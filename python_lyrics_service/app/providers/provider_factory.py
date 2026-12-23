"""Factory resolving the configured lyrics provider."""

from __future__ import annotations

import httpx

from app.core.config import Settings
from app.providers.base_provider import (
    BaseLyricsProvider,
    ProviderCandidate,
    ProviderUnavailableError,
)
from app.providers.lrclib_provider import LrclibProvider
from app.providers.musixmatch_provider import MusixmatchProvider
from app.schemas.lyrics import LyricsSource
from app.services.metadata_normalizer import NormalizedSongMetadata


class DisabledLyricsProvider(BaseLyricsProvider):
    """Graceful unavailable provider used when ``LYRICS_PROVIDER=none``."""

    @property
    def provider_name(self) -> str:
        return "none"

    @property
    def source_enum(self) -> LyricsSource:
        return LyricsSource.NONE

    @property
    def is_configured(self) -> bool:
        return False

    async def search(self, query: NormalizedSongMetadata) -> list[ProviderCandidate]:
        _ = query
        raise ProviderUnavailableError(
            "No lyrics provider is currently enabled on this service.",
            provider=self.provider_name,
        )


def create_lyrics_provider(
    settings: Settings,
    *,
    http_client: httpx.AsyncClient | None = None,
) -> BaseLyricsProvider:
    """Instantiate the configured lyrics provider without hardcoding secrets."""
    provider = settings.lyrics_provider
    if provider == "lrclib":
        return LrclibProvider(
            base_url=settings.resolved_provider_base_url,
            user_agent=settings.lyrics_provider_user_agent,
            timeout_seconds=settings.lyrics_request_timeout_seconds,
            http_client=http_client,
        )
    if provider == "musixmatch":
        return MusixmatchProvider(
            api_key=settings.lyrics_provider_api_key.get_secret_value(),
            base_url=settings.resolved_provider_base_url,
            timeout_seconds=settings.lyrics_request_timeout_seconds,
            http_client=http_client,
        )
    return DisabledLyricsProvider()
