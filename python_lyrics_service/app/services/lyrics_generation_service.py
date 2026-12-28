"""AI original lyrics generation engine (Phase 5, Stage 3).

Responsibilities:
- Enforce copyright and originality input safeguards before calling any AI model.
- Build structured songwriting prompts honoring theme, genre, mood, structure,
  length, and descriptive style guidelines.
- Invoke the configured AI provider asynchronously with timeout and token limits.
- Validate and normalize generated song sections and enforce output limits.
- Return structured LyricsGenerationResponse payloads without exposing internal
  prompts, hidden reasoning, or provider credentials.
"""

from __future__ import annotations

import json
import logging
import re
from datetime import UTC, datetime
from typing import Any

from app.core.exceptions import PolicyViolationError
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
from app.schemas.generation import (
    LyricsGenerationMetadata,
    LyricsGenerationRequest,
    LyricsGenerationResponse,
    LyricsGenerationStatus,
    LyricsLength,
)

logger = logging.getLogger("cadence.lyrics.generation")

_MAX_OUTPUT_CHARS = 8000
_SECTION_HEADER_RE = re.compile(r"^\[([^\[\]\n]{1,48})\]\s*$")
_CODE_FENCE_RE = re.compile(r"^```(?:json)?\s*|\s*```$", flags=re.IGNORECASE)

# Input policy patterns blocking requests to reproduce/continue copyrighted songs
# or imitate specific living artists/songwriters.
_COPYRIGHT_REPRODUCTION_PATTERNS: tuple[re.Pattern[str], ...] = (
    re.compile(
        r"\b(?:continue|finish|complete|extend)\s+(?:the\s+)?(?:lyrics|song|chorus|verse)\b",
        flags=re.IGNORECASE,
    ),
    re.compile(
        r"\b(?:reproduce|copy|transcribe|give\s+me|recite|quote)\s+(?:the\s+)?"
        r"(?:exact\s+|full\s+|original\s+)?lyrics\b",
        flags=re.IGNORECASE,
    ),
    re.compile(
        r"\b(?:rewrite|paraphrase|reword|recreate)\s+(?:the\s+)?(?:lyrics|song)\s+(?:of|for|to)\b",
        flags=re.IGNORECASE,
    ),
    re.compile(
        r"\bcopyrighted\s+lyrics\b",
        flags=re.IGNORECASE,
    ),
)

_ARTIST_IMITATION_PATTERNS: tuple[re.Pattern[str], ...] = (
    re.compile(
        r"\b(?:in\s+the\s+style\s+of|like\s+the\s+artist|sound\s+like|write\s+like|"
        r"imitate|impersonate|mimic|as\s+if\s+written\s+by|ghostwrite\s+for)\s+"
        r"([A-Z][A-Za-z0-9'.&-]+(?:\s+[A-Z][A-Za-z0-9'.&-]+){0,3})",
    ),
    re.compile(
        r"\b(?:in\s+the\s+style\s+of|sound\s+like|write\s+like|imitate|mimic)\s+"
        r"(?:taylor\s+swift|drake|the\s+weeknd|adele|beyonce|beyoncé|ed\s+sheeran|"
        r"billie\s+eilish|kendrick\s+lamar|eminem|ariana\s+grande|bruno\s+mars|"
        r"olivia\s+rodrigo|dua\s+lipa|post\s+malone|bad\s+bunny|justin\s+bieber|"
        r"coldplay|lana\s+del\s+rey|sabrina\s+carpenter|sza|travis\s+scott)\b",
        flags=re.IGNORECASE,
    ),
)

_LENGTH_GUIDANCE: dict[LyricsLength, tuple[str, int]] = {
    LyricsLength.SHORT: ("concise (roughly 80-140 words, 2-4 lines per section)", 512),
    LyricsLength.MEDIUM: ("balanced (roughly 150-260 words, 4-6 lines per section)", 1024),
    LyricsLength.LONG: ("full-length (roughly 270-420 words, 6-8 lines per section)", 1536),
}


