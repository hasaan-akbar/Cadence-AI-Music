"""Request context, size limiting, timeout enforcement, and security headers."""

from __future__ import annotations

import asyncio
import logging
import time
import uuid
from collections.abc import Awaitable, Callable

from fastapi import Request, Response
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware

from app.core.config import Settings
from app.core.exceptions import PayloadTooLargeError, RequestTimeoutError

logger = logging.getLogger("cadence.lyrics.http")

REQUEST_ID_HEADER = "X-Request-ID"
_MAX_REQUEST_ID_LENGTH = 64


def _resolve_request_id(request: Request) -> str:
    raw = request.headers.get(REQUEST_ID_HEADER, "").strip()
    if raw and len(raw) <= _MAX_REQUEST_ID_LENGTH and raw.isascii():
        return raw
    return uuid.uuid4().hex


def _error_json_response(
    *,
    status_code: int,
    code: str,
    message: str,
    request_id: str,
    retryable: bool,
) -> JSONResponse:
    return JSONResponse(
        status_code=status_code,
        content={
            "success": False,
            "error": {
                "code": code,
                "message": message,
                "request_id": request_id,
                "retryable": retryable,
            },
        },
        headers={REQUEST_ID_HEADER: request_id},
    )


class RequestGuardMiddleware(BaseHTTPMiddleware):
    """Enforces request IDs, max body size, timeout, security headers, and safe logging."""

    def __init__(self, app: object, *, settings: Settings) -> None:
        super().__init__(app)  # type: ignore[arg-type]
        self._settings = settings

    async def dispatch(
        self,
        request: Request,
        call_next: Callable[[Request], Awaitable[Response]],
    ) -> Response:
        request_id = _resolve_request_id(request)
        request.state.request_id = request_id
        started = time.perf_counter()

        # 1. Fast-reject oversized requests advertised via Content-Length.
        content_length_header = request.headers.get("content-length")
        if content_length_header is not None:
            try:
                content_length = int(content_length_header)
            except ValueError:
                return _error_json_response(
                    status_code=400,
                    code="invalid_content_length",
                    message="Invalid Content-Length header.",
                    request_id=request_id,
                    retryable=False,
                )
            if content_length > self._settings.max_request_body_bytes:
                err = PayloadTooLargeError(self._settings.max_request_body_bytes)
                response = _error_json_response(
                    status_code=err.status_code,
                    code=err.code,
                    message=err.message,
                    request_id=request_id,
                    retryable=err.retryable,
                )
                return self._apply_security_headers(request, response, request_id)

        # 2. Enforce actual body byte limit even when Transfer-Encoding: chunked is used.
        if request.method in {"POST", "PUT", "PATCH"}:
            body = await request.body()
            if len(body) > self._settings.max_request_body_bytes:
                err = PayloadTooLargeError(self._settings.max_request_body_bytes)
                response = _error_json_response(
                    status_code=err.status_code,
                    code=err.code,
                    message=err.message,
                    request_id=request_id,
                    retryable=err.retryable,
                )
                return self._apply_security_headers(request, response, request_id)

        # 3. Execute downstream handler with route-aware configurable timeout.
        effective_timeout = (
            self._settings.effective_generation_request_timeout
            if request.url.path.rstrip("/")
            in {"/internal/v1/lyrics/generate", "/internal/v1/lyrics/translate"}
            else self._settings.request_timeout
        )
        try:
            response = await asyncio.wait_for(
                call_next(request),
                timeout=effective_timeout,
            )
        except TimeoutError:
            timeout_err = RequestTimeoutError()
            logger.warning(
                "Request timed out.",
                extra={
                    "extra_fields": {
                        "event": "request_timeout",
                        "method": request.method,
                        "path": request.url.path,
                        "request_id": request_id,
                        "timeout_seconds": effective_timeout,
                    }
                },
            )
            response = _error_json_response(
                status_code=timeout_err.status_code,
                code=timeout_err.code,
                message=timeout_err.message,
                request_id=request_id,
                retryable=timeout_err.retryable,
            )

        response = self._apply_security_headers(request, response, request_id)

        duration_ms = round((time.perf_counter() - started) * 1000, 2)
        logger.info(
            "HTTP request completed.",
            extra={
                "extra_fields": {
                    "event": "http_request",
                    "method": request.method,
                    "path": request.url.path,
                    "status_code": response.status_code,
                    "duration_ms": duration_ms,
                    "request_id": request_id,
                }
            },
        )
        return response

    def _apply_security_headers(
        self,
        request: Request,
        response: Response,
        request_id: str,
    ) -> Response:
        response.headers[REQUEST_ID_HEADER] = request_id
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Frame-Options"] = "DENY"
        response.headers["Referrer-Policy"] = "no-referrer"
        response.headers["X-DNS-Prefetch-Control"] = "off"

        if request.url.path.startswith("/internal"):
            response.headers["Cache-Control"] = "no-store, no-cache, must-revalidate"
            response.headers["Pragma"] = "no-cache"

        if self._settings.is_production:
            response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"

        return response
