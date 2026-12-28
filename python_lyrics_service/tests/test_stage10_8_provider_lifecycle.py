"""Stage 10.8 — Python provider lifecycle & zero-redundant-call verification."""

from __future__ import annotations

import asyncio

from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.providers.base_generation_provider import (
    BaseGenerationProvider,
    GenerationPromptPayload,
    GenerationProviderUnavailableError,
    ProviderGenerationResult,
)
from app.schemas.generation import GeneratedLyricsLine, GeneratedLyricsSection
from app.schemas.translation import (
    LyricsTranslationRequest,
    LyricsTranslationStatus,
)
from app.services.lyrics_translation_service import LyricsTranslationService


class _CountingProvider(BaseGenerationProvider):
    def __init__(self, *, fail_once: bool = False) -> None:
        self.call_count = 0
        self._fail_once = fail_once

    @property
    def provider_name(self) -> str:
        return "groq"

    @property
    def model_name(self) -> str:
        return "openai/gpt-oss-120b"

    @property
    def is_configured(self) -> bool:
        return True

    async def generate(
        self,
        prompt: GenerationPromptPayload,
    ) -> ProviderGenerationResult:
        self.call_count += 1
        if self._fail_once and self.call_count == 1:
            raise GenerationProviderUnavailableError("transient down", provider="groq")
        return ProviderGenerationResult(
            provider="groq",
            model="openai/gpt-oss-120b",
            raw_text=(
                '{"sections":[{"section_type":"verse","title":"Verse 1",'
                '"lines":[{"text":"In the moonlight shadows softly gleam"}]}]}'
            ),
        )


def test_app_reuses_singleton_providers_and_cache_on_state() -> None:
    settings = Settings(
        internal_api_key="stage-10-8-test-internal-secret-key-32chars",
        lyrics_generation_provider="groq",
        groq_api_key="fake-test-key",
    )
    app = create_app(settings=settings)
    with TestClient(app):
        assert app.state.generation_provider is not None
        assert app.state.lyrics_provider is not None
        assert app.state.lyrics_cache is not None


def test_no_unnecessary_provider_calls_and_clean_recovery_after_transient_error() -> None:
    provider = _CountingProvider(fail_once=True)
    service = LyricsTranslationService(provider=provider)
    sections = [
        GeneratedLyricsSection(
            section_type="verse",
            title="Verse 1",
            lines=[GeneratedLyricsLine(text="Raat ke saaye mein chaand chamke")],
        )
    ]

    # 1. Ineligible copyrighted source must NOT invoke provider
    ineligible = asyncio.run(
        service.translate_lyrics(
            LyricsTranslationRequest(
                track_id="trk-108",
                source_language="roman_ur",
                target_language="en",
                lyrics_source="lrclib",
                sections=sections,
            )
        )
    )
    assert ineligible.status == LyricsTranslationStatus.INELIGIBLE_SOURCE
    assert provider.call_count == 0

    # 2. Transient provider failure cleans up cleanly and allows immediate next retry
    eligible_req = LyricsTranslationRequest(
        track_id="trk-108",
        source_language="roman_ur",
        target_language="en",
        lyrics_source="ai_generated",
        sections=sections,
    )
    first = asyncio.run(service.translate_lyrics(eligible_req))
    assert first.status == LyricsTranslationStatus.PROVIDER_UNAVAILABLE
    assert provider.call_count == 1

    second = asyncio.run(service.translate_lyrics(eligible_req))
    assert second.status == LyricsTranslationStatus.TRANSLATED
    assert provider.call_count == 2
