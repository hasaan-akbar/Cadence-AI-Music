"""Shared API response envelopes and operational schemas."""

from __future__ import annotations

from typing import Any, Generic, Literal, TypeVar

from pydantic import BaseModel, ConfigDict, Field

T = TypeVar("T")


class SuccessResponse(BaseModel, Generic[T]):
    """Standard JSON success envelope aligned with the Dart Shelf backend."""

    success: Literal[True] = True
    data: T
    request_id: str | None = None


class ErrorDetail(BaseModel):
    """Structured error body that avoids leaking internal implementation details."""

    code: str = Field(..., min_length=1)
    message: str = Field(..., min_length=1)
    request_id: str | None = None
    retryable: bool = False
    details: dict[str, Any] | None = None


class ErrorResponse(BaseModel):
    """Standard JSON error envelope aligned with the Dart Shelf backend."""

    success: Literal[False] = False
    error: ErrorDetail


class HealthStatusData(BaseModel):
    """Payload returned by ``GET /health``."""

    model_config = ConfigDict(extra="forbid")

    service_name: str
    status: Literal["healthy"] = "healthy"
    version: str
    environment: str


class LivenessStatusData(BaseModel):
    """Payload returned by ``GET /health/live``."""

    model_config = ConfigDict(extra="forbid")

    service_name: str
    status: Literal["alive"] = "alive"
    version: str
    environment: str


class ReadinessCheckResult(BaseModel):
    """Individual local readiness check without fabricating external dependency status."""

    model_config = ConfigDict(extra="forbid")

    configuration: Literal["ok"] = "ok"
    lifecycle: Literal["ready", "starting"]
    internal_auth: Literal["configured", "unconfigured"]


class ProviderReadinessInfo(BaseModel):
    """Sanitized availability status for an independent service provider."""

    model_config = ConfigDict(extra="forbid")

    provider: str
    configured: bool
    status: Literal["available", "unconfigured", "disabled", "degraded"]


class ReadinessStatusData(BaseModel):
    """Payload returned by ``GET /health/ready``."""

    model_config = ConfigDict(extra="forbid")

    service_name: str
    status: Literal["ready", "not_ready"]
    version: str
    environment: str
    checks: ReadinessCheckResult
    providers: dict[str, ProviderReadinessInfo] = Field(default_factory=dict)


class InternalStatusData(BaseModel):
    """Payload returned by ``GET /internal/v1/status`` after internal auth succeeds."""

    model_config = ConfigDict(extra="forbid")

    service_name: str
    version: str
    environment: str
    stage: str = "phase_5_stage_1_foundation"
    authenticated: Literal[True] = True
    capabilities: list[str] = Field(default_factory=list)