def check_originality_policy(request: LyricsGenerationRequest) -> None:
    """Validate that the request asks for original lyrics rather than copyrighted copies
    or living-artist imitation. Raises :class:`PolicyViolationError` when violated.
    """
    fields_to_check = [
        ("theme", request.theme or ""),
        ("song_title", request.song_title or ""),
        ("style_description", request.style_description or ""),
        ("creative_instructions", request.creative_instructions or ""),
    ]

    for field_name, text in fields_to_check:
        if not text:
            continue
        for pattern in _COPYRIGHT_REPRODUCTION_PATTERNS:
            if pattern.search(text):
                raise PolicyViolationError(
                    message=(
                        "Cannot reproduce, continue, or paraphrase existing copyrighted song "
                        "lyrics. Provide an original theme and creative direction instead."
                    ),
                    code="copyright_policy_violation",
                    details={"field": field_name, "policy": "original_lyrics_only"},
                )
        for pattern in _ARTIST_IMITATION_PATTERNS:
            if pattern.search(text):
                raise PolicyViolationError(
                    message=(
                        "Cannot generate lyrics imitating a specific artist or songwriter. "
                        "Use general descriptive style characteristics instead "
                        "(for example, 'emotional pop songwriting' or 'dreamy acoustic mood')."
                    ),
                    code="artist_imitation_policy_violation",
                    details={"field": field_name, "policy": "no_artist_imitation"},
                )


