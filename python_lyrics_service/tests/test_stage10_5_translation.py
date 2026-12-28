"""Stage 10.5 — Multilingual Lyrics Translation tests (offline mocked)."""

from __future__ import annotations

import asyncio
import json

import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.security import INTERNAL_API_KEY_HEADER
from app.main import create_app
from app.providers.base_generation_provider import (
    BaseGenerationProvider,
    GenerationPromptPayload,
    GenerationProviderRateLimitError,
    GenerationProviderTimeoutError,
    GenerationProviderUnavailableError,
    ProviderGenerationResult,
)
from app.schemas.generation import GeneratedLyricsLine, GeneratedLyricsSection
from app.schemas.translation import (
    LyricsTranslationRequest,
    LyricsTranslationStatus,
)
from app.services.lyrics_translation_service import LyricsTranslationService


class _FakeTranslationProvider(BaseGenerationProvider):
    def __init__(
        self,
        *,
        raw_text: str | None = None,
        error: Exception | None = None,
        configured: bool = True,
        provider: str = "groq",
        model: str = "openai/gpt-oss-120b",
    ) -> None:
        self._raw_text = raw_text
        self._error = error
        self._configured = configured
        self._provider = provider
        self._model = model
        self.call_count = 0
        self.last_prompt: GenerationPromptPayload | None = None

    @property
    def provider_name(self) -> str:
        return self._provider

    @property
    def model_name(self) -> str:
        return self._model

    @property
    def is_configured(self) -> bool:
        return self._configured

    async def generate(
        self,
        prompt: GenerationPromptPayload,
    ) -> ProviderGenerationResult:
        self.call_count += 1
        self.last_prompt = prompt
        if self._error is not None:
            raise self._error
        return ProviderGenerationResult(
            provider=self._provider,
            model=self._model,
            raw_text=self._raw_text or "",
        )


def _sample_source_sections() -> list[GeneratedLyricsSection]:
    return [
        GeneratedLyricsSection(
            section_type="verse",
            title="Verse 1",
            lines=[
                GeneratedLyricsLine(text="Raat ke saaye mein chaand muskuraye"),
                GeneratedLyricsLine(text="Dil ki dhadkan mein teri yaad aaye"),
            ],
        ),
        GeneratedLyricsSection(
            section_type="chorus",
            title="Chorus",
            lines=[
                GeneratedLyricsLine(text="O mere humsafar chal saath mere"),
                GeneratedLyricsLine(text="Roshni ban ke chamke raaste tere"),
            ],
        ),
    ]


def _make_request(
    *,
    source_language: str = "roman_ur",
    target_language: str = "en",
    lyrics_source: str = "ai_generated",
    lyrics_type: str = "original",
    script: str | None = None,
) -> LyricsTranslationRequest:
    return LyricsTranslationRequest(
        track_id="trk-105",
        track_fingerprint="fp-105",
        source_variant_id="var-orig-1",
        source_language=source_language,
        target_language=target_language,
        lyrics_source=lyrics_source,
        lyrics_type=lyrics_type,
        script=script,
        sections=_sample_source_sections(),
    )


def _translated_json(v1_l1: str, v1_l2: str, c_l1: str, c_l2: str) -> str:
    return json.dumps(
        {
            "sections": [
                {
                    "section_type": "verse",
                    "title": "Verse 1",
                    "lines": [{"text": v1_l1}, {"text": v1_l2}],
                },
                {
                    "section_type": "chorus",
                    "title": "Chorus",
                    "lines": [{"text": c_l1}, {"text": c_l2}],
                },
            ]
        },
        ensure_ascii=False,
    )


