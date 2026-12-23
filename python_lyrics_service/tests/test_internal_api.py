"""Internal API authentication, validation, guardrails, and error consistency tests."""

from __future__ import annotations

import asyncio

from fastapi.testclient import TestClient
from pydantic import SecretStr

from app.core.config import Settings
from app.core.security import INTERNAL_API_KEY_HEADER
from app.main import create_app


def _valid_lyrics_payload() -> dict[str, object]:
    return {
        "track_id": "track-65f1a2b3",
        "song": {
            "track_id": "track-65f1a2b3",
            "title": "Midnight Resonance",
            "artist": "Cadence Ensemble",
            "album": "Nocturnes",
            "duration_seconds": 214.5,
        },
        "preferred_language": "EN",
    }


def test_internal_status_rejects_missing_api_key(client: TestClient) -> None:
    response = client.get("/internal/v1/status")

    assert response.status_code == 401
    body = response.json()
    assert body["success"] is False
    assert body["error"]["code"] == "missing_internal_api_key"
    assert body["error"]["retryable"] is False
    assert body["error"]["request_id"]
    assert "no-store" in response.headers["cache-control"]


def test_internal_status_rejects_invalid_api_key(client: TestClient) -> None:
    response = client.get(
        "/internal/v1/status",
        headers={INTERNAL_API_KEY_HEADER: "wrong-api-key"},
    )

    assert response.status_code == 403
    body = response.json()
    assert body["success"] is False
    assert body["error"]["code"] == "invalid_internal_api_key"
    assert body["error"]["retryable"] is False
    assert body["error"]["request_id"]


def test_internal_status_accepts_valid_api_key(
    client: TestClient,
    internal_headers: dict[str, str],
) -> None:
    response = client.get("/internal/v1/status", headers=internal_headers)

    assert response.status_code == 200
    body = response.json()
    assert body["success"] is True
    assert body["request_id"] == "req-test-12345"
    assert body["data"]["authenticated"] is True
    assert body["data"]["stage"] == "phase_5_stage_5_roman_urdu_transliteration"
    assert "lyrics_retrieval" in body["data"]["capabilities"]
    assert "ai_lyrics_generation" in body["data"]["capabilities"]
    assert "multilingual_lyrics" in body["data"]["capabilities"]
    assert "roman_urdu_transliteration" in body["data"]["capabilities"]


def test_internal_auth_returns_503_when_server_key_unconfigured() -> None:
    settings = Settings(
        _env_file=None,
        service_env="development",
        internal_api_key=SecretStr(""),
    )
    app = create_app(settings=settings)

    with TestClient(app) as unconfigured_client:
        response = unconfigured_client.get(
            "/internal/v1/status",
            headers={INTERNAL_API_KEY_HEADER: "any-key"},
        )

    assert response.status_code == 503
    body = response.json()
    assert body["success"] is False
    assert body["error"]["code"] == "internal_auth_unconfigured"
    assert body["error"]["retryable"] is True


def test_lyrics_validate_endpoint_returns_foundation_response(
    client: TestClient,
    internal_headers: dict[str, str],
) -> None:
    response = client.post(
        "/internal/v1/lyrics/validate",
        headers=internal_headers,
        json=_valid_lyrics_payload(),
    )

    assert response.status_code == 200
    body = response.json()
    assert body["success"] is True
    data = body["data"]
    assert data["track_id"] == "track-65f1a2b3"
    assert data["lyrics_text"] is None
    assert data["status"] == "pending"
    assert data["metadata"]["source"] == "none"
    assert data["metadata"]["language"]["code"] == "en"


def test_lyrics_request_endpoint_returns_authorized_lyrics(
    client: TestClient,
    internal_headers: dict[str, str],
) -> None:
    response = client.post(
        "/internal/v1/lyrics",
        headers=internal_headers,
        json=_valid_lyrics_payload(),
    )

    assert response.status_code == 200
    body = response.json()
    assert body["success"] is True
    assert body["request_id"] == "req-test-12345"
    assert body["data"]["status"] == "found"
    assert "Under the quiet stars" in body["data"]["lyrics_text"]
    assert body["data"]["match"]["status"] == "matched"
    assert body["data"]["license"]["allows_full_lyrics"] is True


def test_lyrics_request_validation_returns_consistent_422_envelope(
    client: TestClient,
    internal_headers: dict[str, str],
) -> None:
    invalid_payload = {
        "track_id": "",
        "song": {
            "track_id": "t1",
            "title": "Valid Title",
            "artist": "Valid Artist",
            "duration_seconds": -5,
            "unexpected_field": "forbidden",
        },
    }

    response = client.post(
        "/internal/v1/lyrics/validate",
        headers=internal_headers,
        json=invalid_payload,
    )

    assert response.status_code == 422
    body = response.json()
    assert body["success"] is False
    assert body["error"]["code"] == "validation_error"
    assert body["error"]["retryable"] is False
    assert body["error"]["request_id"] == "req-test-12345"
    assert len(body["error"]["details"]["fields"]) >= 2


def test_payload_size_limit_returns_413(
    client: TestClient,
    internal_headers: dict[str, str],
) -> None:
    # test_settings sets max_request_body_bytes=4096
    oversized_payload = _valid_lyrics_payload()
    oversized_payload["song"] = {
        "track_id": "track-big",
        "title": "A" * 5000,
        "artist": "Artist",
    }

    response = client.post(
        "/internal/v1/lyrics/validate",
        headers=internal_headers,
        json=oversized_payload,
    )

    assert response.status_code == 413
    body = response.json()
    assert body["success"] is False
    assert body["error"]["code"] == "payload_too_large"
    assert body["error"]["retryable"] is False


def test_not_found_and_method_not_allowed_use_consistent_error_envelope(
    client: TestClient,
) -> None:
    not_found = client.get("/nonexistent")
    assert not_found.status_code == 404
    assert not_found.json()["success"] is False
    assert not_found.json()["error"]["code"] == "not_found"

    method_not_allowed = client.post("/health")
    assert method_not_allowed.status_code == 405
    assert method_not_allowed.json()["success"] is False
    assert method_not_allowed.json()["error"]["code"] == "method_not_allowed"


def test_timeout_middleware_returns_504(test_settings: Settings) -> None:
    fast_timeout_settings = test_settings.model_copy(update={"request_timeout": 0.05})
    app = create_app(settings=fast_timeout_settings)

    @app.get("/_test/slow")
    async def slow_route() -> dict[str, str]:
        await asyncio.sleep(0.3)
        return {"status": "too_late"}

    with TestClient(app) as timeout_client:
        response = timeout_client.get("/_test/slow")

    assert response.status_code == 504
    body = response.json()
    assert body["success"] is False
    assert body["error"]["code"] == "request_timeout"
    assert body["error"]["retryable"] is True


def test_unhandled_exception_returns_safe_500_without_leaking_details(
    test_settings: Settings,
) -> None:
    app = create_app(settings=test_settings)

    @app.get("/_test/boom")
    async def boom_route() -> dict[str, str]:
        raise RuntimeError("sensitive internal database detail")

    with TestClient(app, raise_server_exceptions=False) as err_client:
        response = err_client.get("/_test/boom")

    assert response.status_code == 500
    body = response.json()
    assert body["success"] is False
    assert body["error"]["code"] == "internal_server_error"
    assert body["error"]["retryable"] is True
    assert "sensitive internal database detail" not in response.text
