# Phase 8.2 — Render Production Deployment Guide (Dart Shelf Backend)

This guide documents how to deploy the existing **Cadence AI Dart Shelf Backend** (`cadence_ai/backend`) to **Render** using its multi-stage Dart AOT `Dockerfile`, while preserving the existing `cadence_music` MongoDB Atlas database, security middleware, and all mounted API modules.

> **Important:** Do not fabricate a public URL. Replace `<your-render-service>.onrender.com` in all verification commands below with the actual HTTPS URL assigned by Render after your deployment completes.

---

## 1. Pre-Deployment Architecture Summary

- **Runtime:** Dart Shelf REST API compiled to a native Linux AOT executable via `backend/Dockerfile` (`FROM dart:stable AS build` → `dart compile exe bin/server.dart` → `FROM debian:bookworm-slim AS runtime` with `ca-certificates` and non-root user `cadence`).
- **Port & Host Binding:** Binds `APP_HOST=0.0.0.0` and prioritizes Render-injected `PORT` over `APP_PORT` (fallback `8080`).
- **Database:** Connects to **MongoDB Atlas** (`MONGODB_URI`) using the existing `cadence_music` database and `cadence_media` GridFS bucket, preserving existing collections and indexes. Startup connection uses a 20-second bounded timeout so Render port binding is never blocked; `MongoConnection.getCollection` automatically performs single-flight reconnects on demand.
- **Health Endpoints:**
  - `GET /health` — DB-independent liveness probe (configured as Render `healthCheckPath`).
  - `GET /ready` — Readiness probe (`200` when MongoDB Atlas answers `ping`, `503` without leaking URI/driver errors when down).
  - `GET /api/v1/health` — Service status, environment, and sanitized DB ping latency.
- **Security Pipeline:** Request correlation logging → Security headers (`nosniff`, `DENY`, `no-referrer`, `HSTS`, `Cache-Control: no-store` on `/api/v1/auth/*`) & HTTPS enforcement (`426 https_required` on proxied HTTP) → CORS allowlist → Sanitized error envelope (no stack traces/URIs) → Sliding-window rate limiter (`TRUSTED_PROXY_HOPS=1`) → Request guard (method, size, UTF-8 JSON, MongoDB operator injection).
- **Graceful Shutdown:** Handles `SIGTERM` and `SIGINT`, draining in-flight HTTP requests (10s ceiling), closing the Jamendo HTTP client, and closing MongoDB (5s ceiling).

---

## 2. Step-by-Step Render Setup Instructions

### Step 1: Push Your Latest Changes & Connect GitHub to Render
1. Ensure all Phase 8.1/8.2 changes are committed and pushed to `https://github.com/hasaan-akbar/Cadence-AI-Music` on branch `main` (never commit `.env` or secret files).
2. Sign in to the [Render Dashboard](https://dashboard.render.com).
3. Click **New +** → **Web Service**.
4. Choose **Build and deploy from a Git repository** and authorize Render to access `hasaan-akbar/Cadence-AI-Music`.

### Step 2: Select the Backend Deployment Configuration
Because the Dart backend lives in the `backend/` subdirectory of the repository, configure the Web Service as follows (matching `backend/render.yaml`):

| Render Setting | Value |
| --- | --- |
| **Name** | `cadence-ai-backend` |
| **Region** | Closest region to your MongoDB Atlas cluster |
| **Branch** | `main` |
| **Root Directory** | `backend` |
| **Language / Runtime** | `Docker` |
| **Dockerfile Path** | `./Dockerfile` |
| **Docker Build Context Directory** | `.` (relative to Root Directory `backend`) |
| **Auto-Deploy** | `Yes` (optional) |

> **Note on `backend/render.yaml`:** Render Blueprints look for `render.yaml` at the repository root by default. Using **New Web Service** with **Root Directory = `backend`** uses `backend/Dockerfile` directly without duplicating infrastructure files.

### Step 3: Configure Required Environment Variables
In the Render service's **Environment** tab, add the following variables (inject secrets via Render's encrypted environment variables — never commit them):