@pytest.mark.parametrize(
    ("target_lang", "lines"),
    [
        (
            "en",
            (
                "In the shadows of night the moon softly smiles",
                "In the beat of my heart your memory arrives",
                "Oh my companion walk beside me tonight",
                "May your roads shine bright with golden light",
            ),
        ),
        (
            "roman_ur",
            (
                "Raat ke saaye mein chaand phir muskuraya",
                "Dil ki har dhadkan mein tera naam aaya",
                "Aye mere humsafar saath chalna zara",
                "Tere har raaste pe ujala bana",
            ),
        ),
        (
            "ur",
            (
                "رات کے سائے میں چاند مسکراتا ہے",
                "دل کی دھڑکن میں تیری یاد آتی ہے",
                "اے میرے ہمسفر ساتھ چل میرے",
                "روشنی بن کے چمکیں راستے تیرے",
            ),
        ),
        (
            "hi",
            (
                "रात के साये में चाँद मुस्कुराए",
                "दिल की धड़कन में तेरी याद आए",
                "ओ मेरे हमसफ़र चल साथ मेरे",
                "रोशनी बन के चमकें रास्ते तेरे",
            ),
        ),
        (
            "pa",
            (
                "ਰਾਤ ਦੇ ਸਾਏ ਵਿੱਚ ਚੰਨ ਮੁਸਕੁਰਾਵੇ",
                "ਦਿਲ ਦੀ ਧੜਕਣ ਵਿੱਚ ਤੇਰੀ ਯਾਦ ਆਵੇ",
                "ਓ ਮੇਰੇ ਹਮਸਫ਼ਰ ਚੱਲ ਨਾਲ ਮੇਰੇ",
                "ਰੋਸ਼ਨੀ ਬਣ ਕੇ ਚਮਕਣ ਰਸਤੇ ਤੇਰੇ",
            ),
        ),
        (
            "ps",
            (
                "د شپې په سیوري کې سپوږمۍ مسکا کوي",
                "د زړه په درزا کې ستا یادونه راځي",
                "ای زما ملګریه زما سره لاړ شه",
                "ستا لارې دې په رڼا وځلېږي",
            ),
        ),
        (
            "ar",
            (
                "في ظلال الليل يبتسم القمر بهدوء",
                "في نبض قلبي تعود ذكراك من جديد",
                "يا رفيق دربي سر بجانبي الليلة",
                "لتضيء دروبك بالنور والصفاء",
            ),
        ),
        (
            "es",
            (
                "En la sombra de la noche la luna sonríe",
                "En el latido de mi corazón tu recuerdo vive",
                "Oh mi compañero camina junto a mí",
                "Que brillen tus caminos con luz sin fin",
            ),
        ),
        (
            "fr",
            (
                "Dans l'ombre de la nuit la lune sourit",
                "Au rythme de mon cœur ton souvenir vit",
                "Oh mon compagnon marche près de moi",
                "Que la lumière éclaire chacun de tes pas",
            ),
        ),
        (
            "de",
            (
                "Im Schatten der Nacht lächelt der Mond",
                "In meinem Herzschlag deine Erinnerung wohnt",
                "Oh mein Gefährte geh an meiner Seite",
                "Möge helles Licht deine Wege begleiten",
            ),
        ),
        (
            "tr",
            (
                "Gecenin gölgesinde ay gülümsüyor",
                "Kalp atışımda senin hatıran yaşıyor",
                "Ey yol arkadaşım benimle yürü",
                "Yolların ışıkla parlasın her günü",
            ),
        ),
        (
            "pt",
            (
                "Na sombra da noite a lua sorri",
                "Na batida do meu coração tua lembrança vive",
                "Oh meu companheiro caminha ao meu lado",
                "Que brilhem teus caminhos iluminados",
            ),
        ),
    ],
)
def test_translate_all_12_supported_languages_preserves_structure(
    target_lang: str,
    lines: tuple[str, str, str, str],
) -> None:
    source_lang = "en" if target_lang == "roman_ur" else "roman_ur"
    provider = _FakeTranslationProvider(raw_text=_translated_json(*lines))
    service = LyricsTranslationService(provider=provider)
    req = _make_request(source_language=source_lang, target_language=target_lang)

    resp = asyncio.run(service.translate_lyrics(req))

    assert resp.status == LyricsTranslationStatus.TRANSLATED
    assert resp.source_language == source_lang
    assert resp.display_language == target_lang
    assert resp.is_translation is True
    assert resp.translation_of == "var-orig-1"
    assert resp.lyrics_type == "translation"
    assert resp.lyrics_source == "ai_translation"
    assert len(resp.sections) == 2
    assert [s.section_type for s in resp.sections] == ["verse", "chorus"]
    assert [len(s.lines) for s in resp.sections] == [2, 2]
    assert resp.sections[0].lines[0].text == lines[0]
    assert resp.sections[1].lines[1].text == lines[3]
    assert provider.call_count == 1


