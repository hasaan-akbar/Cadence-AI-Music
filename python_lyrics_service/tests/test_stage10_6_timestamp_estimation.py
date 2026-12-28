"""Stage 10.6 — Estimated Lyrics Synchronization Timestamps tests."""

from __future__ import annotations

import asyncio
import json

import pytest

from app.providers.base_generation_provider import (
    BaseGenerationProvider,
    GenerationPromptPayload,
    ProviderGenerationResult,
)
from app.schemas.generation import GeneratedLyricsLine, GeneratedLyricsSection
from app.schemas.translation import (
    LyricsTranslationRequest,
    LyricsTranslationStatus,
)
from app.services.lyrics_translation_service import LyricsTranslationService
from app.services.timestamp_estimation_service import (
    LyricsTimestampEstimationService,
    TimestampProvenance,
    TimingStatus,
)


class _StubProvider(BaseGenerationProvider):
    def __init__(self, raw_text: str) -> None:
        self._raw_text = raw_text
        self.call_count = 0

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
        return ProviderGenerationResult(
            provider="groq",
            model="openai/gpt-oss-120b",
            raw_text=self._raw_text,
        )


def _timed_source_sections() -> list[GeneratedLyricsSection]:
    return [
        GeneratedLyricsSection(
            section_type="verse",
            title="Verse 1",
            lines=[
                GeneratedLyricsLine(
                    text="Raat ke saaye mein chaand muskuraye",
                    start_time_ms=10000,
                    end_time_ms=14500,
                    timestamp_source="original",
                ),
                GeneratedLyricsLine(
                    text="Dil ki dhadkan mein teri yaad aaye",
                    start_time_ms=15000,
                    end_time_ms=19500,
                    timestamp_source="original",
                ),
            ],
        ),
        GeneratedLyricsSection(
            section_type="chorus",
            title="Chorus",
            lines=[
                GeneratedLyricsLine(
                    text="O mere humsafar chal saath mere",
                    start_time_ms=22000,
                    end_time_ms=27000,
                    timestamp_source="original",
                ),
                GeneratedLyricsLine(
                    text="Roshni ban ke chamke raaste tere",
                    start_time_ms=27500,
                    end_time_ms=32000,
                    timestamp_source="original",
                ),
            ],
        ),
    ]


def _translated_pashto_sections() -> list[GeneratedLyricsSection]:
    return [
        GeneratedLyricsSection(
            section_type="verse",
            title="Verse 1",
            lines=[
                GeneratedLyricsLine(text="د شپې په سیوري کې سپوږمۍ مسکا کوي"),
                GeneratedLyricsLine(text="د زړه په درزا کې ستا یادونه راځي"),
            ],
        ),
        GeneratedLyricsSection(
            section_type="chorus",
            title="Chorus",
            lines=[
                GeneratedLyricsLine(text="ای زما ملګریه زما سره لاړ شه"),
                GeneratedLyricsLine(text="ستا لارې دې په رڼا وځلېږي"),
            ],
        ),
    ]


def test_projects_original_timestamps_1_to_1_preserving_sections_and_multilingual_text() -> None:
    svc = LyricsTimestampEstimationService()
    source = _timed_source_sections()
    translated = _translated_pashto_sections()

    result = svc.estimate_for_translation(
        source_sections=source,
        translated_sections=translated,
    )

    assert result.is_synchronized is True
    assert result.timing_status == TimingStatus.ESTIMATED_FROM_ORIGINAL
    assert result.timestamp_provenance == TimestampProvenance.ESTIMATED_FROM_ORIGINAL
    assert result.timed_line_count == 4
    assert result.total_line_count == 4
    assert result.warnings == []

    # Exact text and section order preserved
    assert [s.title for s in result.sections] == ["Verse 1", "Chorus"]
    assert result.sections[0].lines[0].text == "د شپې په سیوري کې سپوږمۍ مسکا کوي"
    assert result.sections[0].lines[0].start_time_ms == 10000
    assert result.sections[0].lines[0].end_time_ms == 14500
    assert result.sections[0].lines[0].timestamp_source == "estimated_from_original"
    assert result.sections[1].lines[1].start_time_ms == 27500
    assert result.sections[1].lines[1].end_time_ms == 32000

    # Original sections untouched
    assert source[0].lines[0].timestamp_source == "original"


def test_derives_missing_end_time_from_next_line_start() -> None:
    svc = LyricsTimestampEstimationService()
    source = [
        GeneratedLyricsSection(
            section_type="verse",
            title="Verse 1",
            lines=[
                GeneratedLyricsLine(text="Line 1", start_time_ms=5000, end_time_ms=0),
                GeneratedLyricsLine(text="Line 2", start_time_ms=9000, end_time_ms=13000),
            ],
        )
    ]
    translated = [
        GeneratedLyricsSection(
            section_type="verse",
            title="Verse 1",
            lines=[
                GeneratedLyricsLine(text="Translated 1"),
                GeneratedLyricsLine(text="Translated 2"),
            ],
        )
    ]

    result = svc.estimate_for_translation(
        source_sections=source,
        translated_sections=translated,
    )

    assert result.is_synchronized is True
    assert result.sections[0].lines[0].start_time_ms == 5000
    assert result.sections[0].lines[0].end_time_ms == 9000
    assert result.sections[0].lines[1].start_time_ms == 9000
    assert result.sections[0].lines[1].end_time_ms == 13000


