"""Internal API key authentication for Dart Shelf Backend <-> Python Service.

User authentication and JWT verification remain exclusively in the existing
Dart Shelf backend. This module authenticates trusted internal service calls
using a shared secret passed in ``X-Internal-API-Key``.
"""

from __future__ import annotations

import hmac
import logging

from fastapi import Depends, Header, Request

from app.core.config import Settings
from app.core.exceptions import ForbiddenError, ServiceUnavailableError, UnauthorizedError

INTERNAL_API_KEY_HEADER = "X-Internal-API-Key"

logger = logging.getLogger("cadence.lyrics.security")


def get_app_settings(request: Request) -> Settings:
    """Resolve the active Settings instance attached to the FastAPI app."""
    return request.app.state.settings


async def verify_internal_api_key(
    request: Request,
    x_internal_api_key: str | None = Header(default=None, alias=INTERNAL_API_KEY_HEADER),
    settings: Settings = Depends(get_app_settings),
) -> None:
    """Validate the internal API key header using constant-time comparison."""
    request_id = getattr(request.state, "request_id", None)
    expected_key = settings.internal_api_key.get_secret_value().strip()

    if not expected_key:
        logger.error(
            "Rejected internal request because INTERNAL_API_KEY is not configured.",
            extra={
                "extra_fields": {
                    "event": "internal_auth_misconfigured",
                    "path": request.url.path,
                    "request_id": request_id,
                }
            },
        )
        raise ServiceUnavailableError(
            message="Internal authentication is not configured on this service.",
            code="internal_auth_unconfigured",
        )

    if x_internal_api_key is None or not x_internal_api_key.strip():
        logger.warning(
            "Rejected internal request with missing API key.",
            extra={
                "extra_fields": {
                    "event": "internal_auth_missing",
                    "path": request.url.path,
                    "method": request.method,
                    "request_id": request_id,
                }
            },
        )
        raise UnauthorizedError()

    provided_key = x_internal_api_key.strip()
    if not hmac.compare_digest(provided_key.encode("utf-8"), expected_key.encode("utf-8")):
        logger.warning(
            "Rejected internal request with invalid API key.",
            extra={
                "extra_fields": {
                    "event": "internal_auth_invalid",
                    "path": request.url.path,
                    "method": request.method,
                    "request_id": request_id,
                }
            },
        )
        raise ForbiddenError()
