"""Base transliteration engine interface and internal result models."""

from __future__ import annotations

from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from typing import Literal

TransliterationStatus = Literal["transliterated", "low_confidence", "unchanged"]
RomanizationConvention = Literal["cadence_standard", "phonetic_simple"]


@dataclass(frozen=True, slots=True)
class TransliterationOutput:
    """Structured result returned by a transliteration engine."""

    original_text: str
    transliterated_text: str
    source_script: str
    target_script: str
    romanization: str
    status: TransliterationStatus
    confidence: float
    warnings: tuple[str, ...] = field(default_factory=tuple)
    engine: str = "cadence_deterministic_urdu_v1"


class BaseTransliterator(ABC):
    """Abstract interface allowing pluggable transliteration engines."""

    @property
    @abstractmethod
    def engine_name(self) -> str:
        """Stable engine identifier."""

    @abstractmethod
    def supports(self, *, source_language: str, source_script: str, target_script: str) -> bool:
        """Return True if this engine supports the requested script pair."""

    @abstractmethod
    def transliterate(
        self,
        text: str,
        *,
        source_script: str,
        target_script: str,
        romanization: RomanizationConvention = "cadence_standard",
    ) -> TransliterationOutput:
        """Transliterate a copy of ``text`` without mutating the source."""
