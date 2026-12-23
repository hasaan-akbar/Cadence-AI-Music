"""Comprehensive Stage 3 AI original lyrics generation tests (offline mocked)."""

from __future__ import annotations

import asyncio
import json

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.security import INTERNAL_API_KEY_HEADER
from app.main import create_app
from app.providers.ai_generation_provider import (
    DisabledGenerationProvider,
    GeminiGenerationProvider,
    OpenAiGenerationProvider,
)
from app.providers.base_generation_provider import (
    BaseGenerationProvider,
    GenerationPromptPayload,
    GenerationProviderAuthError,
    GenerationProviderRateLimitError,
    GenerationProviderResponseError,
    GenerationProviderTimeoutError,
    GenerationProviderUnavailableError,
    ProviderGenerationResult,
)


class FakeGenerationProvider(BaseGenerationProvider):
    """Deterministic offline AI provider for Stage 3 tests."""

    def __init__(
        self,
        *,
        raw_text: str | None = None,
        error: Exception | None = None,
        configured: bool = True,
        provider: str = "gemini",
        model: str = "gemini-2.0-flash",
    ) -> None:
        self._raw_text = raw_text
        self._error = error
        self._configured = configured
        self._provider = provider
        self._model = model
        self.call_count = 0
        self.last_prompt: GenerationPromptPayload | None = None

    @property
    def provider_name(self) -> str:
        return self._provider

    @property
    def model_name(self) -> str:
        return self._model

    @property
    def is_configured(self) -> bool:
        return self._configured

    async def generate(
        self,
        prompt: GenerationPromptPayload,
    ) -> ProviderGenerationResult:
        self.call_count += 1
        self.last_prompt = prompt
        if self._error is not None:
            raise self._error
        return ProviderGenerationResult(
            provider=self._provider,
            model=self._model,
            raw_text=self._raw_text or "",
        )


def _sample_ai_json() -> str:
    return json.dumps(
        {
            "title": "Across the Distance",
            "lyrics": (
                "[Verse 1]\n"
                "Midnight glows across the quiet glass\n"
                "Counting hours till the oceans pass\n\n"
                "[Pre-Chorus]\n"
                "Every signal carries half my heart\n\n"
                "[Chorus]\n"
                "Across the distance we still shine\n"
                "Two city skies aligned in time\n\n"
                "[Verse 2]\n"
                "Morning coffee while you watch the moon\n"
                "Humming softly to an autumn tune\n\n"
                "[Bridge]\n"
                "Miles are only numbers on a map\n\n"
                "[Final Chorus]\n"
                "Across the distance we still shine\n"
                "Two city skies aligned in time"
            ),
            "structure": [
                "Verse 1",
                "Pre-Chorus",
                "Chorus",
                "Verse 2",
                "Bridge",
                "Final Chorus",
            ],
        }
    )


def _valid_generation_payload(**overrides: object) -> dict[str, object]:
    base: dict[str, object] = {
        "theme": "Long-distance relationship across different time zones",
        "genre": "Pop",
        "mood": "Emotional",
        "song_title": "Across the Distance",
        "style_description": "Dreamy and poetic modern pop songwriting",
        "structure": [
            "Verse 1",
            "Pre-Chorus",
            "Chorus",
            "Verse 2",
            "Bridge",
            "Final Chorus",
        ],
        "length": "medium",
        "creative_instructions": "Focus on late-night phone calls and city lights.",
        "language": "English",
    }
    base.update(overrides)
    return base


def test_generate_lyrics_requires_internal_api_key(
    test_settings: Settings,
) -> None:
    provider = FakeGenerationProvider(raw_text=_sample_ai_json())
    with TestClient(create_app(settings=test_settings, generation_provider=provider)) as client:
        missing = client.post("/internal/v1/lyrics/generate", json=_valid_generation_payload())
        invalid = client.post(
            "/internal/v1/lyrics/generate",
            headers={INTERNAL_API_KEY_HEADER: "wrong-key"},
            json=_valid_generation_payload(),
        )

    assert missing.status_code == 401
    assert invalid.status_code == 403
    assert provider.call_count == 0


