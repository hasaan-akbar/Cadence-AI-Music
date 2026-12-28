"""Stage 10.3 tests for structured multilingual AI lyrics generation."""

from __future__ import annotations

import json

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.security import INTERNAL_API_KEY_HEADER
from app.main import create_app
from app.providers.ai_generation_provider import GroqGenerationProvider
from app.providers.base_provider import ProviderCandidate
from app.schemas.lyrics import LyricsContentAccess, LyricsSource
from tests.conftest import FakeLyricsProvider
from tests.test_lyrics_generation import FakeGenerationProvider

STRUCTURED_LANGUAGE_SAMPLES: list[tuple[str, str | None, str, str, list[str]]] = [
    (
        "en",
        "Latin",
        "Midnight Rain",
        "ltr",
        ["Silver rain falls softly on the glass", "Echoes linger till the shadows pass"],
    ),
    (
        "roman_ur",
        "Roman Urdu",
        "Raat Ki Khamoshi",
        "ltr",
        ["Raat ki khamoshi mein teri yaad aayi hai", "Dil ki har dhadkan ne teri baat sunayi hai"],
    ),
    (
        "ur",
        "Urdu",
        "دوریاں",
        "rtl",
        ["رات کی خاموشی میں تیری یاد آئی ہے", "فاصلوں کے پار بھی یہ روشنی جگمگائی ہے"],
    ),
    (
        "hi",
        "Devanagari",
        "दूरियाँ",
        "ltr",
        ["रात की खामोशी में तेरी याद आती है", "दूरियों के पार भी यह रोशनी जगमगाती है"],
    ),
    (
        "pa",
        "Gurmukhi",
        "ਦੂਰੀਆਂ",
        "ltr",
        ["ਰਾਤ ਦੀ ਚੁੱਪ ਵਿੱਚ ਤੇਰੀ ਯਾਦ ਆਉਂਦੀ ਹੈ", "ਦੂਰੀਆਂ ਦੇ ਪਾਰ ਵੀ ਇਹ ਰੌਸ਼ਨੀ ਜਗਦੀ ਹੈ"],
    ),
    (
        "pa",
        "Shahmukhi",
        "دوریاں",
        "rtl",
        ["رات دی چپ وچ تیری یاد آوندی اے", "دوریاں دے پار وی ایہہ روشنی جگدی اے"],
    ),
    (
        "ps",
        "Pashto",
        "د شپې سندره",
        "rtl",
        ["د شپې په خاموشۍ کې ستا یادونه راځي", "زما زړه کې ستا د مینې رڼا تل پاتې ده"],
    ),
    (
        "ar",
        "Arabic",
        "عبر المسافات",
        "rtl",
        ["في سكون الليل أسمع همس الرياح", "عبر المسافات يبقى نورنا مضيئا حتى الصباح"],
    ),
    (
        "es",
        "Latin",
        "Más Allá",
        "ltr",
        ["Bajo la luna fría pienso en tu canción", "Más allá del océano brilla nuestra pasión"],
    ),
    (
        "fr",
        "Latin",
        "Loin des Étoiles",
        "ltr",
        [
            "Dans la nuit d'été nos cœurs chantent ensemble",
            "Loin des étoiles la lumière nous rassemble",
        ],
    ),
    (
        "de",
        "Latin",
        "Über die Ferne",
        "ltr",
        [
            "In der stillen Nacht träumen wir unter Sternen",
            "Über die Ferne leuchtet unsere Melodie",
        ],
    ),
    (
        "tr",
        "Latin",
        "Uzaklardan",
        "ltr",
        [
            "İstanbul gecesinde ışıklar yağmurla dans eder",
            "Uzaklardan gelen şarkımız kalbimizde yaşar",
        ],
    ),
    (
        "pt",
        "Latin",
        "Além do Mar",
        "ltr",
        [
            "Na noite serena a saudade toca o coração",
            "Além do mar nossa canção ilumina a escuridão",
        ],
    ),
]


