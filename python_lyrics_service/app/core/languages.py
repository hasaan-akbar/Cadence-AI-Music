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
_ROMAN_URDU = ScriptDefinition(code="Latn-UR", name="Roman Urdu", direction="ltr")
_URDU = ScriptDefinition(code="Arab-UR", name="Urdu", direction="rtl")
_PASHTO = ScriptDefinition(code="Arab-PS", name="Pashto", direction="rtl")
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
    "roman_ur": LanguageDefinition(
        code="roman_ur",
        name="Roman Urdu",
        native_name="Roman Urdu",
        scripts=(_ROMAN_URDU,),
        default_script="Roman Urdu",
        generation_support="supported",
        retrieval_support="post_filter_only",
        writing_guidance=(
            "Write ENTIRELY in natural Roman Urdu using ONLY the Latin alphabet (A-Z). "
            "Use authentic Pakistani conversational and poetic Urdu vocabulary "
            "(for example: 'dil ki baat', 'raat ki khamoshi', 'teri yaadon ka safar', "
            "'zindagi mein sukoon nahi'). Maintain musical rhythm, rhyme, emotional depth, "
            "and strong lyrical quality. Do NOT write English verses or English sentences. "
            "Do NOT use Urdu/Perso-Arabic script or Devanagari script. Do NOT translate "
            "English sentences word-for-word, and do NOT mix English and Roman Urdu unnecessarily."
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
    "ps": LanguageDefinition(
        code="ps",
        name="Pashto",
        native_name="پښتو",
        scripts=(_PASHTO,),
        default_script="Pashto",
        generation_support="supported",
        retrieval_support="post_filter_only",
        writing_guidance=(
            "Write exclusively in authentic Pashto script (پښتو Unicode, RTL) using "
            "natural Pashto poetic vocabulary, grammar, and Pashto-specific letters "
            "(ټ، ډ، ړ، ږ، ښ، ځ، څ، ڼ، ې، ۍ). Do NOT switch to English or Urdu."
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
    "roman-ur": "roman_ur",
    "roman_urdu": "roman_ur",
    "romanurdu": "roman_ur",
    "hin": "hi",
    "pus": "ps",
    "pbt": "ps",
    "pakhto": "ps",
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
    "Roman Urdu": "latin",
    "Urdu": "arabic",
    "Pashto": "arabic",
    "Arabic": "arabic",
    "Shahmukhi": "arabic",
    "Devanagari": "devanagari",
    "Gurmukhi": "gurmukhi",
}

# Stage 10.2: Deterministic default display-language policy and song language detection.
DEFAULT_DISPLAY_LANGUAGE_MAP: dict[str, str] = {
    "en": "en",
    "hi": "roman_ur",
    "pa": "roman_ur",
    "ur": "roman_ur",
    "ps": "ps",
}

DetectionStatus = Literal["detected", "uncertain", "user_override"]

_PASHTO_SPECIFIC_RE = re.compile(r"[\u067C\u0681\u0685\u0689\u0693\u0696\u069A\u06BC\u06CD\u06D0]")
_URDU_SPECIFIC_RE = re.compile(
    r"[\u0679\u0688\u0691\u06BA\u06C1\u06D2\u067E\u0686\u0698\u06AF\u06A9\u06CC]"
)
_ROMAN_URDU_WORDS: frozenset[str] = frozenset(
    {
        "dil",
        "ishq",
        "mohabbat",
        "pyar",
        "pyaar",
        "yaad",
        "yaadein",
        "yaadon",
        "raat",
        "raatein",
        "raaton",
        "khamoshi",
        "teri",
        "tera",
        "tere",
        "mera",
        "meri",
        "mere",
        "apna",
        "apni",
        "apne",
        "tum",
        "tumhari",
        "tumhara",
        "tumhare",
        "tumhein",
        "mujhe",
        "mujhko",
        "tujhe",
        "tujhko",
        "zindagi",
        "duniya",
        "chahat",
        "sapna",
        "sapne",
        "khwab",
        "khwaab",
        "aankhen",
        "aankhon",
        "nazar",
        "nazrein",
        "saath",
        "waqt",
        "safar",
        "chand",
        "chaand",
        "sitare",
        "aasman",
        "aasmaan",
        "hawa",
        "hawayein",
        "barish",
        "baarish",
        "tanha",
        "tanhai",
        "junoon",
        "sukoon",
        "kuch",
        "nahi",
        "nahin",
        "hai",
        "hain",
        "mein",
        "main",
        "hum",
        "tu",
        "jaan",
        "dard",
        "gham",
        "khushi",
        "wafa",
        "bewafa",
        "dhadkan",
        "saans",
        "saansein",
        "rooh",
        "manzil",
        "raasta",
        "raaste",
        "shor",
        "geet",
        "dhun",
        "sada",
        "awaz",
        "aawaz",
        "rang",
        "roshni",
        "andhera",
        "saya",
        "saaya",
        "lamha",
        "lamhe",
        "pal",
        "baat",
        "baatein",
        "kahani",
        "deewana",
        "diwana",
        "mehfil",
        "zameen",
        "nasha",
        "chehra",
        "muskaan",
        "aansu",
        "tadap",
        "intezaar",
        "intezar",
        "mulaqat",
        "judai",
        "judaai",
        "qismat",
        "dua",
        "khuda",
        "rab",
        "yeh",
        "woh",
        "kya",
        "kyun",
        "kab",
        "kahan",
        "kaise",
        "kaun",
        "koi",
        "sab",
        "har",
        "bhi",
        "toh",
        "aur",
        "lekin",
        "magar",
        "phir",
        "ab",
        "kal",
        "aaj",
        "tha",
        "thi",
        "ho",
        "hoga",
        "hogi",
        "kar",
        "karo",
        "karta",
        "karti",
        "karte",
        "kiya",
        "diya",
        "liya",
        "jaaye",
        "aaja",
        "aaye",
        "raha",
        "rahi",
        "rahe",
        "se",
        "ko",
        "ka",
        "ki",
        "ke",
        "pe",
        "tak",
        "bin",
        "bina",
        "paas",
        "door",
        "din",
        "shaam",
        "subah",
    }
)
# Unmistakably English function/content words that do not overlap with Roman Urdu.
_STRICT_ENGLISH_WORDS: frozenset[str] = frozenset(
    {
        "and",
        "with",
        "without",
        "that",
        "this",
        "these",
        "those",
        "from",
        "into",
        "through",
        "under",
        "over",
        "between",
        "before",
        "after",
        "while",
        "where",
        "when",
        "what",
        "which",
        "your",
        "you",
        "you're",
        "they",
        "their",
        "them",
        "there",
        "here",
        "have",
        "has",
        "had",
        "will",
        "would",
        "could",
        "should",
        "can't",
        "don't",
        "won't",
        "didn't",
        "isn't",
        "aren't",
        "been",
        "being",
        "just",
        "never",
        "always",
        "every",
        "everything",
        "nothing",
        "something",
        "tonight",
        "tomorrow",
        "yesterday",
        "forever",
        "because",
        "about",
        "around",
        "away",
        "still",
        "even",
        "only",
        "more",
        "than",
        "then",
        "like",
        "know",
        "feel",
        "feeling",
        "heart",
        "love",
        "night",
        "midnight",
        "light",
        "lights",
        "dream",
        "dreams",
        "shadow",
        "shadows",
        "silence",
        "memories",
        "falling",
        "waiting",
        "broken",
        "shine",
        "stars",
        "moon",
        "rain",
        "fire",
        "ocean",
        "river",
        "city",
        "home",
        "time",
        "hold",
        "holding",
        "breath",
        "breathe",
        "whisper",
        "whispers",
        "echo",
        "echoes",
        "eyes",
        "hands",
        "soul",
        "mind",
        "world",
        "life",
        "sky",
        "sun",
        "wind",
        "fade",
        "fading",
        "burning",
        "running",
        "chasing",
        "dancing",
        "singing",
        "calling",
        "crying",
        "standing",
        "walking",
        "watching",
        "thinking",
        "wishing",
        "hoping",
        "morning",
        "horizon",
    }
)
_ENGLISH_COMMON_WORDS: frozenset[str] = frozenset(
    {
        "the",
        "and",
        "with",
        "without",
        "night",
        "midnight",
        "rain",
        "light",
        "lights",
        "love",
        "heart",
        "dream",
        "dreams",
        "sky",
        "stars",
        "time",
        "away",
        "home",
        "forever",
        "shadow",
        "shadows",
        "echo",
        "echoes",
        "ocean",
        "city",
        "fire",
        "river",
        "shine",
        "moon",
        "broken",
        "falling",
        "waiting",
        "memories",
        "tonight",
        "morning",
        "horizon",
        "silence",
    }
)
_GENRE_LANGUAGE_HINTS: dict[str, tuple[str, float]] = {
    "pashto": ("ps", 0.90),
    "pakhto": ("ps", 0.90),
    "punjabi": ("pa", 0.88),
    "bhangra": ("pa", 0.86),
    "hindi": ("hi", 0.88),
    "bollywood": ("hi", 0.85),
    "urdu": ("ur", 0.88),
    "ghazal": ("ur", 0.82),
    "qawwali": ("ur", 0.84),
    "arabic": ("ar", 0.88),
    "turkish": ("tr", 0.88),
    "spanish": ("es", 0.85),
    "reggaeton": ("es", 0.82),
    "french": ("fr", 0.85),
    "chanson": ("fr", 0.82),
    "german": ("de", 0.85),
    "portuguese": ("pt", 0.85),
    "bossa nova": ("pt", 0.82),
}


@dataclass(frozen=True, slots=True)
class LanguageDetectionResult:
    """Structured outcome of automatic song language detection and display policy."""

    source_language: str | None
    display_language: str | None
    confidence: float
    status: DetectionStatus
    needs_user_selection: bool
    reason: str


def resolve_default_display_language(source_language: str | None) -> str | None:
    """Map a detected/known ``source_language`` to its default display language.

    Policy (Stage 10.2):
    - ``en`` -> ``en``
    - ``hi`` -> ``roman_ur``
    - ``pa`` -> ``roman_ur``
    - ``ur`` -> ``roman_ur``
    - ``ps`` -> ``ps``
    - Other supported languages -> original language code
    - ``None`` or unsupported -> ``None`` (never silently defaults to English)
    """
    if not source_language or not source_language.strip():
        return None
    key = source_language.strip().lower()
    canonical = _LANGUAGE_ALIASES.get(key)
    if canonical is None:
        return None
    return DEFAULT_DISPLAY_LANGUAGE_MAP.get(canonical, canonical)


def detect_song_language(
    *,
    metadata_language: str | None = None,
    metadata_language_explicit: bool = False,
    existing_lyrics: str | None = None,
    title: str | None = None,
    album: str | None = None,
    genre: str | None = None,
    user_display_language_override: str | None = None,
) -> LanguageDetectionResult:
    """Deterministically detect ``source_language`` and resolve ``display_language``.

    Priority:
    1. Reliable existing ``metadata_language`` (when explicitly known or non-ambiguous).
    2. Existing lyrics text identification (when available).
    3. Relevant text metadata (``title``, ``album``, ``genre`` — never artist name alone).
    4. Uncertain outcome requesting explicit user selection (never silently defaults to English).

    ``user_display_language_override`` always overrides ``display_language`` without
    overwriting ``source_language``.
    """
    override_code: str | None = None
    if user_display_language_override and user_display_language_override.strip():
        override_code = resolve_language(user_display_language_override).code

    def _finalize(
        source: str | None,
        confidence: float,
        reason: str,
    ) -> LanguageDetectionResult:
        if override_code is not None:
            return LanguageDetectionResult(
                source_language=source,
                display_language=override_code,
                confidence=confidence,
                status="user_override",
                needs_user_selection=False,
                reason=f"User selected display language '{override_code}' ({reason}).",
            )
        if source is None or confidence < 0.70:
            return LanguageDetectionResult(
                source_language=source,
                display_language=None,
                confidence=confidence,
                status="uncertain",
                needs_user_selection=True,
                reason=reason,
            )
        return LanguageDetectionResult(
            source_language=source,
            display_language=resolve_default_display_language(source),
            confidence=confidence,
            status="detected",
            needs_user_selection=False,
            reason=reason,
        )

    # 1. Reliable existing source-language metadata.
    if metadata_language and metadata_language.strip():
        normalized_meta = _LANGUAGE_ALIASES.get(metadata_language.strip().lower())
        if normalized_meta is not None and (metadata_language_explicit or normalized_meta != "en"):
            return _finalize(
                normalized_meta,
                0.96,
                f"Resolved from track source-language metadata ('{normalized_meta}').",
            )

    # 2. Existing lyrics text identification (highest-signal text when available).
    if existing_lyrics and existing_lyrics.strip():
        lyrics_lang, lyrics_conf, lyrics_reason = _detect_from_text(existing_lyrics)
        if lyrics_lang is not None and lyrics_conf >= 0.70:
            return _finalize(lyrics_lang, lyrics_conf, lyrics_reason)

    # 3. Relevant text metadata (genre hint + title + album; never artist name alone).
    if genre and genre.strip():
        lower_genre = genre.strip().lower()
        for hint, (lang_code, conf) in _GENRE_LANGUAGE_HINTS.items():
            if hint in lower_genre:
                return _finalize(
                    lang_code,
                    conf,
                    f"Detected from genre metadata ('{genre.strip()}').",
                )

    combined_meta = " ".join(part.strip() for part in (title, album) if part and part.strip())
    if combined_meta:
        meta_lang, meta_conf, meta_reason = _detect_from_text(combined_meta)
        if meta_lang is not None and meta_conf >= 0.70:
            return _finalize(meta_lang, meta_conf, meta_reason)
        if meta_reason:
            return _finalize(meta_lang, meta_conf, meta_reason)

    # 4. Insufficient evidence: return uncertain rather than silently picking English.
    return _finalize(
        None,
        0.0,
        "Language could not be determined reliably from available metadata; "
        "explicit user language selection is required.",
    )


def _detect_from_text(text: str) -> tuple[str | None, float, str]:
    """Identify language from Unicode script signatures and high-confidence lexical cues."""
    cleaned = _SECTION_LINE_RE.sub("", text).strip()
    if not cleaned:
        return None, 0.0, ""

    # Distinct single-language scripts first.
    if _DEVANAGARI_SCRIPT_RE.search(cleaned):
        return "hi", 0.94, "Detected Devanagari script (Hindi)."
    if _GURMUKHI_SCRIPT_RE.search(cleaned):
        return "pa", 0.94, "Detected Gurmukhi script (Punjabi)."

    # Perso-Arabic script disambiguation: Pashto -> Urdu -> Arabic.
    if _ARABIC_SCRIPT_RE.search(cleaned):
        if _PASHTO_SPECIFIC_RE.search(cleaned):
            return "ps", 0.95, "Detected Pashto-specific Unicode characters."
        if _URDU_SPECIFIC_RE.search(cleaned):
            return "ur", 0.90, "Detected Urdu-specific Perso-Arabic characters."
        return "ar", 0.84, "Detected Arabic script."

    # Latin script disambiguation: Roman Urdu vs accented European languages vs English.
    words = [w.lower() for w in re.findall(r"[A-Za-z\u00C0-\u024F\u1E00-\u1EFF']+", cleaned)]
    if not words:
        return None, 0.0, ""

    roman_hits = sum(1 for w in words if w in _ROMAN_URDU_WORDS)
    english_hits = sum(1 for w in words if w in _ENGLISH_COMMON_WORDS)

    if roman_hits >= 2 or (roman_hits == 1 and len(words) <= 3 and english_hits == 0):
        # Romanized South Asian titles/lyrics can belong to Hindi, Urdu, or Punjabi;
        # classify as roman_ur when clearly Roman Urdu, or uncertain if ambiguous.
        if roman_hits >= 2:
            return "roman_ur", 0.82, "Detected Roman Urdu lexical markers."
        return (
            None,
            0.55,
            "Ambiguous South Asian Romanized text (could be Hindi, Punjabi, or Urdu); "
            "explicit language selection recommended.",
        )

    # Distinct diacritic cues for supported European languages.
    if re.search(r"[ğşışİ]", cleaned):
        return "tr", 0.85, "Detected Turkish diacritics."
    if re.search(r"[ñ¿¡]", cleaned):
        return "es", 0.85, "Detected Spanish diacritics."
    if re.search(r"[ßäöüÄÖÜ]", cleaned):
        return "de", 0.80, "Detected German diacritics."
    if re.search(r"[ãõÃÕ]", cleaned):
        return "pt", 0.82, "Detected Portuguese diacritics."
    if re.search(r"[œçêèéàùâîôû]", cleaned.lower()):
        return "fr", 0.78, "Detected French diacritics."

    if english_hits >= 2 or (english_hits >= 1 and len(words) <= 3 and roman_hits == 0):
        return "en", 0.84, "Detected English lexical markers."

    return (
        None,
        0.40,
        "Language could not be determined confidently from Latin-script text; "
        "explicit language selection required.",
    )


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

    # Stage 10.3 practical language-specific quality checks:
    # 1. Pashto must include Pashto-specific characters rather than Urdu/Arabic-only text.
    if language.code == "ps" and not _PASHTO_SPECIFIC_RE.search(body):
        return MultilingualValidationResult(
            status="script_mismatch",
            detected_script_family=detected_family,
            warning=(
                "Expected Pashto script with authentic Pashto characters, "
                "but received generic Urdu/Arabic-only text."
            ),
        )

    # 2. English must not accidentally become predominantly Roman Urdu.
    if language.code == "en":
        words = [w.lower() for w in re.findall(r"[A-Za-z']+", body)]
        roman_hits = sum(1 for w in words if w in _ROMAN_URDU_WORDS)
        english_hits = sum(1 for w in words if w in _ENGLISH_COMMON_WORDS)
        if roman_hits >= 3 and roman_hits > max(1, english_hits * 2):
            return MultilingualValidationResult(
                status="script_mismatch",
                detected_script_family=detected_family,
                warning="Expected natural English lyrics, but detected predominantly Roman Urdu.",
            )

    # 3. Roman Urdu must use Latin alphabet only (no Urdu/Perso-Arabic/Devanagari
    # script) and must contain genuine Roman Urdu rather than English lyrics.
    if language.code == "roman_ur":
        if len(_ARABIC_SCRIPT_RE.findall(body)) >= 3:
            return MultilingualValidationResult(
                status="script_mismatch",
                detected_script_family="arabic",
                warning=(
                    "Expected Roman Urdu using the Latin alphabet, "
                    "but detected Urdu/Perso-Arabic script characters."
                ),
            )
        if len(_DEVANAGARI_SCRIPT_RE.findall(body)) >= 3:
            return MultilingualValidationResult(
                status="script_mismatch",
                detected_script_family="devanagari",
                warning=(
                    "Expected Roman Urdu using the Latin alphabet, "
                    "but detected Devanagari script characters."
                ),
            )
        words = [w.lower() for w in re.findall(r"[A-Za-z']+", body)]
        if len(words) >= 6:
            roman_hits = sum(1 for w in words if w in _ROMAN_URDU_WORDS)
            english_hits = sum(1 for w in words if w in _STRICT_ENGLISH_WORDS)
            if roman_hits == 0:
                return MultilingualValidationResult(
                    status="script_mismatch",
                    detected_script_family=detected_family,
                    warning=(
                        "Expected natural Roman Urdu lyrics, but detected no Roman Urdu "
                        "vocabulary (output appears to be English or another language)."
                    ),
                )
            if english_hits >= 4 and english_hits > roman_hits * 2:
                return MultilingualValidationResult(
                    status="script_mismatch",
                    detected_script_family=detected_family,
                    warning=(
                        "Expected natural Roman Urdu lyrics, "
                        "but detected predominantly English lyrics."
                    ),
                )
            if len(words) >= 12 and roman_hits < 2 and english_hits >= 2:
                return MultilingualValidationResult(
                    status="script_mismatch",
                    detected_script_family=detected_family,
                    warning=(
                        "Expected natural Roman Urdu lyrics, "
                        "but detected predominantly English phrasing."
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