def test_generate_lyrics_success_and_request_id_preservation(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    provider = FakeGenerationProvider(raw_text=_sample_ai_json())
    with TestClient(create_app(settings=test_settings, generation_provider=provider)) as client:
        res = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json=_valid_generation_payload(),
        )

    assert res.status_code == 200
    body = res.json()
    assert body["success"] is True
    assert body["request_id"] == "req-test-12345"
    data = body["data"]
    assert data["status"] == "generated"
    assert data["title"] == "Across the Distance"
    assert "[Verse 1]" in data["lyrics"]
    assert "[Final Chorus]" in data["lyrics"]
    assert data["genre"] == "Pop"
    assert data["mood"] == "Emotional"
    assert data["language"] == "English"
    assert data["structure"] == [
        "Verse 1",
        "Pre-Chorus",
        "Chorus",
        "Verse 2",
        "Bridge",
        "Final Chorus",
    ]
    assert data["provider"] == "gemini"
    assert data["model"] == "gemini-2.0-flash"
    assert data["metadata"]["section_count"] == 6
    assert data["metadata"]["word_count"] > 20
    assert data["metadata"]["policy_check_passed"] is True


def test_generate_lyrics_validation_errors_and_optional_empty_instructions(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    provider = FakeGenerationProvider(raw_text=_sample_ai_json())
    with TestClient(create_app(settings=test_settings, generation_provider=provider)) as client:
        # Missing theme -> 422
        missing_theme = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json={"genre": "Pop", "mood": "Emotional"},
        )
        assert missing_theme.status_code == 422
        assert missing_theme.json()["error"]["code"] == "validation_error"

        # Invalid genre & mood -> 422
        invalid_enum = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json=_valid_generation_payload(genre="InvalidGenre", mood="UnknownMood"),
        )
        assert invalid_enum.status_code == 422

        # Exceeds max input length -> 422
        too_long = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json=_valid_generation_payload(theme="a" * 350),
        )
        assert too_long.status_code == 422

        # Empty creative_instructions & custom structure -> 200
        custom = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json=_valid_generation_payload(
                creative_instructions="   ",
                structure=["Intro", "Verse 1", "Hook", "Outro"],
            ),
        )
        assert custom.status_code == 200
        assert custom.json()["data"]["status"] == "generated"


def test_generate_lyrics_supports_short_medium_and_long_lengths(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    for length, expected_max in [("short", 512), ("medium", 1024), ("long", 1536)]:
        settings = test_settings.model_copy(update={"lyrics_generation_max_output_tokens": 2048})
        provider = FakeGenerationProvider(raw_text=_sample_ai_json())
        with TestClient(create_app(settings=settings, generation_provider=provider)) as client:
            res = client.post(
                "/internal/v1/lyrics/generate",
                headers=internal_headers,
                json=_valid_generation_payload(length=length),
            )
        assert res.status_code == 200
        assert res.json()["data"]["metadata"]["length"] == length
        assert provider.last_prompt is not None
        assert provider.last_prompt.max_output_tokens == expected_max


def test_generate_lyrics_rejects_copyright_continuation_and_artist_imitation(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    provider = FakeGenerationProvider(raw_text=_sample_ai_json())
    with TestClient(create_app(settings=test_settings, generation_provider=provider)) as client:
        copy_res = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json=_valid_generation_payload(
                theme="Continue the lyrics of Bohemian Rhapsody after the first chorus"
            ),
        )
        assert copy_res.status_code == 422
        assert copy_res.json()["success"] is False
        assert copy_res.json()["error"]["code"] == "copyright_policy_violation"

        imitate_res = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json=_valid_generation_payload(style_description="Write in the style of Taylor Swift"),
        )
        assert imitate_res.status_code == 422
        assert imitate_res.json()["success"] is False
        assert imitate_res.json()["error"]["code"] == "artist_imitation_policy_violation"

    # Neither rejected request should ever call the AI provider.
    assert provider.call_count == 0


