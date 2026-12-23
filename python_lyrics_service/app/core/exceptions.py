"""Typed application exceptions mapped to consistent JSON error responses."""

from __future__ import annotations

from typing import Any


class APIError(Exception):
    """Base HTTP-aware error with machine-readable code and safe message."""

    def __init__(
        self,
        *,
        status_code: int,
        code: str,
        message: str,
        retryable: bool | None = None,
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(message)
        self.status_code = status_code
        self.code = code
        self.message = message
        self.retryable = (
            retryable
            if retryable is not None
            else status_code in {408, 429, 502, 503, 504} or status_code >= 500
        )
        self.details = details


class UnauthorizedError(APIError):
    """Raised when required internal authentication credentials are missing."""

    def __init__(
        self,
        message: str = "Internal API key is required.",
        code: str = "missing_internal_api_key",
    ) -> None:
        super().__init__(
            status_code=401,
            code=code,
            message=message,
            retryable=False,
        )


class ForbiddenError(APIError):
    """Raised when supplied internal authentication credentials are invalid."""

    def __init__(
        self,
        message: str = "Invalid internal API key.",
        code: str = "invalid_internal_api_key",
    ) -> None:
        super().__init__(
            status_code=403,
            code=code,
            message=message,
            retryable=False,
        )


class PayloadTooLargeError(APIError):
    """Raised when a request payload exceeds the configured size limit."""

    def __init__(self, max_bytes: int) -> None:
        super().__init__(
            status_code=413,
            code="payload_too_large",
            message=f"Request payload exceeds the maximum allowed size of {max_bytes} bytes.",
            retryable=False,
        )


class RequestTimeoutError(APIError):
    """Raised when request handling exceeds the configured timeout."""

    def __init__(self) -> None:
        super().__init__(
            status_code=504,
            code="request_timeout",
            message="The request exceeded the service processing timeout.",
            retryable=True,
        )


class ServiceUnavailableError(APIError):
    """Raised when the service cannot fulfill a request due to configuration or state."""

    def __init__(
        self,
        message: str = "Service is temporarily unavailable.",
        code: str = "service_unavailable",
    ) -> None:
        super().__init__(
            status_code=503,
            code=code,
            message=message,
            retryable=True,
        )


class PolicyViolationError(APIError):
    """Raised when a generation request violates copyright or originality safeguards."""

    def __init__(
        self,
        message: str,
        *,
        code: str = "originality_policy_violation",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            status_code=422,
            code=code,
            message=message,
            retryable=False,
            details=details,
        )


class NotImplementedFeatureError(APIError):
    """Raised for future-stage endpoints intentionally unimplemented in Stage 1."""

    def __init__(
        self,
        message: str = "This lyrics capability is not implemented in Stage 1.",
        code: str = "not_implemented",
    ) -> None:
        super().__init__(
            status_code=501,
            code=code,
            message=message,
            retryable=False,
        )
