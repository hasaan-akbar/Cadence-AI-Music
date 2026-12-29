"""Regression tests for Roman Urdu AI lyrics generation, prompt construction,
language validation, controlled regeneration, and copyright safeguards.
"""

from __future__ import annotations

import json

import pytest

from app.core.exceptions import PolicyViolationError
from app.core.languages import (
    SUPPORTED_LANGUAGES,
    resolve_language_and_script,
    validate_multilingual_text,
)
from app.providers.base_generation_provider import (
    BaseGenerationProvider,
    GenerationPromptPayload,
    ProviderGenerationResult,
)
from app.schemas.generation import (
    LyricsGenerationRequest,
    LyricsGenerationStatus,
    TrackAnalysisContext,
)
from app.services.lyrics_generation_service import LyricsGenerationService

VALID_ROMAN_URDU_JSON = json.dumps(
    {
        "title": "Raat Ki Roshni",
        "sections": [
            {
                "section_type": "verse",
                "title": "Verse 1",
                "lines": [
                    {"text": "Raat ki khamoshi mein dil ki baat sun"},
                    {"text": "Teri yaadon ke saath mera safar hai junoon"},
                    {"text": "Chaand sitare bhi aaj humse puchte hain"},
                    {"text": "Kyun yeh aankhein tere khwab bunti hain"},
                ],
            },
            {
                "section_type": "chorus",
                "title": "Chorus",
                "lines": [
                    {"text": "Tu hi mera sukoon hai, tu hi meri jaan"},
                    {"text": "Tere bin zindagi mein kuch nahi aasaan"},
                ],
            },
        ],
    }
)

NATURAL_ROMAN_URDU_WITH_LOANWORD_JSON = json.dumps(
    {
        "title": "City Lights Mein Tera Naam",
        "sections": [
            {
                "section_type": "verse",
                "title": "Verse 1",
                "lines": [
                    {"text": "Beat pe dil ki dhadkan tez ho gayi hai"},
                    {"text": "Raat ke shor mein teri yaad aa gayi hai"},
                    {"text": "Phone pe ab bhi tera intezaar karta hoon"},
                    {"text": "Har pal bas tujhse hi pyaar karta hoon"},
                ],
            },
            {
                "section_type": "chorus",
                "title": "Chorus",
                "lines": [
                    {"text": "Mera dil aur meri jaan bas tere paas hai"},
                    {"text": "Yeh zindagi tere saath hi khaas hai"},
                ],
            },
        ],
    }
)

GENERIC_ENGLISH_POP_JSON = json.dumps(
    {
        "title": "Midnight Amplifier",
        "sections": [
            {
                "section_type": "verse",
                "title": "Verse 1",
                "lines": [
                    {"text": "Walking through the neon city lights tonight"},
                    {"text": "Holding onto memories fading out of sight"},
                    {"text": "Every shadow whispers what my heart cannot say"},
                    {"text": "Running from the silence as you drift away"},
                ],
            },
            {
                "section_type": "chorus",
                "title": "Chorus",
                "lines": [
                    {"text": "Turn the fire higher, let the music shine"},
                    {"text": "Dancing in the midnight rain, forever you are mine"},
                ],
            },
        ],
    }
)

URDU_SCRIPT_JSON = json.dumps(
    {
        "title": "رات کی خاموشی",
        "sections": [
            {
                "section_type": "verse",
                "title": "Verse 1",
                "lines": [
                    {"text": "رات کی خاموشی میں تیری یاد آتی ہے"},
                    {"text": "دل کی ہر دھڑکن تیرا نام گاتی ہے"},
                ],
            },
            {
                "section_type": "chorus",
                "title": "Chorus",
                "lines": [
                    {"text": "تو ہی میرا سکون ہے تو ہی میری جان"},
                    {"text": "تیرے بن یہ دنیا لگتی ہے ویران"},
                ],
            },
        ],
    }
)