class LyricsGenerationService:
    """Orchestrates validated prompt construction, AI invocation, and output normalization."""

    def __init__(
        self,
        *,
        provider: BaseGenerationProvider,
        max_output_tokens: int = 1024,
        temperature: float = 0.85,
    ) -> None:
        self._provider = provider
        self._max_output_tokens = max_output_tokens
        self._temperature = temperature

    async def generate_lyrics(
        self,
        request: LyricsGenerationRequest,
    ) -> LyricsGenerationResponse:
        """Generate original structured lyrics in the requested language and script."""
        # 1. Enforce copyright and artist-imitation policy before any provider call.
        check_originality_policy(request)

        lang_def, script_def = resolve_language_and_script(request.language, request.script)
        now = datetime.now(UTC)

        # 2. Return honest unavailable state when AI provider credentials are missing.
        if not self._provider.is_configured:
            required_key_env = (
                "GROQ_API_KEY"
                if self._provider.provider_name == "groq"
                else "LYRICS_GENERATION_API_KEY"
            )
            return self._failure_response(
                request=request,
                lang_def=lang_def,
                script_def=script_def,
                status=LyricsGenerationStatus.PROVIDER_UNAVAILABLE,
                generated_at=now,
                message=(
                    f"AI lyrics generation provider '{self._provider.provider_name}' "
                    f"is not currently configured. Configure {required_key_env} "
                    "on the Python service to enable generation."
                ),
            )

        # 3. Build language-aware structured prompt honoring user creative preferences.
        prompt = self._build_prompt(request, lang_def=lang_def, script_def=script_def)

        # 4. Call configured AI provider asynchronously with safe error handling.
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
                lang_def=lang_def,
                script_def=script_def,
                status=LyricsGenerationStatus.PROVIDER_RATE_LIMITED,
                generated_at=now,
                message=f"AI lyrics generation rate limit exceeded.{retry_note}",
            )
        except (GenerationProviderTimeoutError, GenerationProviderUnavailableError) as exc:
            return self._failure_response(
                request=request,
                lang_def=lang_def,
                script_def=script_def,
                status=LyricsGenerationStatus.PROVIDER_UNAVAILABLE,
                generated_at=now,
                message=exc.message,
            )
        except GenerationProviderAuthError:
            logger.error(
                "AI generation provider authentication failed.",
                extra={
                    "extra_fields": {
                        "event": "generation_provider_auth_failed",
                        "provider": self._provider.provider_name,
                    }
                },
            )
            return self._failure_response(
                request=request,
                lang_def=lang_def,
                script_def=script_def,
                status=LyricsGenerationStatus.PROVIDER_ERROR,
                generated_at=now,
                message="AI lyrics generation provider authentication failed.",
            )
        except GenerationProviderModelError as exc:
            return self._failure_response(
                request=request,
                lang_def=lang_def,
                script_def=script_def,
                status=LyricsGenerationStatus.PROVIDER_ERROR,
                generated_at=now,
                message=exc.message,
            )
        except GenerationProviderInvalidRequestError as exc:
            return self._failure_response(
                request=request,
                lang_def=lang_def,
                script_def=script_def,
                status=LyricsGenerationStatus.PROVIDER_ERROR,
                generated_at=now,
                message=exc.message,
            )
        except (GenerationProviderResponseError, GenerationProviderError):
            return self._failure_response(
                request=request,
                lang_def=lang_def,
                script_def=script_def,
                status=LyricsGenerationStatus.PROVIDER_ERROR,
                generated_at=now,
                message="AI lyrics generation provider returned an invalid response.",
            )

        # 5. Parse, validate Unicode/script, and normalize generated output.
        parsed = self._parse_and_validate_output(
            raw_text=provider_result.raw_text,
            request=request,
        )
        if parsed is None:
            return self._failure_response(
                request=request,
                lang_def=lang_def,
                script_def=script_def,
                status=LyricsGenerationStatus.GENERATION_FAILED,
                generated_at=now,
                message="The AI model returned empty or unusable lyrics output.",
            )

        title, normalized_lyrics, sections = parsed
        validation = validate_multilingual_text(
            normalized_lyrics,
            language=lang_def,
            script=script_def,
        )
        if validation.status == "script_mismatch":
            return self._failure_response(
                request=request,
                lang_def=lang_def,
                script_def=script_def,
                status=LyricsGenerationStatus.GENERATION_FAILED,
                generated_at=now,
                message=validation.warning
                or f"Generated output did not match requested {lang_def.name} ({script_def.name}).",
                validation_status="script_mismatch",
                validation_warning=validation.warning,
            )

        word_count = len(re.findall(r"\S+", normalized_lyrics))

        return LyricsGenerationResponse(
            status=LyricsGenerationStatus.GENERATED,
            title=title,
            lyrics=normalized_lyrics,
            genre=request.genre.value,
            mood=request.mood.value,
            language_code=lang_def.code,
            language=lang_def.name,
            native_language_name=lang_def.native_name,
            script=script_def.name,
            text_direction=script_def.direction,
            structure=sections,
            provider=provider_result.provider,
            model=provider_result.model,
            generated_at=now,
            metadata=LyricsGenerationMetadata(
                length=request.length,
                section_count=len(sections),
                word_count=word_count,
                policy_check_passed=True,
                language_validation_status=validation.status,
                language_validation_warning=validation.warning,
            ),
            message="Original lyrics generated successfully.",
        )

    def _build_prompt(
        self,
        request: LyricsGenerationRequest,
        *,
        lang_def: LanguageDefinition,
        script_def: ScriptDefinition,
    ) -> GenerationPromptPayload:
        length_desc, recommended_tokens = _LENGTH_GUIDANCE[request.length]
        token_budget = min(self._max_output_tokens, recommended_tokens)

        system_instruction = (
            "You are an original multilingual songwriter assisting Cadence AI Music users. "
            "Write 100% original song lyrics based solely on the user's creative theme, "
            "genre, mood, language, script, and structure. Never transcribe, reproduce, "
            "reconstruct, continue, or paraphrase existing copyrighted songs, and never "
            "imitate any specific living artist. "
            f"Write ALL lyrical lines exclusively in {lang_def.name} ({lang_def.native_name}) "
            f"using {script_def.name} script. {lang_def.writing_guidance} "
            "Maintain consistent language throughout every section, avoid unintended English "
            "words in non-English lyrics, and preserve natural grammar, rhythm, and diacritics. "
            "Return strictly valid JSON with keys: "
            '"title" (string in the requested language), '
            '"lyrics" (string with [Section] headers on their own lines), '
            'and "structure" (array of section header strings without brackets).'
        )

        sections_formatted = ", ".join(request.structure)
        user_lines = [
            f"Theme: {request.theme or 'Original expressive songwriting'}",
            f"Genre: {request.genre.value}",
            f"Mood: {request.mood.value}",
            f"Language: {lang_def.name} ({lang_def.code} / {lang_def.native_name})",
            f"Writing Script: {script_def.name} ({script_def.direction.upper()})",
            f"Target Length: {request.length.value} — {length_desc}",
            f"Requested Structure: {sections_formatted}",
        ]
        if request.song_title:
            user_lines.append(f"Preferred Song Title: {request.song_title}")
        if request.style_description:
            user_lines.append(f"Descriptive Style: {request.style_description}")
        if request.creative_instructions:
            user_lines.append(f"Additional Creative Notes: {request.creative_instructions}")
        if request.track_context is not None:
            ctx = request.track_context
            user_lines.append(
                "Automatic Track Context (use ONLY for high-level musical mood, pacing, "
                "and original thematic inspiration — NEVER reproduce copyrighted lyrics):"
            )
            if ctx.title:
                user_lines.append(f"- Track Title Context: {ctx.title}")
            if ctx.album:
                user_lines.append(f"- Album Context: {ctx.album}")
            if ctx.genre:
                user_lines.append(f"- Metadata Genre: {ctx.genre}")
            if ctx.duration_seconds is not None:
                user_lines.append(f"- Track Duration: {round(ctx.duration_seconds)} seconds")
            if ctx.tempo_bpm is not None:
                user_lines.append(f"- Estimated Tempo: {round(ctx.tempo_bpm)} BPM")
            if ctx.energy is not None:
                user_lines.append(f"- Energy Profile: {ctx.energy:.2f} (0.0 mellow to 1.0 intense)")
            if ctx.mood_hint:
                user_lines.append(f"- Mood Hint: {ctx.mood_hint}")
            if ctx.release_year is not None:
                user_lines.append(f"- Release Era: {ctx.release_year}")
            if ctx.audio_features:
                safe_features = ", ".join(
                    f"{k}={v}" for k, v in list(ctx.audio_features.items())[:8] if v is not None
                )
                if safe_features:
                    user_lines.append(f"- Audio Characteristics: {safe_features}")

        return GenerationPromptPayload(
            system_instruction=system_instruction,
            user_prompt="\n".join(user_lines),
            max_output_tokens=token_budget,
            temperature=self._temperature,
        )

    def _parse_and_validate_output(
        self,
        *,
        raw_text: str,
        request: LyricsGenerationRequest,
    ) -> tuple[str, str, list[str]] | None:
        cleaned_raw = _CODE_FENCE_RE.sub("", raw_text.strip()).strip()
        if not cleaned_raw:
            return None

        title = request.song_title or ""
        lyrics_text = ""
        parsed_structure: list[str] = []

        try:
            decoded: Any = json.loads(cleaned_raw)
        except ValueError:
            decoded = None

        if isinstance(decoded, dict):
            raw_title = decoded.get("title")
            if isinstance(raw_title, str) and raw_title.strip():
                title = raw_title.strip()[:120]
            raw_lyrics = decoded.get("lyrics")
            if isinstance(raw_lyrics, str):
                lyrics_text = raw_lyrics.strip()
            raw_structure = decoded.get("structure")
            if isinstance(raw_structure, list):
                parsed_structure = [
                    str(item).strip().strip("[]")
                    for item in raw_structure
                    if isinstance(item, str) and item.strip()
                ]
        elif "[" in cleaned_raw and "]" in cleaned_raw:
            # Safe fallback when a model emits plain sectioned lyrics directly.
            lyrics_text = cleaned_raw

        if not lyrics_text:
            return None

        normalized_lyrics = self._normalize_lyrics_text(lyrics_text)
        if not normalized_lyrics or len(normalized_lyrics) < 20:
            return None

        if len(normalized_lyrics) > _MAX_OUTPUT_CHARS:
            normalized_lyrics = normalized_lyrics[:_MAX_OUTPUT_CHARS].rstrip()

        extracted_sections = self._extract_sections(normalized_lyrics)
        final_sections = extracted_sections or parsed_structure or list(request.structure)
        final_title = title.strip() or self._fallback_title(request.theme or "")

        return final_title, normalized_lyrics, final_sections

    @staticmethod
    def _normalize_lyrics_text(raw: str) -> str:
        lines = [
            line.rstrip() for line in raw.replace("\r\n", "\n").replace("\r", "\n").split("\n")
        ]
        normalized: list[str] = []
        blank_run = 0
        for line in lines:
            stripped = line.strip()
            if not stripped:
                blank_run += 1
                if blank_run <= 1 and normalized:
                    normalized.append("")
                continue
            blank_run = 0
            header_match = _SECTION_HEADER_RE.match(stripped)
            if header_match:
                if normalized and normalized[-1] != "":
                    normalized.append("")
                normalized.append(f"[{header_match.group(1).strip()}]")
            else:
                normalized.append(stripped)
        return "\n".join(normalized).strip()

    @staticmethod
    def _extract_sections(lyrics: str) -> list[str]:
        sections: list[str] = []
        for line in lyrics.split("\n"):
            match = _SECTION_HEADER_RE.match(line.strip())
            if match:
                sections.append(match.group(1).strip())
        return sections

    @staticmethod
    def _fallback_title(theme: str) -> str:
        words = re.findall(r"[A-Za-z0-9']+", theme)[:5]
        return " ".join(words).title() if words else "Untitled Original"

    def _failure_response(
        self,
        *,
        request: LyricsGenerationRequest,
        lang_def: LanguageDefinition,
        script_def: ScriptDefinition,
        status: LyricsGenerationStatus,
        generated_at: datetime,
        message: str,
        validation_status: str | None = None,
        validation_warning: str | None = None,
    ) -> LyricsGenerationResponse:
        return LyricsGenerationResponse(
            status=status,
            title=request.song_title,
            lyrics=None,
            genre=request.genre.value,
            mood=request.mood.value,
            language_code=lang_def.code,
            language=lang_def.name,
            native_language_name=lang_def.native_name,
            script=script_def.name,
            text_direction=script_def.direction,
            structure=list(request.structure),
            provider=self._provider.provider_name,
            model=self._provider.model_name or None,
            generated_at=generated_at,
            metadata=LyricsGenerationMetadata(
                length=request.length,
                section_count=0,
                word_count=0,
                policy_check_passed=True,
                language_validation_status=validation_status,  # type: ignore[arg-type]
                language_validation_warning=validation_warning,
            ),
            message=message,
        )
