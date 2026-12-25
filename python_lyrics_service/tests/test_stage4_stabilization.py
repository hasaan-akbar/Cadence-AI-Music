"""Phase 9 Stage 4 — Python Lyrics Service stabilization regression tests."""

from __future__ import annotations

import httpx
import pytest
from pydantic import SecretStr

from app.core.config import Settings
from app.providers.ai_generation_provider import GeminiGenerationProvider
from app.providers.base_generation_provider import (
    GenerationPromptPayload,
    GenerationProviderAuthError,
    GenerationProviderRateLimitError,
    GenerationProviderResponseError,
    GenerationProviderTimeoutError,
)


def _sample_prompt() -> GenerationPromptPayload:
    return GenerationPromptPayload(
        system_instruction="Return JSON lyrics.",
        user_prompt="Write an original 2-line chorus about starlight.",
        temperature=0.7,
        max_output_tokens=256,
    )


def test_timeout_hierarchy_and_gemini_model_defaults() -> None:
    groq_defaults = Settings(_env_file=None)
    assert groq_defaults.lyrics_generation_provider == "groq"
    assert groq_defaults.resolved_generation_model == "llama-3.3-70b-versatile"

    settings = Settings(_env_file=None, lyrics_generation_provider="gemini")
    assert settings.resolved_generation_model == "gemini-flash-latest"
    assert settings.request_timeout >= settings.lyrics_generation_timeout_seconds
    assert (
        settings.effective_generation_request_timeout
        >= settings.lyrics_generation_timeout_seconds + 8.0
    )

    # Even if an operator sets a low REQUEST_TIMEOUT, generation route gets safe margin.
    tight = Settings(_env_file=None, request_timeout=10.0, lyrics_generation_timeout_seconds=25.0)
    assert tight.effective_generation_request_timeout == 33.0


def test_generation_config_warning_detects_non_gemini_key_without_leaking_secret() -> None:
    bad_secret = "not-a-valid-gemini-key-format-1234567890"
    settings = Settings(
        _env_file=None,
        lyrics_generation_provider="gemini",
        lyrics_generation_api_key=SecretStr(bad_secret),
    )
    warning = settings.generation_config_warning
    assert warning is not None
    assert "AIza" in warning
    assert bad_secret not in warning

    valid = Settings(
        _env_file=None,
        lyrics_generation_provider="gemini",
        lyrics_generation_api_key=SecretStr("AIzaSyFakeTestKeyForUnitTestsOnly123456"),
    )
    assert valid.generation_config_warning is None


@pytest.mark.anyio
async def test_gemini_classifies_400_api_key_invalid_as_auth_error_without_retry() -> None:
    calls = 0

    def handler(_: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        return httpx.Response(
            400,
            json={
                "error": {
                    "code": 400,
                    "message": "API key not valid. Please pass a valid API key.",
                    "details": [{"reason": "API_KEY_INVALID"}],
                }
            },
        )

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GeminiGenerationProvider(
            api_key="invalid-key",
            http_client=client,
        )
        with pytest.raises(GenerationProviderAuthError):
            await provider.generate(_sample_prompt())

    assert calls == 1


@pytest.mark.anyio
async def test_gemini_classifies_404_retired_model_clearly_without_retry() -> None:
    calls = 0

    def handler(_: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        return httpx.Response(404, json={"error": {"message": "Model not found"}})

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GeminiGenerationProvider(
            api_key="AIzaSyFakeTestKeyForUnitTestsOnly123456",
            model="gemini-2.0-flash",
            http_client=client,
        )
        with pytest.raises(GenerationProviderResponseError, match="unavailable or unsupported"):
            await provider.generate(_sample_prompt())

    assert calls == 1


@pytest.mark.anyio
async def test_gemini_retries_once_on_transient_503_and_succeeds() -> None:
    calls = 0

    def handler(_: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        if calls == 1:
            return httpx.Response(503, json={"error": {"message": "Temporary overload"}})
        return httpx.Response(
            200,
            json={
                "candidates": [
                    {
                        "content": {
                            "parts": [
                                {
                                    "text": (
                                        '{"title": "Starlight", '
                                        '"sections": [{"type": "chorus", '
                                        '"lines": ["Under the silver sky", "We fly"]}]}'
                                    )
                                }
                            ]
                        }
                    }
                ]
            },
        )

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GeminiGenerationProvider(
            api_key="AIzaSyFakeTestKeyForUnitTestsOnly123456",
            http_client=client,
        )
        result = await provider.generate(_sample_prompt())

    assert calls == 2
    assert result.provider == "gemini"
    assert "Starlight" in result.raw_text


@pytest.mark.anyio
async def test_gemini_does_not_retry_429_and_parses_retry_after() -> None:
    calls = 0

    def handler(_: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        return httpx.Response(429, headers={"Retry-After": "12"})

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GeminiGenerationProvider(
            api_key="AIzaSyFakeTestKeyForUnitTestsOnly123456",
            http_client=client,
        )
        with pytest.raises(GenerationProviderRateLimitError) as exc_info:
            await provider.generate(_sample_prompt())

    assert calls == 1
    assert exc_info.value.retry_after_seconds == 12


@pytest.mark.anyio
async def test_gemini_timeout_raises_timeout_error_without_retry() -> None:
    calls = 0

    def handler(_: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        raise httpx.ReadTimeout("timed out")

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GeminiGenerationProvider(
            api_key="AIzaSyFakeTestKeyForUnitTestsOnly123456",
            http_client=client,
        )
        with pytest.raises(GenerationProviderTimeoutError):
            await provider.generate(_sample_prompt())

    assert calls == 1
