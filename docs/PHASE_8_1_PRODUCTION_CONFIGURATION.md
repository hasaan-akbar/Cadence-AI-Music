# Phase 8.1 — Production Environment Configuration & Deployment Preparation

This document defines the production environment configuration, environment separation rules, security controls, manual secret checklist, and pre-deployment prerequisites for **Cadence AI Music**.

> **Scope:** Phase 8.1 prepares configuration, validation, container/blueprint definitions, and documentation only. No production deployment is executed in this phase.

---

## 1. Architecture & Environment Separation

Cadence AI consists of three runtime components with strict separation between **Development** and **Production**:

| Component | Location | Development Runtime | Production Runtime |
| --- | --- | --- | --- |
| **Flutter Client** | `cadence_ai/` | `CADENCE_ENV=development` (default in debug/profile) → `http://127.0.0.1:8080` | `CADENCE_ENV=production` (default in `--release`) → deployed `https://` backend URL |
| **Dart Shelf Backend** | `cadence_ai/backend/` | `APP_ENV=development`, loads `.env`, `cadence_music` DB, permissive local CORS (`*`), HTTP allowed | `APP_ENV=production`, ignores local `.env` by default, `cadence_prod` DB on MongoDB Atlas, `ENFORCE_HTTPS=true`, strict CORS, startup fail-fast validation |
| **Python Lyrics Service** | `cadence_ai/python_lyrics_service/` | `SERVICE_ENV=development`, loads `.env`, binds `127.0.0.1:8001`, Swagger `/docs` enabled | `SERVICE_ENV=production`, binds `0.0.0.0:${PORT:-${SERVICE_PORT:-8001}}`, Swagger/OpenAPI disabled, strict `INTERNAL_API_KEY` & HTTPS upstream validation |

### Safeguards Against Accidental Development Fallback

1. **Dart Backend (`EnvironmentConfig.load`)**: When the host/container process environment sets `APP_ENV=production`, loading a local `.env` file is skipped automatically so production cannot accidentally inherit local development credentials.
2. **Dart Backend (`AppConfig.validateForStartup` & `JamendoEnvironment.validate`)**: In production, startup fails fast (without printing secret values) if:
   - `MONGODB_URI` is empty, targets `localhost`/`127.0.0.1`/`::1`/`0.0.0.0`, lacks `mongodb://` or `mongodb+srv://`, or contains template placeholders (`<db_username>`, `<db_password>`, `<cluster-host>`).
   - `MONGODB_DATABASE` is empty or conflicts with the database name embedded in `MONGODB_URI`.
   - `JWT_SECRET` is shorter than 32 characters or contains placeholder strings (`replace_with`, `changeme`, `change_me`, `your_secret`).
   - `CORS_ALLOWED_ORIGINS` contains `*`, non-HTTPS origins, or loopback hosts.
   - `JAMENDO_CLIENT_ID` is empty or a template placeholder (`YOUR_CLIENT_ID`), or `JAMENDO_API_BASE_URL` is non-HTTPS/local.
   - `LYRICS_SERVICE_BASE_URL` is configured without a strong (`>= 32` chars, non-placeholder) `LYRICS_SERVICE_API_KEY`, or uses HTTP/unsafe URLs.
   - `AI_API_KEY` uses a template placeholder, or `AI_AGENT_BASE_URL` / `AI_API_BASE_URL` fails SSRF/HTTPS validation.
3. **Python Lyrics Service (`Settings`)**: In `SERVICE_ENV=production`, startup fails fast if `INTERNAL_API_KEY` is `< 32` chars or a placeholder, if `DART_BACKEND_URL` (or optional provider base URLs) is non-HTTPS or targets localhost, or if `CORS_ALLOWED_ORIGINS` includes `*`.
4. **Flutter Client (`AppEnvironmentConfig` & `ApiClient`)**: In production, `ApiClient` validates the base URL before every request and blocks `http://`, `localhost`, `127.x.x.x`, `::1`, `.local`, and RFC1918 private LAN IPs (`10.x`, `192.168.x`, `172.16-31.x`, `169.254.x`). Android release/profile builds also enforce `cleartextTrafficPermitted="false"` via `android/app/src/main/res/xml/network_security_config.xml`.

