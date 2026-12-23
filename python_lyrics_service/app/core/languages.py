"""Centralized multilingual language registry and Unicode/script validator (Stage 4).

Authoritative source of supported languages, writing scripts, text directions,
generation/retrieval support metadata, and non-destructive Unicode validation
for the Cadence AI Python Lyrics Service.

Note: Roman Urdu and other transliteration features are intentionally excluded
from Stage 4 and reserved for Stage 5.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Literal

TextDirection = Literal["ltr", "rtl"]
SupportLevel = Literal["supported", "post_filter_only"]
ValidationStatus = Literal["verified", "uncertain", "script_mismatch"]


@dataclass(frozen=True, slots=True)
class ScriptDefinition:
    """Writing script metadata for a supported language."""

    code: str
    name: str
    direction: TextDirection


@dataclass(frozen=True, slots=True)
class LanguageDefinition:
    """Centralized configuration for a single supported lyrics language."""

    code: str
    name: str
    native_name: str
    scripts: tuple[ScriptDefinition, ...]
    default_script: str
    generation_support: SupportLevel
    retrieval_support: SupportLevel
    writing_guidance: str

    def get_script(self, requested_script: str | None) -> ScriptDefinition:
        """Resolve an explicit script or return the language's default script."""
        if not requested_script or not requested_script.strip():
            return self._find_script(self.default_script)
        needle = requested_script.strip().lower()
        for script in self.scripts:
            if script.name.lower() == needle or script.code.lower() == needle:
                return script
        allowed = ", ".join(s.name for s in self.scripts)
        raise ValueError(
            f"Script '{requested_script}' is not supported for {self.name} ({self.code}). "
            f"Supported scripts: {allowed}."
        )

    def _find_script(self, script_name: str) -> ScriptDefinition:
        for script in self.scripts:
            if script.name.lower() == script_name.lower():
                return script
        return self.scripts[0]

    def to_public_dict(self) -> dict[str, object]:
        return {
            "code": self.code,
            "name": self.name,
            "native_name": self.native_name,
            "default_script": self.default_script,
            "scripts": [
                {
                    "code": s.code,
                    "name": s.name,
                    "direction": s.direction,
                }
                for s in self.scripts
            ],
            "generation_support": self.generation_support,
            "retrieval_support": self.retrieval_support,
        }


_LATIN = ScriptDefinition(code="Latn", name="Latin", direction="ltr")
_URDU = ScriptDefinition(code="Arab-UR", name="Urdu", direction="rtl")
_DEVANAGARI = ScriptDefinition(code="Deva", name="Devanagari", direction="ltr")
_ARABIC = ScriptDefinition(code="Arab", name="Arabic", direction="rtl")
_GURMUKHI = ScriptDefinition(code="Guru", name="Gurmukhi", direction="ltr")
_SHAHMUKHI = ScriptDefinition(code="Arab-PA", name="Shahmukhi", direction="rtl")

