"""Deterministic Urdu ↔ Roman Urdu transliteration engine (Phase 5, Stage 5).

Convention: ``cadence_standard`` (default) — readable Pakistani Roman Urdu:
- Preserves aspirated consonants (بھ→bh, پھ→ph, تھ/ٹھ→th, جھ→jh, چھ→chh, دھ/ڈھ→dh, کھ→kh, گھ→gh).
- Preserves distinctive Urdu sounds (خ→kh, غ→gh, ق→q, ش→sh, چ→ch, ژ→zh, ں→n, ے→e).
- Preserves LRC timestamps, ``[Section]`` headers, English words in mixed lyrics,
  punctuation, numbers, emojis, spacing, and blank lines.
- Never translates Urdu into English or Hindi.
- For reverse transliteration (Roman Urdu → Urdu), tracks spelling ambiguity and
  returns ``low_confidence`` with the original Roman Urdu preserved rather than
  inventing unrelated Urdu words when confidence is insufficient.
"""

from __future__ import annotations

import re

from app.services.transliteration.base import (
    BaseTransliterator,
    RomanizationConvention,
    TransliterationOutput,
)
from app.services.transliteration.normalization import (
    LATIN_WORD_RE,
    LRC_PREFIX_RE,
    SECTION_HEADER_RE,
    URDU_DIACRITICS_RE,
    URDU_WORD_RE,
    canonicalize_urdu_word,
    contains_latin_letters,
    contains_urdu_script,
    normalize_for_transliteration,
)

# Curated high-frequency Urdu poetic & conversational lexicon for accurate,
# consistent Pakistani Roman Urdu pronunciation (strictly transliteration, never translation).
_URDU_TO_ROMAN_LEXICON: dict[str, str] = {
    "رات": "raat",
    "دن": "din",
    "شام": "shaam",
    "صبح": "subah",
    "دل": "dil",
    "جان": "jaan",
    "پیار": "pyaar",
    "محبت": "mohabbat",
    "عشق": "ishq",
    "یاد": "yaad",
    "یادیں": "yaadein",
    "خاموشی": "khamoshi",
    "خاموش": "khamosh",
    "چاند": "chaand",
    "چاندنی": "chaandni",
    "ستارے": "sitaare",
    "ستاروں": "sitaaron",
    "آسمان": "aasmaan",
    "زمین": "zameen",
    "بارش": "baarish",
    "ہوا": "hawa",
    "ہوائیں": "hawayein",
    "روشنی": "roshni",
    "اندھیرا": "andhera",
    "خواب": "khwaab",
    "خوابوں": "khwaabon",
    "زندگی": "zindagi",
    "دنیا": "duniya",
    "وقت": "waqt",
    "لمحے": "lamhe",
    "فاصلے": "faasle",
    "فاصلوں": "faaslon",
    "دور": "door",
    "دوریاں": "dooriyaan",
    "پاس": "paas",
    "ساتھ": "saath",
    "ہاتھ": "haath",
    "آنکھیں": "aankhein",
    "آنکھوں": "aankhon",
    "آنسو": "aansoo",
    "مسکان": "muskaan",
    "ہنسی": "hansi",
    "درد": "dard",
    "غم": "gham",
    "خوشی": "khushi",
    "سفر": "safar",
    "راستے": "raaste",
    "منزل": "manzil",
    "شہر": "shehar",
    "گھر": "ghar",
    "گیت": "geet",
    "گانا": "gaana",
    "آواز": "aawaaz",
    "ساز": "saaz",
    "نغمہ": "naghma",
    "دھڑکن": "dhadkan",
    "سانسیں": "saansein",
    "تیرا": "tera",
    "تیری": "teri",
    "تیرے": "tere",
    "میرا": "mera",
    "میری": "meri",
    "میرے": "mere",
    "تم": "tum",
    "تمہارا": "tumhara",
    "تمہاری": "tumhari",
    "تمہارے": "tumhare",
    "ہم": "hum",
    "ہمارا": "hamara",
    "ہماری": "hamari",
    "میں": "mein",
    "تو": "tu",
    "آپ": "aap",
    "یہ": "yeh",
    "وہ": "woh",
    "اس": "is",
    "ان": "un",
    "جو": "jo",
    "جب": "jab",
    "تب": "tab",
    "اب": "ab",
    "کب": "kab",
    "سب": "sab",
    "کچھ": "kuch",
    "کوئی": "koi",
    "نہیں": "nahin",
    "نا": "na",
    "نہ": "na",
    "ہاں": "haan",
    "ہے": "hai",
    "ہیں": "hain",
    "ہوں": "hoon",
    "ہو": "ho",
    "تھا": "tha",
    "تھی": "thi",
    "تھے": "the",
    "گا": "ga",
    "گی": "gi",
    "گے": "ge",
    "کا": "ka",
    "کی": "ki",
    "کے": "ke",
    "کو": "ko",
    "سے": "se",
    "پر": "par",
    "پہ": "pe",
    "تک": "tak",
    "بھی": "bhi",
    "ہی": "hi",
    "اور": "aur",
    "یا": "ya",
    "مگر": "magar",
    "لیکن": "lekin",
    "پھر": "phir",
    "کیوں": "kyun",
    "کیسے": "kaise",
    "کہاں": "kahan",
    "یہاں": "yahan",
    "وہاں": "wahan",
    "پار": "paar",
    "نیچے": "neeche",
    "اوپر": "oopar",
    "اندر": "andar",
    "باہر": "bahar",
    "آئی": "aayi",
    "آیا": "aaya",
    "آئے": "aaye",
    "گئی": "gayi",
    "گیا": "gaya",
    "گئے": "gaye",
    "رہا": "raha",
    "رہی": "rahi",
    "رہے": "rahe",
    "ہوئی": "hui",
    "ہوئے": "hue",
    "گزری": "guzri",
    "جگمگائی": "jagmagayi",
    "سنو": "suno",
    "کہو": "kaho",
    "چلو": "chalo",
    "رکو": "ruko",
    "بولو": "bolo",
    "خدا": "khuda",
    "دعا": "dua",
    "وفا": "wafa",
    "جفا": "jafa",
    "صدا": "sada",
    "ہمسفر": "humsafar",
    "تنہائی": "tanhaai",
    "جدا": "juda",
    "جدائی": "judaai",
    "ملاقات": "mulaqaat",
    "انتظار": "intezaar",
    "احساس": "ehsaas",
    "ارمان": "armaan",
}

