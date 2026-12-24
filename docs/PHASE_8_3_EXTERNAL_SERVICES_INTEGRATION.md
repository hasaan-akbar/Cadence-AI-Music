# Phase 8.3 — Production Database, AI & Third-Party Service Integration Report

This document summarizes external service resilience improvements, live connectivity probe results, separate Python Lyrics Service deployment procedures, and remaining manual configuration for **Cadence AI Music**.

---

## 1. Service Connectivity Report (Live Network vs. Local Automated)

> **Policy:** Mocked unit tests are never treated as proof of live production integration. Below, every service is explicitly classified by actual live probe outcome.

| Service | Live Probe Outcome (from local workstation) | Live from Deployed Render Backend | Status & Notes |
| --- | --- | --- | --- |
| **Jamendo API v3.0** | **VERIFIED LIVE** (`trending=3`, `search("piano")=1`, `track_detail=found`, `genres=32`, valid `https://*.jamendo.com` stream & artwork URLs) | Pending Render deploy | Credentials valid; HTTPS streaming, artwork, search, trending, track detail, and genres verified live. |
| **MongoDB Atlas (`cadence_music` / `cadence_media`)** | **FAILED LIVE** (`MongoDartError`; local `.env` also resolved `database=cadence_prod`) | Pending Render deploy | Likely IP allowlist restriction or stale credentials in local `.env`. Must configure production `MONGODB_URI` + `MONGODB_DATABASE=cadence_music` on Render and allowlist Render egress IPs in Atlas. |
| **AI Assistant Provider** | **FAILED LIVE** (`ServiceUnavailableException: ai_provider_error` with `resolved_provider=openai`, `resolved_model=groq`) | Pending Render deploy | Local `.env` has `AI_MODEL=groq` (a provider name, not a valid model ID such as `llama-3.3-70b-versatile`, `gpt-4o-mini`, or `gemini-2.0-flash`). Safe fallback to `catalog_assistant` verified in resilience tests. |
| **Python Lyrics Service (FastAPI)** | **NOT RUNNING AT CONFIGURED URL** (`HTTP 404` on `/health/ready`) | Pending separate Render deploy | Service code & 14/14 pytest checks pass locally, but service is not yet deployed to an HTTPS production URL. |
| **Render Dart Shelf Backend** | **UNREACHABLE** (`https://cadence-ai-music.onrender.com/health` closed connection) | **Not yet deployed** | Requires manual Render Dashboard setup (see `docs/PHASE_8_2_RENDER_DEPLOYMENT.md`). |

---

## 2. External Service Resilience Improvements Implemented

1. **Shared Circuit Breaker (`backend/lib/src/security/circuit_breaker.dart`)**
   - Deterministic `closed` → `open` → `halfOpen` → `closed` state machine (`failureThreshold: 5`, `resetTimeout: 30s`).
   - Prevents cascading timeouts and socket exhaustion during sustained third-party outages.
2. **Jamendo Service (`backend/lib/src/modules/music/services/jamendo_service.dart`)**
   - Protected with `CircuitBreaker` (`jamendo_circuit_open` fast-fail while fresh in-memory cache entries continue serving).
   - Retries only idempotent `GET` requests (up to 2 transient retries with backoff on `429`, `5xx`, timeouts, socket/HTTP errors).
   - Validates HTTPS streaming URLs (`*.jamendo.com`), respects download/license metadata, and never exposes `JAMENDO_CLIENT_ID`.
3. **AI Assistant Gateway (`backend/lib/src/modules/assistant/services/assistant_ai_gateway.dart`)**
   - Supports only existing providers (`gemini`, `openai`, `python_agent`, `catalog_assistant`).
   - Enforces `HttpClient.connectionTimeout` + per-request timeout, handles `TlsException` (`ai_tls_error`) and `HttpException` (`ai_http_error`), and never blindly retries non-idempotent LLM `POST` requests.
   - Integrates `CircuitBreaker` + safe `fallbackToCatalogOnOutage` (default `true`) so external provider outages degrade gracefully to `catalog_assistant` without leaking API keys or internal errors.
   - Surfaces rate limits (`429 TooManyRequestsException`) cleanly and releases owned sockets on shutdown (`close()`).
4. **Python Lyrics Gateway (`backend/lib/src/modules/lyrics/services/python_lyrics_gateway.dart`)**
   - Protected with `CircuitBreaker` (`lyrics_service_circuit_open`), `followRedirects = false`, and explicit `TlsException` handling (`lyrics_service_tls_error`).
   - Retries at most once for idempotent `identifyLyrics` and `transliterateLyrics` calls on transient transport/`502`/`503`/`504` failures; **never** retries non-idempotent `generateLyrics` calls.
   - Releases owned sockets on shutdown (`close()`).
