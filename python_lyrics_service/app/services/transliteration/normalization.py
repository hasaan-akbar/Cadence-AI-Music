"""Safe Unicode normalization utilities for Urdu & Roman Urdu transliteration.

Applies non-destructive NFC normalization that preserves meaningful Urdu letter
distinctions, combining marks, zero-width non-joiners (ZWNJ), line breaks,
LRC timestamps, ``[Section]`` markers, numbers, and emojis.
"""

from __future__ import annotations

import re
import unicodedata

# Matches Arabic/Urdu combining diacritical marks (zabar, zer, pesh, shadda, etc.).
URDU_DIACRITICS_RE = re.compile(r"[\u064B-\u065F\u0670\u06D6-\u06ED]")
# Matches Urdu/Arabic word letters & combining marks (excluding punctuation/digits).
URDU_WORD_RE = re.compile(
    r"[\u0620-\u065F\u066E-\u06D3\u06D5\u06EE-\u06EF\u06FA-\u06FC\u0750-\u077F\u08A0-\u08FF\u200C]+"
)
# Matches Latin/Roman Urdu word tokens.
LATIN_WORD_RE = re.compile(r"[A-Za-z]+(?:['’-][A-Za-z]+)*")
# Matches LRC timestamp prefix, e.g., "[01:23.45] ".
LRC_PREFIX_RE = re.compile(r"^((?:\[\d{1,2}:\d{2}(?:\.\d{1,3})?\]\s*)+)(.*)$")
# Matches song section header line, e.g., "[Verse 1]".
SECTION_HEADER_RE = re.compile(r"^\s*\[[^\[\]\n]{1,48}\]\s*$")

# Normalize Arabic kaf/yeh variants to standard Urdu equivalents without
# collapsing distinct Urdu letters (e.g., keeping ہ vs ح vs ھ distinct).
_URDU_CANONICAL_CHAR_MAP: dict[str, str] = {
    "\u0643": "\u06a9",  # Arabic kaf ك -> Urdu keheh ک
    "\u064a": "\u06cc",  # Arabic yeh ي -> Urdu farsi yeh ی
    "\u0649": "\u06cc",  # Alef maksura ى -> ی
    "\u06c0": "\u06c1",  # Heh with yeh above -> Urdu heh goal ہ
    "\u06d5": "\u06c1",  # Ae -> Urdu heh goal ہ
    "\u0629": "\u06c1",  # Teh marbuta -> ہ
}


def normalize_for_transliteration(text: str) -> str:
    """Safely normalize line endings and canonical Urdu codepoints on a copy."""
    normalized = unicodedata.normalize("NFC", text)
    normalized = normalized.replace("\r\n", "\n").replace("\r", "\n")
    # Strip invisible bidi control characters that do not carry phonetic meaning,
    # while preserving ZWNJ (\u200c) and all emojis/combining marks.
    normalized = normalized.replace("\u200e", "").replace("\u200f", "")
    return normalized


def canonicalize_urdu_word(word: str) -> str:
    """Canonicalize Arabic/Urdu variant codepoints inside an Urdu token."""
    return "".join(_URDU_CANONICAL_CHAR_MAP.get(ch, ch) for ch in word)


def contains_urdu_script(text: str) -> bool:
    """Return True if ``text`` contains any Urdu/Arabic script letters."""
    return bool(re.search(r"[\u0621-\u064A\u0671-\u06D3]", text))


def contains_latin_letters(text: str) -> bool:
    """Return True if ``text`` contains Latin alphabet letters."""
    return bool(re.search(r"[A-Za-z]", text))


def is_valid_unicode_text(text: str) -> bool:
    """Reject lone surrogate codepoints or NUL bytes."""
    if "\x00" in text:
        return False
    for ch in text:
        code = ord(ch)
        if 0xD800 <= code <= 0xDFFF:
            return False
    return True