---

## 2. Dart Shelf Backend Environment Variables (`cadence_ai/backend`)

Reference template: `backend/.env.example`  
Deployment blueprint: `backend/render.yaml`  
Container image: `backend/Dockerfile`

| Variable | Required in Prod | Safe Production Default | Notes / Validation |
| --- | --- | --- | --- |
| `APP_ENV` | Yes | `production` | Enables strict startup validation, HSTS, HTTPS enforcement, and production DB default. |
| `APP_HOST` | Yes | `0.0.0.0` | Required for container networking. |
| `PORT` | Platform-injected | `8080` | Takes precedence over `APP_PORT`. Injected automatically by Render/Railway/Cloud Run/Fly.io. |
| `MONGODB_URI` | **Yes (Manual Secret)** | *(none)* | MongoDB Atlas `mongodb+srv://...` URI. Omit path DB or match `MONGODB_DATABASE`. |
| `MONGODB_DATABASE` | Yes | `cadence_prod` | Separate production database from dev (`cadence_music`). |
| `MONGODB_GRIDFS_BUCKET` | No | `cadence_media` | GridFS bucket for user-uploaded audio and artwork. |
| `JWT_SECRET` | **Yes (Manual Secret)** | *(none)* | `>= 32` random characters (e.g., `openssl rand -base64 48`). |
| `JWT_ACCESS_TOKEN_EXPIRY` | No | `15m` | Short-lived access token TTL. |
| `JWT_REFRESH_TOKEN_EXPIRY` | No | `30d` | Refresh token TTL with server-side session tracking. |
| `CORS_ALLOWED_ORIGINS` | No | `""` (empty) | Empty blocks arbitrary browser origins while allowing native Flutter mobile/desktop clients. Set exact comma-separated `https://` origins only if deploying Flutter Web. |
| `ENFORCE_HTTPS` | No | `true` (in prod) | Rejects proxied `X-Forwarded-Proto: http` requests with `426 https_required` (exempts `/health` and `/ready`). |
| `TRUSTED_PROXY_HOPS` | No | `1` (in prod) | Number of trusted reverse-proxy hops for `X-Forwarded-For` rate limiting. |
| `RATE_LIMIT_ENABLED` | No | `true` | Sliding-window rate limiting on auth, upload, AI, and general endpoints. |
| `JAMENDO_CLIENT_ID` | **Yes (Manual Secret)** | *(none)* | Jamendo API v3.0 client ID (server-side only). |
| `JAMENDO_API_BASE_URL` | No | `https://api.jamendo.com/v3.0` | Must be non-local HTTPS in production. |
| `JAMENDO_TIMEOUT_SECONDS` | No | `12` | Clamped to `3..30`. |
| `AI_PROVIDER` | No | `auto` | One of `auto`, `gemini`, `openai`, `python_agent`, `catalog_assistant`. |
| `AI_API_KEY` | Conditional (Manual Secret) | *(empty)* | Required if using external LLM (`gemini` or `openai`). Without it, falls back safely to `catalog_assistant`. |
| `AI_MODEL` | Conditional | Provider default | Defaults to `gemini-2.0-flash` (`gemini`) or `gpt-4o-mini` (`openai`). |
| `AI_API_BASE_URL` | Optional | Provider default | Custom HTTPS LLM endpoint (SSRF-validated). |
| `AI_AGENT_BASE_URL` | Optional | *(empty)* | HTTPS URL of an external Python AI Agent service (if deployed). |
| `AI_AGENT_SERVICE_TOKEN` | Conditional (Manual Secret) | *(empty)* | Service token for `AI_AGENT_BASE_URL`. |
| `AI_REQUEST_TIMEOUT_SECONDS` | No | `25` | Outbound AI request timeout. |
| `AI_MAX_PROMPT_LENGTH` | No | `1000` | Maximum prompt characters per assistant turn. |
| `AI_RATE_LIMIT_PER_MINUTE` | No | `20` | Per-user AI assistant rate limit. |
| `AI_CONVERSATION_HISTORY_LIMIT` | No | `12` | Clamped to `1..50`. |
| `AI_RECOMMENDATION_LIMIT` | No | `6` | Clamped to `1..20`. |
| `AI_PERSONALIZATION_ENABLED` | No | `true` | Set `false` to disable personalization signals. |
| `LYRICS_SERVICE_BASE_URL` | Optional (Manual) | *(empty)* | Deployed `https://` URL of `cadence-python-lyrics-service`. |
| `LYRICS_SERVICE_API_KEY` | Conditional (Manual Secret) | *(empty)* | Required (`>= 32` chars) if `LYRICS_SERVICE_BASE_URL` is set; must match `INTERNAL_API_KEY` on the Python service. |
| `LYRICS_SERVICE_TIMEOUT_SECONDS` | No | `12` | Clamped to `1..60`. |
| `EMAIL_HOST`, `EMAIL_PORT`, `EMAIL_USERNAME`, `EMAIL_PASSWORD`, `EMAIL_FROM` | Optional (Manual) | *(empty / 587)* | SMTP credentials for verification and password-reset emails. |
| `PAYMENT_PROVIDER`, `PAYMENT_WEBHOOK_SECRET` | Optional (Manual) | *(empty)* | Paid checkout stays safely disabled (`503`) until configured. |
| `AD_PROVIDER` | Optional (Manual) | *(empty)* | Sponsored audio stays inactive until configured. |

