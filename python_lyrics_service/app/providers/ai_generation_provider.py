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
import re
import time
from collections.abc import Callable
from typing import Any

import httpx

from app.providers.base_generation_provider import (
    BaseGenerationProvider,
    GenerationPromptPayload,
    GenerationProviderAuthError,
    GenerationProviderInvalidRequestError,
    GenerationProviderModelError,
    GenerationProviderRateLimitError,
    GenerationProviderResponseError,
    GenerationProviderTimeoutError,
    GenerationProviderUnavailableError,
    ProviderGenerationResult,
)

logger = logging.getLogger("cadence.lyrics.provider.generation")

_SECRET_TOKEN_RE = re.compile(
    r"(?:Bearer\s+\S+|gsk_[A-Za-z0-9_\-]+|sk-[A-Za-z0-9_\-]+|AIza[A-Za-z0-9_\-]+)",
    flags=re.IGNORECASE,
)
_GROQ_REASONING_MODEL_PREFIXES: tuple[str, ...] = (
    "openai/gpt-oss",
    "qwen/qwen3",
    "deepseek-r1",
)
_MIN_REASONING_COMPLETION_TOKENS = 2048
_MAX_REASONING_COMPLETION_TOKENS = 4096


def _is_groq_reasoning_model(model: str) -> bool:
    lowered = model.strip().lower()
    return any(lowered.startswith(prefix) for prefix in _GROQ_REASONING_MODEL_PREFIXES)


