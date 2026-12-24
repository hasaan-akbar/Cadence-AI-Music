"""Service startup and health/liveness/readiness endpoint tests."""

from __future__ import annotations

from fastapi.testclient import TestClient
from pydantic import SecretStr

from app.core.config import Settings
from app.main import create_app


def test_service_startup_and_shutdown_lifecycle(test_settings: Settings) -> None:
    app = create_app(settings=test_settings)
    assert app.state.ready is False

    with TestClient(app) as client:
        assert app.state.ready is True
        assert app.state.http_client is not None
        response = client.get("/health/live")
        assert response.status_code == 200

    assert app.state.ready is False


def test_health_endpoint_returns_service_metadata(client: TestClient) -> None:
    response = client.get("/health")

    assert response.status_code == 200
    body = response.json()
    assert body["success"] is True
    assert body["data"] == {
        "service_name": "cadence-python-lyrics-service",
        "status": "healthy",
        "version": "0.5.0",
        "environment": "test",
    }
    assert body["request_id"]
    assert response.headers["x-request-id"] == body["request_id"]
    assert response.headers["x-content-type-options"] == "nosniff"
    assert response.headers["x-frame-options"] == "DENY"


def test_liveness_endpoint_reports_alive(client: TestClient) -> None:
    response = client.get("/health/live")

    assert response.status_code == 200
    body = response.json()
    assert body["success"] is True
    assert body["data"]["status"] == "alive"
    assert body["data"]["service_name"] == "cadence-python-lyrics-service"


def test_readiness_endpoint_reports_ready_when_configured(client: TestClient) -> None:
    response = client.get("/health/ready")

    assert response.status_code == 200
    body = response.json()
    assert body["success"] is True
    assert body["data"]["status"] == "ready"
    assert body["data"]["checks"] == {
        "configuration": "ok",
        "lifecycle": "ready",
        "internal_auth": "configured",
    }


def test_readiness_endpoint_returns_503_when_internal_key_missing() -> None:
    unconfigured_settings = Settings(
        _env_file=None,
        service_env="development",
        internal_api_key=SecretStr(""),
    )
    app = create_app(settings=unconfigured_settings)

    with TestClient(app) as unconfigured_client:
        response = unconfigured_client.get("/health/ready")

    assert response.status_code == 503
    body = response.json()
    assert body["success"] is True
    assert body["data"]["status"] == "not_ready"
    assert body["data"]["checks"]["internal_auth"] == "unconfigured"


def test_healthz_endpoint_returns_200_without_auth_or_secrets(client: TestClient) -> None:
    response = client.get("/healthz")

    assert response.status_code == 200
    assert response.json() == {"status": "ok"}
    assert "x-request-id" in response.headers
    assert response.headers["x-content-type-options"] == "nosniff"


def test_production_disables_public_openapi_docs() -> None:
    prod_settings = Settings(
        _env_file=None,
        service_env="production",
        internal_api_key=SecretStr("k9X2mQ7vP4nL8wR1tY6bC3fH5jD0sA2eG4uW8yZ1"),
        dart_backend_url="https://api.cadence.example.com",
    )
    app = create_app(settings=prod_settings)

    with TestClient(app) as prod_client:
        docs_res = prod_client.get("/docs")
        openapi_res = prod_client.get("/openapi.json")
        health_res = prod_client.get("/health")
        healthz_res = prod_client.get("/healthz")

    assert docs_res.status_code == 404
    assert openapi_res.status_code == 404
    assert health_res.status_code == 200
    assert healthz_res.status_code == 200
    assert healthz_res.json() == {"status": "ok"}
    assert "strict-transport-security" in health_res.headers