---

## 3. Python Lyrics Service Environment Variables (`cadence_ai/python_lyrics_service`)

Reference template: `python_lyrics_service/.env.example`  
Container image: `python_lyrics_service/Dockerfile` (honors platform-injected `PORT` before `SERVICE_PORT`).

| Variable | Required in Prod | Safe Production Default | Notes / Validation |
| --- | --- | --- | --- |
| `SERVICE_ENV` | Yes | `production` | Disables `/docs`, `/redoc`, `/openapi.json`; enforces strict validation. |
| `SERVICE_HOST` | Yes | `0.0.0.0` | Container bind address. |
| `PORT` / `SERVICE_PORT` | Platform-injected | `8001` | Docker `CMD` and `HEALTHCHECK` use `${PORT:-${SERVICE_PORT:-8001}}`. |
| `INTERNAL_API_KEY` | **Yes (Manual Secret)** | *(none)* | `>= 32` random chars; must match `LYRICS_SERVICE_API_KEY` on Dart backend. |
| `DART_BACKEND_URL` | **Yes (Manual)** | *(none)* | Deployed `https://` URL of `cadence-ai-backend` (no trailing slash, no localhost). |
| `CORS_ALLOWED_ORIGINS` | No | `""` (empty) | Keep empty for internal server-to-server traffic; `*` is forbidden in production. |
| `LOG_LEVEL` | No | `INFO` | Structured JSON logs with automatic header/secret redaction. |
| `LYRICS_PROVIDER` | No | `lrclib` | `lrclib` (no key required), `musixmatch` (needs `LYRICS_PROVIDER_API_KEY`), or `none`. |
| `LYRICS_PROVIDER_API_KEY` | Conditional (Manual Secret) | *(empty)* | Required only if `LYRICS_PROVIDER=musixmatch`. |
| `LYRICS_GENERATION_PROVIDER` | No | `none` (in `render.yaml`) | Set to `gemini` or `openai` when `LYRICS_GENERATION_API_KEY` is provided. |
| `LYRICS_GENERATION_API_KEY` | Conditional (Manual Secret) | *(empty)* | Required if `LYRICS_GENERATION_PROVIDER` is `gemini` or `openai`. |
| `LYRICS_GENERATION_MODEL` | Optional | Provider default | Defaults to `gemini-2.0-flash` or `gpt-4o-mini`. |
| `REQUEST_TIMEOUT`, `MAX_REQUEST_BODY_BYTES`, `LYRICS_*` | No | Built-in defaults | See `python_lyrics_service/.env.example`. |

