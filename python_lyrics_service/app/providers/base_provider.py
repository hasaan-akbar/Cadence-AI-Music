"""Base provider contract and typed provider exceptions."""

from __future__ import annotations

from abc import ABC, abstractmethod
from dataclasses import dataclass

from app.schemas.lyrics import LyricsContentAccess, LyricsLicenseInfo, LyricsSource
from app.services.metadata_normalizer import NormalizedSongMetadata


class ProviderError(Exception):
    """Base exception for lyrics provider failures."""

    def __init__(self, message: str, *, provider: str) -> None:
        super().__init__(message)
        self.message = message
        self.provider = provider


class ProviderUnavailableError(ProviderError):
    """Raised when the provider is disabled, unconfigured, or unreachable."""


class ProviderAuthError(ProviderError):
    """Raised when provider API credentials are rejected or expired."""


class ProviderRateLimitError(ProviderError):
    """Raised when the provider returns HTTP 429 or enforces rate limits."""

    def __init__(
        self,
        message: str,
        *,
        provider: str,
        retry_after_seconds: int | None = None,
    ) -> None:
        super().__init__(message, provider=provider)
        self.retry_after_seconds = retry_after_seconds


class ProviderTimeoutError(ProviderError):
    """Raised when a provider HTTP call exceeds the configured timeout."""


class ProviderResponseError(ProviderError):
    """Raised when the provider returns malformed or unexpected payload data."""


@dataclass(frozen=True, slots=True)
class ProviderCandidate:
    """Normalized candidate returned by an external lyrics provider."""

    provider: str
    source: LyricsSource
    provider_track_id: str | None
    title: str
    artist: str
    album: str | None = None
    duration_seconds: float | None = None
    isrc: str | None = None
    language: str | None = None
    plain_lyrics: str | None = None
    synced_lyrics: str | None = None
    is_instrumental: bool = False
    content_access: LyricsContentAccess = LyricsContentAccess.NONE
    allows_full_lyrics: bool = False
    allows_caching: bool = False
    allows_persistence: bool = False
    attribution: str | None = None
    copyright_notice: str | None = None
    external_url: str | None = None

    @property
    def has_lyrics_content(self) -> bool:
        return bool((self.plain_lyrics and self.plain_lyrics.strip()) or self.synced_lyrics)

    def to_license_info(self) -> LyricsLicenseInfo:
        return LyricsLicenseInfo(
            content_access=self.content_access,
            allows_full_lyrics=self.allows_full_lyrics,
            allows_caching=self.allows_caching,
            allows_persistence=self.allows_persistence,
            attribution=self.attribution,
            copyright_notice=self.copyright_notice,
            external_url=self.external_url,
        )


class BaseLyricsProvider(ABC):
    """Abstract interface for officially supported lyrics providers."""

    @property
    @abstractmethod
    def provider_name(self) -> str:
        """Stable lowercase provider identifier (e.g., ``lrclib``, ``musixmatch``)."""

    @property
    @abstractmethod
    def source_enum(self) -> LyricsSource:
        """Schema ``LyricsSource`` value corresponding to this provider."""

    @property
    @abstractmethod
    def is_configured(self) -> bool:
        """Whether this provider has all required configuration/credentials."""

    @abstractmethod
    async def search(self, query: NormalizedSongMetadata) -> list[ProviderCandidate]:
        """Search the provider and return zero or more structured candidates."""
