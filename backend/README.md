# Cadence AI Backend

Independent server-side Dart backend for **Cadence AI**, built with **Shelf** and **MongoDB Atlas** (including native **GridFS** media storage via `mongo_dart`).

## Architecture Overview

- **Runtime & Language:** Dart (AOT-compilable native binary via `dart compile exe`)
- **HTTP Framework:** `shelf` + `shelf_router`
- **Database:** MongoDB Atlas (`mongo_dart` with DoH SRV/TXT fallback)
- **Media Storage:** MongoDB GridFS (`cadence_media`)
- **Authentication & Security:** HMAC-SHA256 JWT access tokens (`15m`), rotated SHA-256 hashed opaque refresh tokens (`30d`), Argon2id password hashing, production HTTPS enforcement, strict security headers, and non-leaking error envelopes.

> **Architectural Boundary:** The Flutter mobile application communicates exclusively with this backend over HTTPS REST APIs (`lib/core/network/`). The Flutter app must never connect directly to MongoDB or embed database/JWT secrets.

## Local Development Setup

1. Copy `.env.example` to `.env` and fill in your local values (**never commit `.env`**):
   ```bash
   cp .env.example .env
   ```
2. Install dependencies:
   ```bash
   dart pub get
   ```
3. Run static analysis and tests:
   ```bash
   dart analyze
   dart test
   ```
4. Start the server locally (binds to `0.0.0.0:${PORT:-8080}`):
   ```bash
   dart run bin/server.dart
   ```
5. Operational scripts:
   ```bash
   dart run scripts/database_health_check.dart
   dart run scripts/create_indexes.dart
   ```

## Production Deployment

The backend listens on `0.0.0.0` and automatically honors the standard cloud `PORT` environment variable (falling back to `APP_PORT`, then `8080`).

When `APP_ENV=production`:
- `MONGODB_URI` is **required** and cannot point to `localhost` or `127.0.0.1`.
- `JWT_SECRET` is **required** and must be at least **32 characters** long (`openssl rand -base64 48`).
- `ENFORCE_HTTPS` defaults to `true` (rejecting proxied plaintext HTTP requests with `426`).
- Security headers (`Strict-Transport-Security`, `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, and `Cache-Control: no-store` on `/api/v1/auth/*`) are enabled automatically.

### Option A: Render (Recommended — Included `render.yaml`)
1. Push `cadence_ai/backend/` to your Git repository.
2. In Render Dashboard, select **New → Blueprint** (or **New → Web Service** with **Docker** runtime pointing to `cadence_ai/backend/Dockerfile`).
3. Set the encrypted secret environment variables in Render:
   - `APP_ENV=production`
   - `MONGODB_URI=mongodb+srv://<user>:<password>@<cluster>.mongodb.net/?retryWrites=true&w=majority`
   - `MONGODB_DATABASE=cadence_prod` (use `cadence_music` for local development)
   - `JWT_SECRET=<generate 48+ random chars>` (template placeholders such as `replace_with...` are rejected at startup)
   - `JAMENDO_CLIENT_ID=<your Jamendo client id>` (required in production)
   - `TRUSTED_PROXY_HOPS=1` (already in `render.yaml`; required so per-IP rate limiting sees real client IPs)
4. Render automatically provisions TLS/HTTPS and probes `/health` (liveness, no DB). Use `/ready` (503 when MongoDB is unreachable) for readiness checks on platforms that support them. `/api/v1/health` additionally reports DB latency.

### Option B: Docker / Railway / Fly.io / Google Cloud Run
```bash
# Build production AOT Docker image from cadence_ai/backend
docker build -t cadence-ai-backend .

# Run locally with env file
docker run --rm -p 8080:8080 --env-file .env cadence-ai-backend
```

### MongoDB Atlas Network Access Hardening
- Never embed MongoDB credentials in Flutter or `.env.example`.
- In **MongoDB Atlas → Network Access**:
  - **Recommended:** Add only your cloud provider's static outbound egress IP addresses (e.g., Render/Fly/Cloud Run NAT static IPs) to the IP Access List.
  - Use a dedicated least-privilege database user scoped only to the `cadence_prod` database (`readWrite`).
  - Ensure TLS is enabled (`mongodb+srv://` enforces TLS by default).

## Connecting the Flutter Client (Wi-Fi & Mobile Data)

Never hardcode local LAN IPs (`192.168.x.x` / `10.x.x.x`) in production builds. Pass your deployed HTTPS backend URL at build/run time:

```bash
# Production release APK / App Bundle (HTTPS enforced)
flutter build apk --release \
  --dart-define=CADENCE_ENV=production \
  --dart-define=CADENCE_API_BASE_URL=https://your-deployed-backend.onrender.com

# Debug testing on physical phone over Wi-Fi or mobile data against deployed HTTPS backend
flutter run \
  --dart-define=CADENCE_ENV=production \
  --dart-define=CADENCE_API_BASE_URL=https://your-deployed-backend.onrender.com

# Local development (emulator / USB with `adb reverse tcp:8080 tcp:8080`)
flutter run --dart-define=CADENCE_ENV=development
```
