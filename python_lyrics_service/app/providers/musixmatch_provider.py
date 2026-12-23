"""Official Musixmatch REST API provider (https://developer.musixmatch.com/documentation).

Enforces Musixmatch copyright and licensing restrictions:
- Requires an explicit ``LYRICS_PROVIDER_API_KEY`` from environment variables.
- Never returns lyrics when ``restricted == 1``.
- Marks free-tier truncated responses as ``snippet`` (never claiming full lyrics).
- Sets ``allows_persistence = False`` and preserves attribution/copyright/external URL.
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

logger = logging.getLogger("cadence.lyrics.provider.musixmatch")

_MUSIXMATCH_FREE_TIER_MARKER = "This Lyrics is NOT for Commercial use"


class MusixmatchProvider(BaseLyricsProvider):
    """Officially documented Musixmatch API v1.1 provider with strict license enforcement."""

    def __init__(
        self,
        *,
        api_key: str,
        base_url: str = "https://api.musixmatch.com/ws/1.1",
        timeout_seconds: float = 8.0,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._api_key = api_key.strip()
        self._base_url = base_url.rstrip("/")
        self._timeout = timeout_seconds
        self._external_client = http_client

    @property
    def provider_name(self) -> str:
        return "musixmatch"

    @property
    def source_enum(self) -> LyricsSource:
        return LyricsSource.MUSIXMATCH

    @property
    def is_configured(self) -> bool:
        return bool(self._api_key and self._base_url)

    async def search(self, query: NormalizedSongMetadata) -> list[ProviderCandidate]:
        if not self.is_configured:
            raise ProviderUnavailableError(
                "Musixmatch provider requires LYRICS_PROVIDER_API_KEY to be configured.",
                provider=self.provider_name,
            )

        search_params: dict[str, Any] = {
            "page_size": 5,
            "page": 1,
            "s_track_rating": "desc",
        }
        if query.query_title:
            search_params["q_track"] = query.query_title
        if query.query_artist:
            search_params["q_artist"] = query.query_artist

        search_body = await self._call_endpoint("track.search", search_params)
        track_list = search_body.get("track_list")
        if not isinstance(track_list, list):
            raise ProviderResponseError(
                "Musixmatch track.search response missing track_list.",
                provider=self.provider_name,
            )

        candidates: list[ProviderCandidate] = []
        for entry in track_list[:5]:
            track = entry.get("track") if isinstance(entry, dict) else None
            if not isinstance(track, dict):
                continue
            track_id = track.get("track_id")
            track_name = track.get("track_name")
            artist_name = track.get("artist_name")
            if not isinstance(track_name, str) or not isinstance(artist_name, str):
                continue

            has_lyrics = bool(track.get("has_lyrics"))
            is_restricted = bool(track.get("restricted"))
            is_instrumental = bool(track.get("instrumental"))
            duration = track.get("track_length")
            duration_seconds = (
                float(duration) if isinstance(duration, (int, float)) and duration > 0 else None
            )
            share_url = (
                track.get("track_share_url")
                if isinstance(track.get("track_share_url"), str)
                else None
            )
            album_name = (
                track.get("album_name") if isinstance(track.get("album_name"), str) else None
            )

            lyrics_body: str | None = None
            lyrics_language: str | None = None
            copyright_notice: str | None = None
            content_access = LyricsContentAccess.METADATA_ONLY
            allows_full_lyrics = False

            if is_restricted:
                content_access = LyricsContentAccess.RESTRICTED
            elif has_lyrics and not is_instrumental and track_id is not None:
                lyrics_payload = await self._call_endpoint(
                    "track.lyrics.get",
                    {"track_id": track_id},
                    allow_not_found=True,
                )
                lyrics_obj = (
                    lyrics_payload.get("lyrics") if isinstance(lyrics_payload, dict) else None
                )
                if isinstance(lyrics_obj, dict):
                    if bool(lyrics_obj.get("restricted")):
                        content_access = LyricsContentAccess.RESTRICTED
                    else:
                        raw_body = lyrics_obj.get("lyrics_body")
                        raw_lang = lyrics_obj.get("lyrics_language")
                        if isinstance(raw_lang, str) and raw_lang.strip():
                            lyrics_language = raw_lang.strip().lower()
                        raw_copyright = lyrics_obj.get("lyrics_copyright")
                        copyright_notice = (
                            raw_copyright.strip()
                            if isinstance(raw_copyright, str) and raw_copyright.strip()
                            else None
                        )
                        if isinstance(raw_body, str) and raw_body.strip():
                            lyrics_body = raw_body.strip()
                            if _MUSIXMATCH_FREE_TIER_MARKER in lyrics_body:
                                content_access = LyricsContentAccess.SNIPPET
                                allows_full_lyrics = False
                            else:
                                content_access = LyricsContentAccess.FULL
                                allows_full_lyrics = True

            candidates.append(
                ProviderCandidate(
                    provider=self.provider_name,
                    source=self.source_enum,
                    provider_track_id=str(track_id) if track_id is not None else None,
                    title=track_name.strip(),
                    artist=artist_name.strip(),
                    album=album_name.strip() if album_name else None,
                    duration_seconds=duration_seconds,
                    isrc=track.get("track_isrc")
                    if isinstance(track.get("track_isrc"), str) and track.get("track_isrc")
                    else None,
                    language=lyrics_language,
                    plain_lyrics=lyrics_body,
                    synced_lyrics=None,
                    is_instrumental=is_instrumental,
                    content_access=content_access,
                    allows_full_lyrics=allows_full_lyrics,
                    allows_caching=False,
                    allows_persistence=False,
                    attribution="Lyrics powered by Musixmatch (https://www.musixmatch.com)",
                    copyright_notice=copyright_notice,
                    external_url=share_url,
                )
            )

        return candidates

    async def _call_endpoint(
        self,
        endpoint: str,
        params: dict[str, Any],
        *,
        allow_not_found: bool = False,
    ) -> dict[str, Any]:
        url = f"{self._base_url}/{endpoint}"
        request_params = {**params, "apikey": self._api_key}

        try:
            if self._external_client is not None:
                response = await self._external_client.get(
                    url,
                    params=request_params,
                    timeout=self._timeout,
                )
            else:
                async with httpx.AsyncClient(
                    timeout=self._timeout,
                    follow_redirects=False,
                ) as client:
                    response = await client.get(url, params=request_params)
        except httpx.TimeoutException as exc:
            logger.warning(
                "Musixmatch request timed out.",
                extra={"extra_fields": {"event": "provider_timeout", "provider": "musixmatch"}},
            )
            raise ProviderTimeoutError(
                "Musixmatch lyrics provider request timed out.",
                provider=self.provider_name,
            ) from exc
        except httpx.RequestError as exc:
            logger.warning(
                "Musixmatch network error.",
                extra={
                    "extra_fields": {"event": "provider_network_error", "provider": "musixmatch"}
                },
            )
            raise ProviderUnavailableError(
                "Unable to reach Musixmatch lyrics provider.",
                provider=self.provider_name,
            ) from exc

        if response.status_code == 429:
            raise ProviderRateLimitError(
                "Musixmatch lyrics provider rate limit exceeded.",
                provider=self.provider_name,
            )
        if response.status_code in {401, 403}:
            raise ProviderAuthError(
                "Musixmatch API key was rejected.",
                provider=self.provider_name,
            )
        if response.status_code >= 500:
            raise ProviderUnavailableError(
                f"Musixmatch provider returned HTTP {response.status_code}.",
                provider=self.provider_name,
            )

        try:
            payload = response.json()
        except ValueError as exc:
            raise ProviderResponseError(
                "Musixmatch provider returned malformed JSON.",
                provider=self.provider_name,
            ) from exc

        message = payload.get("message") if isinstance(payload, dict) else None
        header = message.get("header") if isinstance(message, dict) else None
        body = message.get("body") if isinstance(message, dict) else None
        if not isinstance(header, dict):
            raise ProviderResponseError(
                "Musixmatch response missing message.header.",
                provider=self.provider_name,
            )

        status_code = header.get("status_code")
        if status_code == 404 and allow_not_found:
            return {}
        if status_code in {401, 402, 403}:
            raise ProviderAuthError(
                "Musixmatch API key is invalid or unauthorized for this endpoint.",
                provider=self.provider_name,
            )
        if status_code == 429:
            raise ProviderRateLimitError(
                "Musixmatch API rate limit exceeded.",
                provider=self.provider_name,
            )
        if status_code != 200:
            raise ProviderResponseError(
                f"Musixmatch API returned status code {status_code}.",
                provider=self.provider_name,
            )
        if not isinstance(body, dict):
            return {}
        return body
