"""Environment-based configuration for the Cadence Python Lyrics Service.

Separates development/test and production settings, keeps secrets out of source
code, and enforces strict startup validation when ``SERVICE_ENV=production``.
"""

from __future__ import annotations

from functools import lru_cache
from typing import Literal
from urllib.parse import urlparse

from pydantic import Field, SecretStr, field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

ServiceEnvironment = Literal["development", "staging", "production", "test"]
LogLevel = Literal["DEBUG", "INFO", "WARNING", "ERROR", "CRITICAL"]
LyricsProviderName = Literal["lrclib", "musixmatch", "none"]
LyricsGenerationProviderName = Literal["gemini", "openai", "groq", "none"]

_PLACEHOLDER_PATTERNS: tuple[str, ...] = (
    "replace-with",
    "replace_with",
    "changeme",
    "your-api-key",
    "your_api_key",
    "example",
    "placeholder",
    "test-secret",
)
_LOCAL_HOSTS: frozenset[str] = frozenset(
    {"localhost", "127.0.0.1", "0.0.0.0", "::1"}  # noqa: S104
)
_MIN_PROD_API_KEY_LENGTH = 32


class Settings(BaseSettings):
    """Validated runtime settings loaded from environment variables or ``.env``."""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    service_name: str = Field(
        default="cadence-python-lyrics-service",
        min_length=1,
        max_length=100,
    )
    service_version: str = Field(default="0.5.0", min_length=1, max_length=32)
    service_host: str = Field(default="127.0.0.1", min_length=1)
    service_port: int = Field(default=8001, ge=1, le=65535)
    service_env: ServiceEnvironment = Field(default="development")

    internal_api_key: SecretStr = Field(default=SecretStr(""))
    dart_backend_url: str = Field(default="http://127.0.0.1:8080")

    request_timeout: float = Field(default=35.0, gt=0.0, le=120.0)
    max_request_body_bytes: int = Field(
        default=1_048_576,  # 1 MiB
        ge=1024,
        le=10_485_760,
    )
    cors_allowed_origins: str = Field(default="")
    log_level: LogLevel = Field(default="INFO")

    # Stage 2: Lyrics Provider & Matching Configuration
    lyrics_provider: LyricsProviderName = Field(default="lrclib")
    lyrics_provider_api_key: SecretStr = Field(default=SecretStr(""))
    lyrics_provider_base_url: str = Field(default="")
    lyrics_provider_user_agent: str = Field(
        default="CadenceAI/0.2.0 (https://github.com/cadence-ai/cadence-music)",
        min_length=3,
        max_length=200,
    )
    lyrics_request_timeout_seconds: float = Field(default=8.0, gt=0.0, le=60.0)
    lyrics_match_confidence_threshold: float = Field(default=0.72, ge=0.5, le=1.0)
    lyrics_cache_ttl_seconds: int = Field(default=300, ge=0, le=86400)
    lyrics_cache_max_entries: int = Field(default=512, ge=1, le=10000)

    # Stage 3: AI Lyrics Generation Provider Configuration
    lyrics_generation_provider: LyricsGenerationProviderName = Field(default="groq")
    lyrics_generation_api_key: SecretStr = Field(default=SecretStr(""))
    groq_api_key: SecretStr = Field(default=SecretStr(""))
    lyrics_generation_model: str = Field(default="", max_length=128)
    lyrics_generation_base_url: str = Field(default="")
    lyrics_generation_timeout_seconds: float = Field(default=25.0, gt=0.0, le=90.0)
    lyrics_generation_max_output_tokens: int = Field(default=1024, ge=128, le=4096)
    lyrics_generation_temperature: float = Field(default=0.85, ge=0.0, le=1.5)

    @field_validator("service_env", mode="before")
    @classmethod
    def _normalize_service_env(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip().lower()
        return value

    @field_validator("lyrics_provider", "lyrics_generation_provider", mode="before")
    @classmethod
    def _normalize_lyrics_provider(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip().lower()
        return value

    @field_validator("log_level", mode="before")
    @classmethod
    def _normalize_log_level(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip().upper()
        return value

    @field_validator(
        "dart_backend_url",
        "lyrics_provider_base_url",
        "lyrics_generation_base_url",
    )
    @classmethod
    def _validate_optional_http_url(cls, value: str) -> str:
        cleaned = value.strip().rstrip("/")
        if not cleaned:
            return ""
        parsed = urlparse(cleaned)
        if parsed.scheme not in {"http", "https"} or not parsed.netloc:
            raise ValueError("URL must be a valid http:// or https:// address.")
        return cleaned

    @model_validator(mode="after")
    def _validate_environment_rules(self) -> Settings:
        if self.service_env == "production":
            api_key = self.internal_api_key.get_secret_value().strip()
            if len(api_key) < _MIN_PROD_API_KEY_LENGTH:
                raise ValueError(
                    "INTERNAL_API_KEY is required in production and must be at least "
                    f"{_MIN_PROD_API_KEY_LENGTH} characters long."
                )
            lowered_key = api_key.lower()
            if any(pattern in lowered_key for pattern in _PLACEHOLDER_PATTERNS):
                raise ValueError(
                    "INTERNAL_API_KEY must not use a template or placeholder value in production."
                )

            if not self.dart_backend_url:
                raise ValueError("DART_BACKEND_URL is required in production.")
            parsed_backend = urlparse(self.dart_backend_url)
            if parsed_backend.scheme != "https":
                raise ValueError("DART_BACKEND_URL must use https:// in production.")
            if (parsed_backend.hostname or "").lower() in _LOCAL_HOSTS:
                raise ValueError("DART_BACKEND_URL cannot point to localhost in production.")

            if self.lyrics_provider_base_url:
                parsed_provider = urlparse(self.lyrics_provider_base_url)
                if parsed_provider.scheme != "https":
                    raise ValueError("LYRICS_PROVIDER_BASE_URL must use https:// in production.")
                if (parsed_provider.hostname or "").lower() in _LOCAL_HOSTS:
                    raise ValueError(
                        "LYRICS_PROVIDER_BASE_URL cannot point to localhost in production."
                    )

            if self.lyrics_generation_base_url:
                parsed_gen = urlparse(self.lyrics_generation_base_url)
                if parsed_gen.scheme != "https":
                    raise ValueError("LYRICS_GENERATION_BASE_URL must use https:// in production.")
                if (parsed_gen.hostname or "").lower() in _LOCAL_HOSTS:
                    raise ValueError(
                        "LYRICS_GENERATION_BASE_URL cannot point to localhost in production."
                    )

            if "*" in self.parsed_cors_origins:
                raise ValueError("Wildcard CORS origin '*' is forbidden in production.")

        return self

    @property
    def is_production(self) -> bool:
        return self.service_env == "production"

    @property
    def is_development(self) -> bool:
        return self.service_env == "development"

    @property
    def has_internal_api_key(self) -> bool:
        return bool(self.internal_api_key.get_secret_value().strip())

    @property
    def resolved_provider_base_url(self) -> str:
        if self.lyrics_provider_base_url:
            return self.lyrics_provider_base_url
        if self.lyrics_provider == "lrclib":
            return "https://lrclib.net"
        if self.lyrics_provider == "musixmatch":
            return "https://api.musixmatch.com/ws/1.1"
        return ""

    @property
    def resolved_generation_base_url(self) -> str:
        if self.lyrics_generation_base_url:
            return self.lyrics_generation_base_url
        if self.lyrics_generation_provider == "gemini":
            return "https://generativelanguage.googleapis.com/v1beta"
        if self.lyrics_generation_provider == "openai":
            return "https://api.openai.com/v1"
        if self.lyrics_generation_provider == "groq":
            return "https://api.groq.com/openai/v1"
        return ""

    @property
    def resolved_generation_api_key(self) -> str:
        """Return the active generation provider API key without exposing it in repr."""
        if self.lyrics_generation_provider == "groq":
            primary = self.groq_api_key.get_secret_value().strip()
            if primary:
                return primary
            return self.lyrics_generation_api_key.get_secret_value().strip()
        if self.lyrics_generation_provider in {"gemini", "openai"}:
            return self.lyrics_generation_api_key.get_secret_value().strip()
        return ""

    @property
    def effective_generation_request_timeout(self) -> float:
        """Middleware timeout for AI generation routes, always exceeding LLM timeout."""
        return min(120.0, max(self.request_timeout, self.lyrics_generation_timeout_seconds + 8.0))

    @property
    def generation_config_warning(self) -> str | None:
        """Return a safe, secret-free diagnostic warning if generation config looks invalid."""
        if self.lyrics_generation_provider == "none":
            return None
        key = self.resolved_generation_api_key
        env_var_name = (
            "GROQ_API_KEY"
            if self.lyrics_generation_provider == "groq"
            else "LYRICS_GENERATION_API_KEY"
        )
        if not key:
            return f"{env_var_name} is not set."
        lowered = key.lower()
        if any(pattern in lowered for pattern in _PLACEHOLDER_PATTERNS):
            return f"{env_var_name} appears to be a placeholder value."
        if (
            self.lyrics_generation_provider == "gemini"
            and not self.lyrics_generation_base_url
            and not key.startswith("AIza")
        ):
            return (
                "LYRICS_GENERATION_API_KEY does not match the standard Google Gemini "
                "API key prefix ('AIza...')."
            )
        if (
            self.lyrics_generation_provider == "groq"
            and not self.lyrics_generation_base_url
            and not key.startswith("gsk_")
        ):
            return "GROQ_API_KEY does not match the standard Groq API key prefix ('gsk_...')."
        return None

    @property
    def resolved_generation_model(self) -> str:
        if self.lyrics_generation_model.strip():
            return self.lyrics_generation_model.strip()
        if self.lyrics_generation_provider == "gemini":
            return "gemini-flash-latest"
        if self.lyrics_generation_provider == "openai":
            return "gpt-4o-mini"
        if self.lyrics_generation_provider == "groq":
            return "llama-3.3-70b-versatile"
        return ""

    @property
    def parsed_cors_origins(self) -> list[str]:
        if not self.cors_allowed_origins.strip():
            return []
        return [
            origin.strip().rstrip("/")
            for origin in self.cors_allowed_origins.split(",")
            if origin.strip()
        ]


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    """Return cached runtime settings loaded from the environment."""
    return Settings()