# Compound aspirated Urdu consonants (must be matched before single chars).
_URDU_COMPOUNDS: dict[str, str] = {
    "بھ": "bh",
    "پھ": "ph",
    "تھ": "th",
    "ٹھ": "th",
    "جھ": "jh",
    "چھ": "chh",
    "دھ": "dh",
    "ڈھ": "dh",
    "ڑھ": "rh",
    "کھ": "kh",
    "گھ": "gh",
    "لھ": "lh",
    "مھ": "mh",
    "نھ": "nh",
}

# Single Urdu character mappings for ``cadence_standard``.
_URDU_CHAR_MAP_STANDARD: dict[str, str] = {
    "آ": "aa",
    "ا": "a",
    "أ": "a",
    "إ": "i",
    "ب": "b",
    "پ": "p",
    "ت": "t",
    "ٹ": "t",
    "ث": "s",
    "ج": "j",
    "چ": "ch",
    "ح": "h",
    "خ": "kh",
    "د": "d",
    "ڈ": "d",
    "ذ": "z",
    "ر": "r",
    "ڑ": "r",
    "ز": "z",
    "ژ": "zh",
    "س": "s",
    "ش": "sh",
    "ص": "s",
    "ض": "z",
    "ط": "t",
    "ظ": "z",
    "ع": "a",
    "غ": "gh",
    "ف": "f",
    "ق": "q",
    "ک": "k",
    "گ": "g",
    "ل": "l",
    "م": "m",
    "ن": "n",
    "ں": "n",
    "و": "o",
    "ؤ": "o",
    "ہ": "h",
    "ھ": "h",
    "ء": "'",
    "ی": "i",
    "ئ": "i",
    "ے": "e",
    "\u200c": "-",
}

