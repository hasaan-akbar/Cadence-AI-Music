"""Orchestration service for deterministic Urdu ↔ Roman Urdu transliteration."""

from __future__ import annotations

from app.core.exceptions import APIError
from app.schemas.transliteration import TransliterationRequest, TransliterationResponse
from app.services.transliteration.base import BaseTransliterator
from app.services.transliteration.normalization import is_valid_unicode_text
from app.services.transliteration.urdu_transliterator import CadenceUrduTransliterator


class TransliterationService:
    """Validates and executes script transliteration on a copy of the source text."""

    def __init__(self, *, engine: BaseTransliterator | None = None) -> None:
        self._engine = engine or CadenceUrduTransliterator()

    async def transliterate(
        self,
        request: TransliterationRequest,
    ) -> TransliterationResponse:
        if not is_valid_unicode_text(request.text):
            raise APIError(
                status_code=422,
                code="invalid_unicode_input",
                message="Input text contains invalid Unicode surrogates or NUL characters.",
                retryable=False,
            )

        if not self._engine.supports(
            source_language=request.source_language,
            source_script=request.source_script,
            target_script=request.target_script,
        ):
            raise APIError(
                status_code=422,
                code="unsupported_transliteration_pair",
                message=(
                    f"Transliteration from '{request.source_script}' to "
                    f"'{request.target_script}' is not supported for language "
                    f"'{request.source_language}'."
                ),
                retryable=False,
            )

        output = self._engine.transliterate(
            request.text,
            source_script=request.source_script,
            target_script=request.target_script,
            romanization=request.romanization,
        )

        source_dir = "rtl" if output.source_script == "Urdu" else "ltr"
        target_dir = "rtl" if output.target_script == "Urdu" else "ltr"

        return TransliterationResponse(
            original_text=output.original_text,
            transliterated_text=output.transliterated_text,
            source_language="ur",
            source_script=output.source_script,
            target_script=output.target_script,
            source_direction=source_dir,
            target_direction=target_dir,
            romanization=output.romanization,
            status=output.status,
            confidence=output.confidence,
            warnings=list(output.warnings),
            engine=output.engine,
        )