---

## 4. Flutter Client Configuration (`cadence_ai`)

`AppEnvironmentConfig` (`lib/core/config/app_environment.dart`) and `ApiClient` (`lib/core/network/api_client.dart`) control environment selection at compile time via `--dart-define`:

### Development Build / Run (unchanged)
```bash
# Uses CADENCE_ENV=development -> http://127.0.0.1:8080 (with `adb reverse tcp:8080 tcp:8080` on USB Android)
flutter run

# Optional custom local backend URL
flutter run --dart-define=CADENCE_ENV=development --dart-define=CADENCE_API_BASE_URL=http://127.0.0.1:8080
```

### Production Build (HTTPS enforced)
```bash
# Android APK / App Bundle targeting deployed HTTPS backend
flutter build apk --release \
  --dart-define=CADENCE_ENV=production \
  --dart-define=CADENCE_API_BASE_URL=https://<your-deployed-backend-domain>

flutter build appbundle --release \
  --dart-define=CADENCE_ENV=production \
  --dart-define=CADENCE_API_BASE_URL=https://<your-deployed-backend-domain>
```

### Verified Client Security & Resilience Properties
- **No backend secrets in Flutter**: Zero occurrences of `MONGODB_URI`, `JWT_SECRET`, `JAMENDO_CLIENT_ID`, `AI_API_KEY`, or internal service keys in `lib/`.
- **HTTPS enforcement**: `AppEnvironmentConfig.validateBaseUrl` blocks HTTP and local/private hosts in production; Android release `network_security_config.xml` sets `cleartextTrafficPermitted="false"`.
- **Connectivity probing**: `ConnectivityService` derives its default DNS lookup host from `AppEnvironmentConfig.connectivityHost` (respecting custom production domains).
- **Authentication & refresh tokens**: `AuthRepository` stores tokens encrypted via Android Keystore (`SecureAuthStorageService`), proactively refreshes expiring JWTs (30s skew) via single-flight `POST /api/v1/auth/refresh`, clears credentials on `401`/`403`, and preserves offline sessions on transient network errors.
- **Network failure handling**: `ApiClient` enforces `15s` connect / `30s` receive timeouts, retries only idempotent `GET` requests (up to 2 retries on transient 5xx/socket/timeout errors), never retries mutations (`POST`/`PUT`/`PATCH`/`DELETE`), and classifies DNS/socket/TLS/HTTP errors into user-friendly messages while `AppLogger` redacts sensitive patterns.

---

## 5. Variables That Must Be Configured Manually Before Deployment

Configure these exclusively in your hosting provider's encrypted secrets/environment dashboard (never commit them to Git):

### Dart Shelf Backend (`cadence-ai-backend`)
1. `MONGODB_URI` — MongoDB Atlas SRV connection string for production cluster (`mongodb+srv://...`).
2. `JWT_SECRET` — Cryptographically random string, `>= 32` characters (`openssl rand -base64 48`).
3. `JAMENDO_CLIENT_ID` — Production Jamendo API v3.0 client ID.
4. `AI_API_KEY` *(if enabling external LLM)* — Gemini or OpenAI API key, plus `AI_PROVIDER` / `AI_MODEL` as needed (or `AI_AGENT_BASE_URL` + `AI_AGENT_SERVICE_TOKEN` if using an external Python AI agent).
5. `LYRICS_SERVICE_BASE_URL` *(if deploying Python Lyrics Service)* — Deployed `https://` URL of `cadence-python-lyrics-service`.
6. `LYRICS_SERVICE_API_KEY` *(if `LYRICS_SERVICE_BASE_URL` is set)* — Random `>= 32` char shared secret matching `INTERNAL_API_KEY`.
7. `CORS_ALLOWED_ORIGINS` *(only if deploying Flutter Web)* — Exact comma-separated `https://` web origins (leave empty for mobile/desktop).
8. `EMAIL_HOST`, `EMAIL_PORT`, `EMAIL_USERNAME`, `EMAIL_PASSWORD`, `EMAIL_FROM` *(optional, for verification/recovery emails)*.
9. `PAYMENT_PROVIDER`, `PAYMENT_WEBHOOK_SECRET`, `AD_PROVIDER` *(optional, for billing/ads)*.

