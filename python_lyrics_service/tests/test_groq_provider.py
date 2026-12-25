"""Unit and integration tests for first-class Groq AI lyrics generation support."""

from __future__ import annotations

import json

import httpx
import pytest
from fastapi.testclient import TestClient
from pydantic import SecretStr

from app.core.config import Settings
from app.core.logging import sanitize_log_data
from app.main import create_app
from app.providers.ai_generation_provider import (
    DisabledGenerationProvider,
    GeminiGenerationProvider,
    GroqGenerationProvider,
    OpenAiGenerationProvider,
)
from app.providers.base_generation_provider import (
    GenerationPromptPayload,
    GenerationProviderAuthError,
    GenerationProviderRateLimitError,
    GenerationProviderResponseError,
    GenerationProviderTimeoutError,
    GenerationProviderUnavailableError,
)
from app.providers.generation_provider_factory import create_generation_provider


def _sample_prompt() -> GenerationPromptPayload:
    return GenerationPromptPayload(
        system_instruction="Return structured original lyrics JSON.",
        user_prompt="Write an original 2-line chorus about midnight rain.",
        temperature=0.75,
        max_output_tokens=256,
    )


def test_groq_settings_initialization_base_url_model_and_secret_masking() -> None:
    fake_secret = "gsk_test_secret_value_should_never_appear_in_repr_1234"
    settings = Settings(
        _env_file=None,
        lyrics_generation_provider="groq",
        groq_api_key=SecretStr(fake_secret),
    )

    assert settings.lyrics_generation_provider == "groq"
    assert settings.resolved_generation_base_url == "https://api.groq.com/openai/v1"
    assert settings.resolved_generation_model == "llama-3.3-70b-versatile"
    assert settings.resolved_generation_api_key == fake_secret
    assert settings.generation_config_warning is None
    assert fake_secret not in repr(settings)
    assert fake_secret not in str(settings.groq_api_key)

    # Custom model override via LYRICS_GENERATION_MODEL is honored.
    custom = Settings(
        _env_file=None,
        lyrics_generation_provider="groq",
        groq_api_key=SecretStr(fake_secret),
        lyrics_generation_model="llama-3.1-8b-instant",
    )
    assert custom.resolved_generation_model == "llama-3.1-8b-instant"


def test_groq_missing_api_key_validation_and_warning() -> None:
    settings = Settings(
        _env_file=None,
        lyrics_generation_provider="groq",
        groq_api_key=SecretStr(""),
    )
    provider = create_generation_provider(settings)

    assert isinstance(provider, GroqGenerationProvider)
    assert provider.provider_name == "groq"
    assert provider.is_configured is False
    assert settings.generation_config_warning == "GROQ_API_KEY is not set."


def test_groq_non_standard_key_warning_never_exposes_secret() -> None:
    bad_key = "not-a-gsk-key-value-987654321"
    settings = Settings(
        _env_file=None,
        lyrics_generation_provider="groq",
        groq_api_key=SecretStr(bad_key),
    )
    warning = settings.generation_config_warning
    assert warning is not None
    assert "gsk_" in warning
    assert bad_key not in warning

    sanitized = sanitize_log_data({"groq_api_key": bad_key, "safe": "ok"})
    assert sanitized["groq_api_key"] == "[REDACTED]"
    assert sanitized["safe"] == "ok"


@pytest.mark.anyio
async def test_groq_missing_key_raises_unavailable_error() -> None:
    provider = GroqGenerationProvider(api_key="")
    with pytest.raises(GenerationProviderUnavailableError, match="GROQ_API_KEY"):
        await provider.generate(_sample_prompt())


@pytest.mark.anyio
async def test_groq_successful_mocked_generation_uses_official_endpoint_and_bearer_auth() -> None:
    captured_url = ""
    captured_auth = ""
    captured_model = ""
    fake_key = "gsk_unit_test_mock_key_0000000000000000"

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal captured_url, captured_auth, captured_model
        captured_url = str(request.url)
        captured_auth = request.headers.get("authorization", "")
        body = json.loads(request.content.decode("utf-8"))
        captured_model = body.get("model", "")
        return httpx.Response(
            200,
            json={
                "choices": [
                    {
                        "message": {
                            "content": json.dumps(
                                {
                                    "title": "Midnight Rain",
                                    "sections": [
                                        {
                                            "type": "chorus",
                                            "lines": [
                                                "Silver drops on neon glass tonight",
                                                "Holding onto echoes in the quiet light",
                                            ],
                                        }
                                    ],
                                }
                            )
                        }
                    }
                ]
            },
        )

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GroqGenerationProvider(
            api_key=fake_key,
            model="llama-3.3-70b-versatile",
            http_client=client,
        )
        result = await provider.generate(_sample_prompt())

    assert captured_url == "https://api.groq.com/openai/v1/chat/completions"
    assert captured_auth == f"Bearer {fake_key}"
    assert captured_model == "llama-3.3-70b-versatile"
    assert result.provider == "groq"
    assert result.model == "llama-3.3-70b-versatile"
    assert "Midnight Rain" in result.raw_text