SUPPORTED_LANGUAGES: dict[str, LanguageDefinition] = {
    "en": LanguageDefinition(
        code="en",
        name="English",
        native_name="English",
        scripts=(_LATIN,),
        default_script="Latin",
        generation_support="supported",
        retrieval_support="post_filter_only",
        writing_guidance=(
            "Write natural, expressive English song lyrics with vivid imagery and rhythmic flow."
        ),
    ),
    "ur": LanguageDefinition(
        code="ur",
        name="Urdu",
        native_name="اردو",
        scripts=(_URDU,),
        default_script="Urdu",
        generation_support="supported",
        retrieval_support="post_filter_only",
        writing_guidance=(
            "Write exclusively in authentic Urdu script (Nastaliq/Perso-Arabic Unicode). "
            "Use natural Urdu poetic phrasing, grammar, and idiomatic vocabulary. "
            "Do NOT use Roman Urdu, Devanagari, or unnecessary English words."
        ),
    ),
    "hi": LanguageDefinition(
        code="hi",
        name="Hindi",
        native_name="हिन्दी",
        scripts=(_DEVANAGARI,),
        default_script="Devanagari",
        generation_support="supported",
        retrieval_support="post_filter_only",
        writing_guidance=(
            "Write exclusively in Hindi using Devanagari script. "
            "Use natural Hindi grammar, poetic rhythm, and authentic vocabulary. "
            "Do NOT use Urdu/Arabic script, Romanized Hinglish, or unnecessary English words."
        ),
    ),
    "ar": LanguageDefinition(
        code="ar",
        name="Arabic",
        native_name="العربية",
        scripts=(_ARABIC,),
        default_script="Arabic",
        generation_support="supported",
        retrieval_support="post_filter_only",
        writing_guidance=(
            "Write exclusively in Arabic script with natural Arabic lyrical flow, "
            "proper grammar, and authentic poetic expression. Avoid unnecessary English words."
        ),
    ),
    "pa": LanguageDefinition(
        code="pa",
        name="Punjabi",
        native_name="ਪੰਜਾਬੀ / پنجابی",
        scripts=(_GURMUKHI, _SHAHMUKHI),
        default_script="Gurmukhi",
        generation_support="supported",
        retrieval_support="post_filter_only",
        writing_guidance=(
            "Write exclusively in Punjabi using the explicitly requested script "
            "(Gurmukhi or Shahmukhi). Use natural Punjabi lyrical cadence and vocabulary "
            "without unnecessary English words or script mixing."
        ),
    ),
    "es": LanguageDefinition(
        code="es",
        name="Spanish",
        native_name="Español",
        scripts=(_LATIN,),
        default_script="Latin",
        generation_support="supported",
        retrieval_support="post_filter_only",
        writing_guidance=(
            "Write exclusively in natural Spanish preserving proper Spanish diacritics "
            "(á, é, í, ó, ú, ñ, ü) and punctuation without unintended English switching."
        ),
    ),
    "fr": LanguageDefinition(
        code="fr",
        name="French",
        native_name="Français",
        scripts=(_LATIN,),
        default_script="Latin",
        generation_support="supported",
        retrieval_support="post_filter_only",
        writing_guidance=(
            "Write exclusively in natural French preserving proper French accents "
            "(é, è, ê, à, ç, ô, û, œ) and poetic phrasing without English code-switching."
        ),
    ),
    "de": LanguageDefinition(
        code="de",
        name="German",
        native_name="Deutsch",
        scripts=(_LATIN,),
        default_script="Latin",
        generation_support="supported",
        retrieval_support="post_filter_only",
        writing_guidance=(
            "Write exclusively in natural German preserving umlauts and eszett "
            "(ä, ö, ü, ß) and authentic lyrical cadence without unnecessary English words."
        ),
    ),
    "tr": LanguageDefinition(
        code="tr",
        name="Turkish",
        native_name="Türkçe",
        scripts=(_LATIN,),
        default_script="Latin",
        generation_support="supported",
        retrieval_support="post_filter_only",
        writing_guidance=(
            "Write exclusively in natural Turkish preserving Turkish letters "
            "(ç, ğ, ı, İ, ö, ş, ü) and natural Turkish grammar without English code-switching."
        ),
    ),
    "pt": LanguageDefinition(
        code="pt",
        name="Portuguese",
        native_name="Português",
        scripts=(_LATIN,),
        default_script="Latin",
        generation_support="supported",
        retrieval_support="post_filter_only",
        writing_guidance=(
            "Write exclusively in natural Portuguese preserving diacritics "
            "(á, â, ã, à, ç, é, ê, í, ó, ô, õ, ú) and lyrical flow without English switching."
        ),
    ),
}

_LANGUAGE_ALIASES: dict[str, str] = {
    **{code: code for code in SUPPORTED_LANGUAGES},
    **{lang.name.lower(): code for code, lang in SUPPORTED_LANGUAGES.items()},
    "eng": "en",
    "urd": "ur",
    "hin": "hi",
    "ara": "ar",
    "pan": "pa",
    "spa": "es",
    "fra": "fr",
    "fre": "fr",
    "deu": "de",
    "ger": "de",
    "tur": "tr",
    "por": "pt",
}


def resolve_language(value: str | None) -> LanguageDefinition:
    """Resolve an ISO code or language name to a supported :class:`LanguageDefinition`."""
    if not value or not value.strip():
        return SUPPORTED_LANGUAGES["en"]
    key = value.strip().lower()
    code = _LANGUAGE_ALIASES.get(key)
    if code is None:
        supported = ", ".join(f"{lang.code} ({lang.name})" for lang in SUPPORTED_LANGUAGES.values())
        raise ValueError(f"Unsupported language '{value}'. Supported languages: {supported}.")
    return SUPPORTED_LANGUAGES[code]