#### Required Variables
| Key | Value / Format | Notes |
| --- | --- | --- |
| `APP_ENV` | `production` | Enables strict startup validation, HSTS, HTTPS enforcement, and ignores local `.env`. |
| `APP_HOST` | `0.0.0.0` | Required for container networking. |
| `ENFORCE_HTTPS` | `true` | Rejects proxied HTTP requests on non-health routes with `426`. |
| `TRUSTED_PROXY_HOPS` | `1` | Render terminates TLS behind one reverse proxy hop. |
| `MONGODB_URI` | `mongodb+srv://<user>:<password>@<cluster>.mongodb.net/?retryWrites=true&w=majority` | **Manual secret.** Omit path DB or match `cadence_music`. |
| `MONGODB_DATABASE` | `cadence_music` | Preserves existing collections and indexes. |
| `MONGODB_GRIDFS_BUCKET` | `cadence_media` | GridFS bucket for media storage. |
| `JWT_SECRET` | `>= 32` random chars | **Manual secret.** Generate with `openssl rand -base64 48`. |
| `JWT_ACCESS_TOKEN_EXPIRY` | `15m` | Access token TTL. |
| `JWT_REFRESH_TOKEN_EXPIRY` | `30d` | Refresh token TTL. |
| `JAMENDO_CLIENT_ID` | `<your-jamendo-client-id>` | **Manual secret.** Required in production for online music endpoints. |
| `CORS_ALLOWED_ORIGINS` | `""` *(empty)* | Leave empty for native Flutter mobile/desktop clients. Set comma-separated `https://` origins only if hosting Flutter Web. |

#### Optional Feature Variables
| Key | Value / Notes |
| --- | --- |
| `AI_PROVIDER` | `auto` (or `gemini`, `openai`, `python_agent`, `catalog_assistant`). |
| `AI_API_KEY` | **Manual secret.** Required if using `gemini` or `openai`; without it, AI Assistant safely uses `catalog_assistant`. |
| `AI_MODEL` | Optional override (defaults to `gemini-2.0-flash` or `gpt-4o-mini`). |
| `AI_API_BASE_URL` | Optional custom HTTPS LLM endpoint. |
| `AI_AGENT_BASE_URL`, `AI_AGENT_SERVICE_TOKEN` | Optional external HTTPS Python AI Agent service. |
| `LYRICS_SERVICE_BASE_URL`, `LYRICS_SERVICE_API_KEY` | Optional deployed HTTPS Python Lyrics Service (`LYRICS_SERVICE_API_KEY` must be `>= 32` chars and match `INTERNAL_API_KEY`). |
| `LYRICS_SERVICE_TIMEOUT_SECONDS` | `12` |
| `EMAIL_HOST`, `EMAIL_PORT`, `EMAIL_USERNAME`, `EMAIL_PASSWORD`, `EMAIL_FROM` | Optional SMTP for verification and password recovery emails. |
| `PAYMENT_PROVIDER`, `PAYMENT_WEBHOOK_SECRET`, `AD_PROVIDER` | Optional billing/ads providers. |

> **Do not manually set `PORT` on Render** — Render injects `PORT` automatically at runtime and the Dart backend prioritizes `PORT` over `APP_PORT`.

### Step 4: Configure MongoDB Atlas Network Access Securely
1. In **MongoDB Atlas → Network Access**, add the **static outbound IP addresses** listed for your Render service (**Render Dashboard → Service → Connect → Outbound IP Addresses**).
2. Avoid leaving `0.0.0.0/0` open permanently in production; if your Render plan uses shared outbound IPs, restrict to Render's documented region outbound CIDR/IP list and enforce SCRAM authentication with a least-privilege `readWrite` user scoped strictly to `cadence_music`.
3. Confirm TLS is enabled (`mongodb+srv://...`).