class _ScriptedGenerationProvider(BaseGenerationProvider):
    """Deterministic provider returning scripted responses and capturing prompts."""

    def __init__(self, responses: list[str]) -> None:
        self._responses = list(responses)
        self.prompts: list[GenerationPromptPayload] = []

    @property
    def provider_name(self) -> str:
        return "groq"

    @property
    def model_name(self) -> str:
        return "openai/gpt-oss-120b"

    @property
    def is_configured(self) -> bool:
        return True

    async def generate(self, prompt: GenerationPromptPayload) -> ProviderGenerationResult:
        self.prompts.append(prompt)
        idx = min(len(self.prompts) - 1, len(self._responses) - 1)
        return ProviderGenerationResult(
            provider=self.provider_name,
            model=self.model_name,
            raw_text=self._responses[idx],
        )


@pytest.mark.anyio
async def test_roman_urdu_request_sends_explicit_prompt_and_returns_latin_roman_urdu() -> None:
    provider = _ScriptedGenerationProvider([VALID_ROMAN_URDU_JSON])
    service = LyricsGenerationService(provider=provider)
    request = LyricsGenerationRequest(
        language="roman_ur",
        display_language="roman_ur",
        genre="Pop",
        mood="Energetic",
        track_context=TrackAnalysisContext(
            track_id="trk_amplifier",
            title="01 Amplifier",
            artist="Imran Khan",
            genre="Pop",
        ),
        auto_analyze=True,
    )

    # Ensure model_dump() works cleanly (regression for removed stray serializer).
    dumped = request.model_dump()
    assert dumped["display_language"] == "roman_ur"
    assert dumped["language"] == "roman_ur"

    result = await service.generate_lyrics(request)

    assert result.status == LyricsGenerationStatus.GENERATED
    assert result.display_language == "roman_ur"
    assert result.language_code == "roman_ur"
    assert result.language == "Roman Urdu"
    assert result.script == "Roman Urdu"
    assert result.text_direction == "ltr"
    assert result.lyrics is not None
    assert "Raat ki khamoshi" in result.lyrics

    # Verify Groq prompt received explicit Roman Urdu rules.
    assert len(provider.prompts) == 1
    sys_prompt = provider.prompts[0].system_instruction
    user_prompt = provider.prompts[0].user_prompt
    assert "STRICT ROMAN URDU RULES" in sys_prompt
    assert "Latin alphabet" in sys_prompt
    assert "Do NOT write English verses" in sys_prompt
    assert "Do NOT use Urdu/Perso-Arabic script" in sys_prompt
    assert "Roman Urdu" in user_prompt
    assert "roman_ur" in user_prompt


@pytest.mark.anyio
async def test_roman_urdu_rejects_english_and_retries_once_successfully() -> None:
    provider = _ScriptedGenerationProvider([GENERIC_ENGLISH_POP_JSON, VALID_ROMAN_URDU_JSON])
    service = LyricsGenerationService(provider=provider)
    request = LyricsGenerationRequest(
        theme="Late night city drive with nostalgic feelings",
        display_language="roman_ur",
    )

    result = await service.generate_lyrics(request)

    assert result.status == LyricsGenerationStatus.GENERATED
    assert result.display_language == "roman_ur"
    assert len(provider.prompts) == 2
    assert "CRITICAL LANGUAGE CORRECTION" in provider.prompts[1].user_prompt
    assert result.lyrics is not None
    assert "Raat ki khamoshi" in result.lyrics


@pytest.mark.anyio
async def test_roman_urdu_rejects_persistent_english_output_without_silent_fallback() -> None:
    provider = _ScriptedGenerationProvider([GENERIC_ENGLISH_POP_JSON, GENERIC_ENGLISH_POP_JSON])
    service = LyricsGenerationService(provider=provider)
    request = LyricsGenerationRequest(
        theme="Energetic party vibe",
        display_language="roman_ur",
    )

    result = await service.generate_lyrics(request)

    assert result.status == LyricsGenerationStatus.GENERATION_FAILED
    assert result.lyrics is None
    assert result.sections == []
    assert result.display_language == "roman_ur"
    assert result.language_code == "roman_ur"
    assert len(provider.prompts) == 2  # Exactly 1 initial + 1 controlled retry


