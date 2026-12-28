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
    ProviderCircuitBreaker,
)
from app.providers.base_generation_provider import (
    GenerationPromptPayload,
    GenerationProviderAuthError,
    GenerationProviderInvalidRequestError,
    GenerationProviderModelError,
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


def test_groq_falls_back_to_lyrics_generation_api_key_when_groq_key_empty() -> None:
    fallback_key = "gsk_fallback_env_key_1234567890"
    settings = Settings(
        _env_file=None,
        lyrics_generation_provider="groq",
        groq_api_key=SecretStr(""),
        lyrics_generation_api_key=SecretStr(fallback_key),
    )
    assert settings.resolved_generation_api_key == fallback_key
    assert settings.generation_config_warning is None
    provider = create_generation_provider(settings)
    assert provider.is_configured is True


@pytest.mark.anyio
async def test_groq_circuit_breaker_opens_on_transient_failures_and_recovers_after_cooldown() -> (
    None
):
    now = 100.0
    breaker = ProviderCircuitBreaker(
        failure_threshold=2,
        cooldown_seconds=30.0,
        clock=lambda: now,
    )
    calls = 0
    should_fail = True

    def handler(_: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        if should_fail:
            return httpx.Response(503, json={"error": {"message": "Upstream overloaded"}})
        return httpx.Response(
            200,
            json={
                "choices": [
                    {
                        "message": {
                            "content": json.dumps(
                                {
                                    "title": "Recovered Dawn",
                                    "lyrics": (
                                        "[Verse 1]\nMorning breaks across the quiet sea\n"
                                        "[Chorus]\nEvery shadow fades away from me"
                                    ),
                                    "structure": ["Verse 1", "Chorus"],
                                }
                            )
                        }
                    }
                ]
            },
        )

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GroqGenerationProvider(
            api_key="gsk_valid_key",
            http_client=client,
            circuit_breaker=breaker,
        )

        # Two consecutive transient 503 failures trip the breaker.
        with pytest.raises(GenerationProviderUnavailableError):
            await provider.generate(_sample_prompt())
        with pytest.raises(GenerationProviderUnavailableError):
            await provider.generate(_sample_prompt())

        assert provider.is_circuit_open is True
        calls_when_opened = calls

        # While open, calls are short-circuited without hitting Groq.
        with pytest.raises(GenerationProviderUnavailableError, match="temporarily paused"):
            await provider.generate(_sample_prompt())
        assert calls == calls_when_opened

        # Advance clock past cooldown: half-open probe succeeds and closes breaker.
        now += 35.0
        should_fail = False
        result = await provider.generate(_sample_prompt())
        assert "Recovered Dawn" in result.raw_text
        assert provider.is_circuit_open is False
        assert breaker.consecutive_failures == 0


@pytest.mark.anyio
async def test_groq_auth_and_rate_limit_errors_do_not_trip_circuit_breaker() -> None:
    breaker = ProviderCircuitBreaker(failure_threshold=2, cooldown_seconds=30.0)

    def auth_handler(_: httpx.Request) -> httpx.Response:
        return httpx.Response(401, json={"error": {"message": "Invalid API Key"}})

    async with httpx.AsyncClient(transport=httpx.MockTransport(auth_handler)) as client:
        provider = GroqGenerationProvider(
            api_key="gsk_bad",
            http_client=client,
            circuit_breaker=breaker,
        )
        for _ in range(3):
            with pytest.raises(GenerationProviderAuthError):
                await provider.generate(_sample_prompt())
        assert provider.is_circuit_open is False

    def rate_handler(_: httpx.Request) -> httpx.Response:
        return httpx.Response(429, headers={"Retry-After": "12"})

    async with httpx.AsyncClient(transport=httpx.MockTransport(rate_handler)) as client:
        provider = GroqGenerationProvider(
            api_key="gsk_valid",
            http_client=client,
            circuit_breaker=breaker,
        )
        for _ in range(3):
            with pytest.raises(GenerationProviderRateLimitError):
                await provider.generate(_sample_prompt())
        assert provider.is_circuit_open is False


def test_one_click_track_context_generation_infers_metadata_and_handles_missing_fields() -> None:
    captured_prompt = ""

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal captured_prompt
        body = json.loads(request.content.decode("utf-8"))
        captured_prompt = body["messages"][1]["content"]
        return httpx.Response(
            200,
            json={
                "choices": [
                    {
                        "message": {
                            "content": json.dumps(
                                {
                                    "title": "Neon Horizon",
                                    "lyrics": (
                                        "[Verse 1]\nCity rivers glowing through the night\n"
                                        "Footsteps chasing echoes out of sight\n\n"
                                        "[Chorus]\nHold the rhythm till the morning sky\n"
                                        "We are weightless as the hours fly"
                                    ),
                                    "structure": ["Verse 1", "Chorus"],
                                }
                            )
                        }
                    }
                ]
            },
        )

    settings = Settings(
        _env_file=None,
        service_env="test",
        internal_api_key=SecretStr("test-internal-api-key-12345678901234567890"),
        lyrics_generation_provider="groq",
        groq_api_key=SecretStr("gsk_mock_one_click_key"),
    )
    mock_client = httpx.AsyncClient(transport=httpx.MockTransport(handler))
    provider = GroqGenerationProvider(
        api_key="gsk_mock_one_click_key",
        http_client=mock_client,
    )
    app = create_app(settings=settings, generation_provider=provider)
    with TestClient(app) as client:
        # 1. Full local track context without manual theme.
        res = client.post(
            "/internal/v1/lyrics/generate",
            headers={"X-Internal-API-Key": "test-internal-api-key-12345678901234567890"},
            json={
                "auto_analyze": True,
                "track_context": {
                    "track_id": "local_42",
                    "title": "Midnight Drive",
                    "artist": "Unknown Artist",
                    "genre": "Lo-Fi",
                    "duration_seconds": 118,
                    "source_type": "local",
                    "energy": 0.35,
                },
            },
        )
        assert res.status_code == 200
        data = res.json()["data"]
        assert data["status"] == "generated"
        assert data["genre"] == "Lo-Fi"
        assert data["mood"] == "Chill"
        assert data["metadata"]["length"] == "short"
        assert "Midnight Drive" in captured_prompt

        # 2. Missing metadata fallback (completely minimal track context).
        res_fallback = client.post(
            "/internal/v1/lyrics/generate",
            headers={"X-Internal-API-Key": "test-internal-api-key-12345678901234567890"},
            json={
                "auto_analyze": True,
                "track_context": {
                    "track_id": "local_empty",
                    "title": "Untitled Track",
                    "artist": "Unknown Artist",
                    "source_type": "local",
                },
            },
        )
        assert res_fallback.status_code == 200
        assert res_fallback.json()["data"]["status"] == "generated"

        # 3. Readiness endpoint exposes sanitized provider availability.
        ready = client.get("/health/ready")
        assert ready.status_code == 200
        providers = ready.json()["data"]["providers"]
        assert providers["lyrics_retrieval"]["provider"] == "lrclib"
        assert providers["ai_generation"]["provider"] == "groq"
        assert providers["ai_generation"]["status"] == "available"


@pytest.mark.anyio
async def test_groq_reasoning_model_uses_max_completion_tokens_and_low_effort() -> None:
    captured_body: dict[str, object] = {}

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal captured_body
        captured_body = json.loads(request.content.decode("utf-8"))
        return httpx.Response(
            200,
            json={
                "choices": [
                    {
                        "message": {
                            "content": json.dumps(
                                {
                                    "title": "Silent Horizon",
                                    "lyrics": (
                                        "[Verse 1]\nCity lights whisper through the rain\n"
                                        "[Chorus]\nEvery melody washes away the pain"
                                    ),
                                    "structure": ["Verse 1", "Chorus"],
                                }
                            )
                        }
                    }
                ]
            },
        )

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GroqGenerationProvider(
            api_key="gsk_test_reasoning_key",
            model="openai/gpt-oss-120b",
            http_client=client,
        )
        result = await provider.generate(_sample_prompt())

    assert result.provider == "groq"
    assert result.model == "openai/gpt-oss-120b"
    assert "max_tokens" not in captured_body
    assert captured_body["max_completion_tokens"] == 2048
    assert captured_body["reasoning_effort"] == "low"
    assert captured_body["response_format"] == {"type": "json_object"}


@pytest.mark.anyio
async def test_groq_non_reasoning_model_omits_reasoning_effort() -> None:
    captured_body: dict[str, object] = {}

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal captured_body
        captured_body = json.loads(request.content.decode("utf-8"))
        return httpx.Response(
            200,
            json={"choices": [{"message": {"content": '{"title":"A","lyrics":"[Chorus]\\nHi"}'}}]},
        )

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GroqGenerationProvider(
            api_key="gsk_test_standard_key",
            model="llama-3.3-70b-versatile",
            http_client=client,
        )
        await provider.generate(_sample_prompt())

    assert "max_tokens" not in captured_body
    assert captured_body["max_completion_tokens"] == 256
    assert "reasoning_effort" not in captured_body


@pytest.mark.anyio
async def test_groq_http_400_json_validate_failed_classified_logged_safely_and_no_secret_leak(
    caplog: pytest.LogCaptureFixture,
) -> None:
    secret_key = "gsk_super_secret_should_never_appear_in_logs_999"
    calls = 0

    def handler(_: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        return httpx.Response(
            400,
            headers={"x-request-id": "req_groq_400_abc123"},
            json={
                "error": {
                    "type": "invalid_request_error",
                    "code": "json_validate_failed",
                    "message": (
                        f"Failed to validate JSON for key {secret_key}. "
                        "See 'failed_generation' for more details."
                    ),
                    "failed_generation": "",
                }
            },
        )

    caplog.set_level("WARNING", logger="cadence.lyrics.provider.generation")
    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GroqGenerationProvider(
            api_key=secret_key,
            model="openai/gpt-oss-120b",
            http_client=client,
        )
        with pytest.raises(GenerationProviderInvalidRequestError) as exc_info:
            await provider.generate(_sample_prompt())

    assert calls == 1
    assert exc_info.value.error_code == "json_validate_failed"
    assert exc_info.value.error_type == "invalid_request_error"
    assert "structured lyrics output" in exc_info.value.message
    assert secret_key not in exc_info.value.message

    records = [r for r in caplog.records if getattr(r, "extra_fields", None)]
    assert records
    fields = records[-1].extra_fields  # type: ignore[attr-defined]
    assert fields["event"] == "generation_invalid_request"
    assert fields["status_code"] == 400
    assert fields["error_code"] == "json_validate_failed"
    assert fields["error_type"] == "invalid_request_error"
    assert fields["provider_request_id"] == "req_groq_400_abc123"
    assert "[REDACTED]" in fields["error_message"]
    assert secret_key not in str(fields)


@pytest.mark.anyio
async def test_groq_malformed_json_and_invalid_model_classification() -> None:
    def malformed_handler(_: httpx.Request) -> httpx.Response:
        return httpx.Response(200, text="not-valid-json{{{")

    async with httpx.AsyncClient(transport=httpx.MockTransport(malformed_handler)) as client:
        provider = GroqGenerationProvider(api_key="gsk_valid", http_client=client)
        with pytest.raises(GenerationProviderResponseError, match="malformed JSON"):
            await provider.generate(_sample_prompt())

    def model_handler(_: httpx.Request) -> httpx.Response:
        return httpx.Response(
            404,
            headers={"x-request-id": "req_groq_404_xyz"},
            json={
                "error": {
                    "type": "invalid_request_error",
                    "code": "model_not_found",
                    "message": "The model `missing-model` does not exist.",
                }
            },
        )

    async with httpx.AsyncClient(transport=httpx.MockTransport(model_handler)) as client:
        provider = GroqGenerationProvider(
            api_key="gsk_valid",
            model="missing-model",
            http_client=client,
        )
        with pytest.raises(GenerationProviderModelError) as exc_info:
            await provider.generate(_sample_prompt())
    assert exc_info.value.error_code == "model_not_found"


def test_internal_endpoint_surfaces_sanitized_message_for_groq_400_and_model_errors() -> None:
    def handler(_: httpx.Request) -> httpx.Response:
        return httpx.Response(
            400,
            headers={"x-request-id": "req_groq_400_endpoint"},
            json={
                "error": {
                    "type": "invalid_request_error",
                    "code": "json_validate_failed",
                    "message": "Failed to validate JSON.",
                }
            },
        )

    settings = Settings(
        _env_file=None,
        service_env="test",
        internal_api_key=SecretStr("test-internal-api-key-12345678901234567890"),
        lyrics_generation_provider="groq",
        groq_api_key=SecretStr("gsk_mock_key_endpoint"),
        lyrics_generation_model="openai/gpt-oss-120b",
    )
    mock_client = httpx.AsyncClient(transport=httpx.MockTransport(handler))
    provider = GroqGenerationProvider(
        api_key="gsk_mock_key_endpoint",
        model="openai/gpt-oss-120b",
        http_client=mock_client,
    )
    app = create_app(settings=settings, generation_provider=provider)
    with TestClient(app) as client:
        res = client.post(
            "/internal/v1/lyrics/generate",
            headers={"X-Internal-API-Key": "test-internal-api-key-12345678901234567890"},
            json={
                "auto_analyze": True,
                "track_context": {"track_id": "t1", "title": "Night Drive"},
            },
        )
        assert res.status_code == 200
        data = res.json()["data"]
        assert data["status"] == "provider_error"
        assert "structured lyrics output" in data["message"]
        assert data["message"] != "AI lyrics generation provider returned an invalid response."
