"""Pydantic schemas for Stage 10.5 multilingual lyrics translation."""

from __future__ import annotations

from datetime import datetime
from enum import StrEnum
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.core.languages import (
    TextDirection,
    ValidationStatus,
    resolve_language,
    resolve_language_and_script,
)
from app.schemas.generation import GeneratedLyricsSection

ELIGIBLE_TRANSLATION_SOURCES: frozenset[str] = frozenset(
    {
        "ai_generated",
        "user_created",
        "user_supplied",
        "personal_edit",
        "authorized_original",
    }
)


class LyricsTranslationStatus(StrEnum):
    """Outcome status for an internal multilingual lyrics translation request."""

    TRANSLATED = "translated"
    INELIGIBLE_SOURCE = "ineligible_source"
    PROVIDER_UNAVAILABLE = "provider_unavailable"
    PROVIDER_RATE_LIMITED = "provider_rate_limited"
    PROVIDER_ERROR = "provider_error"
    TRANSLATION_FAILED = "translation_failed"


class LyricsTranslationRequest(BaseModel):
    """Validated internal request payload for ``POST /internal/v1/lyrics/translate``."""

    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    track_id: str | None = Field(default=None, max_length=128)
    track_fingerprint: str | None = Field(default=None, max_length=128)
    source_variant_id: str | None = Field(default=None, max_length=128)
    title: str | None = Field(default=None, max_length=200)
    source_language: str = Field(..., min_length=2, max_length=32)
    target_language: str = Field(..., min_length=2, max_length=32)
    script: str | None = Field(default=None, max_length=32)
    sections: list[GeneratedLyricsSection] = Field(..., min_length=1, max_length=24)
    lyrics_type: str = Field(default="original", min_length=1, max_length=40)
    lyrics_source: str = Field(default="ai_generated", min_length=1, max_length=40)

    @field_validator(
        "track_id",
        "track_fingerprint",
        "source_variant_id",
        "title",
        "script",
        mode="before",
    )
    @classmethod
    def _empty_to_none(cls, value: object) -> object:
        if isinstance(value, str) and not value.strip():
            return None
        return value

    @model_validator(mode="after")
    def _validate_languages(self) -> LyricsTranslationRequest:
        src_def = resolve_language(self.source_language)
        tgt_def, tgt_script = resolve_language_and_script(self.target_language, self.script)
        self.source_language = src_def.code
        self.target_language = tgt_def.code
        self.script = tgt_script.name
        if self.source_language == self.target_language and self.source_language != "pa":
            raise ValueError(
                f"target_language ('{self.target_language}') must differ from "
                f"source_language ('{self.source_language}')."
            )
        return self


class LyricsTranslationMetadata(BaseModel):
    """Structured diagnostic & alignment metadata for a translation result."""

    model_config = ConfigDict(extra="forbid")

    section_count: int = Field(default=0, ge=0)
    line_count: int = Field(default=0, ge=0)
    timed_line_count: int = Field(default=0, ge=0)
    structure_preserved: bool = True
    language_validation_status: ValidationStatus | None = None
    language_validation_warning: str | None = None
    timestamp_warnings: list[str] = Field(default_factory=list)


class LyricsTranslationResponse(BaseModel):
    """Structured response returned by ``POST /internal/v1/lyrics/translate``."""

    model_config = ConfigDict(extra="forbid")

    status: LyricsTranslationStatus
    track_id: str | None = None
    title: str | None = None
    source_language: str
    display_language: str
    is_translation: Literal[True] = True
    translation_of: str | None = None
    lyrics_type: Literal["translation"] = "translation"
    lyrics_source: str = "ai_translation"
    is_synchronized: bool = False
    timing_status: Literal["estimated_from_original", "unavailable"] = "unavailable"
    timestamp_provenance: Literal["original", "estimated_from_original", "unavailable"] = (
        "unavailable"
    )
    sections: list[GeneratedLyricsSection] = Field(default_factory=list)
    lyrics: str | None = None
    structure: list[str] = Field(default_factory=list)
    language: str
    native_language_name: str
    script: str
    text_direction: TextDirection
    provider: str
    model: str | None = None
    translated_at: datetime
    metadata: LyricsTranslationMetadata
    message: str | None = None
