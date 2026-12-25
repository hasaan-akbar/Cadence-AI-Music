"""AI model provider implementations for Stage 3 original lyrics generation.

Supports:
- **Google Gemini REST API** (`https://ai.google.dev/api/generate-content`)
  using `x-goog-api-key` header (never exposing keys in URL query parameters).
- **OpenAI Chat Completions API** (`https://platform.openai.com/docs/api-reference/chat`)
  using `Authorization: Bearer <key>`.
- **DisabledGenerationProvider** for graceful unavailable mode when no provider
  or API key is configured.
"""

from __future__ import annotations

import asyncio
import logging
from typing import Any

import httpx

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

logger = logging.getLogger("cadence.lyrics.provider.generation")


class GeminiGenerationProvider(BaseGenerationProvider):
    """Google Gemini `generateContent` REST API provider."""

    def __init__(
        self,
        *,
        api_key: str,
        model: str = "gemini-flash-latest",
        base_url: str = "https://generativelanguage.googleapis.com/v1beta",
        timeout_seconds: float = 25.0,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._api_key = api_key.strip()
        self._model = model.strip() or "gemini-flash-latest"
        self._base_url = base_url.rstrip("/")
        self._timeout = timeout_seconds
        self._external_client = http_client

    @property
    def provider_name(self) -> str:
        return "gemini"

    @property
    def model_name(self) -> str:
        return self._model

    @property
    def is_configured(self) -> bool:
        return bool(self._api_key and self._base_url and self._model)

    async def generate(
        self,
        prompt: GenerationPromptPayload,
    ) -> ProviderGenerationResult:
        if not self.is_configured:
            raise GenerationProviderUnavailableError(
                "Gemini AI generation provider requires LYRICS_GENERATION_API_KEY.",
                provider=self.provider_name,
            )

        url = f"{self._base_url}/models/{self._model}:generateContent"
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json",
            "x-goog-api-key": self._api_key,
        }
        body: dict[str, Any] = {
            "systemInstruction": {
                "parts": [{"text": prompt.system_instruction}],
            },
            "contents": [
                {
                    "role": "user",
                    "parts": [{"text": prompt.user_prompt}],
                }
            ],
            "generationConfig": {
                "temperature": prompt.temperature,
                "maxOutputTokens": prompt.max_output_tokens,
                "responseMimeType": "application/json",
            },
        }

        payload = await _post_json(
            provider_name=self.provider_name,
            url=url,
            headers=headers,
            body=body,
            timeout=self._timeout,
            external_client=self._external_client,
        )

        candidates = payload.get("candidates")
        if not isinstance(candidates, list) or not candidates:
            raise GenerationProviderResponseError(
                "Gemini returned no generation candidates.",
                provider=self.provider_name,
            )

        first = candidates[0] if isinstance(candidates[0], dict) else {}
        content = first.get("content") if isinstance(first.get("content"), dict) else {}
        parts = content.get("parts") if isinstance(content.get("parts"), list) else []
        text_chunks = [
            part["text"]
            for part in parts
            if isinstance(part, dict) and isinstance(part.get("text"), str)
        ]
        raw_text = "\n".join(text_chunks).strip()
        if not raw_text:
            raise GenerationProviderResponseError(
                "Gemini returned empty generated text.",
                provider=self.provider_name,
            )

        return ProviderGenerationResult(
            provider=self.provider_name,
            model=self._model,
            raw_text=raw_text,
        )