def test_missing_source_timestamps_returns_unavailable_without_inventing_timing() -> None:
    svc = LyricsTimestampEstimationService()
    untimed_source = [
        GeneratedLyricsSection(
            section_type="verse",
            title="Verse 1",
            lines=[
                GeneratedLyricsLine(text="No timing line 1"),
                GeneratedLyricsLine(text="No timing line 2"),
            ],
        )
    ]
    translated = [
        GeneratedLyricsSection(
            section_type="verse",
            title="Verse 1",
            lines=[
                GeneratedLyricsLine(text="Translated line 1"),
                GeneratedLyricsLine(text="Translated line 2"),
            ],
        )
    ]

    result = svc.estimate_for_translation(
        source_sections=untimed_source,
        translated_sections=translated,
    )

    assert result.is_synchronized is False
    assert result.timing_status == TimingStatus.UNAVAILABLE
    assert result.timestamp_provenance == TimestampProvenance.UNAVAILABLE
    assert result.timed_line_count == 0
    assert result.sections[0].lines[0].start_time_ms is None
    assert result.sections[0].lines[0].timestamp_source == "unavailable"


def test_rejects_negative_and_inverted_timestamps_in_schema() -> None:
    with pytest.raises(ValueError):
        GeneratedLyricsLine(text="Bad line", start_time_ms=-100)

    with pytest.raises(ValueError, match="end_time_ms"):
        GeneratedLyricsLine(text="Inverted", start_time_ms=10000, end_time_ms=5000)


def test_out_of_order_source_timestamps_fall_back_safely_to_unavailable() -> None:
    svc = LyricsTimestampEstimationService()
    out_of_order_source = [
        GeneratedLyricsSection(
            section_type="verse",
            title="Verse 1",
            lines=[
                GeneratedLyricsLine(text="Line 1", start_time_ms=20000, end_time_ms=24000),
                GeneratedLyricsLine(text="Line 2", start_time_ms=12000, end_time_ms=16000),
            ],
        )
    ]
    translated = [
        GeneratedLyricsSection(
            section_type="verse",
            title="Verse 1",
            lines=[
                GeneratedLyricsLine(text="Translated 1"),
                GeneratedLyricsLine(text="Translated 2"),
            ],
        )
    ]

    result = svc.estimate_for_translation(
        source_sections=out_of_order_source,
        translated_sections=translated,
    )

    assert result.is_synchronized is False
    assert result.timing_status == TimingStatus.UNAVAILABLE
    assert any("Out-of-order" in w for w in result.warnings)


def test_preserves_existing_valid_timestamps_on_translated_lines() -> None:
    svc = LyricsTimestampEstimationService()
    source = _timed_source_sections()
    translated = [
        GeneratedLyricsSection(
            section_type="verse",
            title="Verse 1",
            lines=[
                GeneratedLyricsLine(
                    text="Existing timed translation 1",
                    start_time_ms=10500,
                    end_time_ms=14200,
                    timestamp_source="original",
                ),
                GeneratedLyricsLine(text="Untimed translation 2"),
            ],
        ),
        GeneratedLyricsSection(
            section_type="chorus",
            title="Chorus",
            lines=[
                GeneratedLyricsLine(text="Untimed chorus 1"),
                GeneratedLyricsLine(text="Untimed chorus 2"),
            ],
        ),
    ]

    result = svc.estimate_for_translation(
        source_sections=source,
        translated_sections=translated,
    )

    assert result.is_synchronized is True
    # Existing timestamp preserved rather than overwritten
    assert result.sections[0].lines[0].start_time_ms == 10500
    assert result.sections[0].lines[0].end_time_ms == 14200
    assert result.sections[0].lines[0].timestamp_source == "original"
    # Remaining lines estimated from source
    assert result.sections[0].lines[1].start_time_ms == 15000
    assert result.sections[0].lines[1].timestamp_source == "estimated_from_original"


def test_translation_service_attaches_estimated_timestamps_end_to_end() -> None:
    raw = json.dumps(
        {
            "sections": [
                {
                    "section_type": "verse",
                    "title": "Verse 1",
                    "lines": [
                        {"text": "In the shadows of night the moon softly smiles"},
                        {"text": "In the beat of my heart your memory arrives"},
                    ],
                },
                {
                    "section_type": "chorus",
                    "title": "Chorus",
                    "lines": [
                        {"text": "Oh my companion walk beside me tonight"},
                        {"text": "May your roads shine bright with golden light"},
                    ],
                },
            ]
        }
    )
    provider = _StubProvider(raw)
    service = LyricsTranslationService(provider=provider)
    req = LyricsTranslationRequest(
        track_id="trk-106",
        source_variant_id="var-106",
        source_language="roman_ur",
        target_language="en",
        lyrics_source="ai_generated",
        sections=_timed_source_sections(),
    )

    resp = asyncio.run(service.translate_lyrics(req))

    assert resp.status == LyricsTranslationStatus.TRANSLATED
    assert resp.is_synchronized is True
    assert resp.timing_status == "estimated_from_original"
    assert resp.timestamp_provenance == "estimated_from_original"
    assert resp.metadata.timed_line_count == 4
    assert resp.sections[0].lines[0].start_time_ms == 10000
    assert resp.sections[0].lines[0].end_time_ms == 14500
    assert resp.sections[1].lines[0].start_time_ms == 22000
