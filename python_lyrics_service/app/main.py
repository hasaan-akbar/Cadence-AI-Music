"""FastAPI application entrypoint for the Cadence Python Lyrics Service."""

from __future__ import annotations

import logging
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Any

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

from app.api.routes.health import router as health_router
from app.api.routes.internal import router as internal_router
from app.core.config import Settings, get_settings
from app.core.exceptions import APIError
from app.core.logging import configure_logging
from app.core.security import INTERNAL_API_KEY_HEADER
from app.middleware.request_context import REQUEST_ID_HEADER, RequestGuardMiddleware
from app.providers.base_generation_provider import BaseGenerationProvider
from app.providers.base_provider import BaseLyricsProvider
from app.providers.generation_provider_factory import create_generation_provider
from app.providers.provider_factory import create_lyrics_provider
from app.services.lyrics_cache import LyricsCache
from app.utils.http_client import create_external_http_client, create_internal_http_client

logger = logging.getLogger("cadence.lyrics.app")


def _build_error_response(
    *,
    request: Request,
    status_code: int,
    code: str,
    message: str,
    retryable: bool,
    details: dict[str, Any] | None = None,
) -> JSONResponse:
    request_id = getattr(request.state, "request_id", None)
    error_body: dict[str, Any] = {
        "code": code,
        "message": message,
        "request_id": request_id,
        "retryable": retryable,
    }
    if details is not None:
        error_body["details"] = details

    headers = {REQUEST_ID_HEADER: request_id} if request_id else {}
    return JSONResponse(
        status_code=status_code,
        content={"success": False, "error": error_body},
        headers=headers,
    )


def create_app(
    settings: Settings | None = None,
    *,
    lyrics_provider: BaseLyricsProvider | None = None,
    generation_provider: BaseGenerationProvider | None = None,
) -> FastAPI:
    """Create and configure a FastAPI application instance."""
    active_settings = settings or get_settings()
    configure_logging(active_settings.log_level)

    @asynccontextmanager
    async def lifespan(application: FastAPI) -> AsyncIterator[None]:
        application.state.ready = False
        application.state.http_client = create_internal_http_client(active_settings)
        application.state.external_http_client = create_external_http_client(active_settings)
        application.state.lyrics_cache = LyricsCache(
            ttl_seconds=active_settings.lyrics_cache_ttl_seconds,
            max_entries=active_settings.lyrics_cache_max_entries,
        )
        application.state.lyrics_provider = lyrics_provider or create_lyrics_provider(
            active_settings,
            http_client=application.state.external_http_client,
        )
        application.state.generation_provider = generation_provider or create_generation_provider(
            active_settings,
            http_client=application.state.external_http_client,
        )
        application.state.ready = True
        gen_warning = active_settings.generation_config_warning
        logger.info(
            "Python Lyrics Service started.",
            extra={
                "extra_fields": {
                    "event": "service_startup",
                    "service_name": active_settings.service_name,
                    "version": active_settings.service_version,
                    "environment": active_settings.service_env,
                    "lyrics_provider": application.state.lyrics_provider.provider_name,
                    "provider_configured": application.state.lyrics_provider.is_configured,
                    "generation_provider": application.state.generation_provider.provider_name,
                    "generation_model": application.state.generation_provider.model_name,
                    "generation_configured": application.state.generation_provider.is_configured,
                }
            },
        )
        if gen_warning:
            logger.warning(
                "Lyrics generation configuration warning.",
                extra={
                    "extra_fields": {
                        "event": "generation_config_warning",
                        "provider": active_settings.lyrics_generation_provider,
                        "warning": gen_warning,
                    }
                },
            )
        try:
            yield
        finally:
            application.state.ready = False
            application.state.lyrics_cache.clear()
            await application.state.external_http_client.aclose()
            await application.state.http_client.aclose()
            logger.info(
                "Python Lyrics Service stopped.",
                extra={
                    "extra_fields": {
                        "event": "service_shutdown",
                        "service_name": active_settings.service_name,
                    }
                },
            )

    app = FastAPI(
        title=active_settings.service_name,
        version=active_settings.service_version,
        docs_url=None if active_settings.is_production else "/docs",
        redoc_url=None if active_settings.is_production else "/redoc",
        openapi_url=None if active_settings.is_production else "/openapi.json",
        lifespan=lifespan,
    )
    app.state.settings = active_settings
    app.state.ready = False

    app.add_middleware(RequestGuardMiddleware, settings=active_settings)

    if active_settings.parsed_cors_origins:
        app.add_middleware(
            CORSMiddleware,
            allow_origins=active_settings.parsed_cors_origins,
            allow_credentials=False,
            allow_methods=["GET", "POST", "OPTIONS"],
            allow_headers=["Content-Type", INTERNAL_API_KEY_HEADER, REQUEST_ID_HEADER],
        )

    @app.exception_handler(APIError)
    async def handle_api_error(request: Request, exc: APIError) -> JSONResponse:
        return _build_error_response(
            request=request,
            status_code=exc.status_code,
            code=exc.code,
            message=exc.message,
            retryable=exc.retryable,
            details=exc.details,
        )

    @app.exception_handler(RequestValidationError)
    async def handle_validation_error(
        request: Request,
        exc: RequestValidationError,
    ) -> JSONResponse:
        field_errors = [
            {
                "field": ".".join(str(part) for part in err.get("loc", ())),
                "message": err.get("msg", "Invalid value."),
                "type": err.get("type", "value_error"),
            }
            for err in exc.errors()
        ]
        return _build_error_response(
            request=request,
            status_code=422,
            code="validation_error",
            message="Request validation failed.",
            retryable=False,
            details={"fields": field_errors},
        )

    @app.exception_handler(StarletteHTTPException)
    async def handle_http_exception(
        request: Request,
        exc: StarletteHTTPException,
    ) -> JSONResponse:
        status_code_map = {
            404: ("not_found", "The requested resource was not found."),
            405: ("method_not_allowed", "This HTTP method is not allowed."),
        }
        code, safe_message = status_code_map.get(
            exc.status_code,
            ("http_error", "The request could not be processed."),
        )
        return _build_error_response(
            request=request,
            status_code=exc.status_code,
            code=code,
            message=safe_message,
            retryable=exc.status_code >= 500,
        )

    @app.exception_handler(Exception)
    async def handle_unexpected_error(request: Request, exc: Exception) -> JSONResponse:
        logger.exception(
            "Unhandled exception during request processing.",
            extra={
                "extra_fields": {
                    "event": "unhandled_exception",
                    "path": request.url.path,
                    "method": request.method,
                    "request_id": getattr(request.state, "request_id", None),
                    "error_type": type(exc).__name__,
                }
            },
        )
        return _build_error_response(
            request=request,
            status_code=500,
            code="internal_server_error",
            message="An unexpected internal error occurred.",
            retryable=True,
        )

    app.include_router(health_router)
    app.include_router(internal_router)

    return app


app = create_app()
