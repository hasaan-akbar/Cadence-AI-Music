"""Authenticated internal API routes for Dart Shelf backend integration.

All routes in this router require a valid ``X-Internal-API-Key`` header.
Public client traffic from Flutter must never call this service directly;
end-user authentication, JWT verification, authorization, and MongoDB access
remain strictly inside the existing Dart Shelf backend.
"""

from __future__ import annotations

from fastapi import APIRouter, Depends, Request

from app.core.config import Settings
from app.core.languages import list_supported_languages
from app.core.security import get_app_settings, verify_internal_api_key
from app.providers.generation_provider_factory import create_generation_provider
from app.providers.provider_factory import create_lyrics_provider
from app.schemas.common import InternalStatusData, SuccessResponse
from app.schemas.generation import LyricsGenerationRequest, LyricsGenerationResponse
from app.schemas.lyrics import LyricsRequest, LyricsResponse
from app.schemas.translation import LyricsTranslationRequest, LyricsTranslationResponse
from app.schemas.transliteration import TransliterationRequest, TransliterationResponse
from app.services.lyrics_cache import LyricsCache
from app.services.lyrics_generation_service import LyricsGenerationService
from app.services.lyrics_service import LyricsService
from app.services.lyrics_translation_service import LyricsTranslationService
from app.services.song_matcher import SongMatcher
from app.services.transliteration.service import TransliterationService

router = APIRouter(
    prefix="/internal/v1",
    tags=["internal"],
    dependencies=[Depends(verify_internal_api_key)],
)


def get_lyrics_service(
    request: Request,
    settings: Settings = Depends(get_app_settings),
) -> LyricsService:
    """Resolve the active LyricsService wired to app state provider and cache."""
    provider = getattr(request.app.state, "lyrics_provider", None)
    if provider is None:
        provider = create_lyrics_provider(settings)
    cache = getattr(request.app.state, "lyrics_cache", None)
    if cache is None:
        cache = LyricsCache(
            ttl_seconds=settings.lyrics_cache_ttl_seconds,
            max_entries=settings.lyrics_cache_max_entries,
        )
    matcher = SongMatcher(confidence_threshold=settings.lyrics_match_confidence_threshold)
    return LyricsService(provider=provider, matcher=matcher, cache=cache)


def get_lyrics_generation_service(
    request: Request,
    settings: Settings = Depends(get_app_settings),
) -> LyricsGenerationService:
    """Resolve the active Stage 3 LyricsGenerationService wired to app state."""
    provider = getattr(request.app.state, "generation_provider", None)
    if provider is None:
        provider = create_generation_provider(settings)
    return LyricsGenerationService(
        provider=provider,
        max_output_tokens=settings.lyrics_generation_max_output_tokens,
        temperature=settings.lyrics_generation_temperature,
    )


def get_lyrics_translation_service(
    request: Request,
    settings: Settings = Depends(get_app_settings),
) -> LyricsTranslationService:
    """Resolve the active Stage 10.5 LyricsTranslationService wired to app state."""
    provider = getattr(request.app.state, "generation_provider", None)
    if provider is None:
        provider = create_generation_provider(settings)
    return LyricsTranslationService(
        provider=provider,
        max_output_tokens=max(settings.lyrics_generation_max_output_tokens, 2048),
    )


def get_transliteration_service() -> TransliterationService:
    """Resolve the deterministic Stage 5 TransliterationService."""
    return TransliterationService()


@router.get(
    "/status",
    response_model=SuccessResponse[InternalStatusData],
    summary="Authenticated internal connectivity check",
)
async def get_internal_status(
    request: Request,
    settings: Settings = Depends(get_app_settings),
) -> SuccessResponse[InternalStatusData]:
    """Confirm internal API key authentication and active Stage 2 capabilities."""
    return SuccessResponse(
        data=InternalStatusData(
            service_name=settings.service_name,
            version=settings.service_version,
            environment=settings.service_env,
            stage="phase_5_stage_5_roman_urdu_transliteration",
            authenticated=True,
            capabilities=[
                "metadata_normalization",
                "song_matching",
                "lyrics_retrieval",
                "ai_lyrics_generation",
                "multilingual_lyrics",
                "roman_urdu_transliteration",
            ],
        ),
        request_id=getattr(request.state, "request_id", None),
    )


