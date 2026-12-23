"""Lyrics identification and retrieval Pydantic schemas (Phase 5, Stage 2).

Extends the Stage 1 foundation schemas with rich song identification metadata,
structured match scoring results, explicit provider licensing metadata, and
fine-grained retrieval result statuses.
"""

from __future__ import annotations

from datetime import datetime
from enum import StrEnum
from typing import Any

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.core.languages import TextDirection, resolve_language_and_script


class LyricsStatus(StrEnum):
    """Granular lifecycle / retrieval status for a lyrics request."""

    FOUND = "found"
    NOT_FOUND = "not_found"
    LANGUAGE_MISMATCH = "language_mismatch"
    AMBIGUOUS_MATCH = "ambiguous_match"
    INSUFFICIENT_METADATA = "insufficient_metadata"
    PROVIDER_UNAVAILABLE = "provider_unavailable"
    PROVIDER_RATE_LIMITED = "provider_rate_limited"
    PROVIDER_ERROR = "provider_error"
    NOT_LICENCED = "not_licensed"
    NOT_IMPLEMENTED = "not_implemented"
    PENDING = "pending"


class LyricsSource(StrEnum):
    """Origin of lyrics data."""

    NONE = "none"
    LRCLIB = "lrclib"
    MUSIXMATCH = "musixmatch"
    EXTERNAL_PROVIDER = "external_provider"
    AI_GENERATED = "ai_generated"
    USER_SUBMITTED = "user_submitted"


class LyricsContentAccess(StrEnum):
    """What level of lyrics content the provider's terms permit returning."""

    NONE = "none"
    FULL = "full"
    SNIPPET = "snippet"
    METADATA_ONLY = "metadata_only"
    RESTRICTED = "restricted"


class MatchStatus(StrEnum):
    """Outcome of song-to-candidate identification matching."""

    MATCHED = "matched"
    REJECTED = "rejected"
    AMBIGUOUS = "ambiguous"
    NO_CANDIDATES = "no_candidates"
    SKIPPED = "skipped"


class SongMetadata(BaseModel):
    """Song metadata supplied by the Dart Shelf backend for identification.

    Original display values are preserved unmodified; normalization is applied
    separately during lookup and matching.
    """

    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    track_id: str = Field(..., min_length=1, max_length=128)
    title: str = Field(default="", max_length=256)
    artist: str = Field(default="", max_length=256)
    album: str | None = Field(default=None, max_length=256)
    album_artist: str | None = Field(default=None, max_length=256)
    duration_seconds: float | None = Field(default=None, gt=0.0, le=86400.0)
    release_year: int | None = Field(default=None, ge=1900, le=2100)
    isrc: str | None = Field(default=None, max_length=32)
    source_id: str | None = Field(default=None, max_length=128)
    source_provider: str | None = Field(default=None, max_length=64)
    audio_metadata: dict[str, str | int | float | bool | None] | None = None
    language: str | None = Field(default=None, min_length=2, max_length=16)

    @field_validator("isrc")
    @classmethod
    def _normalize_isrc(cls, value: str | None) -> str | None:
        if value is None:
            return None
        cleaned = value.replace("-", "").replace(" ", "").strip().upper()
        return cleaned or None

    @field_validator("language")
    @classmethod
    def _normalize_language(cls, value: str | None) -> str | None:
        if value is None:
            return None
        cleaned = value.strip().lower()
        return cleaned or None


class LanguageMetadata(BaseModel):
    """Language descriptor for lyrics content."""

    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    code: str = Field(
        ...,
        min_length=2,
        max_length=16,
        description="ISO 639 language tag (e.g., 'en', 'ur', 'hi').",
    )
    name: str | None = Field(default=None, max_length=64)
    native_name: str | None = Field(default=None, max_length=64)
    script: str | None = Field(default=None, max_length=32)
    direction: TextDirection = Field(default="ltr")
    confidence: float | None = Field(default=None, ge=0.0, le=1.0)


class LyricsMatchResult(BaseModel):
    """Structured result describing how a provider candidate matched the request."""

    model_config = ConfigDict(extra="forbid")

    matched_title: str | None = None
    matched_artist: str | None = None
    matched_album: str | None = None
    provider: str | None = None
    provider_track_id: str | None = None
    confidence: float = Field(default=0.0, ge=0.0, le=1.0)
    status: MatchStatus = MatchStatus.NO_CANDIDATES
    duration_seconds: float | None = None
    isrc: str | None = None
    available_metadata: dict[str, Any] = Field(default_factory=dict)
    rejection_reason: str | None = None


class LyricsLicenseInfo(BaseModel):
    """Licensing, attribution, and caching constraints enforced for a result."""

    model_config = ConfigDict(extra="forbid")

    content_access: LyricsContentAccess = LyricsContentAccess.NONE
    allows_full_lyrics: bool = False
    allows_caching: bool = False
    allows_persistence: bool = False
    attribution: str | None = None
    copyright_notice: str | None = None
    external_url: str | None = None


class LyricsMetadata(BaseModel):
    """Metadata describing the provenance and state of lyrics content."""

    model_config = ConfigDict(extra="forbid")

    source: LyricsSource = Field(default=LyricsSource.NONE)
    status: LyricsStatus = Field(default=LyricsStatus.NOT_FOUND)
    language: LanguageMetadata | None = None
    is_synced: bool = False
    is_instrumental: bool = False
    updated_at: datetime | None = None


class LyricsRequest(BaseModel):
    """Internal API request payload sent by the Dart Shelf backend."""

    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    track_id: str = Field(..., min_length=1, max_length=128)
    song: SongMetadata
    preferred_language: str | None = Field(default=None, min_length=2, max_length=32)
    preferred_script: str | None = Field(default=None, max_length=32)

    @field_validator("preferred_language", "preferred_script", mode="before")
    @classmethod
    def _empty_optional_to_none(cls, value: object) -> object:
        if isinstance(value, str) and not value.strip():
            return None
        return value

    @model_validator(mode="after")
    def _validate_optional_language_and_script(self) -> LyricsRequest:
        if self.preferred_language is not None:
            lang_def, script_def = resolve_language_and_script(
                self.preferred_language,
                self.preferred_script,
            )
            self.preferred_language = lang_def.code
            self.preferred_script = script_def.name
        elif self.preferred_script is not None:
            raise ValueError("preferred_script requires preferred_language to be specified.")
        return self


class LyricsResponse(BaseModel):
    """Structured internal API response returned to the Dart Shelf backend."""

    model_config = ConfigDict(extra="forbid")

    track_id: str = Field(..., min_length=1, max_length=128)
    song: SongMetadata
    lyrics_text: str | None = None
    synced_lyrics: str | None = None
    metadata: LyricsMetadata
    match: LyricsMatchResult | None = None
    license: LyricsLicenseInfo | None = None
    status: LyricsStatus
    message: str | None = None
    cached: bool = False
