"""Lyrics identification and retrieval orchestration service (Phase 5, Stage 2).

Workflow:
1. Validate and normalize supplied song metadata (preserving originals).
2. Reject incomplete metadata before calling external providers.
3. Check the in-memory TTL cache / deduplicate concurrent in-flight lookups.
4. Query the configured official lyrics provider.
5. Score and match candidates using exact IDs + weighted metadata similarity.
6. Enforce provider licensing and content restrictions.
7. Return a structured LyricsResponse with granular status and match metadata.
"""

from __future__ import annotations

import logging
from datetime import UTC, datetime

from app.core.languages import (
    SUPPORTED_LANGUAGES,
    resolve_language_and_script,
    validate_multilingual_text,
)
from app.providers.base_provider import (
    BaseLyricsProvider,
    ProviderAuthError,
    ProviderCandidate,
    ProviderError,
    ProviderRateLimitError,
    ProviderResponseError,
    ProviderTimeoutError,
    ProviderUnavailableError,
)
from app.schemas.lyrics import (
    LanguageMetadata,
    LyricsContentAccess,
    LyricsLicenseInfo,
    LyricsMatchResult,
    LyricsMetadata,
    LyricsRequest,
    LyricsResponse,
    LyricsSource,
    LyricsStatus,
    MatchStatus,
)
from app.services.lyrics_cache import LyricsCache
from app.services.metadata_normalizer import NormalizedSongMetadata, normalize_song_metadata
from app.services.song_matcher import SongMatcher

logger = logging.getLogger("cadence.lyrics.service")