def test_copyright_ineligible_lrclib_source_rejected_without_calling_provider() -> None:
    provider = _FakeTranslationProvider(raw_text=_translated_json("a", "b", "c", "d"))
    service = LyricsTranslationService(provider=provider)
    req = _make_request(lyrics_source="lrclib")

    resp = asyncio.run(service.translate_lyrics(req))

    assert resp.status == LyricsTranslationStatus.INELIGIBLE_SOURCE
    assert resp.sections == []
    assert resp.lyrics is None
    assert provider.call_count == 0


def test_roman_urdu_script_enforcement_rejects_urdu_script() -> None:
    # Target is roman_ur, but provider mistakenly returned Urdu script.
    provider = _FakeTranslationProvider(
        raw_text=_translated_json(
            "رات کے سائے میں چاند مسکراتا ہے",
            "دل کی دھڑکن میں تیری یاد آتی ہے",
            "اے میرے ہمسفر ساتھ چل میرے",
            "روشنی بن کے چمکیں راستے تیرے",
        )
    )
    service = LyricsTranslationService(provider=provider)
    req = _make_request(source_language="en", target_language="roman_ur")

    resp = asyncio.run(service.translate_lyrics(req))

    assert resp.status == LyricsTranslationStatus.TRANSLATION_FAILED
    assert resp.sections == []


def test_pashto_script_enforcement_rejects_latin_output() -> None:
    provider = _FakeTranslationProvider(
        raw_text=_translated_json(
            "This is English instead of Pashto",
            "Another Latin line here",
            "Chorus line one in English",
            "Chorus line two in English",
        )
    )
    service = LyricsTranslationService(provider=provider)
    req = _make_request(source_language="en", target_language="ps")

    resp = asyncio.run(service.translate_lyrics(req))

    assert resp.status == LyricsTranslationStatus.TRANSLATION_FAILED
    assert resp.sections == []


def test_section_count_mismatch_rejected() -> None:
    provider = _FakeTranslationProvider(
        raw_text=json.dumps(
            {
                "sections": [
                    {
                        "section_type": "verse",
                        "title": "Verse 1",
                        "lines": [{"text": "Line 1"}, {"text": "Line 2"}],
                    }
                ]
            }
        )
    )
    service = LyricsTranslationService(provider=provider)
    resp = asyncio.run(service.translate_lyrics(_make_request(target_language="en")))

    assert resp.status == LyricsTranslationStatus.TRANSLATION_FAILED
    assert resp.sections == []


def test_line_count_mismatch_within_section_rejected() -> None:
    provider = _FakeTranslationProvider(
        raw_text=json.dumps(
            {
                "sections": [
                    {
                        "section_type": "verse",
                        "title": "Verse 1",
                        "lines": [{"text": "Only one line instead of two"}],
                    },
                    {
                        "section_type": "chorus",
                        "title": "Chorus",
                        "lines": [{"text": "Line 1"}, {"text": "Line 2"}],
                    },
                ]
            }
        )
    )
    service = LyricsTranslationService(provider=provider)
    resp = asyncio.run(service.translate_lyrics(_make_request(target_language="en")))

    assert resp.status == LyricsTranslationStatus.TRANSLATION_FAILED