@router.get(
    "/languages",
    response_model=SuccessResponse[list[dict[str, object]]],
    summary="List authoritative supported languages, scripts, and text directions",
)
async def get_supported_languages(
    request: Request,
) -> SuccessResponse[list[dict[str, object]]]:
    """Return the centralized Stage 4 language and script registry."""
    return SuccessResponse(
        data=list_supported_languages(),
        request_id=getattr(request.state, "request_id", None),
    )


@router.post(
    "/lyrics/validate",
    response_model=SuccessResponse[LyricsResponse],
    summary="Validate and normalize lyrics request metadata without external lookup",
)
async def validate_lyrics_contract(
    payload: LyricsRequest,
    request: Request,
    service: LyricsService = Depends(get_lyrics_service),
) -> SuccessResponse[LyricsResponse]:
    """Validate incoming lyrics metadata and return normalized preview without provider calls."""
    result = await service.validate_contract(payload)
    return SuccessResponse(
        data=result,
        request_id=getattr(request.state, "request_id", None),
    )


@router.post(
    "/lyrics",
    response_model=SuccessResponse[LyricsResponse],
    summary="Identify song and retrieve permitted lyrics",
)
async def request_lyrics(
    payload: LyricsRequest,
    request: Request,
    service: LyricsService = Depends(get_lyrics_service),
) -> SuccessResponse[LyricsResponse]:
    """Identify the requested song and return matched lyrics with licensing metadata."""
    result = await service.request_lyrics(payload)
    return SuccessResponse(
        data=result,
        request_id=getattr(request.state, "request_id", None),
    )


@router.post(
    "/lyrics/generate",
    response_model=SuccessResponse[LyricsGenerationResponse],
    summary="Generate original AI song lyrics from creative preferences",
)
async def generate_lyrics(
    payload: LyricsGenerationRequest,
    request: Request,
    service: LyricsGenerationService = Depends(get_lyrics_generation_service),
) -> SuccessResponse[LyricsGenerationResponse]:
    """Generate original structured song lyrics while enforcing copyright safeguards."""
    result = await service.generate_lyrics(payload)
    return SuccessResponse(
        data=result,
        request_id=getattr(request.state, "request_id", None),
    )


@router.post(
    "/lyrics/translate",
    response_model=SuccessResponse[LyricsTranslationResponse],
    summary="Translate eligible structured lyrics into another supported language",
)
async def translate_lyrics(
    payload: LyricsTranslationRequest,
    request: Request,
    service: LyricsTranslationService = Depends(get_lyrics_translation_service),
) -> SuccessResponse[LyricsTranslationResponse]:
    """Translate eligible original/user lyrics while preserving section and line structure."""
    result = await service.translate_lyrics(payload)
    return SuccessResponse(
        data=result,
        request_id=getattr(request.state, "request_id", None),
    )


@router.post(
    "/lyrics/transliterate",
    response_model=SuccessResponse[TransliterationResponse],
    summary="Transliterate Urdu lyrics between Urdu script and Roman Urdu",
)
async def transliterate_lyrics(
    payload: TransliterationRequest,
    request: Request,
    service: TransliterationService = Depends(get_transliteration_service),
) -> SuccessResponse[TransliterationResponse]:
    """Transliterate a copy of Urdu lyrics between Urdu script and Roman Urdu."""
    result = await service.transliterate(payload)
    return SuccessResponse(
        data=result,
        request_id=getattr(request.state, "request_id", None),
    )