class LyricsService:
    """Orchestrates song identification, provider lookup, matching, and licensing."""

    def __init__(
        self,
        *,
        provider: BaseLyricsProvider,
        matcher: SongMatcher | None = None,
        cache: LyricsCache | None = None,
    ) -> None:
        self._provider = provider
        self._matcher = matcher or SongMatcher()
        self._cache = cache or LyricsCache()

    async def validate_contract(self, payload: LyricsRequest) -> LyricsResponse:
        """Validate and normalize metadata without calling any external lyrics provider."""
        normalized = normalize_song_metadata(payload.song)
        language = _build_language_metadata(
            payload.preferred_language or normalized.language,
            payload.preferred_script,
        )

        if not normalized.has_sufficient_identification:
            return LyricsResponse(
                track_id=payload.track_id,
                song=payload.song,
                lyrics_text=None,
                synced_lyrics=None,
                metadata=LyricsMetadata(
                    source=LyricsSource.NONE,
                    status=LyricsStatus.INSUFFICIENT_METADATA,
                    language=language,
                    updated_at=datetime.now(UTC),
                ),
                match=LyricsMatchResult(
                    status=MatchStatus.SKIPPED,
                    rejection_reason=(
                        "At least a meaningful song title and artist (or an ISRC) "
                        "are required for lyrics identification."
                    ),
                    available_metadata={
                        "normalized_title": normalized.normalized_title,
                        "normalized_primary_artist": normalized.normalized_primary_artist,
                    },
                ),
                license=LyricsLicenseInfo(),
                status=LyricsStatus.INSUFFICIENT_METADATA,
                message="Insufficient song metadata to perform lyrics identification.",
            )

        return LyricsResponse(
            track_id=payload.track_id,
            song=payload.song,
            lyrics_text=None,
            synced_lyrics=None,
            metadata=LyricsMetadata(
                source=LyricsSource.NONE,
                status=LyricsStatus.PENDING,
                language=language,
                updated_at=datetime.now(UTC),
            ),
            match=LyricsMatchResult(
                status=MatchStatus.SKIPPED,
                available_metadata={
                    "query_title": normalized.query_title,
                    "query_artist": normalized.query_artist,
                    "query_album": normalized.query_album,
                    "normalized_title": normalized.normalized_title,
                    "normalized_primary_artist": normalized.normalized_primary_artist,
                    "normalized_artists": list(normalized.normalized_artists),
                    "provider": self._provider.provider_name,
                    "provider_configured": self._provider.is_configured,
                    "preferred_language": payload.preferred_language,
                    "preferred_script": payload.preferred_script,
                },
            ),
            license=LyricsLicenseInfo(),
            status=LyricsStatus.PENDING,
            message="Metadata validated and ready for lyrics identification.",
        )

    async def request_lyrics(self, payload: LyricsRequest) -> LyricsResponse:
        """Identify the requested song and retrieve permitted lyrics."""
        normalized = normalize_song_metadata(payload.song)
        language = _build_language_metadata(
            payload.preferred_language or normalized.language,
            payload.preferred_script,
        )

        if not normalized.has_sufficient_identification:
            return LyricsResponse(
                track_id=payload.track_id,
                song=payload.song,
                lyrics_text=None,
                synced_lyrics=None,
                metadata=LyricsMetadata(
                    source=LyricsSource.NONE,
                    status=LyricsStatus.INSUFFICIENT_METADATA,
                    language=language,
                    updated_at=datetime.now(UTC),
                ),
                match=LyricsMatchResult(
                    status=MatchStatus.SKIPPED,
                    rejection_reason=(
                        "Both a meaningful song title and artist name (or an ISRC) "
                        "are required to identify lyrics reliably."
                    ),
                ),
                license=LyricsLicenseInfo(),
                status=LyricsStatus.INSUFFICIENT_METADATA,
                message="Song metadata is incomplete; provide both title and artist.",
            )

        if not self._provider.is_configured:
            return self._build_failure_response(
                payload=payload,
                status=LyricsStatus.PROVIDER_UNAVAILABLE,
                language=language,
                message=(
                    f"Lyrics provider '{self._provider.provider_name}' is not currently "
                    "configured or available."
                ),
            )

        lang_scope = (
            f"{payload.preferred_language or 'any'}:{payload.preferred_script or 'default'}"
        )
        cache_key = f"{self._provider.provider_name}:{lang_scope}:{normalized.cache_key}"

        async def _compute() -> LyricsResponse:
            return await self._retrieve_from_provider(
                payload=payload,
                normalized=normalized,
                language=language,
            )

        response = await self._cache.get_or_compute(cache_key, _compute)
        # Preserve caller's track_id and original song display metadata on cache hits.
        if response.track_id != payload.track_id or response.song != payload.song:
            response = response.model_copy(
                update={"track_id": payload.track_id, "song": payload.song}
            )
        return response

    async def _retrieve_from_provider(
        self,
        *,
        payload: LyricsRequest,
        normalized: NormalizedSongMetadata,
        language: LanguageMetadata | None,
    ) -> LyricsResponse:
        try:
            candidates = await self._provider.search(normalized)
        except ProviderRateLimitError as exc:
            logger.warning(
                "Lyrics provider rate limit hit.",
                extra={
                    "extra_fields": {
                        "event": "lyrics_provider_rate_limited",
                        "provider": exc.provider,
                        "retry_after_seconds": exc.retry_after_seconds,
                    }
                },
            )
            retry_note = (
                f" Retry after {exc.retry_after_seconds} seconds."
                if exc.retry_after_seconds
                else ""
            )
            return self._build_failure_response(
                payload=payload,
                status=LyricsStatus.PROVIDER_RATE_LIMITED,
                language=language,
                message=f"Lyrics provider rate limit exceeded.{retry_note}",
            )
        except ProviderTimeoutError as exc:
            return self._build_failure_response(
                payload=payload,
                status=LyricsStatus.PROVIDER_UNAVAILABLE,
                language=language,
                message=exc.message,
            )
        except ProviderUnavailableError as exc:
            return self._build_failure_response(
                payload=payload,
                status=LyricsStatus.PROVIDER_UNAVAILABLE,
                language=language,
                message=exc.message,
            )
        except ProviderAuthError as exc:
            logger.error(
                "Lyrics provider authentication failed.",
                extra={
                    "extra_fields": {
                        "event": "lyrics_provider_auth_failed",
                        "provider": exc.provider,
                    }
                },
            )
            return self._build_failure_response(
                payload=payload,
                status=LyricsStatus.PROVIDER_ERROR,
                language=language,
                message="Lyrics provider authentication failed.",
            )
        except (ProviderResponseError, ProviderError) as exc:
            logger.warning(
                "Lyrics provider returned an invalid response.",
                extra={
                    "extra_fields": {
                        "event": "lyrics_provider_error",
                        "provider": exc.provider,
                    }
                },
            )
            return self._build_failure_response(
                payload=payload,
                status=LyricsStatus.PROVIDER_ERROR,
                language=language,
                message="Lyrics provider returned an unexpected error.",
            )

        candidates_for_matching = _prefer_language_candidates(
            candidates,
            preferred_language=payload.preferred_language,
            preferred_script=payload.preferred_script,
        )
        evaluation = self._matcher.evaluate(normalized, candidates_for_matching)

        if evaluation.result.status == MatchStatus.AMBIGUOUS:
            return LyricsResponse(
                track_id=payload.track_id,
                song=payload.song,
                lyrics_text=None,
                synced_lyrics=None,
                metadata=LyricsMetadata(
                    source=self._provider.source_enum,
                    status=LyricsStatus.AMBIGUOUS_MATCH,
                    language=language,
                    updated_at=datetime.now(UTC),
                ),
                match=evaluation.result,
                license=LyricsLicenseInfo(),
                status=LyricsStatus.AMBIGUOUS_MATCH,
                message=evaluation.result.rejection_reason
                or "Multiple possible songs matched; cannot return lyrics reliably.",
            )

        if evaluation.selected is None:
            return LyricsResponse(
                track_id=payload.track_id,
                song=payload.song,
                lyrics_text=None,
                synced_lyrics=None,
                metadata=LyricsMetadata(
                    source=self._provider.source_enum,
                    status=LyricsStatus.NOT_FOUND,
                    language=language,
                    updated_at=datetime.now(UTC),
                ),
                match=evaluation.result,
                license=LyricsLicenseInfo(),
                status=LyricsStatus.NOT_FOUND,
                message=evaluation.result.rejection_reason
                or "No reliable lyrics match was found for this song.",
            )

        selected = evaluation.selected
        license_info = selected.to_license_info()

        # Post-retrieval language & script verification when user explicitly requested a language.
        if payload.preferred_language is not None:
            mismatch_reason = _check_candidate_language_mismatch(
                selected,
                preferred_language=payload.preferred_language,
                preferred_script=payload.preferred_script,
            )
            if mismatch_reason is not None:
                return LyricsResponse(
                    track_id=payload.track_id,
                    song=payload.song,
                    lyrics_text=None,
                    synced_lyrics=None,
                    metadata=LyricsMetadata(
                        source=selected.source,
                        status=LyricsStatus.LANGUAGE_MISMATCH,
                        language=_build_language_metadata(selected.language, None),
                        updated_at=datetime.now(UTC),
                    ),
                    match=evaluation.result.model_copy(
                        update={"rejection_reason": mismatch_reason}
                    ),
                    license=license_info,
                    status=LyricsStatus.LANGUAGE_MISMATCH,
                    message=mismatch_reason,
                )

        resolved_lang = _build_language_metadata(
            selected.language or (language.code if language else None),
            payload.preferred_script if payload.preferred_language else None,
        )

        # Enforce licensing and content restrictions strictly.
        if selected.content_access == LyricsContentAccess.RESTRICTED:
            return LyricsResponse(
                track_id=payload.track_id,
                song=payload.song,
                lyrics_text=None,
                synced_lyrics=None,
                metadata=LyricsMetadata(
                    source=selected.source,
                    status=LyricsStatus.NOT_LICENCED,
                    language=resolved_lang,
                    updated_at=datetime.now(UTC),
                ),
                match=evaluation.result,
                license=license_info,
                status=LyricsStatus.NOT_LICENCED,
                message=(
                    "This song was identified, but full lyrics cannot be displayed "
                    "under the provider's copyright and licensing restrictions."
                ),
            )

        if selected.is_instrumental:
            return LyricsResponse(
                track_id=payload.track_id,
                song=payload.song,
                lyrics_text=None,
                synced_lyrics=None,
                metadata=LyricsMetadata(
                    source=selected.source,
                    status=LyricsStatus.NOT_FOUND,
                    language=resolved_lang,
                    is_instrumental=True,
                    updated_at=datetime.now(UTC),
                ),
                match=evaluation.result,
                license=license_info,
                status=LyricsStatus.NOT_FOUND,
                message="This track is marked as instrumental and has no lyrics.",
            )

        if (
            selected.content_access == LyricsContentAccess.METADATA_ONLY
            or not selected.has_lyrics_content
        ):
            return LyricsResponse(
                track_id=payload.track_id,
                song=payload.song,
                lyrics_text=None,
                synced_lyrics=None,
                metadata=LyricsMetadata(
                    source=selected.source,
                    status=LyricsStatus.NOT_FOUND,
                    language=resolved_lang,
                    updated_at=datetime.now(UTC),
                ),
                match=evaluation.result,
                license=license_info,
                status=LyricsStatus.NOT_FOUND,
                message="Track metadata matched, but no lyrics text is available.",
            )

        if (
            selected.content_access == LyricsContentAccess.SNIPPET
            and not selected.allows_full_lyrics
        ):
            return LyricsResponse(
                track_id=payload.track_id,
                song=payload.song,
                lyrics_text=selected.plain_lyrics,
                synced_lyrics=None,
                metadata=LyricsMetadata(
                    source=selected.source,
                    status=LyricsStatus.NOT_LICENCED,
                    language=resolved_lang,
                    is_synced=False,
                    updated_at=datetime.now(UTC),
                ),
                match=evaluation.result,
                license=license_info,
                status=LyricsStatus.NOT_LICENCED,
                message=(
                    "Full lyrics are not licensed under the current provider tier; "
                    "returning permitted preview snippet and attribution only."
                ),
            )

        return LyricsResponse(
            track_id=payload.track_id,
            song=payload.song,
            lyrics_text=selected.plain_lyrics,
            synced_lyrics=selected.synced_lyrics,
            metadata=LyricsMetadata(
                source=selected.source,
                status=LyricsStatus.FOUND,
                language=resolved_lang,
                is_synced=bool(selected.synced_lyrics),
                is_instrumental=False,
                updated_at=datetime.now(UTC),
            ),
            match=evaluation.result,
            license=license_info,
            status=LyricsStatus.FOUND,
            message="Lyrics identified and retrieved successfully.",
        )

    def _build_failure_response(
        self,
        *,
        payload: LyricsRequest,
        status: LyricsStatus,
        language: LanguageMetadata | None,
        message: str,
    ) -> LyricsResponse:
        return LyricsResponse(
            track_id=payload.track_id,
            song=payload.song,
            lyrics_text=None,
            synced_lyrics=None,
            metadata=LyricsMetadata(
                source=self._provider.source_enum,
                status=status,
                language=language,
                updated_at=datetime.now(UTC),
            ),
            match=LyricsMatchResult(
                provider=self._provider.provider_name,
                status=MatchStatus.NO_CANDIDATES,
                rejection_reason=message,
            ),
            license=LyricsLicenseInfo(),
            status=status,
            message=message,
        )


