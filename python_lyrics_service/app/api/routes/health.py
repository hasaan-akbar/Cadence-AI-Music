"""Health, liveness, and readiness monitoring endpoints."""

from __future__ import annotations

from fastapi import APIRouter, Depends, Request, Response, status

from app.core.config import Settings
from app.core.security import get_app_settings
from app.schemas.common import (
    HealthStatusData,
    LivenessStatusData,
    ProviderReadinessInfo,
    ReadinessCheckResult,
    ReadinessStatusData,
    SuccessResponse,
)

router = APIRouter(tags=["health"])


@router.get(
    "/healthz",
    summary="Render / platform lightweight health check",
)
async def get_healthz(
    request: Request,
    response: Response,
) -> dict[str, str]:
    """Lightweight unauthenticated health check for Render and container probes.

    Returns ``200 OK`` with ``{"status": "ok"}`` once application lifespan
    startup has completed, or ``503 Service Unavailable`` while starting.
    Never exposes API keys, configuration, or internal infrastructure details.
    """
    if not bool(getattr(request.app.state, "ready", False)):
        response.status_code = status.HTTP_503_SERVICE_UNAVAILABLE
        return {"status": "starting"}
    return {"status": "ok"}


@router.get(
    "/health",
    response_model=SuccessResponse[HealthStatusData],
    summary="Service health metadata",
)
async def get_health(
    request: Request,
    settings: Settings = Depends(get_app_settings),
) -> SuccessResponse[HealthStatusData]:
    """Return service identity, status, version, and active environment."""
    return SuccessResponse(
        data=HealthStatusData(
            service_name=settings.service_name,
            status="healthy",
            version=settings.service_version,
            environment=settings.service_env,
        ),
        request_id=getattr(request.state, "request_id", None),
    )


@router.get(
    "/health/live",
    response_model=SuccessResponse[LivenessStatusData],
    summary="Process liveness probe",
)
async def get_liveness(
    request: Request,
    settings: Settings = Depends(get_app_settings),
) -> SuccessResponse[LivenessStatusData]:
    """Lightweight liveness check confirming the Python process is responsive."""
    return SuccessResponse(
        data=LivenessStatusData(
            service_name=settings.service_name,
            status="alive",
            version=settings.service_version,
            environment=settings.service_env,
        ),
        request_id=getattr(request.state, "request_id", None),
    )


@router.get(
    "/health/ready",
    response_model=SuccessResponse[ReadinessStatusData],
    summary="Service readiness probe",
)
async def get_readiness(
    request: Request,
    response: Response,
    settings: Settings = Depends(get_app_settings),
) -> SuccessResponse[ReadinessStatusData]:
    """Verify local runtime readiness without fabricating external dependency health.

    Reports ``200 OK`` only when application startup has completed and internal
    authentication is configured; otherwise returns ``503 Service Unavailable``.
    """
    lifecycle_ready = bool(getattr(request.app.state, "ready", False))
    auth_configured = settings.has_internal_api_key
    is_ready = lifecycle_ready and auth_configured

    if not is_ready:
        response.status_code = status.HTTP_503_SERVICE_UNAVAILABLE

    checks = ReadinessCheckResult(
        configuration="ok",
        lifecycle="ready" if lifecycle_ready else "starting",
        internal_auth="configured" if auth_configured else "unconfigured",
    )

    lyrics_provider = getattr(request.app.state, "lyrics_provider", None)
    gen_provider = getattr(request.app.state, "generation_provider", None)

    def _provider_info(provider_obj: object | None, configured_name: str) -> ProviderReadinessInfo:
        if provider_obj is None:
            return ProviderReadinessInfo(
                provider=configured_name,
                configured=False,
                status="disabled" if configured_name == "none" else "unconfigured",
            )
        name = str(getattr(provider_obj, "provider_name", configured_name))
        configured = bool(getattr(provider_obj, "is_configured", False))
        circuit_open = bool(getattr(provider_obj, "is_circuit_open", False))
        if name == "none":
            provider_status = "disabled"
        elif not configured:
            provider_status = "unconfigured"
        elif circuit_open:
            provider_status = "degraded"
        else:
            provider_status = "available"
        return ProviderReadinessInfo(
            provider=name,
            configured=configured,
            status=provider_status,  # type: ignore[arg-type]
        )

    providers = {
        "lyrics_retrieval": _provider_info(lyrics_provider, settings.lyrics_provider),
        "ai_generation": _provider_info(gen_provider, settings.lyrics_generation_provider),
    }

    return SuccessResponse(
        data=ReadinessStatusData(
            service_name=settings.service_name,
            status="ready" if is_ready else "not_ready",
            version=settings.service_version,
            environment=settings.service_env,
            checks=checks,
            providers=providers,
        ),
        request_id=getattr(request.state, "request_id", None),
    )