5. **Sanitized Service Availability Monitoring (`backend/lib/src/modules/health/health_controller.dart` & `backend/bin/server.dart`)**
   - `GET /api/v1/health` now includes a sanitized `services` object (`jamendo`, `aiAssistant`, `lyricsService`) showing configuration status and circuit breaker state without exposing any URLs, API keys, or secrets.
   - `GET /health` remains DB-independent for Render liveness; `GET /ready` remains strict MongoDB Atlas readiness.

---

## 3. Separate Deployment Procedure for Python Lyrics Service

The Python Lyrics Service (`cadence_ai/python_lyrics_service`) remains an **independent FastAPI microservice** and must NOT be merged into the Dart Shelf backend.

### Render Service Settings
| Setting | Value |
| --- | --- |
| **Service Name** | `cadence-python-lyrics-service` |
| **Root Directory** | `python_lyrics_service` |
| **Runtime** | `Docker` |
| **Dockerfile Path** | `./Dockerfile` (honors Render-injected `PORT`) |
| **Health Check Path** | `/health/live` |

### Required Python Service Environment Variables
| Key | Value / Format | Notes |
| --- | --- | --- |
| `SERVICE_ENV` | `production` | Disables `/docs`, `/redoc`, `/openapi.json`; enforces strict validation. |
| `SERVICE_HOST` | `0.0.0.0` | Container bind address. |
| `LOG_LEVEL` | `INFO` | Redacted JSON logs. |
| `INTERNAL_API_KEY` | `>= 32` random chars | **Manual secret.** Must match `LYRICS_SERVICE_API_KEY` on `cadence-ai-backend`. |
| `DART_BACKEND_URL` | `https://<your-dart-backend>.onrender.com` | **Manual.** Must be non-local HTTPS. |
| `CORS_ALLOWED_ORIGINS` | `""` *(empty)* | Server-to-server only (`*` is rejected in production). |
| `LYRICS_PROVIDER` | `lrclib` | `lrclib` (no key needed), `musixmatch` (needs `LYRICS_PROVIDER_API_KEY`), or `none`. |
| `LYRICS_GENERATION_PROVIDER` | `none` *(or `gemini`/`openai`)* | If set to `gemini` or `openai`, configure `LYRICS_GENERATION_API_KEY` and optional `LYRICS_GENERATION_MODEL`. |

### Wiring Dart Backend to Python Lyrics Service
Once `cadence-python-lyrics-service` is live, set on `cadence-ai-backend` in Render:
- `LYRICS_SERVICE_BASE_URL=https://<your-python-lyrics-service>.onrender.com`
- `LYRICS_SERVICE_API_KEY=<exact same >= 32 char secret as INTERNAL_API_KEY>`
- `LYRICS_SERVICE_TIMEOUT_SECONDS=12`

---

## 4. Remaining Manual Configuration & Failure Remediation

1. **Deploy Dart Shelf Backend to Render** (`cadence-ai-backend`) with `MONGODB_DATABASE=cadence_music` and valid `MONGODB_URI`, `JWT_SECRET`, `JAMENDO_CLIENT_ID`.
2. **Fix MongoDB Atlas Connectivity**: Confirm your Atlas cluster credentials and allowlist Render's outbound IPs in **MongoDB Atlas → Network Access** (confirming `cadence_music` collections, indexes, and `cadence_media` GridFS bucket are reachable via `GET /ready`).
3. **Fix AI Provider Configuration**: Set a valid `AI_PROVIDER` (`gemini` or `openai`), `AI_API_KEY`, `AI_API_BASE_URL` (e.g., `https://api.groq.com/openai/v1` if using Groq's OpenAI-compatible API), and a **real model ID** in `AI_MODEL` (e.g., `llama-3.3-70b-versatile`, `gpt-4o-mini`, or `gemini-2.0-flash` — not `groq`).
4. **Deploy Python Lyrics Service** (optional but recommended for full lyrics retrieval/generation/transliteration) using the separate Render procedure above, then set `LYRICS_SERVICE_BASE_URL` and `LYRICS_SERVICE_API_KEY` on `cadence-ai-backend`.
5. **Run Full Production E2E Verification** (`Flutter → Render Dart Shelf Backend → MongoDB Atlas / AI Provider / Jamendo / Python Lyrics Service`) once Render services are live.