# Urdu punctuation & digits mapped cleanly to readable Roman Urdu equivalents.
_URDU_PUNCTUATION_MAP: dict[str, str] = {
    "،": ",",
    "؛": ";",
    "؟": "?",
    "۔": ".",
    "۰": "0",
    "۱": "1",
    "۲": "2",
    "۳": "3",
    "۴": "4",
    "۵": "5",
    "۶": "6",
    "۷": "7",
    "۸": "8",
    "۹": "9",
}

# Diacritic vowel hints when explicit harakaat are present.
_DIACRITIC_VOWELS: dict[str, str] = {
    "\u064e": "a",  # zabar / fatha
    "\u0650": "i",  # zer / kasra
    "\u064f": "u",  # pesh / damma
}

# Reverse lexicon (Roman Urdu -> Urdu) including common Pakistani spelling variants.
_ROMAN_TO_URDU_LEXICON: dict[str, str] = {
    **{roman.lower(): urdu for urdu, roman in _URDU_TO_ROMAN_LEXICON.items()},
    # Common spelling variations
    "pyar": "پیار",
    "muhabbat": "محبت",
    "chand": "چاند",
    "sitare": "ستارے",
    "asman": "آسمان",
    "aasman": "آسمان",
    "barish": "بارش",
    "khwab": "خواب",
    "dunya": "دنیا",
    "waqat": "وقت",
    "fasle": "فاصلے",
    "faslon": "فاصلوں",
    "dur": "دور",
    "duriyaan": "دوریاں",
    "dooriyan": "دوریاں",
    "pas": "پاس",
    "sath": "ساتھ",
    "hath": "ہاتھ",
    "aankhen": "آنکھیں",
    "ankhein": "آنکھیں",
    "ansu": "آنسو",
    "muskan": "مسکان",
    "shehr": "شہر",
    "awaz": "آواز",
    "aawaz": "آواز",
    "main": "میں",
    "mai": "میں",
    "ye": "یہ",
    "wo": "وہ",
    "nhi": "نہیں",
    "nahi": "نہیں",
    "han": "ہاں",
    "he": "ہے",
    "hy": "ہے",
    "hen": "ہیں",
    "hun": "ہوں",
    "hu": "ہوں",
    "bh": "بھی",
    "or": "اور",
    "kyon": "کیوں",
    "q": "کیوں",
    "kese": "کیسے",
    "kahaan": "کہاں",
    "aai": "آئی",
    "ayi": "آئی",
    "gai": "گئی",
    "gyi": "گئی",
    "intezar": "انتظار",
    "tanhai": "تنہائی",
    "judai": "جدائی",
    "mulaqat": "ملاقات",
    "ehsas": "احساس",
    "arman": "ارمان",
}

# Words known to have multiple valid Urdu spellings in Roman Urdu.
_AMBIGUOUS_ROMAN_WORDS: frozenset[str] = frozenset(
    {
        "sada",
        "hal",
        "haal",
        "kam",
        "kaam",
        "tarah",
        "nazar",
        "sabar",
        "qismat",
        "kismat",
        "arz",
        "main",
        "mein",
        "hua",
        "hawa",
        "na",
        "sa",
        "kar",
        "par",
    }
)

_MIN_REVERSE_CONFIDENCE = 0.50


