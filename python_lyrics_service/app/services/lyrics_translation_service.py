"""Multilingual structured lyrics translation service (Phase 10, Stage 10.5).

Translates eligible original/user lyrics into any of the 12 supported target
languages while strictly preserving section order, section types, and exact
line-by-line alignment. Reuses the existing Groq/OpenAI/Gemini generation
provider and circuit breaker without duplicating HTTP clients.
"""

from __future__ import annotations

import json
import logging
import re
from datetime import UTC, datetime
from typing import Any

from app.core.languages import (
    LanguageDefinition,
    ScriptDefinition,
    resolve_language_and_script,
    validate_multilingual_text,
)
from app.providers.base_generation_provider import (
    BaseGenerationProvider,
    GenerationPromptPayload,
    GenerationProviderAuthError,
    GenerationProviderError,
    GenerationProviderInvalidRequestError,
    GenerationProviderModelError,
    GenerationProviderRateLimitError,
    GenerationProviderResponseError,
    GenerationProviderTimeoutError,
    GenerationProviderUnavailableError,
)
from app.schemas.generation import GeneratedLyricsLine, GeneratedLyricsSection
from app.schemas.translation import (
    ELIGIBLE_TRANSLATION_SOURCES,
    LyricsTranslationMetadata,
    LyricsTranslationRequest,
    LyricsTranslationResponse,
    LyricsTranslationStatus,
)
from app.services.timestamp_estimation_service import (
    LyricsTimestampEstimationService,
)

logger = logging.getLogger("cadence.lyrics.translation")

_CODE_FENCE_RE = re.compile(r"^```(?:json)?\s*|\s*```$", flags=re.IGNORECASE)