@pytest.mark.anyio
async def test_groq_invalid_api_key_raises_auth_error_without_retry() -> None:
    calls = 0

    def handler(_: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        return httpx.Response(401, json={"error": {"message": "Invalid API Key"}})

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GroqGenerationProvider(api_key="gsk_invalid", http_client=client)
        with pytest.raises(GenerationProviderAuthError):
            await provider.generate(_sample_prompt())

    assert calls == 1


@pytest.mark.anyio
async def test_groq_rate_limit_parses_retry_after_without_retry() -> None:
    calls = 0

    def handler(_: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        return httpx.Response(429, headers={"Retry-After": "18"})

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GroqGenerationProvider(api_key="gsk_valid", http_client=client)
        with pytest.raises(GenerationProviderRateLimitError) as exc_info:
            await provider.generate(_sample_prompt())

    assert calls == 1
    assert exc_info.value.retry_after_seconds == 18


@pytest.mark.anyio
async def test_groq_timeout_raises_timeout_error_without_retry() -> None:
    calls = 0

    def handler(_: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        raise httpx.ReadTimeout("groq timed out")

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GroqGenerationProvider(api_key="gsk_valid", http_client=client)
        with pytest.raises(GenerationProviderTimeoutError):
            await provider.generate(_sample_prompt())

    assert calls == 1


@pytest.mark.anyio
async def test_groq_unsupported_or_decommissioned_model_raises_clear_error_without_retry() -> None:
    calls = 0

    def handler(_: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        return httpx.Response(
            400,
            json={
                "error": {
                    "code": "model_decommissioned",
                    "message": "The model `llama3-70b-8192` has been decommissioned.",
                }
            },
        )

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GroqGenerationProvider(
            api_key="gsk_valid",
            model="llama3-70b-8192",
            http_client=client,
        )
        with pytest.raises(GenerationProviderResponseError, match="unavailable or unsupported"):
            await provider.generate(_sample_prompt())

    assert calls == 1


def test_provider_factory_selection_and_backward_compatibility() -> None:
    groq_provider = create_generation_provider(
        Settings(
            _env_file=None,
            lyrics_generation_provider="groq",
            groq_api_key=SecretStr("gsk_factory_key_12345"),
        )
    )
    assert isinstance(groq_provider, GroqGenerationProvider)
    assert groq_provider.provider_name == "groq"
    assert groq_provider.is_configured is True

    gemini_provider = create_generation_provider(
        Settings(
            _env_file=None,
            lyrics_generation_provider="gemini",
            lyrics_generation_api_key=SecretStr("AIzaSyFakeTestKey1234567890"),
        )
    )
    assert isinstance(gemini_provider, GeminiGenerationProvider)
    assert gemini_provider.provider_name == "gemini"
    assert gemini_provider.is_configured is True

    openai_provider = create_generation_provider(
        Settings(
            _env_file=None,
            lyrics_generation_provider="openai",
            lyrics_generation_api_key=SecretStr("sk-fake-openai-key-12345"),
        )
    )
    assert isinstance(openai_provider, OpenAiGenerationProvider)
    assert not isinstance(openai_provider, GroqGenerationProvider)
    assert openai_provider.provider_name == "openai"
    assert openai_provider.is_configured is True

    disabled_provider = create_generation_provider(
        Settings(_env_file=None, lyrics_generation_provider="none")
    )
    assert isinstance(disabled_provider, DisabledGenerationProvider)
    assert disabled_provider.is_configured is False


def test_fastapi_app_boots_cleanly_with_groq_provider_and_reports_missing_key_safely() -> None:
    settings = Settings(
        _env_file=None,
        service_env="test",
        internal_api_key=SecretStr("test-internal-api-key-12345678901234567890"),
        lyrics_generation_provider="groq",
        groq_api_key=SecretStr(""),
    )
    app = create_app(settings=settings)
    with TestClient(app) as client:
        health = client.get("/healthz")
        assert health.status_code == 200
        assert health.json() == {"status": "ok"}

        gen = client.post(
            "/internal/v1/lyrics/generate",
            headers={"X-Internal-API-Key": "test-internal-api-key-12345678901234567890"},
            json={
                "theme": "midnight rain",
                "mood": "melancholic",
                "genre": "indie",
                "language": "en",
                "structure": ["Verse 1", "Chorus"],
            },
        )
        assert gen.status_code == 200
        data = gen.json()["data"]
        assert data["status"] == "provider_unavailable"
        assert "GROQ_API_KEY" in data["message"]
