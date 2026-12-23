"""Mocked external lyrics provider tests (LRCLIB, Musixmatch, Disabled)."""

from __future__ import annotations

import asyncio

import httpx
import pytest

from app.providers.base_provider import (
    ProviderAuthError,
    ProviderRateLimitError,
    ProviderResponseError,
    ProviderTimeoutError,
    ProviderUnavailableError,
)
from app.providers.lrclib_provider import LrclibProvider
from app.providers.musixmatch_provider import MusixmatchProvider
from app.providers.provider_factory import DisabledLyricsProvider
from app.schemas.lyrics import LyricsContentAccess, SongMetadata
from app.services.metadata_normalizer import normalize_song_metadata


def _query() -> object:
    return normalize_song_metadata(
        SongMetadata(
            track_id="t1",
            title="Blinding Lights",
            artist="The Weeknd",
            album="After Hours",
            duration_seconds=200.0,
        )
    )


def test_lrclib_exact_get_returns_full_lyrics_and_sends_user_agent() -> None:
    seen_headers: dict[str, str] = {}

    def handler(request: httpx.Request) -> httpx.Response:
        seen_headers.update(dict(request.headers))
        assert request.url.path == "/api/get"
        return httpx.Response(
            200,
            json={
                "id": 12345,
                "trackName": "Blinding Lights",
                "artistName": "The Weeknd",
                "albumName": "After Hours",
                "duration": 200,
                "instrumental": False,
                "plainLyrics": "I been tryna call",
                "syncedLyrics": "[00:27.00] I been tryna call",
            },
        )

    async def _run() -> None:
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            provider = LrclibProvider(
                user_agent="CadenceAI/0.2.0 (test)",
                http_client=client,
            )
            results = await provider.search(_query())  # type: ignore[arg-type]

        assert len(results) == 1
        assert results[0].title == "Blinding Lights"
        assert results[0].plain_lyrics == "I been tryna call"
        assert results[0].synced_lyrics == "[00:27.00] I been tryna call"
        assert results[0].content_access == LyricsContentAccess.FULL
        assert results[0].allows_full_lyrics is True
        assert seen_headers.get("user-agent") == "CadenceAI/0.2.0 (test)"

    asyncio.run(_run())


def test_lrclib_falls_back_to_search_on_404_and_handles_empty() -> None:
    paths: list[str] = []

    def handler(request: httpx.Request) -> httpx.Response:
        paths.append(request.url.path)
        if request.url.path == "/api/get":
            return httpx.Response(404, json={"message": "Not Found"})
        return httpx.Response(200, json=[])

    async def _run() -> None:
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            provider = LrclibProvider(http_client=client)
            results = await provider.search(_query())  # type: ignore[arg-type]

        assert paths == ["/api/get", "/api/search"]
        assert results == []

    asyncio.run(_run())


def test_lrclib_handles_rate_limit_auth_timeout_and_malformed_json() -> None:
    def rate_limit_handler(request: httpx.Request) -> httpx.Response:
        _ = request
        return httpx.Response(429, headers={"Retry-After": "45"})

    def auth_handler(request: httpx.Request) -> httpx.Response:
        _ = request
        return httpx.Response(403)

    def malformed_handler(request: httpx.Request) -> httpx.Response:
        _ = request
        return httpx.Response(200, content=b"not-valid-json{{{")

    def timeout_handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ReadTimeout("timed out", request=request)

    async def _run() -> None:
        async with httpx.AsyncClient(transport=httpx.MockTransport(rate_limit_handler)) as client:
            with pytest.raises(ProviderRateLimitError) as exc_info:
                await LrclibProvider(http_client=client).search(_query())  # type: ignore[arg-type]
            assert exc_info.value.retry_after_seconds == 45

        async with httpx.AsyncClient(transport=httpx.MockTransport(auth_handler)) as client:
            with pytest.raises(ProviderAuthError):
                await LrclibProvider(http_client=client).search(_query())  # type: ignore[arg-type]

        async with httpx.AsyncClient(transport=httpx.MockTransport(malformed_handler)) as client:
            with pytest.raises(ProviderResponseError):
                await LrclibProvider(http_client=client).search(_query())  # type: ignore[arg-type]

        async with httpx.AsyncClient(transport=httpx.MockTransport(timeout_handler)) as client:
            with pytest.raises(ProviderTimeoutError):
                await LrclibProvider(http_client=client).search(_query())  # type: ignore[arg-type]

    asyncio.run(_run())


def test_musixmatch_enforces_snippet_and_restricted_licensing() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/track.search"):
            return httpx.Response(
                200,
                json={
                    "message": {
                        "header": {"status_code": 200},
                        "body": {
                            "track_list": [
                                {
                                    "track": {
                                        "track_id": 100,
                                        "track_name": "Blinding Lights",
                                        "artist_name": "The Weeknd",
                                        "has_lyrics": 1,
                                        "restricted": 0,
                                        "track_share_url": "https://www.musixmatch.com/lyrics/100",
                                    }
                                },
                                {
                                    "track": {
                                        "track_id": 200,
                                        "track_name": "Restricted Song",
                                        "artist_name": "Artist",
                                        "has_lyrics": 1,
                                        "restricted": 1,
                                        "track_share_url": "https://www.musixmatch.com/lyrics/200",
                                    }
                                },
                            ]
                        },
                    }
                },
            )
        return httpx.Response(
            200,
            json={
                "message": {
                    "header": {"status_code": 200},
                    "body": {
                        "lyrics": {
                            "restricted": 0,
                            "lyrics_body": (
                                "Snippet line...\n"
                                "******* This Lyrics is NOT for Commercial use *******"
                            ),
                            "lyrics_copyright": "Lyrics powered by www.musixmatch.com",
                        }
                    },
                }
            },
        )

    async def _run() -> None:
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            provider = MusixmatchProvider(api_key="test-mxm-key", http_client=client)
            candidates = await provider.search(_query())  # type: ignore[arg-type]

        assert len(candidates) == 2
        assert candidates[0].content_access == LyricsContentAccess.SNIPPET
        assert candidates[0].allows_full_lyrics is False
        assert candidates[0].allows_caching is False
        assert candidates[0].external_url == "https://www.musixmatch.com/lyrics/100"
        assert candidates[1].content_access == LyricsContentAccess.RESTRICTED
        assert candidates[1].plain_lyrics is None

    asyncio.run(_run())


def test_disabled_provider_raises_unavailable() -> None:
    provider = DisabledLyricsProvider()
    assert provider.is_configured is False
    with pytest.raises(ProviderUnavailableError):
        asyncio.run(provider.search(_query()))  # type: ignore[arg-type]
