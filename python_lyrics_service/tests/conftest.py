"""Shared pytest fixtures for the Cadence Python Lyrics Service."""

from __future__ import annotations

from collections.abc import Iterator

import pytest
from fastapi.testclient import TestClient
from pydantic import SecretStr

from app.core.config import Settings
from app.core.security import INTERNAL_API_KEY_HEADER
from app.main import create_app
from app.providers.base_provider import BaseLyricsProvider, ProviderCandidate
from app.schemas.lyrics import LyricsContentAccess, LyricsSource
from app.services.metadata_normalizer import NormalizedSongMetadata

TEST_INTERNAL_API_KEY = "unit-test-internal-api-key-0123456789abcdef"


class FakeLyricsProvider(BaseLyricsProvider):
    """Deterministic in-memory provider for offline automated tests."""

    def __init__(
        self,
        *,
        candidates: list[ProviderCandidate] | None = None,
        error: Exception | None = None,
        configured: bool = True,
        name: str = "lrclib",
        source: LyricsSource = LyricsSource.LRCLIB,
    ) -> None:
        self._candidates = candidates if candidates is not None else []
        self._error = error
        self._configured = configured
        self._name = name
        self._source = source
        self.call_count = 0

    @property
    def provider_name(self) -> str:
        return self._name

    @property
    def source_enum(self) -> LyricsSource:
        return self._source

    @property
    def is_configured(self) -> bool:
        return self._configured

    async def search(self, query: NormalizedSongMetadata) -> list[ProviderCandidate]:
        _ = query
        self.call_count += 1
        if self._error is not None:
            raise self._error
        return list(self._candidates)


def sample_authorized_candidate() -> ProviderCandidate:
    return ProviderCandidate(
        provider="lrclib",
        source=LyricsSource.LRCLIB,
        provider_track_id="lrclib-9001",
        title="Midnight Resonance",
        artist="Cadence Ensemble",
        album="Nocturnes",
        duration_seconds=214.5,
        plain_lyrics="Under the quiet stars\nA melody awakens",
        synced_lyrics="[00:05.00] Under the quiet stars\n[00:10.50] A melody awakens",
        content_access=LyricsContentAccess.FULL,
        allows_full_lyrics=True,
        allows_caching=True,
        allows_persistence=False,
        attribution="Lyrics provided by LRCLIB (https://lrclib.net)",
        external_url="https://lrclib.net/api/get/9001",
    )


@pytest.fixture
def test_settings() -> Settings:
    """Return isolated test settings that do not depend on local .env files."""
    return Settings(
        _env_file=None,
        service_name="cadence-python-lyrics-service",
        service_version="0.5.0",
        service_host="127.0.0.1",
        service_port=8001,
        service_env="test",
        internal_api_key=SecretStr(TEST_INTERNAL_API_KEY),
        dart_backend_url="http://127.0.0.1:8080",
        request_timeout=5.0,
        max_request_body_bytes=4096,
        cors_allowed_origins="",
        log_level="WARNING",
        lyrics_provider="lrclib",
        lyrics_cache_ttl_seconds=300,
    )


@pytest.fixture
def fake_provider() -> FakeLyricsProvider:
    return FakeLyricsProvider(candidates=[sample_authorized_candidate()])


@pytest.fixture
def client(
    test_settings: Settings,
    fake_provider: FakeLyricsProvider,
) -> Iterator[TestClient]:
    """Yield a TestClient with FastAPI lifespan startup/shutdown active."""
    app = create_app(settings=test_settings, lyrics_provider=fake_provider)
    with TestClient(app, raise_server_exceptions=False) as test_client:
        yield test_client


@pytest.fixture
def internal_headers() -> dict[str, str]:
    """Return valid internal authentication headers."""
    return {
        INTERNAL_API_KEY_HEADER: TEST_INTERNAL_API_KEY,
        "X-Request-ID": "req-test-12345",
    }