### Step 5: Configure the Health-Check Path
In **Settings → Health & Alerts**:
- **Health Check Path:** `/health`

### Step 6: Deploy & Inspect Build and Runtime Logs
1. Click **Create Web Service** (or **Manual Deploy → Deploy latest commit**).
2. Open the **Logs** tab and watch:
   - **Build logs:** `dart pub get` → `dart compile exe bin/server.dart -o /app/bin/server` → minimal Debian runtime image build.
   - **Runtime startup logs** (healthy example; contains zero secrets):
     ```text
     Connected to MongoDB database "cadence_music".
     Cadence AI backend listening on http://0.0.0.0:10000 (env: production, db: cadence_music, httpsEnforced: true, aiProvider: ..., jamendoConfigured: true, lyricsServiceConfigured: ...)
     ```
   - If startup exits immediately with `StateError`, check the message for which environment variable failed production validation (e.g., `JWT_SECRET`, `MONGODB_URI`, `JAMENDO_CLIENT_ID`, `CORS_ALLOWED_ORIGINS`).

---

## 3. Post-Deployment Verification Runbook (Run Against Live Render URL)

Replace `BASE_URL` with your actual Render HTTPS URL after deployment:

```bash
BASE_URL="https://<your-render-service>.onrender.com"

# 1. Public HTTPS connectivity & liveness (/health)
curl -i "$BASE_URL/health"

# 2. MongoDB Atlas readiness (/ready -> expect HTTP 200 and database: "up")
curl -i "$BASE_URL/ready"

# 3. Versioned health & security headers (check HSTS, X-Content-Type-Options, X-Frame-Options)
curl -i "$BASE_URL/api/v1/health"

# 4. Protected endpoint authorization (expect HTTP 401 without token)
curl -i "$BASE_URL/api/v1/auth/session"

# 5. Authentication login & refresh token flow (use a real test account)
curl -i -X POST "$BASE_URL/api/v1/auth/login" \
  -H "Content-Type: application/json" \
  -d '{"email":"<test-email>","password":"<test-password>"}'

# 6. Protected endpoint with valid Bearer token (expect HTTP 200)
curl -i "$BASE_URL/api/v1/auth/session" \
  -H "Authorization: Bearer <access-token>"

# 7. Token refresh (expect new accessToken & refreshToken)
curl -i -X POST "$BASE_URL/api/v1/auth/refresh" \
  -H "Content-Type: application/json" \
  -d '{"refreshToken":"<refresh-token>"}'

# 8. CORS verification (untrusted origin must NOT receive Access-Control-Allow-Origin)
curl -i -H "Origin: https://untrusted.example.com" "$BASE_URL/api/v1/health"

# 9. Online music / Jamendo availability
curl -i "$BASE_URL/api/v1/music/trending?limit=5"

# 10. AI Assistant availability (requires Bearer token)
curl -i "$BASE_URL/api/v1/assistant/status" \
  -H "Authorization: Bearer <access-token>"

# 11. Restart behavior
# Trigger "Manual Deploy -> Restart Service" in Render Dashboard, verify graceful
# SIGTERM log ("Received SIGTERM, shutting down gracefully..."), and re-run /health and /ready.
```

---

## 4. Verification Status Matrix

| Check Category | Status | Notes |
| --- | --- | --- |
| **Local Automated Verification** (Dart format, `dart analyze`, Dart AOT `dart compile exe`, backend unit/integration tests for auth/JWT/refresh, health probes, production readiness, security, online music, lyrics, AI assistant) | Completed locally | Verified in workspace before deployment. |
| **Actual Render Cloud Deployment Verification** (Live Render URL, live Atlas connectivity from Render, live TLS/HTTPS, live restart) | **Pending Manual Render Deployment** | Requires user authorization/account access in Render Dashboard and MongoDB Atlas Network Access. |