def test_invalid_json_returns_sanitized_provider_error() -> None:
    provider = _FakeTranslationProvider(raw_text="{not valid json at all")
    service = LyricsTranslationService(provider=provider)
    resp = asyncio.run(service.translate_lyrics(_make_request(target_language="en")))

    assert resp.status == LyricsTranslationStatus.TRANSLATION_FAILED
    assert resp.sections == []


def test_provider_timeout_rate_limit_and_unavailable_handled() -> None:
    for exc, expected_status in (
        (
            GenerationProviderTimeoutError("timeout", provider="groq"),
            LyricsTranslationStatus.PROVIDER_UNAVAILABLE,
        ),
        (
            GenerationProviderRateLimitError("429", provider="groq"),
            LyricsTranslationStatus.PROVIDER_RATE_LIMITED,
        ),
        (
            GenerationProviderUnavailableError("down", provider="groq"),
            LyricsTranslationStatus.PROVIDER_UNAVAILABLE,
        ),
    ):
        provider = _FakeTranslationProvider(error=exc)
        service = LyricsTranslationService(provider=provider)
        resp = asyncio.run(service.translate_lyrics(_make_request(target_language="en")))
        assert resp.status == expected_status
        assert resp.sections == []


def test_request_validation_rejects_invalid_and_same_language() -> None:
    with pytest.raises(ValueError, match="Unsupported language"):
        _make_request(target_language="xx_invalid")

    with pytest.raises(ValueError, match="must differ"):
        _make_request(source_language="en", target_language="en")


def test_internal_translate_route_requires_auth_and_returns_translation() -> None:
    secret_key = "test-internal-secret-key-stage-10-5-minimum-32-chars"
    settings = Settings(
        internal_api_key=secret_key,
        lyrics_generation_provider="groq",
        groq_api_key="fake-test-key",
    )
    app = create_app(settings=settings)
    fake_provider = _FakeTranslationProvider(
        raw_text=_translated_json(
            "In the shadows of night the moon smiles",
            "In my heartbeat your memory arrives",
            "Oh my companion walk with me",
            "May your paths shine with light",
        )
    )
    from app.api.routes.internal import get_lyrics_translation_service

    app.dependency_overrides[get_lyrics_translation_service] = lambda: LyricsTranslationService(
        provider=fake_provider
    )
    client = TestClient(app)

    payload = {
        "track_id": "trk-105",
        "source_variant_id": "var-orig-1",
        "source_language": "roman_ur",
        "target_language": "en",
        "lyrics_source": "ai_generated",
        "lyrics_type": "original",
        "sections": [
            {
                "section_type": "verse",
                "title": "Verse 1",
                "lines": [
                    {"text": "Raat ke saaye mein chaand muskuraye"},
                    {"text": "Dil ki dhadkan mein teri yaad aaye"},
                ],
            },
            {
                "section_type": "chorus",
                "title": "Chorus",
                "lines": [
                    {"text": "O mere humsafar chal saath mere"},
                    {"text": "Roshni ban ke chamke raaste tere"},
                ],
            },
        ],
    }

    unauth = client.post("/internal/v1/lyrics/translate", json=payload)
    assert unauth.status_code == 401

    ok = client.post(
        "/internal/v1/lyrics/translate",
        json=payload,
        headers={INTERNAL_API_KEY_HEADER: secret_key},
    )
    assert ok.status_code == 200
    body = ok.json()["data"]
    assert body["status"] == "translated"
    assert body["source_language"] == "roman_ur"
    assert body["display_language"] == "en"
    assert body["is_translation"] is True
    assert body["translation_of"] == "var-orig-1"
    assert len(body["sections"]) == 2
    assert len(body["sections"][0]["lines"]) == 2
