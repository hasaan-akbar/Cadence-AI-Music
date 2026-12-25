"""Factory resolving the configured AI lyrics generation provider."""

from __future__ import annotations

import httpx

from app.core.config import Settings
from app.providers.ai_generation_provider import (
    DisabledGenerationProvider,
    GeminiGenerationProvider,
    GroqGenerationProvider,
    OpenAiGenerationProvider,
)
from app.providers.base_generation_provider import BaseGenerationProvider


def create_generation_provider(
    settings: Settings,
    *,
    http_client: httpx.AsyncClient | None = None,
) -> BaseGenerationProvider:
    """Instantiate the configured AI generation provider from environment settings."""
    provider = settings.lyrics_generation_provider
    api_key = settings.resolved_generation_api_key
    if provider == "gemini":
        return GeminiGenerationProvider(
            api_key=api_key,
            model=settings.resolved_generation_model,
            base_url=settings.resolved_generation_base_url,
            timeout_seconds=settings.lyrics_generation_timeout_seconds,
            http_client=http_client,
        )
    if provider == "openai":
        return OpenAiGenerationProvider(
            api_key=api_key,
            model=settings.resolved_generation_model,
            base_url=settings.resolved_generation_base_url,
            timeout_seconds=settings.lyrics_generation_timeout_seconds,
            http_client=http_client,
        )
    if provider == "groq":
        return GroqGenerationProvider(
            api_key=api_key,
            model=settings.resolved_generation_model,
            base_url=settings.resolved_generation_base_url,
            timeout_seconds=settings.lyrics_generation_timeout_seconds,
            http_client=http_client,
        )
    return DisabledGenerationProvider()
