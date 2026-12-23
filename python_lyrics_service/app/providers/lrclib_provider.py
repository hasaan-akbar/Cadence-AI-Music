"""Official LRCLIB REST API provider (https://lrclib.net/docs).

LRCLIB is an open, community-maintained lyrics API that requires a descriptive
``User-Agent`` header and asks clients to cache responsibly and honor
``Retry-After`` on HTTP 429 responses.
"""

from __future__ import annotations

import logging
from typing import Any

import httpx

from app.providers.base_provider import (
    BaseLyricsProvider,
    ProviderAuthError,
    ProviderCandidate,
    ProviderRateLimitError,
    ProviderResponseError,
    ProviderTimeoutError,
    ProviderUnavailableError,
)
from app.schemas.lyrics import LyricsContentAccess, LyricsSource
from app.services.metadata_normalizer import NormalizedSongMetadata

logger = logging.getLogger("cadence.lyrics.provider.lrclib")


class LrclibProvider(BaseLyricsProvider):
    """Retrieves lyrics candidates via LRCLIB's official ``/api/get`` and ``/api/search``."""

    def __init__(
        self,
        *,
        base_url: str = "https://lrclib.net",
        user_agent: str = "CadenceAI/0.2.0 (https://github.com/cadence-ai/cadence-music)",
        timeout_seconds: float = 8.0,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._base_url = base_url.rstrip("/")
        self._user_agent = user_agent
        self._timeout = timeout_seconds
        self._external_client = http_client

    @property
    def provider_name(self) -> str:
        return "lrclib"

    @property
    def source_enum(self) -> LyricsSource:
        return LyricsSource.LRCLIB

    @property
    def is_configured(self) -> bool:
        return bool(self._base_url)

    async def search(self, query: NormalizedSongMetadata) -> list[ProviderCandidate]:
        if not self.is_configured:
            raise ProviderUnavailableError(
                "LRCLIB provider base URL is not configured.",
                provider=self.provider_name,
            )

        candidates: list[ProviderCandidate] = []
        seen_ids: set[str] = set()

        # 1. Try exact lookup via GET /api/get when title, artist, and duration/album exist.
        if (
            query.query_title
            and query.query_artist
            and (query.duration_seconds is not None or query.query_album)
        ):
            exact_params: dict[str, str | int] = {
                "track_name": query.query_title,
                "artist_name": query.query_artist,
            }
            if query.query_album:
                exact_params["album_name"] = query.query_album
            if query.duration_seconds is not None:
                exact_params["duration"] = round(query.duration_seconds)

            exact_payload = await self._request_json("/api/get", exact_params, allow_404=True)
            if isinstance(exact_payload, dict):
                parsed = self._parse_record(exact_payload)
                if parsed is not None:
                    candidates.append(parsed)
                    if parsed.provider_track_id:
                        seen_ids.add(parsed.provider_track_id)

        # 2. Query GET /api/search for candidate evaluation when exact lookup did not return.
        if not candidates and query.query_title:
            search_params: dict[str, str] = {"track_name": query.query_title}
            if query.query_artist:
                search_params["artist_name"] = query.query_artist
            if query.query_album:
                search_params["album_name"] = query.query_album

            search_payload = await self._request_json("/api/search", search_params, allow_404=True)
            if isinstance(search_payload, list):
                for item in search_payload[:15]:
                    if not isinstance(item, dict):
                        continue
                    parsed = self._parse_record(item)
                    if parsed is None:
                        continue
                    if parsed.provider_track_id and parsed.provider_track_id in seen_ids:
                        continue
                    if parsed.provider_track_id:
                        seen_ids.add(parsed.provider_track_id)
                    candidates.append(parsed)
            elif search_payload is not None:
                raise ProviderResponseError(
                    "LRCLIB search endpoint returned an unexpected non-list payload.",
                    provider=self.provider_name,
                )

        return candidates

    async def _request_json(
        self,
        path: str,
        params: dict[str, Any],
        *,
        allow_404: bool = False,
    ) -> Any:
        url = f"{self._base_url}{path}"
        headers = {
            "Accept": "application/json",
            "User-Agent": self._user_agent,
            "Lrclib-Client": self._user_agent,
        }

        try:
            if self._external_client is not None:
                response = await self._external_client.get(
                    url,
                    params=params,
                    headers=headers,
                    timeout=self._timeout,
                )
            else:
                async with httpx.AsyncClient(
                    timeout=self._timeout,
                    follow_redirects=False,
                ) as client:
                    response = await client.get(url, params=params, headers=headers)
        except httpx.TimeoutException as exc:
            logger.warning(
                "LRCLIB request timed out.",
                extra={"extra_fields": {"event": "provider_timeout", "provider": "lrclib"}},
            )
            raise ProviderTimeoutError(
                "LRCLIB lyrics provider request timed out.",
                provider=self.provider_name,
            ) from exc
        except httpx.RequestError as exc:
            logger.warning(
                "LRCLIB network error.",
                extra={"extra_fields": {"event": "provider_network_error", "provider": "lrclib"}},
            )
            raise ProviderUnavailableError(
                "Unable to reach LRCLIB lyrics provider.",
                provider=self.provider_name,
            ) from exc

        if response.status_code == 404 and allow_404:
            return None
        if response.status_code in {401, 403}:
            raise ProviderAuthError(
                "LRCLIB provider rejected the request credentials.",
                provider=self.provider_name,
            )
        if response.status_code == 429:
            retry_after = _parse_retry_after(response.headers.get("retry-after"))
            raise ProviderRateLimitError(
                "LRCLIB lyrics provider rate limit exceeded.",
                provider=self.provider_name,
                retry_after_seconds=retry_after,
            )
        if response.status_code >= 500:
            raise ProviderUnavailableError(
                f"LRCLIB lyrics provider returned HTTP {response.status_code}.",
                provider=self.provider_name,
            )
        if response.status_code != 200:
            raise ProviderResponseError(
                f"LRCLIB lyrics provider returned unexpected HTTP {response.status_code}.",
                provider=self.provider_name,
            )

        try:
            return response.json()
        except ValueError as exc:
            raise ProviderResponseError(
                "LRCLIB lyrics provider returned malformed JSON.",
                provider=self.provider_name,
            ) from exc

    def _parse_record(self, raw: dict[str, Any]) -> ProviderCandidate | None:
        track_name = raw.get("trackName") or raw.get("name")
        artist_name = raw.get("artistName")
        if not isinstance(track_name, str) or not track_name.strip():
            return None
        if not isinstance(artist_name, str) or not artist_name.strip():
            return None

        raw_id = raw.get("id")
        provider_track_id = str(raw_id) if raw_id is not None else None
        album_name = raw.get("albumName") if isinstance(raw.get("albumName"), str) else None
        duration = raw.get("duration")
        duration_seconds = (
            float(duration) if isinstance(duration, (int, float)) and duration > 0 else None
        )
        is_instrumental = bool(raw.get("instrumental", False))
        plain_lyrics = (
            raw.get("plainLyrics").strip()
            if isinstance(raw.get("plainLyrics"), str) and raw.get("plainLyrics").strip()
            else None
        )
        synced_lyrics = (
            raw.get("syncedLyrics").strip()
            if isinstance(raw.get("syncedLyrics"), str) and raw.get("syncedLyrics").strip()
            else None
        )

        has_text = bool(plain_lyrics or synced_lyrics)
        content_access = LyricsContentAccess.FULL if has_text else LyricsContentAccess.METADATA_ONLY

        return ProviderCandidate(
            provider=self.provider_name,
            source=self.source_enum,
            provider_track_id=provider_track_id,
            title=track_name.strip(),
            artist=artist_name.strip(),
            album=album_name.strip() if album_name else None,
            duration_seconds=duration_seconds,
            plain_lyrics=None if is_instrumental else plain_lyrics,
            synced_lyrics=None if is_instrumental else synced_lyrics,
            is_instrumental=is_instrumental,
            content_access=content_access,
            allows_full_lyrics=has_text and not is_instrumental,
            allows_caching=True,
            allows_persistence=False,
            attribution="Lyrics provided by LRCLIB (https://lrclib.net)",
            external_url=f"{self._base_url}/api/get/{provider_track_id}"
            if provider_track_id
            else self._base_url,
        )


def _parse_retry_after(raw: str | None) -> int | None:
    if not raw:
        return None
    try:
        value = int(raw.strip())
        return value if value > 0 else None
    except ValueError:
        return None
