"""Stage 10.2 tests for language registry, automatic detection, and display-language policy."""

from __future__ import annotations

import pytest

from app.core.languages import (
    SUPPORTED_LANGUAGES,
    detect_song_language,
    resolve_default_display_language,
    resolve_language_and_script,
)


def test_registry_includes_pashto_rtl_and_roman_urdu_ltr() -> None:
    expected = {"en", "ur", "roman_ur", "hi", "pa", "ps", "ar", "es", "fr", "de", "tr", "pt"}
    assert expected.issubset(set(SUPPORTED_LANGUAGES.keys()))

    ps_lang, ps_script = resolve_language_and_script("ps")
    assert ps_lang.code == "ps"
    assert ps_lang.name == "Pashto"
    assert ps_script.direction == "rtl"

    ur_lang, ur_script = resolve_language_and_script("ur")
    assert ur_script.direction == "rtl"

    ru_lang, ru_script = resolve_language_and_script("roman_ur")
    assert ru_lang.code == "roman_ur"
    assert ru_lang.name == "Roman Urdu"
    assert ru_script.direction == "ltr"

    en_lang, en_script = resolve_language_and_script("en")
    assert en_script.direction == "ltr"


@pytest.mark.parametrize(
    ("source", "expected_display"),
    [
        ("en", "en"),
        ("hi", "roman_ur"),
        ("pa", "roman_ur"),
        ("ur", "roman_ur"),
        ("ps", "ps"),
        ("ar", "ar"),
        ("es", "es"),
        ("fr", "fr"),
        ("de", "de"),
        ("tr", "tr"),
        ("pt", "pt"),
        ("roman_ur", "roman_ur"),
        ("xx_invalid", None),
        (None, None),
    ],
)
def test_deterministic_display_language_policy(
    source: str | None,
    expected_display: str | None,
) -> None:
    assert resolve_default_display_language(source) == expected_display


def test_detect_english_hindi_punjabi_urdu_pashto_and_roman_urdu() -> None:
    en = detect_song_language(title="Midnight Rain", album="City Lights")
    assert en.source_language == "en"
    assert en.display_language == "en"
    assert en.status == "detected"
    assert en.needs_user_selection is False

    hi = detect_song_language(title="रात की खामोशी")
    assert hi.source_language == "hi"
    assert hi.display_language == "roman_ur"
    assert hi.status == "detected"

    pa = detect_song_language(title="ਰਾਤ ਦੀ ਚੁੱਪ")
    assert pa.source_language == "pa"
    assert pa.display_language == "roman_ur"
    assert pa.status == "detected"

    ur = detect_song_language(title="رات کی خاموشی")
    assert ur.source_language == "ur"
    assert ur.display_language == "roman_ur"
    assert ur.status == "detected"

    ps = detect_song_language(title="د شپې په خاموشۍ کې ستا یادونه راځي")
    assert ps.source_language == "ps"
    assert ps.display_language == "ps"
    assert ps.status == "detected"

    ru = detect_song_language(
        existing_lyrics="Raat ki khamoshi mein teri yaad aayi hai\nDil ki baat sun le"
    )
    assert ru.source_language == "roman_ur"
    assert ru.display_language == "roman_ur"
    assert ru.status == "detected"


def test_uncertain_language_does_not_silently_default_to_english() -> None:
    # Ambiguous or unknown Latin title must return uncertain, NOT English.
    uncertain = detect_song_language(title="Zara")
    assert uncertain.status == "uncertain"
    assert uncertain.needs_user_selection is True
    assert uncertain.display_language is None

    # Single Romanized word common across Hindi/Punjabi/Urdu is ambiguous.
    ambiguous = detect_song_language(title="Ishq")
    assert ambiguous.status == "uncertain"
    assert ambiguous.needs_user_selection is True
    assert ambiguous.display_language is None

    # No metadata at all must also return uncertain.
    empty = detect_song_language()
    assert empty.status == "uncertain"
    assert empty.needs_user_selection is True
    assert empty.display_language is None


def test_user_override_preserves_source_language_and_invalid_override_raises() -> None:
    overridden = detect_song_language(
        metadata_language="hi",
        metadata_language_explicit=True,
        user_display_language_override="hi",
    )
    assert overridden.source_language == "hi"
    assert overridden.display_language == "hi"
    assert overridden.status == "user_override"
    assert overridden.needs_user_selection is False

    with pytest.raises(ValueError, match="Unsupported language"):
        detect_song_language(
            metadata_language="en",
            metadata_language_explicit=True,
            user_display_language_override="invalid_lang",
        )
