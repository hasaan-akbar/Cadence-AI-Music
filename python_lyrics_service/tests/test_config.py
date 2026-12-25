"""Configuration and environment validation tests."""

from __future__ import annotations

import pytest
from pydantic import SecretStr, ValidationError

from app.core.config import Settings
from app.core.logging import sanitize_log_data


def test_development_defaults_load_without_secrets() -> None:
    settings = Settings(_env_file=None)

    assert settings.service_name == "cadence-python-lyrics-service"
    assert settings.service_env == "development"
    assert settings.service_port == 8001
    assert settings.request_timeout == 35.0
    assert (
        settings.effective_generation_request_timeout
        >= settings.lyrics_generation_timeout_seconds
    )
    assert settings.log_level == "INFO"
    assert settings.is_development is True
    assert settings.is_production is False


def test_production_requires_strong_internal_api_key() -> None:
    with pytest.raises(ValidationError, match="INTERNAL_API_KEY"):
        Settings(
            _env_file=None,
            service_env="production",
            internal_api_key=SecretStr("short-key"),
            dart_backend_url="https://api.cadence.example.com",
        )


def test_production_rejects_placeholder_api_key() -> None:
    with pytest.raises(ValidationError, match="placeholder"):
        Settings(
            _env_file=None,
            service_env="production",
            internal_api_key=SecretStr("replace-with-a-strong-random-internal-api-key-32"),
            dart_backend_url="https://api.cadence.example.com",
        )


def test_production_requires_https_non_local_dart_backend_url() -> None:
    strong_key = SecretStr("a" * 48)

    with pytest.raises(ValidationError, match="https://"):
        Settings(
            _env_file=None,
            service_env="production",
            internal_api_key=strong_key,
            dart_backend_url="http://api.cadence.example.com",
        )

    with pytest.raises(ValidationError, match="localhost"):
        Settings(
            _env_file=None,
            service_env="production",
            internal_api_key=strong_key,
            dart_backend_url="https://localhost:8080",
        )


def test_production_rejects_wildcard_cors_origin() -> None:
    with pytest.raises(ValidationError, match="Wildcard CORS"):
        Settings(
            _env_file=None,
            service_env="production",
            internal_api_key=SecretStr("z" * 48),
            dart_backend_url="https://api.cadence.example.com",
            cors_allowed_origins="*",
        )


def test_production_accepts_valid_configuration() -> None:
    secret_value = "k9X2mQ7vP4nL8wR1tY6bC3fH5jD0sA2eG4uW8yZ1"
    settings = Settings(
        _env_file=None,
        service_env="production",
        internal_api_key=SecretStr(secret_value),
        dart_backend_url="https://api.cadence.example.com/",
        request_timeout=20.0,
        log_level="warning",
    )

    assert settings.is_production is True
    assert settings.dart_backend_url == "https://api.cadence.example.com"
    assert settings.log_level == "WARNING"
    # SecretStr must never expose the raw secret in string representations.
    assert secret_value not in repr(settings)
    assert secret_value not in str(settings.internal_api_key)


def test_invalid_port_timeout_and_url_fail_validation() -> None:
    with pytest.raises(ValidationError):
        Settings(_env_file=None, service_port=70000)

    with pytest.raises(ValidationError):
        Settings(_env_file=None, request_timeout=0)

    with pytest.raises(ValidationError):
        Settings(_env_file=None, dart_backend_url="ftp://invalid.example.com")


def test_log_sanitization_redacts_sensitive_fields() -> None:
    sanitized = sanitize_log_data(
        {
            "event": "auth_check",
            "x-internal-api-key": "super-secret-value",
            "nested": {"authorization": "Bearer abc", "safe": "ok"},
        }
    )

    assert sanitized["event"] == "auth_check"
    assert sanitized["x-internal-api-key"] == "[REDACTED]"
    assert sanitized["nested"]["authorization"] == "[REDACTED]"
    assert sanitized["nested"]["safe"] == "ok"
