"""Base abstraction and typed exceptions for AI lyrics generation providers."""

from __future__ import annotations

from abc import ABC, abstractmethod
from dataclasses import dataclass


class GenerationProviderError(Exception):
    """Base exception for AI lyrics generation provider failures."""

    def __init__(self, message: str, *, provider: str) -> None:
        super().__init__(message)
        self.message = message
        self.provider = provider


class GenerationProviderUnavailableError(GenerationProviderError):
    """Raised when the AI provider is unconfigured, disabled, or unreachable."""


class GenerationProviderAuthError(GenerationProviderError):
    """Raised when AI provider credentials are rejected."""


class GenerationProviderRateLimitError(GenerationProviderError):
    """Raised when the AI provider enforces rate limits (HTTP 429)."""

    def __init__(
        self,
        message: str,
        *,
        provider: str,
        retry_after_seconds: int | None = None,
    ) -> None:
        super().__init__(message, provider=provider)
        self.retry_after_seconds = retry_after_seconds


class GenerationProviderTimeoutError(GenerationProviderError):
    """Raised when the AI provider request exceeds the configured timeout."""


class GenerationProviderResponseError(GenerationProviderError):
    """Raised when the AI provider returns malformed, blocked, or empty content."""


class GenerationProviderInvalidRequestError(GenerationProviderResponseError):
    """Raised when the AI provider rejects the request payload (HTTP 400)."""

    def __init__(
        self,
        message: str,
        *,
        provider: str,
        error_code: str | None = None,
        error_type: str | None = None,
    ) -> None:
        super().__init__(message, provider=provider)
        self.error_code = error_code
        self.error_type = error_type


class GenerationProviderModelError(GenerationProviderResponseError):
    """Raised when the configured AI model is unavailable, unsupported, or retired."""

    def __init__(
        self,
        message: str,
        *,
        provider: str,
        error_code: str | None = None,
    ) -> None:
        super().__init__(message, provider=provider)
        self.error_code = error_code


@dataclass(frozen=True, slots=True)
class GenerationPromptPayload:
    """Structured prompt & generation parameters passed to an AI provider."""

    system_instruction: str
    user_prompt: str
    max_output_tokens: int
    temperature: float


@dataclass(frozen=True, slots=True)
class ProviderGenerationResult:
    """Raw structured text output returned by an AI generation provider."""

    provider: str
    model: str
    raw_text: str


class BaseGenerationProvider(ABC):
    """Abstract interface for external AI lyrics generation providers."""

    @property
    @abstractmethod
    def provider_name(self) -> str:
        """Stable lowercase provider identifier (e.g., ``gemini``, ``openai``, ``none``)."""

    @property
    @abstractmethod
    def model_name(self) -> str:
        """Configured model identifier (e.g., ``gemini-2.0-flash``)."""

    @property
    @abstractmethod
    def is_configured(self) -> bool:
        """True when all required credentials and endpoints are configured."""

    @abstractmethod
    async def generate(
        self,
        prompt: GenerationPromptPayload,
    ) -> ProviderGenerationResult:
        """Invoke the configured AI model asynchronously and return raw text."""