def test_generate_lyrics_handles_missing_credentials_and_provider_failures(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    unconfigured = FakeGenerationProvider(configured=False)
    with TestClient(create_app(settings=test_settings, generation_provider=unconfigured)) as client:
        res = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json=_valid_generation_payload(),
        )
    assert res.status_code == 200
    assert res.json()["data"]["status"] == "provider_unavailable"
    assert res.json()["data"]["lyrics"] is None
    assert unconfigured.call_count == 0

    failure_cases = [
        (GenerationProviderAuthError("401", provider="gemini"), "provider_error"),
        (
            GenerationProviderRateLimitError("429", provider="gemini", retry_after_seconds=30),
            "provider_rate_limited",
        ),
        (GenerationProviderTimeoutError("timeout", provider="gemini"), "provider_unavailable"),
        (GenerationProviderUnavailableError("503", provider="gemini"), "provider_unavailable"),
        (GenerationProviderResponseError("malformed", provider="gemini"), "provider_error"),
    ]

    for exc, expected_status in failure_cases:
        provider = FakeGenerationProvider(error=exc)
        with TestClient(create_app(settings=test_settings, generation_provider=provider)) as client:
            res = client.post(
                "/internal/v1/lyrics/generate",
                headers=internal_headers,
                json=_valid_generation_payload(),
            )
        assert res.status_code == 200
        assert res.json()["data"]["status"] == expected_status
        assert res.json()["data"]["lyrics"] is None

    # Empty generated lyrics -> generation_failed
    empty_provider = FakeGenerationProvider(raw_text='{"title": "Empty", "lyrics": "   "}')
    with TestClient(
        create_app(settings=test_settings, generation_provider=empty_provider)
    ) as client:
        empty_res = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json=_valid_generation_payload(),
        )
    assert empty_res.status_code == 200
    assert empty_res.json()["data"]["status"] == "generation_failed"


def test_gemini_and_openai_http_providers_with_mock_transport() -> None:
    prompt = GenerationPromptPayload(
        system_instruction="Write original lyrics.",
        user_prompt="Theme: City lights",
        max_output_tokens=512,
        temperature=0.8,
    )

    def gemini_handler(request: httpx.Request) -> httpx.Response:
        assert request.headers.get("x-goog-api-key") == "secret-gemini-key"
        assert "secret-gemini-key" not in str(request.url)
        return httpx.Response(
            200,
            json={
                "candidates": [
                    {
                        "content": {
                            "parts": [{"text": _sample_ai_json()}],
                        }
                    }
                ]
            },
        )

    def openai_handler(request: httpx.Request) -> httpx.Response:
        assert request.headers.get("authorization") == "Bearer secret-openai-key"
        return httpx.Response(
            200,
            json={
                "choices": [
                    {"message": {"content": _sample_ai_json()}},
                ]
            },
        )

    async def _run() -> None:
        async with httpx.AsyncClient(transport=httpx.MockTransport(gemini_handler)) as client:
            gemini = GeminiGenerationProvider(api_key="secret-gemini-key", http_client=client)
            res = await gemini.generate(prompt)
            assert res.provider == "gemini"
            assert "Across the Distance" in res.raw_text

        async with httpx.AsyncClient(transport=httpx.MockTransport(openai_handler)) as client:
            openai = OpenAiGenerationProvider(api_key="secret-openai-key", http_client=client)
            res = await openai.generate(prompt)
            assert res.provider == "openai"
            assert "Across the Distance" in res.raw_text

    asyncio.run(_run())

    disabled = DisabledGenerationProvider()
    assert disabled.is_configured is False
    with pytest.raises(GenerationProviderUnavailableError):
        asyncio.run(disabled.generate(prompt))