class OpenAiGenerationProvider(BaseGenerationProvider):
    """OpenAI-compatible Chat Completions REST API provider."""

    def __init__(
        self,
        *,
        api_key: str,
        model: str = "gpt-4o-mini",
        base_url: str = "https://api.openai.com/v1",
        timeout_seconds: float = 25.0,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._api_key = api_key.strip()
        self._model = model.strip() or "gpt-4o-mini"
        self._base_url = base_url.rstrip("/")
        self._timeout = timeout_seconds
        self._external_client = http_client

    @property
    def provider_name(self) -> str:
        return "openai"

    @property
    def model_name(self) -> str:
        return self._model

    @property
    def is_configured(self) -> bool:
        return bool(self._api_key and self._base_url and self._model)

    async def generate(
        self,
        prompt: GenerationPromptPayload,
    ) -> ProviderGenerationResult:
        if not self.is_configured:
            env_var = (
                "GROQ_API_KEY" if self.provider_name == "groq" else "LYRICS_GENERATION_API_KEY"
            )
            raise GenerationProviderUnavailableError(
                f"{self.provider_name.capitalize()} generation provider requires {env_var}.",
                provider=self.provider_name,
            )

        url = f"{self._base_url}/chat/completions"
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json",
            "Authorization": f"Bearer {self._api_key}",
        }
        body: dict[str, Any] = {
            "model": self._model,
            "temperature": prompt.temperature,
            "max_tokens": prompt.max_output_tokens,
            "response_format": {"type": "json_object"},
            "messages": [
                {"role": "system", "content": prompt.system_instruction},
                {"role": "user", "content": prompt.user_prompt},
            ],
        }

        payload = await _post_json(
            provider_name=self.provider_name,
            url=url,
            headers=headers,
            body=body,
            timeout=self._timeout,
            external_client=self._external_client,
        )

        choices = payload.get("choices")
        if not isinstance(choices, list) or not choices:
            raise GenerationProviderResponseError(
                "OpenAI returned no generation choices.",
                provider=self.provider_name,
            )

        first = choices[0] if isinstance(choices[0], dict) else {}
        message = first.get("message") if isinstance(first.get("message"), dict) else {}
        raw_text = message.get("content")
        if not isinstance(raw_text, str) or not raw_text.strip():
            raise GenerationProviderResponseError(
                "OpenAI returned empty generated content.",
                provider=self.provider_name,
            )

        return ProviderGenerationResult(
            provider=self.provider_name,
            model=self._model,
            raw_text=raw_text.strip(),
        )