class CadenceUrduTransliterator(BaseTransliterator):
    """Deterministic offline Urdu ↔ Roman Urdu transliterator."""

    @property
    def engine_name(self) -> str:
        return "cadence_deterministic_urdu_v1"

    def supports(
        self,
        *,
        source_language: str,
        source_script: str,
        target_script: str,
    ) -> bool:
        lang = source_language.strip().lower()
        src = source_script.strip().lower()
        tgt = target_script.strip().lower()
        if lang not in {"ur", "urdu"}:
            return False
        urdu_aliases = {"urdu", "arab-ur", "ur"}
        roman_aliases = {"roman urdu", "roman_urdu", "roman", "latin", "latn"}
        return (src in urdu_aliases and tgt in roman_aliases) or (
            src in roman_aliases and tgt in urdu_aliases
        )

    def transliterate(
        self,
        text: str,
        *,
        source_script: str,
        target_script: str,
        romanization: RomanizationConvention = "cadence_standard",
    ) -> TransliterationOutput:
        clean_copy = normalize_for_transliteration(text)
        src = source_script.strip().lower()
        tgt = target_script.strip().lower()

        if src in {"urdu", "arab-ur", "ur"} and tgt in {
            "roman urdu",
            "roman_urdu",
            "roman",
            "latin",
            "latn",
        }:
            return self._urdu_to_roman(clean_copy, original=text, romanization=romanization)

        return self._roman_to_urdu(clean_copy, original=text, romanization=romanization)

    def _urdu_to_roman(
        self,
        text: str,
        *,
        original: str,
        romanization: RomanizationConvention,
    ) -> TransliterationOutput:
        if not contains_urdu_script(text):
            return TransliterationOutput(
                original_text=original,
                transliterated_text=text,
                source_script="Urdu",
                target_script="Roman Urdu",
                romanization=romanization,
                status="unchanged",
                confidence=1.0,
                warnings=("No Urdu script characters were detected; text returned unchanged.",),
                engine=self.engine_name,
            )

        out_lines: list[str] = []
        total_words = 0
        lexicon_hits = 0

        for line in text.split("\n"):
            if not line.strip() or SECTION_HEADER_RE.match(line):
                out_lines.append(line)
                continue

            prefix = ""
            content = line
            lrc_match = LRC_PREFIX_RE.match(line)
            if lrc_match:
                prefix, content = lrc_match.group(1), lrc_match.group(2)

            converted, words_in_line, hits_in_line = self._convert_urdu_line(
                content,
                romanization=romanization,
            )
            total_words += words_in_line
            lexicon_hits += hits_in_line
            out_lines.append(f"{prefix}{converted}")

        result_text = "\n".join(out_lines)
        confidence = round(0.75 + (0.25 * (lexicon_hits / max(total_words, 1))), 2)
        warnings: list[str] = []
        if total_words > 0 and lexicon_hits < total_words:
            warnings.append(
                "Some Urdu words were transliterated using phonetic character rules; "
                "vowel nuances may vary slightly."
            )

        return TransliterationOutput(
            original_text=original,
            transliterated_text=result_text,
            source_script="Urdu",
            target_script="Roman Urdu",
            romanization=romanization,
            status="transliterated",
            confidence=min(confidence, 1.0),
            warnings=tuple(warnings),
            engine=self.engine_name,
        )

    def _convert_urdu_line(
        self,
        line: str,
        *,
        romanization: RomanizationConvention,
    ) -> tuple[str, int, int]:
        words_seen = 0
        lexicon_hits = 0

        def _replace_word(match: re.Match[str]) -> str:
            nonlocal words_seen, lexicon_hits
            raw_token = match.group(0)
            # Separate trailing/leading Urdu punctuation if present inside range.
            if all(ch in _URDU_PUNCTUATION_MAP for ch in raw_token):
                return "".join(_URDU_PUNCTUATION_MAP[ch] for ch in raw_token)

            words_seen += 1
            roman, hit = self._transliterate_urdu_word(raw_token, romanization=romanization)
            if hit:
                lexicon_hits += 1
            return roman

        # First replace Urdu words, then convert any standalone Urdu punctuation/digits.
        converted = URDU_WORD_RE.sub(_replace_word, line)
        converted = "".join(_URDU_PUNCTUATION_MAP.get(ch, ch) for ch in converted)
        return converted, words_seen, lexicon_hits

    def _transliterate_urdu_word(
        self,
        raw_word: str,
        *,
        romanization: RomanizationConvention,
    ) -> tuple[str, bool]:
        canonical = canonicalize_urdu_word(raw_word)
        stripped = URDU_DIACRITICS_RE.sub("", canonical)

        # Preserve pure punctuation/digits inside Urdu block.
        if stripped and all(ch in _URDU_PUNCTUATION_MAP for ch in stripped):
            return "".join(_URDU_PUNCTUATION_MAP[ch] for ch in stripped), True

        if stripped in _URDU_TO_ROMAN_LEXICON:
            word_out = _URDU_TO_ROMAN_LEXICON[stripped]
            if romanization == "phonetic_simple":
                word_out = word_out.replace("aa", "a").replace("oo", "u")
            return word_out, True

        # Rule-based phonetic transliteration for words not in lexicon.
        chars: list[str] = []
        i = 0
        length = len(canonical)
        while i < length:
            ch = canonical[i]
            if ch in _DIACRITIC_VOWELS:
                chars.append(_DIACRITIC_VOWELS[ch])
                i += 1
                continue
            if URDU_DIACRITICS_RE.match(ch):
                i += 1
                continue
            if ch in _URDU_PUNCTUATION_MAP:
                chars.append(_URDU_PUNCTUATION_MAP[ch])
                i += 1
                continue

            # Check two-character aspirated compounds first.
            if i + 1 < length and canonical[i : i + 2] in _URDU_COMPOUNDS:
                chars.append(_URDU_COMPOUNDS[canonical[i : i + 2]])
                i += 2
                continue

            # Context-aware vowel/consonant choices for ا, و, ی, ہ.
            if ch == "ا":
                chars.append("a" if i == 0 else "aa")
            elif ch == "و":
                chars.append("w" if i == 0 else "o")
            elif ch == "ی":
                chars.append("y" if i == 0 else ("i" if i == length - 1 else "ee"))
            elif ch == "ہ" and i == length - 1 and i > 0:
                chars.append("a")
            else:
                mapped = _URDU_CHAR_MAP_STANDARD.get(ch)
                chars.append(mapped if mapped is not None else ch)
            i += 1

        result = "".join(chars)
        if romanization == "phonetic_simple":
            result = result.replace("aa", "a").replace("ee", "i")
        return result, False

    def _roman_to_urdu(
        self,
        text: str,
        *,
        original: str,
        romanization: RomanizationConvention,
    ) -> TransliterationOutput:
        if not contains_latin_letters(text):
            return TransliterationOutput(
                original_text=original,
                transliterated_text=text,
                source_script="Roman Urdu",
                target_script="Urdu",
                romanization=romanization,
                status="unchanged",
                confidence=1.0,
                warnings=("No Roman Urdu letters were detected; text returned unchanged.",),
                engine=self.engine_name,
            )

        out_lines: list[str] = []
        total_words = 0
        matched_words = 0
        ambiguous_found: set[str] = set()
        unmatched_words: list[str] = []

        for line in text.split("\n"):
            if not line.strip() or SECTION_HEADER_RE.match(line):
                out_lines.append(line)
                continue

            prefix = ""
            content = line
            lrc_match = LRC_PREFIX_RE.match(line)
            if lrc_match:
                prefix, content = lrc_match.group(1), lrc_match.group(2)

            def _replace_roman(match: re.Match[str]) -> str:
                nonlocal total_words, matched_words
                token = match.group(0)
                key = token.lower()
                total_words += 1
                if key in _AMBIGUOUS_ROMAN_WORDS:
                    ambiguous_found.add(key)
                if key in _ROMAN_TO_URDU_LEXICON:
                    matched_words += 1
                    return _ROMAN_TO_URDU_LEXICON[key]
                unmatched_words.append(token)
                return token

            converted = LATIN_WORD_RE.sub(_replace_roman, content)
            out_lines.append(f"{prefix}{converted}")

        confidence = round(matched_words / max(total_words, 1), 2)
        warnings: list[str] = []
        if ambiguous_found:
            sample = ", ".join(sorted(ambiguous_found)[:5])
            warnings.append(
                f"Ambiguous Roman Urdu spelling(s) detected ({sample}); "
                "multiple Urdu spellings may be valid."
            )

        if confidence < _MIN_REVERSE_CONFIDENCE:
            warnings.append(
                "Reverse transliteration confidence is too low to recover Urdu script reliably; "
                "original Roman Urdu text has been preserved."
            )
            return TransliterationOutput(
                original_text=original,
                transliterated_text=original,
                source_script="Roman Urdu",
                target_script="Urdu",
                romanization=romanization,
                status="low_confidence",
                confidence=confidence,
                warnings=tuple(warnings),
                engine=self.engine_name,
            )

        if unmatched_words:
            warnings.append(
                "Some unrecognized Roman Urdu tokens were left unchanged rather than "
                "substituting uncertain Urdu spellings."
            )

        return TransliterationOutput(
            original_text=original,
            transliterated_text="\n".join(out_lines),
            source_script="Roman Urdu",
            target_script="Urdu",
            romanization=romanization,
            status="transliterated",
            confidence=confidence,
            warnings=tuple(warnings),
            engine=self.engine_name,
        )