@pytest.mark.parametrize(
    ("display_lang", "script", "title", "direction", "lines"),
    STRUCTURED_LANGUAGE_SAMPLES,
)
def test_structured_generation_succeeds_for_every_supported_display_language(
    test_settings: Settings,
    internal_headers: dict[str, str],
    display_lang: str,
    script: str | None,
    title: str,
    direction: str,
    lines: list[str],
) -> None:
    payload_json = json.dumps(
        {
            "title": title,
            "sections": [
                {"section_type": "verse", "title": "Verse 1", "lines": [{"text": lines[0]}]},
                {"section_type": "chorus", "title": "Chorus", "lines": [{"text": lines[1]}]},
            ],
        },
        ensure_ascii=False,
    )
    fake_gen = FakeGenerationProvider(
        raw_text=payload_json, provider="groq", model="openai/gpt-oss-120b"
    )
    app = create_app(settings=test_settings, generation_provider=fake_gen)

    with TestClient(app) as client:
        res = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json={
                "theme": "Quiet night reflections across distant horizons",
                "source_language": display_lang,
                "display_language": display_lang,
                "script": script,
                "generation_type": "original",
            },
        )

    assert res.status_code == 200
    data = res.json()["data"]
    assert data["status"] == "generated"
    assert data["source_language"] == display_lang
    assert data["display_language"] == display_lang
    assert data["lyrics_type"] == "original"
    assert data["text_direction"] == direction
    assert len(data["sections"]) == 2
    assert data["sections"][0]["section_type"] == "verse"
    assert data["sections"][0]["title"] == "Verse 1"
    assert data["sections"][0]["lines"] == [{"text": lines[0]}]
    assert data["sections"][1]["section_type"] == "chorus"
    assert data["sections"][1]["lines"] == [{"text": lines[1]}]


def test_source_and_display_language_remain_separate_for_hindi_to_roman_urdu(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    payload_json = json.dumps(
        {
            "title": "Yaadon Ka Safar",
            "sections": [
                {
                    "section_type": "intro",
                    "title": "Intro",
                    "lines": [{"text": "Halki si hawa mein teri khushboo hai"}],
                },
                {
                    "section_type": "chorus",
                    "title": "Chorus",
                    "lines": [{"text": "Dil ki har baat mein tera naam aata hai"}],
                },
            ],
        }
    )
    fake_gen = FakeGenerationProvider(
        raw_text=payload_json, provider="groq", model="openai/gpt-oss-120b"
    )
    app = create_app(settings=test_settings, generation_provider=fake_gen)

    with TestClient(app) as client:
        res = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json={
                "theme": "Nostalgic evening memories",
                "source_language": "hi",
                "display_language": "roman_ur",
                "track_title": "Yaadon Ka Safar",
                "artist": "Indie Vocalist",
                "duration_seconds": 195,
            },
        )

    assert res.status_code == 200
    data = res.json()["data"]
    assert data["status"] == "generated"
    assert data["source_language"] == "hi"
    assert data["display_language"] == "roman_ur"
    assert data["text_direction"] == "ltr"
    assert fake_gen.last_prompt is not None
    assert "Roman Urdu" in fake_gen.last_prompt.system_instruction


def test_script_validation_rejects_wrong_script_for_roman_urdu_pashto_hindi_and_english(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    cases = [
        # Roman Urdu must NOT be written in Urdu script
        ("ur", "roman_ur", "رات کی خاموشی میں تیری یاد آئی ہے اور دل بے قرار ہے"),
        # Pashto must NOT be Urdu/Arabic-only without Pashto-specific characters
        ("ps", "ps", "في سكون الليل أسمع همس الرياح تحت ضوء القمر"),
        # Hindi must use Devanagari, not Latin
        ("hi", "hi", "Raat ki khamoshi mein teri yaad aayi hai dil se"),
        # English must NOT accidentally become Roman Urdu
        ("en", "en", "Dil ki baat raat ki khamoshi mein teri yaad aur mohabbat hai"),
    ]

    for src, disp, bad_line in cases:
        fake_gen = FakeGenerationProvider(
            raw_text=json.dumps(
                {
                    "title": "Mismatch",
                    "sections": [
                        {"section_type": "verse", "title": "Verse 1", "lines": [{"text": bad_line}]}
                    ],
                },
                ensure_ascii=False,
            )
        )
        app = create_app(settings=test_settings, generation_provider=fake_gen)
        with TestClient(app) as client:
            res = client.post(
                "/internal/v1/lyrics/generate",
                headers=internal_headers,
                json={
                    "theme": "Quiet evening reflections",
                    "source_language": src,
                    "display_language": disp,
                },
            )
        assert res.status_code == 200
        data = res.json()["data"]
        assert data["status"] == "generation_failed"
        assert data["metadata"]["language_validation_status"] == "script_mismatch"


@pytest.mark.parametrize(
    "bad_raw_output",
    [
        "This is not valid JSON [Verse 1]\nSome plain text",
        json.dumps({"title": "No Sections", "sections": []}),
        json.dumps(
            {
                "title": "Empty Lines",
                "sections": [
                    {"section_type": "verse", "title": "Verse 1", "lines": [{"text": "   "}]}
                ],
            }
        ),
    ],
)
def test_malformed_json_empty_sections_and_empty_lines_are_rejected(
    test_settings: Settings,
    internal_headers: dict[str, str],
    bad_raw_output: str,
) -> None:
    fake_gen = FakeGenerationProvider(raw_text=bad_raw_output)
    app = create_app(settings=test_settings, generation_provider=fake_gen)
    with TestClient(app) as client:
        res = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json={
                "theme": "Ocean horizon at dusk",
                "source_language": "en",
                "display_language": "en",
            },
        )
    assert res.status_code == 200
    data = res.json()["data"]
    assert data["status"] == "generation_failed"
    assert data["sections"] == []


