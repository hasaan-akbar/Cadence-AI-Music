"""End-to-end Stage 2 lyrics retrieval, caching, error states, and licensing tests."""

from __future__ import annotations

from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.providers.base_provider import (
    ProviderAuthError,
    ProviderCandidate,
    ProviderRateLimitError,
    ProviderResponseError,
    ProviderTimeoutError,
    ProviderUnavailableError,
)
from app.schemas.lyrics import LyricsContentAccess, LyricsSource
from tests.conftest import FakeLyricsProvider, sample_authorized_candidate


def _payload(
    *,
    track_id: str = "trk_1",
    title: str = "Midnight Resonance",
    artist: str = "Cadence Ensemble",
) -> dict[str, object]:
    return {
        "track_id": track_id,
        "song": {
            "track_id": track_id,
            "title": title,
            "artist": artist,
            "album": "Nocturnes",
            "duration_seconds": 214.5,
        },
    }


def test_retrieval_caches_permitted_results_and_avoids_repeat_provider_calls(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    provider = FakeLyricsProvider(candidates=[sample_authorized_candidate()])
    app = create_app(settings=test_settings, lyrics_provider=provider)

    with TestClient(app) as client:
        first = client.post("/internal/v1/lyrics", headers=internal_headers, json=_payload())
        second = client.post(
            "/internal/v1/lyrics",
            headers=internal_headers,
            json=_payload(track_id="trk_2"),
        )

    assert first.status_code == 200
    assert first.json()["data"]["status"] == "found"
    assert first.json()["data"]["cached"] is False

    assert second.status_code == 200
    assert second.json()["data"]["status"] == "found"
    assert second.json()["data"]["cached"] is True
    assert second.json()["data"]["track_id"] == "trk_2"
    assert provider.call_count == 1


def test_retrieval_rejects_missing_metadata_without_calling_provider(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    provider = FakeLyricsProvider(candidates=[sample_authorized_candidate()])
    app = create_app(settings=test_settings, lyrics_provider=provider)

    with TestClient(app) as client:
        res = client.post(
            "/internal/v1/lyrics",
            headers=internal_headers,
            json=_payload(title="   ", artist="Unknown Artist"),
        )

    assert res.status_code == 200
    assert res.json()["data"]["status"] == "insufficient_metadata"
    assert res.json()["data"]["lyrics_text"] is None
    assert provider.call_count == 0


def test_retrieval_handles_empty_results_and_ambiguous_matches(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    empty_provider = FakeLyricsProvider(candidates=[])
    with TestClient(create_app(settings=test_settings, lyrics_provider=empty_provider)) as client:
        res = client.post("/internal/v1/lyrics", headers=internal_headers, json=_payload())
    assert res.status_code == 200
    assert res.json()["data"]["status"] == "not_found"

    ambiguous_provider = FakeLyricsProvider(
        candidates=[
            ProviderCandidate(
                provider="lrclib",
                source=LyricsSource.LRCLIB,
                provider_track_id="a",
                title="Midnight Resonance",
                artist="Cadence Ensemble",
                duration_seconds=180.0,
                plain_lyrics="Version A",
                content_access=LyricsContentAccess.FULL,
                allows_full_lyrics=True,
                allows_caching=True,
            ),
            ProviderCandidate(
                provider="lrclib",
                source=LyricsSource.LRCLIB,
                provider_track_id="b",
                title="Midnight Resonance",
                artist="Cadence Ensemble",
                duration_seconds=250.0,
                plain_lyrics="Version B",
                content_access=LyricsContentAccess.FULL,
                allows_full_lyrics=True,
                allows_caching=True,
            ),
        ]
    )
    ambiguous_payload = {
        "track_id": "trk_amb",
        "song": {
            "track_id": "trk_amb",
            "title": "Midnight Resonance",
            "artist": "Cadence Ensemble",
        },
    }
    with TestClient(
        create_app(settings=test_settings, lyrics_provider=ambiguous_provider)
    ) as client:
        res = client.post("/internal/v1/lyrics", headers=internal_headers, json=ambiguous_payload)
    assert res.status_code == 200
    assert res.json()["data"]["status"] == "ambiguous_match"
    assert res.json()["data"]["lyrics_text"] is None


def test_retrieval_maps_provider_failures_to_granular_statuses(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    cases = [
        (ProviderTimeoutError("timed out", provider="lrclib"), "provider_unavailable"),
        (ProviderUnavailableError("down", provider="lrclib"), "provider_unavailable"),
        (
            ProviderRateLimitError("429", provider="lrclib", retry_after_seconds=30),
            "provider_rate_limited",
        ),
        (ProviderAuthError("bad key", provider="musixmatch"), "provider_error"),
        (ProviderResponseError("bad json", provider="lrclib"), "provider_error"),
    ]

    for exc, expected_status in cases:
        provider = FakeLyricsProvider(error=exc)
        with TestClient(create_app(settings=test_settings, lyrics_provider=provider)) as client:
            res = client.post("/internal/v1/lyrics", headers=internal_headers, json=_payload())
        assert res.status_code == 200
        assert res.json()["data"]["status"] == expected_status
        assert res.json()["data"]["lyrics_text"] is None


def test_retrieval_handles_unconfigured_provider_gracefully(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    provider = FakeLyricsProvider(configured=False, name="none", source=LyricsSource.NONE)
    with TestClient(create_app(settings=test_settings, lyrics_provider=provider)) as client:
        res = client.post("/internal/v1/lyrics", headers=internal_headers, json=_payload())

    assert res.status_code == 200
    assert res.json()["data"]["status"] == "provider_unavailable"
    assert provider.call_count == 0


def test_retrieval_enforces_licensing_restrictions_and_does_not_cache_restricted(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    restricted_candidate = ProviderCandidate(
        provider="musixmatch",
        source=LyricsSource.MUSIXMATCH,
        provider_track_id="mxm-77",
        title="Midnight Resonance",
        artist="Cadence Ensemble",
        duration_seconds=214.5,
        plain_lyrics=None,
        content_access=LyricsContentAccess.RESTRICTED,
        allows_full_lyrics=False,
        allows_caching=False,
        allows_persistence=False,
        attribution="Lyrics powered by Musixmatch",
        external_url="https://www.musixmatch.com/lyrics/77",
    )
    provider = FakeLyricsProvider(
        candidates=[restricted_candidate],
        name="musixmatch",
        source=LyricsSource.MUSIXMATCH,
    )
    with TestClient(create_app(settings=test_settings, lyrics_provider=provider)) as client:
        first = client.post("/internal/v1/lyrics", headers=internal_headers, json=_payload())
        second = client.post("/internal/v1/lyrics", headers=internal_headers, json=_payload())

    assert first.status_code == 200
    data = first.json()["data"]
    assert data["status"] == "not_licensed"
    assert data["lyrics_text"] is None
    assert data["license"]["external_url"] == "https://www.musixmatch.com/lyrics/77"
    assert data["license"]["allows_persistence"] is False
    # Restricted results must not be cached.
    assert second.json()["data"]["cached"] is False
    assert provider.call_count == 2
