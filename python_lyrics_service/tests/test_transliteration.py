"""Stage 5 Urdu ↔ Roman Urdu transliteration unit and API tests."""

from __future__ import annotations

from fastapi.testclient import TestClient

from app.core.security import INTERNAL_API_KEY_HEADER


def test_transliterate_requires_internal_api_key(client: TestClient) -> None:
    payload = {
        "text": "رات کی خاموشی",
        "source_language": "ur",
        "source_script": "Urdu",
        "target_script": "Roman Urdu",
    }
    missing = client.post("/internal/v1/lyrics/transliterate", json=payload)
    invalid = client.post(
        "/internal/v1/lyrics/transliterate",
        headers={INTERNAL_API_KEY_HEADER: "wrong-key"},
        json=payload,
    )
    assert missing.status_code == 401
    assert invalid.status_code == 403


def test_urdu_to_roman_common_lyrics_multiline_lrc_and_punctuation(
    client: TestClient,
    internal_headers: dict[str, str],
) -> None:
    urdu_lyrics = (
        "[Verse 1]\n"
        "[00:05.00] رات کی خاموشی میں تیری یاد آئی ہے،\n"
        "\n"
        "[00:10.50] فاصلوں کے پار بھی یہ روشنی جگمگائی ہے؟"
    )
    res = client.post(
        "/internal/v1/lyrics/transliterate",
        headers=internal_headers,
        json={
            "text": urdu_lyrics,
            "source_language": "ur",
            "source_script": "Urdu",
            "target_script": "Roman Urdu",
            "romanization": "cadence_standard",
        },
    )

    assert res.status_code == 200
    body = res.json()
    assert body["success"] is True
    assert body["request_id"] == "req-test-12345"
    data = body["data"]
    assert data["status"] == "transliterated"
    assert data["source_script"] == "Urdu"
    assert data["target_script"] == "Roman Urdu"
    assert data["source_direction"] == "rtl"
    assert data["target_direction"] == "ltr"
    # Original text must be returned unmodified.
    assert data["original_text"] == urdu_lyrics
    lines = data["transliterated_text"].split("\n")
    assert len(lines) == 4
    assert lines[0] == "[Verse 1]"
    assert lines[1] == "[00:05.00] raat ki khamoshi mein teri yaad aayi hai,"
    assert lines[2] == ""
    assert lines[3] == "[00:10.50] faaslon ke paar bhi yeh roshni jagmagayi hai?"


def test_urdu_to_roman_handles_mixed_english_numbers_emojis_and_unicode_variants(
    client: TestClient,
    internal_headers: dict[str, str],
) -> None:
    # Includes Arabic kaf/yeh variants (\u0643, \u064a), English words, numbers, and emoji.
    mixed = "دل \u0643\u064a دھڑکن Baby 2026 🎵"
    res = client.post(
        "/internal/v1/lyrics/transliterate",
        headers=internal_headers,
        json={
            "text": mixed,
            "source_language": "ur",
            "source_script": "Urdu",
            "target_script": "Roman Urdu",
        },
    )

    assert res.status_code == 200
    out = res.json()["data"]["transliterated_text"]
    assert "dil" in out
    assert "ki" in out
    assert "dhadkan" in out
    assert "Baby 2026 🎵" in out


def test_roman_to_urdu_conversion_ambiguity_warnings_and_low_confidence_fallback(
    client: TestClient,
    internal_headers: dict[str, str],
) -> None:
    # 1. Recognizable Roman Urdu with ambiguous word ('mein' / 'par') -> converts + warns.
    res = client.post(
        "/internal/v1/lyrics/transliterate",
        headers=internal_headers,
        json={
            "text": "raat ki khamoshi mein teri yaad hai",
            "source_language": "ur",
            "source_script": "Roman Urdu",
            "target_script": "Urdu",
        },
    )
    assert res.status_code == 200
    data = res.json()["data"]
    assert data["status"] == "transliterated"
    assert data["target_direction"] == "rtl"
    assert "رات" in data["transliterated_text"]
    assert "خاموشی" in data["transliterated_text"]
    assert any("Ambiguous" in w for w in data["warnings"])

    # 2. Unrecognized/low-confidence Roman text -> preserves original Roman text honestly.
    unknown_roman = "zxqvblorp flibberty gibbet nonsense"
    low_res = client.post(
        "/internal/v1/lyrics/transliterate",
        headers=internal_headers,
        json={
            "text": unknown_roman,
            "source_language": "ur",
            "source_script": "Roman Urdu",
            "target_script": "Urdu",
        },
    )
    assert low_res.status_code == 200
    low_data = low_res.json()["data"]
    assert low_data["status"] == "low_confidence"
    assert low_data["transliterated_text"] == unknown_roman
    assert len(low_data["warnings"]) >= 1


def test_transliterate_validation_empty_unsupported_pair_and_large_text(
    client: TestClient,
    internal_headers: dict[str, str],
) -> None:
    # Empty text -> 422
    empty = client.post(
        "/internal/v1/lyrics/transliterate",
        headers=internal_headers,
        json={"text": "   "},
    )
    assert empty.status_code == 422

    # Unsupported language/script pair -> 422
    bad_pair = client.post(
        "/internal/v1/lyrics/transliterate",
        headers=internal_headers,
        json={
            "text": "Hola mundo",
            "source_language": "es",
            "source_script": "Latin",
            "target_script": "Urdu",
        },
    )
    assert bad_pair.status_code == 422

    # Same source and target script -> 422
    same_script = client.post(
        "/internal/v1/lyrics/transliterate",
        headers=internal_headers,
        json={
            "text": "دل",
            "source_language": "ur",
            "source_script": "Urdu",
            "target_script": "Urdu",
        },
    )
    assert same_script.status_code == 422

    # NUL character -> 422
    nul_res = client.post(
        "/internal/v1/lyrics/transliterate",
        headers=internal_headers,
        json={"text": "دل\x00یاد"},
    )
    assert nul_res.status_code == 422
    assert nul_res.json()["error"]["code"] == "invalid_unicode_input"

    # Large multi-line lyrics within middleware body size works cleanly.
    multi_line = "\n".join(["رات کی خاموشی میں تیری یاد آئی ہے"] * 20)
    large_ok = client.post(
        "/internal/v1/lyrics/transliterate",
        headers=internal_headers,
        json={"text": multi_line},
    )
    assert large_ok.status_code == 200
    assert len(large_ok.json()["data"]["transliterated_text"].split("\n")) == 20