class LyricsTranslationService:
    """Orchestrates copyright-safe, structure-preserving multilingual translation."""

    def __init__(
        self,
        *,
        provider: BaseGenerationProvider,
        timestamp_service: LyricsTimestampEstimationService | None = None,
        max_output_tokens: int = 2048,
        temperature: float = 0.35,
    ) -> None:
        self._provider = provider
        self._timestamp_service = timestamp_service or LyricsTimestampEstimationService()
        self._max_output_tokens = max_output_tokens
        self._temperature = temperature

    async def translate_lyrics(
        self,
        request: LyricsTranslationRequest,
    ) -> LyricsTranslationResponse:
        """Translate eligible structured lyrics into the requested target language."""
        tgt_lang, tgt_script = resolve_language_and_script(
            request.target_language,
            request.script,
        )
        now = datetime.now(UTC)

        # 1. Enforce copyright & licensing eligibility before calling any AI provider.
        normalized_source = request.lyrics_source.strip().lower()
        if normalized_source not in ELIGIBLE_TRANSLATION_SOURCES:
            return self._failure_response(
                request=request,
                tgt_lang=tgt_lang,
                tgt_script=tgt_script,
                status=LyricsTranslationStatus.INELIGIBLE_SOURCE,
                translated_at=now,
                message=(
                    f"Lyrics from source '{request.lyrics_source}' are not eligible "
                    "for automated translation under copyright and licensing rules."
                ),
            )

        # 2. Honest unavailable state when AI provider credentials are missing.
        if not self._provider.is_configured:
            return self._failure_response(
                request=request,
                tgt_lang=tgt_lang,
                tgt_script=tgt_script,
                status=LyricsTranslationStatus.PROVIDER_UNAVAILABLE,
                translated_at=now,
                message=(
                    f"AI translation provider '{self._provider.provider_name}' "
                    "is not currently configured."
                ),
            )

        # 3. Build centralized structure-preserving translation prompt.
        prompt = self._build_prompt(
            request,
            tgt_lang=tgt_lang,
            tgt_script=tgt_script,
        )

        # 4. Invoke existing AI provider with safe error classification.
        try:
            provider_result = await self._provider.generate(prompt)
        except GenerationProviderRateLimitError as exc:
            retry_note = (
                f" Please retry after {exc.retry_after_seconds} seconds."
                if exc.retry_after_seconds
                else ""
            )
            return self._failure_response(
                request=request,
                tgt_lang=tgt_lang,
                tgt_script=tgt_script,
                status=LyricsTranslationStatus.PROVIDER_RATE_LIMITED,
                translated_at=now,
                message=f"AI translation rate limit exceeded.{retry_note}",
            )
        except (GenerationProviderTimeoutError, GenerationProviderUnavailableError) as exc:
            return self._failure_response(
                request=request,
                tgt_lang=tgt_lang,
                tgt_script=tgt_script,
                status=LyricsTranslationStatus.PROVIDER_UNAVAILABLE,
                translated_at=now,
                message=exc.message,
            )
        except GenerationProviderAuthError:
            logger.error(
                "AI translation provider authentication failed.",
                extra={
                    "extra_fields": {
                        "event": "translation_provider_auth_failed",
                        "provider": self._provider.provider_name,
                    }
                },
            )
            return self._failure_response(
                request=request,
                tgt_lang=tgt_lang,
                tgt_script=tgt_script,
                status=LyricsTranslationStatus.PROVIDER_ERROR,
                translated_at=now,
                message="AI translation provider authentication failed.",
            )
        except (GenerationProviderModelError, GenerationProviderInvalidRequestError) as exc:
            return self._failure_response(
                request=request,
                tgt_lang=tgt_lang,
                tgt_script=tgt_script,
                status=LyricsTranslationStatus.PROVIDER_ERROR,
                translated_at=now,
                message=exc.message,
            )
        except (GenerationProviderResponseError, GenerationProviderError):
            return self._failure_response(
                request=request,
                tgt_lang=tgt_lang,
                tgt_script=tgt_script,
                status=LyricsTranslationStatus.PROVIDER_ERROR,
                translated_at=now,
                message="AI translation provider returned an invalid response.",
            )

        # 5. Parse JSON and verify exact section count, order, and per-section line counts.
        parsed = self._parse_and_validate_alignment(
            raw_text=provider_result.raw_text,
            request=request,
        )
        if parsed is None:
            return self._failure_response(
                request=request,
                tgt_lang=tgt_lang,
                tgt_script=tgt_script,
                status=LyricsTranslationStatus.TRANSLATION_FAILED,
                translated_at=now,
                message=(
                    "Translated lyrics did not preserve the required section and "
                    "line structure. Please try again."
                ),
                structure_preserved=False,
            )

        translated_title, translated_sections = parsed
        rendered_lyrics = self._render_sections(translated_sections)

        # 6. Validate target-language script quality.
        validation = validate_multilingual_text(
            rendered_lyrics,
            language=tgt_lang,
            script=tgt_script,
        )
        if validation.status == "script_mismatch":
            return self._failure_response(
                request=request,
                tgt_lang=tgt_lang,
                tgt_script=tgt_script,
                status=LyricsTranslationStatus.TRANSLATION_FAILED,
                translated_at=now,
                message=validation.warning
                or (
                    f"Translated output did not match requested {tgt_lang.name} "
                    f"({tgt_script.name}) script."
                ),
                validation_status="script_mismatch",
                validation_warning=validation.warning,
            )

        # 7. Stage 10.6: Estimate line-level synchronization timestamps from
        # reliable original timing (never inventing timing when unavailable).
        timing_result = self._timestamp_service.estimate_for_translation(
            source_sections=request.sections,
            translated_sections=translated_sections,
        )
        final_sections = timing_result.sections
        total_lines = sum(len(sec.lines) for sec in final_sections)
        section_titles = [sec.title for sec in final_sections]

        return LyricsTranslationResponse(
            status=LyricsTranslationStatus.TRANSLATED,
            track_id=request.track_id,
            title=translated_title,
            source_language=request.source_language,
            display_language=tgt_lang.code,
            is_translation=True,
            translation_of=request.source_variant_id,
            lyrics_type="translation",
            lyrics_source="ai_translation",
            is_synchronized=timing_result.is_synchronized,
            timing_status=timing_result.timing_status.value,  # type: ignore[arg-type]
            timestamp_provenance=timing_result.timestamp_provenance.value,  # type: ignore[arg-type]
            sections=final_sections,
            lyrics=rendered_lyrics,
            structure=section_titles,
            language=tgt_lang.name,
            native_language_name=tgt_lang.native_name,
            script=tgt_script.name,
            text_direction=tgt_script.direction,
            provider=provider_result.provider,
            model=provider_result.model,
            translated_at=now,
            metadata=LyricsTranslationMetadata(
                section_count=len(final_sections),
                line_count=total_lines,
                timed_line_count=timing_result.timed_line_count,
                structure_preserved=True,
                language_validation_status=validation.status,
                language_validation_warning=validation.warning,
                timestamp_warnings=timing_result.warnings,
            ),
            message="Lyrics translated successfully.",
        )

    def _build_prompt(
        self,
        request: LyricsTranslationRequest,
        *,
        tgt_lang: LanguageDefinition,
        tgt_script: ScriptDefinition,
    ) -> GenerationPromptPayload:
        system_instruction = (
            "You are a professional multilingual lyric translator for Cadence AI Music. "
            "Translate the provided original lyrics accurately into "
            f"{tgt_lang.name} ({tgt_lang.native_name}) using {tgt_script.name} script "
            f"({tgt_script.direction.upper()}). {tgt_lang.writing_guidance} "
            "Translate meaning and emotional tone naturally while maintaining musical phrasing. "
            "STRICT STRUCTURE RULES: "
            "1) Preserve the EXACT same number of sections in the EXACT same order. "
            "2) Preserve each section's section_type and title label. "
            "3) Preserve the EXACT same number of lines inside EVERY section "
            "(1-to-1 line alignment). "
            "4) Never merge lines, never drop repeated choruses, and never invent extra verses. "
            "Return strictly valid JSON with keys: "
            '"title" (optional translated title string) and '
            '"sections" (array of {"section_type": "...", "title": "...", '
            '"lines": [{"text": "..."}]}).'
        )

        source_payload = {
            "source_language": request.source_language,
            "target_language": tgt_lang.code,
            "target_script": tgt_script.name,
            "title": request.title,
            "sections": [
                {
                    "section_type": sec.section_type.value,
                    "title": sec.title,
                    "lines": [{"text": line.text} for line in sec.lines],
                }
                for sec in request.sections
            ],
        }
        user_prompt = (
            "Translate the following structured lyrics JSON into "
            f"{tgt_lang.name} ({tgt_script.name}) preserving exact section and line counts:\n"
            f"{json.dumps(source_payload, ensure_ascii=False)}"
        )

        return GenerationPromptPayload(
            system_instruction=system_instruction,
            user_prompt=user_prompt,
            max_output_tokens=self._max_output_tokens,
            temperature=self._temperature,
        )

    @staticmethod
    def _parse_and_validate_alignment(
        *,
        raw_text: str,
        request: LyricsTranslationRequest,
    ) -> tuple[str | None, list[GeneratedLyricsSection]] | None:
        cleaned = _CODE_FENCE_RE.sub("", raw_text.strip()).strip()
        if not cleaned:
            return None
        try:
            decoded: Any = json.loads(cleaned)
        except ValueError:
            return None
        if not isinstance(decoded, dict):
            return None

        raw_sections = decoded.get("sections")
        if not isinstance(raw_sections, list) or len(raw_sections) != len(request.sections):
            return None

        aligned_sections: list[GeneratedLyricsSection] = []
        for src_sec, raw_sec in zip(request.sections, raw_sections, strict=True):
            if not isinstance(raw_sec, dict):
                return None
            raw_lines = raw_sec.get("lines")
            if not isinstance(raw_lines, list) or len(raw_lines) != len(src_sec.lines):
                return None
            translated_lines: list[GeneratedLyricsLine] = []
            for item in raw_lines:
                if isinstance(item, dict):
                    text = str(item.get("text", "")).strip()
                elif isinstance(item, str):
                    text = item.strip()
                else:
                    text = ""
                if not text:
                    return None
                translated_lines.append(GeneratedLyricsLine(text=text[:400]))

            # Preserve authoritative source section_type and title so repeated
            # choruses and verse labels remain 100% consistent.
            aligned_sections.append(
                GeneratedLyricsSection(
                    section_type=src_sec.section_type,
                    title=src_sec.title,
                    lines=translated_lines,
                )
            )

        raw_title = decoded.get("title")
        final_title = (
            raw_title.strip()[:200]
            if isinstance(raw_title, str) and raw_title.strip()
            else request.title
        )
        return final_title, aligned_sections

    @staticmethod
    def _render_sections(sections: list[GeneratedLyricsSection]) -> str:
        blocks: list[str] = []
        for sec in sections:
            blocks.append("\n".join([f"[{sec.title}]", *(line.text for line in sec.lines)]))
        return "\n\n".join(blocks).strip()

    def _failure_response(
        self,
        *,
        request: LyricsTranslationRequest,
        tgt_lang: LanguageDefinition,
        tgt_script: ScriptDefinition,
        status: LyricsTranslationStatus,
        translated_at: datetime,
        message: str,
        structure_preserved: bool = False,
        validation_status: str | None = None,
        validation_warning: str | None = None,
    ) -> LyricsTranslationResponse:
        return LyricsTranslationResponse(
            status=status,
            track_id=request.track_id,
            title=request.title,
            source_language=request.source_language,
            display_language=tgt_lang.code,
            is_translation=True,
            translation_of=request.source_variant_id,
            lyrics_type="translation",
            lyrics_source="ai_translation",
            sections=[],
            lyrics=None,
            structure=[sec.title for sec in request.sections],
            language=tgt_lang.name,
            native_language_name=tgt_lang.native_name,
            script=tgt_script.name,
            text_direction=tgt_script.direction,
            provider=self._provider.provider_name,
            model=self._provider.model_name or None,
            translated_at=translated_at,
            metadata=LyricsTranslationMetadata(
                section_count=0,
                line_count=0,
                structure_preserved=structure_preserved,
                language_validation_status=validation_status,  # type: ignore[arg-type]
                language_validation_warning=validation_warning,
            ),
            message=message,
        )