class GroqGenerationProvider(OpenAiGenerationProvider):
    """Groq OpenAI-compatible Chat Completions REST API provider."""

    def __init__(
        self,
        *,
        api_key: str,
        model: str = "llama-3.3-70b-versatile",
        base_url: str = "https://api.groq.com/openai/v1",
        timeout_seconds: float = 25.0,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        super().__init__(
            api_key=api_key,
            model=model.strip() or "llama-3.3-70b-versatile",
            base_url=base_url or "https://api.groq.com/openai/v1",
            timeout_seconds=timeout_seconds,
            http_client=http_client,
        )

    @property
    def provider_name(self) -> str:
        return "groq"


class DisabledGenerationProvider(BaseGenerationProvider):
    """Graceful unavailable provider used when ``LYRICS_GENERATION_PROVIDER=none``."""

    @property
    def provider_name(self) -> str:
        return "none"

    @property
    def model_name(self) -> str:
        return ""

    @property
    def is_configured(self) -> bool:
        return False

    async def generate(
        self,
        prompt: GenerationPromptPayload,
    ) -> ProviderGenerationResult:
        _ = prompt
        raise GenerationProviderUnavailableError(
            "AI lyrics generation provider is not enabled on this service.",
            provider=self.provider_name,
        )


async def _post_json(
    *,
    provider_name: str,
    url: str,
    headers: dict[str, str],
    body: dict[str, Any],
    timeout: float,
    external_client: httpx.AsyncClient | None,
) -> dict[str, Any]:
    # Retry at most once on transient 5xx or connection resets; never retry
    # authentication errors, invalid requests, unsupported models, or 429s.
    max_attempts = 2
    response: httpx.Response | None = None
    for attempt in range(max_attempts):
        if attempt > 0:
            await asyncio.sleep(0.35)
        try:
            if external_client is not None:
                response = await external_client.post(
                    url,
                    headers=headers,
                    json=body,
                    timeout=timeout,
                )
            else:
                async with httpx.AsyncClient(timeout=timeout, follow_redirects=False) as client:
                    response = await client.post(url, headers=headers, json=body)
        except httpx.TimeoutException as exc:
            logger.warning(
                "AI generation provider timed out.",
                extra={"extra_fields": {"event": "generation_timeout", "provider": provider_name}},
            )
            raise GenerationProviderTimeoutError(
                "AI lyrics generation request timed out.",
                provider=provider_name,
            ) from exc
        except httpx.RequestError as exc:
            if attempt + 1 < max_attempts:
                continue
            logger.warning(
                "AI generation provider network error.",
                extra={
                    "extra_fields": {"event": "generation_network_error", "provider": provider_name}
                },
            )
            raise GenerationProviderUnavailableError(
                "Unable to reach the AI lyrics generation provider.",
                provider=provider_name,
            ) from exc

        if response.status_code in {502, 503, 504} and attempt + 1 < max_attempts:
            continue
        break

    if response is None:
        raise GenerationProviderUnavailableError(
            "Unable to reach the AI lyrics generation provider.",
            provider=provider_name,
        )

    if response.status_code in {401, 403}:
        raise GenerationProviderAuthError(
            "AI lyrics generation provider rejected credentials.",
            provider=provider_name,
        )
    if response.status_code == 400 and _is_provider_auth_400(response):
        raise GenerationProviderAuthError(
            "AI lyrics generation provider rejected the configured API key.",
            provider=provider_name,
        )
    if response.status_code == 404 or (
        response.status_code == 400 and _is_unsupported_model_400(response)
    ):
        raise GenerationProviderResponseError(
            "Configured AI lyrics generation model is unavailable or unsupported by the provider.",
            provider=provider_name,
        )
    if response.status_code == 429:
        retry_after = _parse_retry_after(response.headers.get("retry-after"))
        raise GenerationProviderRateLimitError(
            "AI lyrics generation provider rate limit exceeded.",
            provider=provider_name,
            retry_after_seconds=retry_after,
        )
    if response.status_code >= 500:
        raise GenerationProviderUnavailableError(
            f"AI lyrics generation provider returned HTTP {response.status_code}.",
            provider=provider_name,
        )
    if response.status_code != 200:
        raise GenerationProviderResponseError(
            f"AI lyrics generation provider returned HTTP {response.status_code}.",
            provider=provider_name,
        )

    try:
        decoded = response.json()
    except ValueError as exc:
        raise GenerationProviderResponseError(
            "AI lyrics generation provider returned malformed JSON.",
            provider=provider_name,
        ) from exc

    if not isinstance(decoded, dict):
        raise GenerationProviderResponseError(
            "AI lyrics generation provider returned a non-object JSON payload.",
            provider=provider_name,
        )
    return decoded


def _is_provider_auth_400(response: httpx.Response) -> bool:
    """Detect Gemini HTTP 400 responses caused specifically by invalid API keys."""
    try:
        payload = response.json()
    except ValueError:
        return False
    if not isinstance(payload, dict):
        return False
    err = payload.get("error")
    if not isinstance(err, dict):
        return False
    msg = str(err.get("message", "")).lower()
    if "api key not valid" in msg or "api_key_invalid" in msg:
        return True
    details = err.get("details")
    if isinstance(details, list):
        for item in details:
            if isinstance(item, dict) and str(item.get("reason", "")).upper() == "API_KEY_INVALID":
                return True
    return False


def _is_unsupported_model_400(response: httpx.Response) -> bool:
    """Detect OpenAI/Groq HTTP 400 responses caused by unsupported or retired models."""
    try:
        payload = response.json()
    except ValueError:
        return False
    if not isinstance(payload, dict):
        return False
    err = payload.get("error")
    if not isinstance(err, dict):
        return False
    code = str(err.get("code", "")).lower()
    if code in {"model_not_found", "model_decommissioned", "invalid_model"}:
        return True
    msg = str(err.get("message", "")).lower()
    return "model" in msg and (
        "does not exist" in msg or "decommissioned" in msg or "not supported" in msg
    )


def _parse_retry_after(raw: str | None) -> int | None:
    if not raw:
        return None
    try:
        value = int(raw.strip())
        return value if value > 0 else None
    except ValueError:
        return None