def test_invalid_or_empty_display_language_returns_422_validation_error(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    app = create_app(settings=test_settings, generation_provider=FakeGenerationProvider())
    with TestClient(app) as client:
        res_empty = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json={
                "theme": "Quiet night skies",
                "source_language": "hi",
                "display_language": "",
            },
        )
        assert res_empty.status_code == 422

        res_invalid = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json={
                "theme": "Quiet night skies",
                "source_language": "en",
                "display_language": "xx_unsupported",
            },
        )
        assert res_invalid.status_code == 422


def test_groq_reasoning_request_and_lrclib_retrieval_remain_compatible(
    test_settings: Settings,
) -> None:
    captured_body: dict[str, object] = {}

    def groq_handler(request: httpx.Request) -> httpx.Response:
        nonlocal captured_body
        captured_body = json.loads(request.content.decode("utf-8"))
        return httpx.Response(
            200,
            json={
                "choices": [
                    {
                        "message": {
                            "content": json.dumps(
                                {
                                    "title": "Dusk Reflections",
                                    "sections": [
                                        {
                                            "section_type": "verse",
                                            "title": "Verse 1",
                                            "lines": [
                                                {"text": "Soft echoes drift across the quiet river"}
                                            ],
                                        },
                                        {
                                            "section_type": "chorus",
                                            "title": "Chorus",
                                            "lines": [
                                                {"text": "Holding fading starlight in our hands"}
                                            ],
                                        },
                                    ],
                                }
                            )
                        }
                    }
                ]
            },
        )

    mock_client = httpx.AsyncClient(transport=httpx.MockTransport(groq_handler))
    groq_provider = GroqGenerationProvider(
        api_key="gsk_stage10_3_test_key",
        model="openai/gpt-oss-120b",
        http_client=mock_client,
    )
    lrclib_fake = FakeLyricsProvider(
        candidates=[
            ProviderCandidate(
                provider="lrclib",
                source=LyricsSource.LRCLIB,
                provider_track_id="lrc_99",
                title="Blinding Lights",
                artist="The Weeknd",
                duration_seconds=200.0,
                plain_lyrics="Yeah I been tryna call",
                synced_lyrics="[00:27.00] Yeah I been tryna call",
                content_access=LyricsContentAccess.FULL,
                allows_full_lyrics=True,
                attribution="Lyrics provided by LRCLIB",
            )
        ]
    )

    headers = {INTERNAL_API_KEY_HEADER: test_settings.internal_api_key.get_secret_value()}
    app = create_app(
        settings=test_settings,
        lyrics_provider=lrclib_fake,
        generation_provider=groq_provider,
    )
    with TestClient(app) as client:
        gen_res = client.post(
            "/internal/v1/lyrics/generate",
            headers=headers,
            json={
                "theme": "Quiet river under fading starlight",
                "source_language": "en",
                "display_language": "en",
            },
        )
        assert gen_res.status_code == 200
        assert gen_res.json()["data"]["status"] == "generated"
        assert captured_body["max_completion_tokens"] == 2048
        assert captured_body["reasoning_effort"] == "low"
        assert "max_tokens" not in captured_body

        # Existing LRCLIB retrieval remains completely unaffected.
        lrc_res = client.post(
            "/internal/v1/lyrics",
            headers=headers,
            json={
                "track_id": "trk_lrc_99",
                "song": {
                    "track_id": "trk_lrc_99",
                    "title": "Blinding Lights",
                    "artist": "The Weeknd",
                    "duration_seconds": 200.0,
                },
            },
        )
        assert lrc_res.status_code == 200
        assert lrc_res.json()["data"]["status"] == "found"