@pytest.mark.anyio
async def test_roman_urdu_rejects_urdu_script_output() -> None:
    provider = _ScriptedGenerationProvider([URDU_SCRIPT_JSON, URDU_SCRIPT_JSON])
    service = LyricsGenerationService(provider=provider)
    request = LyricsGenerationRequest(
        theme="Emotional evening song",
        display_language="roman_ur",
    )

    result = await service.generate_lyrics(request)

    assert result.status == LyricsGenerationStatus.GENERATION_FAILED
    assert result.lyrics is None
    assert result.display_language == "roman_ur"
    assert len(provider.prompts) == 2


@pytest.mark.anyio
async def test_roman_urdu_allows_natural_loanwords() -> None:
    provider = _ScriptedGenerationProvider([NATURAL_ROMAN_URDU_WITH_LOANWORD_JSON])
    service = LyricsGenerationService(provider=provider)
    request = LyricsGenerationRequest(
        theme="Modern city romance",
        display_language="roman_ur",
    )

    result = await service.generate_lyrics(request)

    assert result.status == LyricsGenerationStatus.GENERATED
    assert result.display_language == "roman_ur"
    assert len(provider.prompts) == 1


@pytest.mark.anyio
async def test_english_and_urdu_script_generation_still_work() -> None:
    en_provider = _ScriptedGenerationProvider([GENERIC_ENGLISH_POP_JSON])
    en_service = LyricsGenerationService(provider=en_provider)
    en_res = await en_service.generate_lyrics(
        LyricsGenerationRequest(theme="Midnight city drive", display_language="en")
    )
    assert en_res.status == LyricsGenerationStatus.GENERATED
    assert en_res.display_language == "en"
    assert en_res.text_direction == "ltr"

    ur_provider = _ScriptedGenerationProvider([URDU_SCRIPT_JSON])
    ur_service = LyricsGenerationService(provider=ur_provider)
    ur_res = await ur_service.generate_lyrics(
        LyricsGenerationRequest(theme="رات کی خاموشی", display_language="ur")
    )
    assert ur_res.status == LyricsGenerationStatus.GENERATED
    assert ur_res.display_language == "ur"
    assert ur_res.script == "Urdu"
    assert ur_res.text_direction == "rtl"


def test_all_12_supported_languages_remain_mapped() -> None:
    expected_codes = {
        "en",
        "ur",
        "roman_ur",
        "hi",
        "ps",
        "ar",
        "pa",
        "es",
        "fr",
        "de",
        "tr",
        "pt",
    }
    assert set(SUPPORTED_LANGUAGES.keys()) == expected_codes
    for code in expected_codes:
        lang_def, script_def = resolve_language_and_script(code)
        assert lang_def.code == code
        assert script_def.name == lang_def.default_script


def test_validate_multilingual_text_distinguishes_roman_urdu_urdu_and_english() -> None:
    roman_lang, roman_script = resolve_language_and_script("roman_ur")

    assert (
        validate_multilingual_text(
            "Raat ki khamoshi mein dil ki baat sun\nTeri yaadon ke saath mera safar hai junoon",
            language=roman_lang,
            script=roman_script,
        ).status
        == "verified"
    )
    assert (
        validate_multilingual_text(
            "Walking through the neon city lights tonight\nHolding onto memories fading away",
            language=roman_lang,
            script=roman_script,
        ).status
        == "script_mismatch"
    )
    assert (
        validate_multilingual_text(
            "رات کی خاموشی میں تیری یاد آتی ہے",
            language=roman_lang,
            script=roman_script,
        ).status
        == "script_mismatch"
    )


@pytest.mark.anyio
async def test_copyright_restrictions_remain_functional_for_roman_urdu() -> None:
    provider = _ScriptedGenerationProvider([VALID_ROMAN_URDU_JSON])
    service = LyricsGenerationService(provider=provider)
    request = LyricsGenerationRequest(
        theme="Reproduce the exact lyrics of Amplifier by Imran Khan",
        display_language="roman_ur",
    )

    with pytest.raises(PolicyViolationError):
        await service.generate_lyrics(request)
    assert len(provider.prompts) == 0
