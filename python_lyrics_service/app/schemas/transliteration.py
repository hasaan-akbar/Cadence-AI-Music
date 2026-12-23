"""Pydantic request and response schemas for Stage 5 Urdu ↔ Roman Urdu transliteration."""

from __future__ import annotations

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.core.languages import TextDirection
from app.services.transliteration.base import RomanizationConvention, TransliterationStatus

_MAX_TRANSLITERATION_CHARS = 20_000

_SCRIPT_CANONICAL: dict[str, str] = {
    "urdu": "Urdu",
    "arab-ur": "Urdu",
    "ur": "Urdu",
    "roman urdu": "Roman Urdu",
    "roman_urdu": "Roman Urdu",
    "roman": "Roman Urdu",
    "latin": "Roman Urdu",
    "latn": "Roman Urdu",
}


class TransliterationRequest(BaseModel):
    """Validated internal API request for Urdu ↔ Roman Urdu transliteration."""

    model_config = ConfigDict(extra="forbid")

    text: str = Field(
        ...,
        min_length=1,
        max_length=_MAX_TRANSLITERATION_CHARS,
        description="Source lyrics text to transliterate (original is never mutated).",
    )
    source_language: str = Field(default="ur", min_length=2, max_length=32)
    source_script: str = Field(default="Urdu", min_length=2, max_length=32)
    target_script: str = Field(default="Roman Urdu", min_length=2, max_length=32)
    romanization: RomanizationConvention = Field(default="cadence_standard")

    @field_validator("text")
    @classmethod
    def _reject_blank_text(cls, value: str) -> str:
        if not value.strip():
            raise ValueError("text cannot be empty or whitespace-only.")
        return value

    @field_validator("source_language", mode="before")
    @classmethod
    def _normalize_language(cls, value: object) -> object:
        if isinstance(value, str):
            cleaned = value.strip().lower()
            if cleaned in {"ur", "urdu", "urd"}:
                return "ur"
            return cleaned
        return value

    @field_validator("source_script", "target_script", mode="before")
    @classmethod
    def _normalize_script(cls, value: object) -> object:
        if isinstance(value, str):
            cleaned = value.strip()
            return _SCRIPT_CANONICAL.get(cleaned.lower(), cleaned)
        return value

    @field_validator("romanization", mode="before")
    @classmethod
    def _normalize_romanization(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip().lower()
        return value

    @model_validator(mode="after")
    def _validate_supported_pair(self) -> TransliterationRequest:
        if self.source_language != "ur":
            raise ValueError(
                f"Transliteration is currently supported for Urdu ('ur') only, "
                f"not '{self.source_language}'."
            )
        if self.source_script == self.target_script:
            raise ValueError("source_script and target_script must be different.")
        valid_pairs = {("Urdu", "Roman Urdu"), ("Roman Urdu", "Urdu")}
        if (self.source_script, self.target_script) not in valid_pairs:
            raise ValueError(
                f"Unsupported script pair '{self.source_script}' -> '{self.target_script}'. "
                "Supported pairs: Urdu -> Roman Urdu, Roman Urdu -> Urdu."
            )
        return self


class TransliterationResponse(BaseModel):
    """Structured response returned by ``POST /internal/v1/lyrics/transliterate``."""

    model_config = ConfigDict(extra="forbid")

    original_text: str
    transliterated_text: str
    source_language: str = "ur"
    source_script: str
    target_script: str
    source_direction: TextDirection
    target_direction: TextDirection
    romanization: str
    status: TransliterationStatus
    confidence: float = Field(..., ge=0.0, le=1.0)
    warnings: list[str] = Field(default_factory=list)
    engine: str