class ProviderCircuitBreaker:
    """Lightweight transient-failure circuit breaker isolated to a single AI provider.

    Opens only after consecutive transient availability failures (5xx, network,
    timeout) and automatically transitions to half-open after ``cooldown_seconds``
    so recovery succeeds without restarting the service. Auth errors (401/403)
    and rate limits (429) must NOT trip this breaker.
    """

    def __init__(
        self,
        *,
        failure_threshold: int = 5,
        cooldown_seconds: float = 30.0,
        clock: Callable[[], float] | None = None,
    ) -> None:
        self._failure_threshold = max(1, failure_threshold)
        self._cooldown_seconds = max(1.0, cooldown_seconds)
        self._clock = clock or time.monotonic
        self._consecutive_failures = 0
        self._opened_at: float | None = None

    @property
    def is_open(self) -> bool:
        if self._opened_at is None:
            return False
        return (self._clock() - self._opened_at) < self._cooldown_seconds

    @property
    def consecutive_failures(self) -> int:
        return self._consecutive_failures

    def allow_request(self) -> bool:
        return not self.is_open

    def record_success(self) -> None:
        self._consecutive_failures = 0
        self._opened_at = None

    def record_transient_failure(self) -> None:
        self._consecutive_failures += 1
        if self._consecutive_failures >= self._failure_threshold:
            self._opened_at = self._clock()

    def reset(self) -> None:
        self._consecutive_failures = 0
        self._opened_at = None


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
        circuit_breaker: ProviderCircuitBreaker | None = None,
    ) -> None:
        self._api_key = api_key.strip()
        self._model = model.strip() or "gpt-4o-mini"
        self._base_url = base_url.rstrip("/")
        self._timeout = timeout_seconds
        self._external_client = http_client
        self._circuit_breaker = circuit_breaker or ProviderCircuitBreaker()

    @property
    def is_circuit_open(self) -> bool:
        return self._circuit_breaker.is_open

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

        if not self._circuit_breaker.allow_request():
            logger.warning(
                "AI generation provider circuit breaker is open.",
                extra={
                    "extra_fields": {
                        "event": "generation_circuit_open",
                        "provider": self.provider_name,
                        "consecutive_failures": self._circuit_breaker.consecutive_failures,
                    }
                },
            )
            raise GenerationProviderUnavailableError(
                "AI lyrics generation provider is temporarily paused after repeated "
                "upstream failures. Please try again shortly.",
                provider=self.provider_name,
            )

        url = f"{self._base_url}/chat/completions"
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json",
            "Authorization": f"Bearer {self._api_key}",
        }
        body = self._build_request_body(prompt)

        try:
            payload = await _post_json(
                provider_name=self.provider_name,
                url=url,
                headers=headers,
                body=body,
                timeout=self._timeout,
                external_client=self._external_client,
            )
        except (GenerationProviderTimeoutError, GenerationProviderUnavailableError):
            self._circuit_breaker.record_transient_failure()
            raise
        except Exception:
            # Auth (401/403), rate limit (429), and model/response errors do not
            # trip the transient availability circuit breaker.
            raise
        self._circuit_breaker.record_success()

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

    def _build_request_body(self, prompt: GenerationPromptPayload) -> dict[str, Any]:
        return {
            "model": self._model,
            "temperature": prompt.temperature,
            "max_tokens": prompt.max_output_tokens,
            "response_format": {"type": "json_object"},
            "messages": [
                {"role": "system", "content": prompt.system_instruction},
                {"role": "user", "content": prompt.user_prompt},
            ],
        }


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
        circuit_breaker: ProviderCircuitBreaker | None = None,
    ) -> None:
        super().__init__(
            api_key=api_key,
            model=model.strip() or "llama-3.3-70b-versatile",
            base_url=base_url or "https://api.groq.com/openai/v1",
            timeout_seconds=timeout_seconds,
            http_client=http_client,
            circuit_breaker=circuit_breaker,
        )

    @property
    def provider_name(self) -> str:
        return "groq"

    def _build_request_body(self, prompt: GenerationPromptPayload) -> dict[str, Any]:
        is_reasoning = _is_groq_reasoning_model(self._model)
        max_completion_tokens = (
            min(
                _MAX_REASONING_COMPLETION_TOKENS,
                max(prompt.max_output_tokens, _MIN_REASONING_COMPLETION_TOKENS),
            )
            if is_reasoning
            else prompt.max_output_tokens
        )
        body: dict[str, Any] = {
            "model": self._model,
            "temperature": prompt.temperature,
            "max_completion_tokens": max_completion_tokens,
            "response_format": {"type": "json_object"},
            "messages": [
                {"role": "system", "content": prompt.system_instruction},
                {"role": "user", "content": prompt.user_prompt},
            ],
        }
        if is_reasoning:
            # Groq reasoning models (e.g. openai/gpt-oss-120b) spend completion
            # tokens on internal thinking before emitting JSON. Low reasoning
            # effort prevents token-budget exhaustion and HTTP 400
            # `json_validate_failed` with empty `failed_generation`.
            body["reasoning_effort"] = "low"
        return body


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

    err_info = _extract_sanitized_provider_error(response) if response.status_code != 200 else {}

    if response.status_code in {401, 403}:
        logger.error(
            "AI generation provider rejected credentials.",
            extra={
                "extra_fields": {
                    "event": "generation_auth_error",
                    "provider": provider_name,
                    "status_code": response.status_code,
                    **err_info,
                }
            },
        )
        raise GenerationProviderAuthError(
            "AI lyrics generation provider rejected credentials.",
            provider=provider_name,
        )
    if response.status_code == 400 and _is_provider_auth_400(response):
        logger.error(
            "AI generation provider rejected API key with HTTP 400.",
            extra={
                "extra_fields": {
                    "event": "generation_auth_error",
                    "provider": provider_name,
                    "status_code": 400,
                    **err_info,
                }
            },
        )
        raise GenerationProviderAuthError(
            "AI lyrics generation provider rejected the configured API key.",
            provider=provider_name,
        )
    if response.status_code == 404 or (
        response.status_code == 400 and _is_unsupported_model_400(response)
    ):
        logger.error(
            "Configured AI generation model is unavailable or unsupported.",
            extra={
                "extra_fields": {
                    "event": "generation_model_error",
                    "provider": provider_name,
                    "status_code": response.status_code,
                    **err_info,
                }
            },
        )
        raise GenerationProviderModelError(
            "Configured AI lyrics generation model is unavailable or unsupported by the provider.",
            provider=provider_name,
            error_code=err_info.get("error_code"),
        )
    if response.status_code == 429:
        retry_after = _parse_retry_after(response.headers.get("retry-after"))
        logger.warning(
            "AI generation provider rate limit exceeded.",
            extra={
                "extra_fields": {
                    "event": "generation_rate_limited",
                    "provider": provider_name,
                    "retry_after_seconds": retry_after,
                    **err_info,
                }
            },
        )
        raise GenerationProviderRateLimitError(
            "AI lyrics generation provider rate limit exceeded.",
            provider=provider_name,
            retry_after_seconds=retry_after,
        )
    if response.status_code == 400:
        logger.warning(
            "AI generation provider rejected the request with HTTP 400.",
            extra={
                "extra_fields": {
                    "event": "generation_invalid_request",
                    "provider": provider_name,
                    "status_code": 400,
                    **err_info,
                }
            },
        )
        error_code = err_info.get("error_code")
        if error_code == "json_validate_failed":
            safe_msg = (
                "AI lyrics generation provider could not format structured lyrics output. "
                "Please try again."
            )
        else:
            safe_msg = "AI lyrics generation request was rejected by the provider."
        raise GenerationProviderInvalidRequestError(
            safe_msg,
            provider=provider_name,
            error_code=error_code,
            error_type=err_info.get("error_type"),
        )
    if response.status_code >= 500:
        logger.warning(
            "AI generation provider returned upstream server error.",
            extra={
                "extra_fields": {
                    "event": "generation_upstream_5xx",
                    "provider": provider_name,
                    "status_code": response.status_code,
                    **err_info,
                }
            },
        )
        raise GenerationProviderUnavailableError(
            f"AI lyrics generation provider returned HTTP {response.status_code}.",
            provider=provider_name,
        )
    if response.status_code != 200:
        logger.warning(
            "AI generation provider returned unexpected HTTP status.",
            extra={
                "extra_fields": {
                    "event": "generation_unexpected_status",
                    "provider": provider_name,
                    "status_code": response.status_code,
                    **err_info,
                }
            },
        )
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


def _extract_sanitized_provider_error(response: httpx.Response) -> dict[str, str]:
    """Extract safe diagnostic fields from an upstream error response without secrets."""
    info: dict[str, str] = {}
    req_id = response.headers.get("x-request-id") or response.headers.get("request-id")
    if req_id and req_id.strip():
        info["provider_request_id"] = req_id.strip()[:128]

    try:
        payload = response.json()
    except ValueError:
        return info
    if not isinstance(payload, dict):
        return info
    err = payload.get("error")
    if not isinstance(err, dict):
        return info

    raw_type = err.get("type")
    if isinstance(raw_type, str) and raw_type.strip():
        info["error_type"] = raw_type.strip()[:80]
    raw_code = err.get("code")
    if isinstance(raw_code, str) and raw_code.strip():
        info["error_code"] = raw_code.strip()[:80]
    raw_msg = err.get("message")
    if isinstance(raw_msg, str) and raw_msg.strip():
        sanitized = _SECRET_TOKEN_RE.sub("[REDACTED]", raw_msg.strip())
        info["error_message"] = sanitized[:300]
    return info


def _parse_retry_after(raw: str | None) -> int | None:
    if not raw:
        return None
    try:
        value = int(raw.strip())
        return value if value > 0 else None
    except ValueError:
        return None