### Python Lyrics Service (`cadence-python-lyrics-service`)
1. `INTERNAL_API_KEY` — Random `>= 32` char shared secret matching `LYRICS_SERVICE_API_KEY` on the Dart backend.
2. `DART_BACKEND_URL` — Deployed `https://` URL of `cadence-ai-backend`.
3. `LYRICS_GENERATION_API_KEY` *(optional, if setting `LYRICS_GENERATION_PROVIDER=gemini|openai`)* — LLM API key.
4. `LYRICS_PROVIDER_API_KEY` *(optional, only if setting `LYRICS_PROVIDER=musixmatch`)*.

### Flutter Release Build
1. `CADENCE_API_BASE_URL` (via `--dart-define`) — Deployed `https://` URL of `cadence-ai-backend`.
2. `android/key.properties` & release keystore (`.jks` / `.keystore`) — Local/CI signing credentials only (already gitignored).

---

## 6. Deployment Prerequisites Checklist

- [ ] **Git & Secret Hygiene**: Verify `git status` and `git ls-files` contain no `.env`, `key.properties`, `.jks`, `.keystore`, `.pem`, or `.key` files.
- [ ] **MongoDB Atlas**:
  - [ ] Dedicated production database (`cadence_prod`) provisioned separately from development (`cadence_music`).
  - [ ] Dedicated least-privilege database user (`readWrite` on `cadence_prod`) with strong password.
  - [ ] TLS enabled (`mongodb+srv://`) and network access rules configured for the hosting provider's egress IPs.
- [ ] **Secrets Generated**:
  - [ ] Fresh `JWT_SECRET` (`>= 32` chars, unique to production).
  - [ ] Fresh `INTERNAL_API_KEY` / `LYRICS_SERVICE_API_KEY` (`>= 32` chars, identical on both services).
  - [ ] Valid production `JAMENDO_CLIENT_ID` and optional `AI_API_KEY` / `LYRICS_GENERATION_API_KEY`.
- [ ] **Container & Blueprint Readiness**:
  - [ ] `backend/Dockerfile` builds cleanly (`dart compile exe`, non-root user `cadence`, `/health` check).
  - [ ] `python_lyrics_service/Dockerfile` builds cleanly (pinned `requirements.lock`, non-root user `cadence`, honors `$PORT`, `/health/live` check).
  - [ ] `backend/render.yaml` environment variables reviewed and `sync: false` secrets populated in Render dashboard.
- [ ] **TLS & Security Headers**:
  - [ ] Hosting provider terminates HTTPS with valid TLS certificate.
  - [ ] `ENFORCE_HTTPS=true` and `TRUSTED_PROXY_HOPS=1` active on backend.
  - [ ] Health checks verified (`/health` returns `200`, `/ready` returns `200` when Atlas is reachable and `503` without leaking URI/driver details when down).
- [ ] **Flutter Release Verification**:
  - [ ] Release build compiled with `--dart-define=CADENCE_ENV=production --dart-define=CADENCE_API_BASE_URL=https://<domain>`.
  - [ ] Release keystore configured outside Git (`android/key.properties`).
  - [ ] End-to-end smoke test planned post-deploy (sign in, token refresh, Jamendo streaming, AI assistant, lyrics).
