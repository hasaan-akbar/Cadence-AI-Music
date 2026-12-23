"""Pydantic schemas for Stage 3 & Stage 4 multilingual AI original lyrics generation."""

from __future__ import annotations

import re
from datetime import datetime
from enum import StrEnum

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.core.languages import (
    TextDirection,
    ValidationStatus,
    resolve_language_and_script,
)

DEFAULT_SONG_STRUCTURE: tuple[str, ...] = (
    "Verse 1",
    "Pre-Chorus",
    "Chorus",
    "Verse 2",
    "Bridge",
    "Final Chorus",
)

_ALLOWED_SECTION_BASES: frozenset[str] = frozenset(
    {
        "verse",
        "chorus",
        "pre-chorus",
        "pre chorus",
        "final chorus",
        "post-chorus",
        "post chorus",
        "bridge",
        "intro",
        "outro",
        "hook",
        "instrumental break",
        "instrumental",
    }
)
_SECTION_NUMBER_SUFFIX_RE = re.compile(r"\s+\d{1,2}$")


class LyricsLength(StrEnum):
    """Target length profile for generated original lyrics."""

    SHORT = "short"
    MEDIUM = "medium"
    LONG = "long"


class LyricsGenre(StrEnum):
    """Supported music genres for AI lyrics generation."""

    POP = "Pop"
    ROCK = "Rock"
    HIP_HOP = "Hip-Hop"
    R_AND_B = "R&B"
    INDIE = "Indie"
    FOLK = "Folk"
    ACOUSTIC = "Acoustic"
    ELECTRONIC = "Electronic"
    JAZZ = "Jazz"
    SOUL = "Soul"
    COUNTRY = "Country"
    ALTERNATIVE = "Alternative"
    BALLAD = "Ballad"
    CINEMATIC = "Cinematic"
    LO_FI = "Lo-Fi"


class LyricsMood(StrEnum):
    """Supported emotional moods for AI lyrics generation."""

    EMOTIONAL = "Emotional"
    NOSTALGIC = "Nostalgic"
    UPLIFTING = "Uplifting"
    MELANCHOLIC = "Melancholic"
    ENERGETIC = "Energetic"
    ROMANTIC = "Romantic"
    DREAMY = "Dreamy"
    REFLECTIVE = "Reflective"
    HOPEFUL = "Hopeful"
    DARK = "Dark"
    CHILL = "Chill"
    DRAMATIC = "Dramatic"


class LyricsGenerationStatus(StrEnum):
    """Outcome status for an AI lyrics generation request."""

    GENERATED = "generated"
    POLICY_REJECTED = "policy_rejected"
    PROVIDER_UNAVAILABLE = "provider_unavailable"
    PROVIDER_RATE_LIMITED = "provider_rate_limited"
    PROVIDER_ERROR = "provider_error"
    GENERATION_FAILED = "generation_failed"


_GENRE_LOOKUP: dict[str, LyricsGenre] = {
    re.sub(r"[\s_\-&]+", "", g.value.lower()): g for g in LyricsGenre
}
_MOOD_LOOKUP: dict[str, LyricsMood] = {
    re.sub(r"[\s_\-]+", "", m.value.lower()): m for m in LyricsMood
}


class LyricsGenerationRequest(BaseModel):
    """Validated user creative inputs for multilingual original AI lyrics generation."""

    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    theme: str = Field(
        ...,
        min_length=3,
        max_length=300,
        description="Core topic, story, or theme for the original song.",
    )
    genre: LyricsGenre = Field(default=LyricsGenre.POP)
    mood: LyricsMood = Field(default=LyricsMood.EMOTIONAL)
    song_title: str | None = Field(default=None, max_length=120)
    style_description: str | None = Field(
        default=None,
        max_length=200,
        description="General descriptive songwriting style (never a specific living artist).",
    )
    structure: list[str] = Field(
        default_factory=lambda: list(DEFAULT_SONG_STRUCTURE),
        min_length=1,
        max_length=12,
    )
    length: LyricsLength = Field(default=LyricsLength.MEDIUM)
    creative_instructions: str | None = Field(default=None, max_length=500)
    language: str = Field(default="en", min_length=2, max_length=32)
    script: str | None = Field(default=None, max_length=32)

    @field_validator("genre", mode="before")
    @classmethod
    def _normalize_genre(cls, value: object) -> object:
        if isinstance(value, str):
            key = re.sub(r"[\s_\-&]+", "", value.strip().lower())
            if key in _GENRE_LOOKUP:
                return _GENRE_LOOKUP[key]
        return value

    @field_validator("mood", mode="before")
    @classmethod
    def _normalize_mood(cls, value: object) -> object:
        if isinstance(value, str):
            key = re.sub(r"[\s_\-]+", "", value.strip().lower())
            if key in _MOOD_LOOKUP:
                return _MOOD_LOOKUP[key]
        return value

    @field_validator("length", mode="before")
    @classmethod
    def _normalize_length(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip().lower()
        return value

    @field_validator(
        "song_title",
        "style_description",
        "creative_instructions",
        "script",
        mode="before",
    )
    @classmethod
    def _empty_to_none(cls, value: object) -> object:
        if isinstance(value, str) and not value.strip():
            return None
        return value

    @field_validator("structure")
    @classmethod
    def _validate_structure(cls, value: list[str]) -> list[str]:
        cleaned: list[str] = []
        for raw in value:
            section = re.sub(r"\s+", " ", raw.strip().strip("[]"))
            if not section or len(section) > 40:
                raise ValueError("Each song structure section must be 1 to 40 characters.")
            base = _SECTION_NUMBER_SUFFIX_RE.sub("", section.lower()).strip()
            if base not in _ALLOWED_SECTION_BASES:
                raise ValueError(
                    f"Unsupported song structure section '{section}'. Supported sections include: "
                    "Intro, Verse, Pre-Chorus, Chorus, Final Chorus, Bridge, Hook, Outro, "
                    "Instrumental Break."
                )
            cleaned.append(section)
        return cleaned

    @model_validator(mode="after")
    def _validate_language_and_script(self) -> LyricsGenerationRequest:
        lang_def, script_def = resolve_language_and_script(self.language, self.script)
        self.language = lang_def.code
        self.script = script_def.name
        return self


class LyricsGenerationMetadata(BaseModel):
    """Structured metadata describing a multilingual lyrics generation result."""

    model_config = ConfigDict(extra="forbid")

    length: LyricsLength
    section_count: int = Field(default=0, ge=0)
    word_count: int = Field(default=0, ge=0)
    policy_check_passed: bool = True
    policy_note: str = (
        "Automated input policy check passed; this is a limited policy filter "
        "and does not constitute a legal guarantee of originality."
    )
    language_validation_status: ValidationStatus | None = None
    language_validation_warning: str | None = None


class LyricsGenerationResponse(BaseModel):
    """Structured response returned by ``POST /internal/v1/lyrics/generate``."""

    model_config = ConfigDict(extra="forbid")

    status: LyricsGenerationStatus
    title: str | None = None
    lyrics: str | None = None
    genre: str
    mood: str
    language_code: str
    language: str
    native_language_name: str
    script: str
    text_direction: TextDirection
    structure: list[str] = Field(default_factory=list)
    provider: str
    model: str | None = None
    generated_at: datetime
    metadata: LyricsGenerationMetadata
    message: str | None = None