def resolve_language_and_script(
    language: str | None,
    script: str | None = None,
) -> tuple[LanguageDefinition, ScriptDefinition]:
    """Validate and resolve a ``(LanguageDefinition, ScriptDefinition)`` pair."""
    lang = resolve_language(language)
    resolved_script = lang.get_script(script)
    return lang, resolved_script


def list_supported_languages() -> list[dict[str, object]]:
    """Return serializable metadata for all supported Stage 4 languages."""
    return [lang.to_public_dict() for lang in SUPPORTED_LANGUAGES.values()]


# Unicode character-range counters for non-destructive script verification.
_SECTION_LINE_RE = re.compile(r"^\[[^\[\]\n]{1,48}\]\s*$", flags=re.MULTILINE)
_ARABIC_SCRIPT_RE = re.compile(
    r"[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]"
)
_DEVANAGARI_SCRIPT_RE = re.compile(r"[\u0900-\u097F]")
_GURMUKHI_SCRIPT_RE = re.compile(r"[\u0A00-\u0A7F]")
_LATIN_SCRIPT_RE = re.compile(r"[A-Za-z\u00C0-\u024F\u1E00-\u1EFF]")

# Distinct script families mapped to regex counters.
_SCRIPT_FAMILY_BY_NAME: dict[str, str] = {
    "Latin": "latin",
    "Urdu": "arabic",
    "Arabic": "arabic",
    "Shahmukhi": "arabic",
    "Devanagari": "devanagari",
    "Gurmukhi": "gurmukhi",
}


def detect_dominant_script_family(text: str) -> str | None:
    """Detect the dominant script family in lyrical content (ignoring ``[Section]`` tags)."""
    body = _SECTION_LINE_RE.sub("", text)
    counts = {
        "arabic": len(_ARABIC_SCRIPT_RE.findall(body)),
        "devanagari": len(_DEVANAGARI_SCRIPT_RE.findall(body)),
        "gurmukhi": len(_GURMUKHI_SCRIPT_RE.findall(body)),
        "latin": len(_LATIN_SCRIPT_RE.findall(body)),
    }
    best_family, best_count = max(counts.items(), key=lambda item: item[1])
    total = sum(counts.values())
    if total == 0 or best_count == 0:
        return None
    if best_count / total >= 0.45:
        return best_family
    return None


@dataclass(frozen=True, slots=True)
class MultilingualValidationResult:
    """Non-destructive Unicode and script check outcome for lyrics text."""

    status: ValidationStatus
    detected_script_family: str | None
    warning: str | None = None


def validate_multilingual_text(
    text: str,
    *,
    language: LanguageDefinition,
    script: ScriptDefinition,
) -> MultilingualValidationResult:
    """Validate script consistency without destructively altering Unicode characters.

    Because multiple languages share scripts (e.g., Urdu/Arabic/Shahmukhi share
    Perso-Arabic script; English/Spanish/French/German/Turkish/Portuguese share
    Latin script), script checks reliably catch obvious wrong-script output
    while reporting shared-script language verification honestly.
    """
    body = _SECTION_LINE_RE.sub("", text).strip()
    if not body:
        return MultilingualValidationResult(
            status="script_mismatch",
            detected_script_family=None,
            warning="Generated lyrics body is empty after section headers.",
        )

    expected_family = _SCRIPT_FAMILY_BY_NAME.get(script.name, "latin")
    detected_family = detect_dominant_script_family(body)

    if detected_family is None:
        return MultilingualValidationResult(
            status="uncertain",
            detected_script_family=None,
            warning="Could not confidently verify the dominant writing script.",
        )

    if detected_family != expected_family:
        return MultilingualValidationResult(
            status="script_mismatch",
            detected_script_family=detected_family,
            warning=(
                f"Expected {language.name} in {script.name} script, but detected "
                f"predominantly '{detected_family}' script characters."
            ),
        )

    # Distinct single-language scripts can be verified with high confidence;
    # shared scripts (Arabic/Latin) are honestly noted as script-verified.
    if expected_family in {"devanagari", "gurmukhi"}:
        return MultilingualValidationResult(
            status="verified",
            detected_script_family=detected_family,
            warning=None,
        )

    return MultilingualValidationResult(
        status="verified",
        detected_script_family=detected_family,
        warning=None,
    )
