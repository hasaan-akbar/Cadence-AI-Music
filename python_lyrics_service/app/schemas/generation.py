"""Pydantic schemas for Stage 3 & Stage 4 multilingual AI original lyrics generation."""

from __future__ import annotations

import re
from datetime import datetime
from enum import StrEnum
from typing import Literal

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    field_validator,
    model_serializer,
    model_validator,
)

from app.core.languages import (
    TextDirection,
    ValidationStatus,
    resolve_default_display_language,
    resolve_language,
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


class SectionType(StrEnum):
    """Canonical structured section types for Stage 10.3 AI lyrics generation."""

    INTRO = "intro"
    VERSE = "verse"
    PRE_CHORUS = "pre_chorus"
    CHORUS = "chorus"
    BRIDGE = "bridge"
    POST_CHORUS = "post_chorus"
    FINAL_CHORUS = "final_chorus"
    OUTRO = "outro"


class GeneratedLyricsLine(BaseModel):
    """Single validated lyric line inside a structured song section."""

    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    text: str = Field(..., min_length=1, max_length=400)
    start_time_ms: int | None = Field(default=None, ge=0)
    end_time_ms: int | None = Field(default=None, ge=0)
    timestamp_source: Literal["original", "estimated_from_original", "unavailable"] | None = None

    @model_validator(mode="after")
    def _validate_timestamps(self) -> GeneratedLyricsLine:
        if (
            self.start_time_ms is not None
            and self.end_time_ms is not None
            and self.end_time_ms > 0
            and self.end_time_ms < self.start_time_ms
        ):
            raise ValueError("end_time_ms must be greater than or equal to start_time_ms.")
        return self

    @model_serializer(mode="plain")
    def _serialize(self) -> dict[str, object]:
        payload: dict[str, object] = {"text": self.text}
        if self.start_time_ms is not None:
            payload["start_time_ms"] = self.start_time_ms
        if self.end_time_ms is not None:
            payload["end_time_ms"] = self.end_time_ms
        if self.timestamp_source is not None:
            payload["timestamp_source"] = self.timestamp_source
        return payload


class GeneratedLyricsSection(BaseModel):
    """Validated structured song section preserving ordering and display title."""

    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    section_type: SectionType
    title: str = Field(..., min_length=1, max_length=60)
    lines: list[GeneratedLyricsLine] = Field(..., min_length=1, max_length=64)


def normalize_section_type(raw_type: str | None, title: str | None = None) -> SectionType:
    """Map raw section labels or types to a canonical :class:`SectionType`."""
    for candidate in (raw_type, title):
        if not candidate or not candidate.strip():
            continue
        cleaned = re.sub(r"[\s\-]+", "_", candidate.strip().lower().strip("[]"))
        cleaned = re.sub(r"_\d{1,2}$", "", cleaned)
        if cleaned in {"intro"}:
            return SectionType.INTRO
        if cleaned in {"verse", "v"}:
            return SectionType.VERSE
        if cleaned in {"pre_chorus", "prechorus"}:
            return SectionType.PRE_CHORUS
        if cleaned in {"final_chorus", "finalchorus"}:
            return SectionType.FINAL_CHORUS
        if cleaned in {"post_chorus", "postchorus"}:
            return SectionType.POST_CHORUS
        if cleaned in {"chorus", "hook"}:
            return SectionType.CHORUS
        if cleaned in {"bridge", "instrumental", "instrumental_break"}:
            return SectionType.BRIDGE
        if cleaned in {"outro"}:
            return SectionType.OUTRO
    return SectionType.VERSE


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
    source_language: str | None = Field(default=None, max_length=32)
    display_language: str | None = Field(default=None, max_length=32)
    script: str | None = Field(default=None, max_length=32)
    track_title: str | None = Field(default=None, max_length=200)
    artist: str | None = Field(default=None, max_length=200)
    duration_seconds: float | None = Field(default=None, gt=0.0, le=7200.0)
    generation_type: Literal["original"] = "original"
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
        "source_language",
        "display_language",
        "track_title",
        "artist",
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
        fields_set = self.model_fields_set
        ctx = self.track_context

        # Sync top-level track metadata conveniences with track_context if provided.
        if ctx is None and (self.track_title or self.artist or self.duration_seconds is not None):
            ctx = TrackAnalysisContext(
                title=self.track_title,
                artist=self.artist,
                duration_seconds=self.duration_seconds,
                language=self.source_language,
            )
            self.track_context = ctx

        if ctx is not None:
            self.auto_analyze = True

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
            effective_duration = self.duration_seconds or ctx.duration_seconds
            if "length" not in fields_set and effective_duration is not None:
                if effective_duration < 135:
                    self.length = LyricsLength.SHORT
                elif effective_duration > 255:
                    self.length = LyricsLength.LONG
                else:
                    self.length = LyricsLength.MEDIUM

            # Populate original theme fallback when omitted in one-click mode.
            if not self.theme or len(self.theme.strip()) < 3:
                self.theme = _synthesize_theme_from_context(ctx, self.genre, self.mood)

            effective_title = self.track_title or ctx.title
            if (
                not self.song_title
                and effective_title
                and not _is_placeholder_meta(effective_title)
            ):
                self.song_title = effective_title[:120]
        else:
            if not self.theme or len(self.theme.strip()) < 3:
                raise ValueError(
                    "theme is required and must be at least 3 characters when "
                    "track_context is not provided."
                )

        # Stage 10.3: Validate source_language and display_language independently.
        # If caller explicitly supplied display_language=None/empty, reject instead
        # of silently defaulting to English.
        if "display_language" in fields_set and self.display_language is None:
            raise ValueError("display_language is required and must be a supported language code.")

        resolved_source: str | None = None
        if self.source_language is not None:
            resolved_source = resolve_language(self.source_language).code
        elif ctx is not None and ctx.language:
            resolved_source = resolve_language(ctx.language).code

        if self.display_language is not None:
            display_def, script_def = resolve_language_and_script(
                self.display_language,
                self.script,
            )
            self.display_language = display_def.code
            self.language = display_def.code
            self.script = script_def.name
            self.source_language = resolved_source or display_def.code
        elif "language" in fields_set:
            # Backward-compatible caller specifying only `language`.
            display_def, script_def = resolve_language_and_script(self.language, self.script)
            self.language = display_def.code
            self.display_language = display_def.code
            self.script = script_def.name
            self.source_language = resolved_source or display_def.code
        elif resolved_source is not None:
            # Dual-language auto-mapping from known source_language.
            mapped_display = resolve_default_display_language(resolved_source)
            if mapped_display is None:
                raise ValueError(
                    f"Unable to determine display_language for source_language '{resolved_source}'."
                )
            display_def, script_def = resolve_language_and_script(mapped_display, self.script)
            self.source_language = resolved_source
            self.display_language = display_def.code
            self.language = display_def.code
            self.script = script_def.name
        else:
            # Legacy caller omitting all language fields defaults to English.
            display_def, script_def = resolve_language_and_script(self.language, self.script)
            self.language = display_def.code
            self.display_language = display_def.code
            self.source_language = display_def.code
            self.script = script_def.name

        return self

    @model_serializer(mode="plain")
    def _serialize(self) -> dict[str, object]:
        payload: dict[str, object] = {"text": self.text}
        if self.start_time_ms is not None:
            payload["start_time_ms"] = self.start_time_ms
        if self.end_time_ms is not None:
            payload["end_time_ms"] = self.end_time_ms
        if self.timestamp_source is not None:
            payload["timestamp_source"] = self.timestamp_source
        return payload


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
    sections: list[GeneratedLyricsSection] = Field(default_factory=list)
    lyrics_type: Literal["original"] = "original"
    source_language: str
    display_language: str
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