def _build_language_metadata(
    code: str | None,
    script: str | None,
) -> LanguageMetadata | None:
    if not code or not code.strip():
        return None
    cleaned = code.strip().lower()
    if cleaned in SUPPORTED_LANGUAGES:
        lang_def, script_def = resolve_language_and_script(cleaned, script)
        return LanguageMetadata(
            code=lang_def.code,
            name=lang_def.name,
            native_name=lang_def.native_name,
            script=script_def.name,
            direction=script_def.direction,
        )
    return LanguageMetadata(code=cleaned)


def _prefer_language_candidates(
    candidates: list[ProviderCandidate],
    *,
    preferred_language: str | None,
    preferred_script: str | None,
) -> list[ProviderCandidate]:
    """When a language is requested, prefer candidates whose metadata/script aligns."""
    if not preferred_language or len(candidates) <= 1:
        return candidates
    matching = [
        cand
        for cand in candidates
        if _check_candidate_language_mismatch(
            cand,
            preferred_language=preferred_language,
            preferred_script=preferred_script,
        )
        is None
    ]
    return matching if matching else candidates


def _check_candidate_language_mismatch(
    candidate: ProviderCandidate,
    *,
    preferred_language: str,
    preferred_script: str | None,
) -> str | None:
    """Return a clear mismatch reason if candidate contradicts the requested language/script."""
    lang_def, script_def = resolve_language_and_script(preferred_language, preferred_script)

    # 1. Explicit provider language metadata takes precedence when available.
    if candidate.language:
        cand_code = candidate.language.strip().lower().split("-")[0]
        if cand_code and cand_code != lang_def.code:
            return (
                f"Matched song lyrics are in '{candidate.language}', which does not match "
                f"the requested language '{lang_def.name}' ({lang_def.code})."
            )

    # 2. Check distinct-script mismatch on retrieved lyrics text when available.
    sample_text = candidate.plain_lyrics or candidate.synced_lyrics
    if sample_text:
        validation = validate_multilingual_text(
            sample_text,
            language=lang_def,
            script=script_def,
        )
        if validation.status == "script_mismatch":
            return (
                f"Retrieved lyrics do not match the requested {lang_def.name} "
                f"({script_def.name}) script."
            )

    return None
