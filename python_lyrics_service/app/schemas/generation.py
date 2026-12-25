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


class TrackAnalysisContext(BaseModel):
    """High-level track metadata & lightweight audio features for one-click AI generation."""

    model_config = ConfigDict(extra="ignore", str_strip_whitespace=True)

    track_id: str | None = Field(default=None, max_length=128)
    title: str | None = Field(default=None, max_length=200)
    artist: str | None = Field(default=None, max_length=200)
    album: str | None = Field(default=None, max_length=200)
    genre: str | None = Field(default=None, max_length=64)
    language: str | None = Field(default=None, max_length=32)
    duration_seconds: float | None = Field(default=None, gt=0.0, le=7200.0)
    release_year: int | None = Field(default=None, ge=1900, le=2100)
    source_type: str | None = Field(default=None, max_length=32)
    tempo_bpm: float | None = Field(default=None, gt=0.0, le=300.0)
    energy: float | None = Field(default=None, ge=0.0, le=1.0)
    mood_hint: str | None = Field(default=None, max_length=64)
    audio_features: dict[str, str | int | float | bool | None] | None = None

    @field_validator(
        "track_id",
        "title",
        "artist",
        "album",
        "genre",
        "language",
        "source_type",
        "mood_hint",
        mode="before",
    )
    @classmethod
    def _empty_str_to_none(cls, value: object) -> object:
        if isinstance(value, str) and not value.strip():
            return None
        return value


class LyricsGenerationRequest(BaseModel):
    """Validated creative inputs or automatic track context for AI lyrics generation."""

    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    theme: str | None = Field(
        default=None,
        max_length=300,
        description=(
            "Core topic, story, or theme for the original song. Optional when "
            "track_context is supplied for one-click automatic generation."
        ),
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
    track_context: TrackAnalysisContext | None = None
    auto_analyze: bool = False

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
        "theme",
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
    def _validate_and_enrich(self) -> LyricsGenerationRequest:
        ctx = self.track_context
        if ctx is not None:
            self.auto_analyze = True
            fields_set = self.model_fields_set

            # Infer language from track_context when caller did not explicitly override it.
            if "language" not in fields_set and ctx.language:
                try:
                    resolve_language_and_script(ctx.language, self.script)
                    self.language = ctx.language
                except ValueError:
                    pass

            # Infer genre from track_context when not explicitly provided.
            if "genre" not in fields_set and ctx.genre:
                inferred_genre = _infer_genre(ctx.genre)
                if inferred_genre is not None:
                    self.genre = inferred_genre

            # Infer mood from mood_hint or lightweight audio characteristics.
            if "mood" not in fields_set:
                inferred_mood = _infer_mood(
                    mood_hint=ctx.mood_hint,
                    energy=ctx.energy,
                    tempo_bpm=ctx.tempo_bpm,
                )
                if inferred_mood is not None:
                    self.mood = inferred_mood

            # Infer length from track duration when not explicitly provided.
            if "length" not in fields_set and ctx.duration_seconds is not None:
                if ctx.duration_seconds < 135:
                    self.length = LyricsLength.SHORT
                elif ctx.duration_seconds > 255:
                    self.length = LyricsLength.LONG
                else:
                    self.length = LyricsLength.MEDIUM

            # Populate original theme fallback when omitted in one-click mode.
            if not self.theme or len(self.theme.strip()) < 3:
                self.theme = _synthesize_theme_from_context(ctx, self.genre, self.mood)

            if not self.song_title and ctx.title and not _is_placeholder_meta(ctx.title):
                self.song_title = ctx.title[:120]
        else:
            if not self.theme or len(self.theme.strip()) < 3:
                raise ValueError(
                    "theme is required and must be at least 3 characters when "
                    "track_context is not provided."
                )

        lang_def, script_def = resolve_language_and_script(self.language, self.script)
        self.language = lang_def.code
        self.script = script_def.name
        return self


_PLACEHOLDER_META: frozenset[str] = frozenset(
    {
        "unknown",
        "unknown artist",
        "unknown title",
        "unknown track",
        "untitled",
        "untitled track",
        "local device",
        "none",
        "n/a",
    }
)


def _is_placeholder_meta(value: str | None) -> bool:
    if not value:
        return True
    return value.strip().lower() in _PLACEHOLDER_META


def _infer_genre(raw_genre: str) -> LyricsGenre | None:
    cleaned = re.sub(r"[\s_\-&]+", "", raw_genre.strip().lower())
    if cleaned in _GENRE_LOOKUP:
        return _GENRE_LOOKUP[cleaned]
    lower = raw_genre.strip().lower()
    if "rap" in lower or "hip" in lower or "trap" in lower:
        return LyricsGenre.HIP_HOP
    if "rnb" in lower or "r&b" in lower:
        return LyricsGenre.R_AND_B
    if "edm" in lower or "house" in lower or "synth" in lower or "electro" in lower:
        return LyricsGenre.ELECTRONIC
    if "lofi" in lower or "lo-fi" in lower:
        return LyricsGenre.LO_FI
    if "rock" in lower or "metal" in lower or "punk" in lower:
        return LyricsGenre.ROCK
    if "indie" in lower:
        return LyricsGenre.INDIE
    if "folk" in lower:
        return LyricsGenre.FOLK
    if "acoustic" in lower:
        return LyricsGenre.ACOUSTIC
    if "jazz" in lower:
        return LyricsGenre.JAZZ
    if "soul" in lower:
        return LyricsGenre.SOUL
    if "country" in lower:
        return LyricsGenre.COUNTRY
    if "ballad" in lower:
        return LyricsGenre.BALLAD
    if "ambient" in lower or "soundtrack" in lower or "cinematic" in lower:
        return LyricsGenre.CINEMATIC
    return None


def _infer_mood(
    *,
    mood_hint: str | None,
    energy: float | None,
    tempo_bpm: float | None,
) -> LyricsMood | None:
    if mood_hint:
        key = re.sub(r"[\s_\-]+", "", mood_hint.strip().lower())
        if key in _MOOD_LOOKUP:
            return _MOOD_LOOKUP[key]
    if energy is not None:
        if energy >= 0.72:
            return LyricsMood.ENERGETIC
        if energy >= 0.55:
            return LyricsMood.UPLIFTING
        if energy <= 0.28:
            return LyricsMood.MELANCHOLIC
        if energy <= 0.42:
            return LyricsMood.CHILL
    if tempo_bpm is not None:
        if tempo_bpm >= 124:
            return LyricsMood.ENERGETIC
        if tempo_bpm <= 82:
            return LyricsMood.REFLECTIVE
    return None


def _synthesize_theme_from_context(
    ctx: TrackAnalysisContext,
    genre: LyricsGenre,
    mood: LyricsMood,
) -> str:
    parts: list[str] = []
    if ctx.title and not _is_placeholder_meta(ctx.title):
        parts.append(
            f"Original {mood.value.lower()} {genre.value.lower()} song inspired by '{ctx.title}'"
        )
    else:
        parts.append(f"Original {mood.value.lower()} {genre.value.lower()} song")
    if ctx.album and not _is_placeholder_meta(ctx.album):
        parts.append(f"with atmospheric imagery echoing '{ctx.album}'")
    if ctx.tempo_bpm is not None:
        parts.append(f"around {round(ctx.tempo_bpm)} BPM")
    if ctx.energy is not None:
        energy_label = (
            "high-energy"
            if ctx.energy >= 0.68
            else ("mellow" if ctx.energy <= 0.35 else "balanced")
        )
        parts.append(f"and a {energy_label} groove")
    return " ".join(parts)[:300]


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
