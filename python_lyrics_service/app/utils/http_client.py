"""Reusable async HTTPX client factory for internal service communication."""

from __future__ import annotations

import httpx

from app.core.config import Settings


def create_internal_http_client(settings: Settings) -> httpx.AsyncClient:
    """Create an async HTTPX client configured with timeout and safe defaults.

    Intended for future internal callbacks or health probes against the
    existing Dart Shelf backend when explicitly enabled in later stages.
    """
    timeout = httpx.Timeout(
        timeout=settings.request_timeout,
        connect=min(5.0, settings.request_timeout),
    )
    headers = {
        "Accept": "application/json",
        "User-Agent": f"{settings.service_name}/{settings.service_version}",
    }
    return httpx.AsyncClient(
        base_url=settings.dart_backend_url or None,
        timeout=timeout,
        headers=headers,
        follow_redirects=False,
    )


def create_external_http_client(settings: Settings) -> httpx.AsyncClient:
    """Create an async HTTPX client for outbound third-party provider APIs.

    Deliberately omits ``base_url`` so external provider calls (LRCLIB, Groq,
    OpenAI, Gemini) never inherit ``DART_BACKEND_URL``.
    """
    max_timeout = max(
        settings.lyrics_request_timeout_seconds,
        settings.lyrics_generation_timeout_seconds,
        settings.request_timeout,
    )
    timeout = httpx.Timeout(
        timeout=max_timeout,
        connect=min(8.0, max_timeout),
    )
    headers = {
        "Accept": "application/json",
        "User-Agent": f"{settings.service_name}/{settings.service_version}",
    }
    return httpx.AsyncClient(
        timeout=timeout,
        headers=headers,
        follow_redirects=False,
    )
