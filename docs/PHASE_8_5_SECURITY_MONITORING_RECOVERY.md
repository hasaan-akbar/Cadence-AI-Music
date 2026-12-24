# Phase 8.5 — Production Security, Monitoring, Load Testing & Recovery Guide

This document summarizes the security audit findings, structured production logging and monitoring setup, measured local load-test benchmarks, MongoDB Atlas backup & recovery procedures, and remaining production risks for **Cadence AI Music**.

> **Honesty Note:** This phase includes automated security tests and local loopback HTTP benchmarks against the Dart Shelf pipeline. It is **not** a third-party penetration test or security certification, and live cloud load testing must be executed after Render deployment.

---

## 1. Security Review Summary

### A. Authentication & Authorization
- **Password Hashing:** OWASP Argon2id (`19456 KiB` memory, `2` iterations, `1` parallelism, `32`-byte hash) via `PasswordHashService`.
- **JWT & Refresh Tokens:** HS256 JWT access tokens (`15m` default TTL) signed with `JWT_SECRET` (`>= 32` chars, placeholders rejected in production); opaque 32-byte random refresh tokens stored strictly as SHA-256 hashes in MongoDB `sessions`/`refresh_tokens` with rotation and revocation on logout/password change.
- **Ownership & IDOR Enforcement:** Protected routes require verified active sessions (`AuthSessionService` with `verifyActiveSession: true`). Playlists, conversations, preferences, user security sessions, and private GridFS media streams enforce `ownerId == callerId` **before** reading/mutating records or binary chunks (`401`/`403`).

### B. API & Transport Security
- **HTTPS Enforcement:** `ENFORCE_HTTPS=true` in production rejects proxied `X-Forwarded-Proto: http` requests on non-health paths with `426 https_required`.
- **Security Headers:** `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, `X-DNS-Prefetch-Control: off`, `Permissions-Policy: geolocation=(), microphone=(), camera=()`, production `Strict-Transport-Security: max-age=31536000; includeSubDomains`, and `Cache-Control: no-store` on `/api/v1/auth/*`.
- **CORS Restrictions:** Empty allowlist in production (blocks arbitrary browser origins while allowing native Flutter apps). Wildcard `*`, `http://`, and loopback origins are rejected at startup in production.
- **Rate Limiting & Request Guards:** Sliding-window per-IP rate limiting (`TRUSTED_PROXY_HOPS=1`) covering login (`10/5m`), register (`5/1h`), forgot-password (`5/15m`), refresh (`30/5m`), media upload (`20/1h`), AI generation (`30/1m`), and general traffic (`600/1m`). `requestGuardMiddleware` enforces allowed HTTP methods, per-route body size limits (`16 KiB` auth, `1 MiB` default, `70 MiB` upload), UTF-8 JSON, and MongoDB operator injection (`$where`, `$ne`, etc.) rejection.

### C. MongoDB Atlas Security
- TLS (`mongodb+srv://`) required; loopback/placeholder URIs rejected in production.
- Least-privilege database user scoped to `cadence_music` (`readWrite` only); restrict Atlas Network Access to Render's outbound IPs rather than permanent `0.0.0.0/0`.

---

## 2. Structured Production Logging & Health Monitoring

### Structured JSON Logging (`backend/lib/src/logging/structured_logger.dart`)
- In production (`APP_ENV=production`), `requestLoggingMiddleware` and `bin/server.dart` emit single-line JSON log records containing `timestamp`, `level`, `event`, `requestId`, and sanitized fields:
  - `server_started`, `mongodb_connected`, `mongodb_startup_unavailable`
  - `http_request` (`info`), `http_client_error` (`warn`), `http_auth_failure` (`warn`, `401`/`403`), `http_server_error` (`error`, `>= 500`) — all with `method`, `path`, `statusCode`, `latencyMs`.
- **Automatic Redaction:** Recursively redacts keys matching `password`, `secret`, `token`, `authorization`, `cookie`, `api_key`, `client_id`, `mongodb_uri`, `jwt`, plus inline Bearer tokens, JWT strings, `mongodb(+srv)://` URIs, and query secrets.

### Health & Service Availability Endpoints
| Endpoint | Purpose | Exposed Data |
| --- | --- | --- |
| `GET /health` | Render liveness probe (DB-independent) | `service`, `status`, `timestamp` |
| `GET /ready` | Database readiness probe (`200` / `503`) | `service`, `status`, `database: up\|down`, `timestamp` |
| `GET /api/v1/health` | Service & dependency overview | `status`, `environment`, DB `healthy`/`latencyMs`, sanitized `services` (`jamendo`, `aiAssistant`, `lyricsService`: `configured` + `circuit.state` only — zero URLs or secrets) |

---

## 3. Measured Load & Concurrency Benchmark Results (Local Loopback)

Measured locally against the full Dart Shelf `ApiRouter` HTTP pipeline (Dart VM, Windows loopback, in-memory repositories; rate limiter disabled during throughput measurement):

| Scenario | Requests | Concurrency | Errors | Throughput (req/s) | p50 | p95 | Max |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `GET /health` (cold warmup) | 100 | 20 | 0 | 213.2 | 54ms | 247ms | 252ms |
| `GET /api/v1/auth/session` (JWT verify) | 100 | 20 | 0 | 332.2 | 48ms | 97ms | 99ms |
| `GET /api/v1/music/online/search` (cached) | 100 | 20 | 0 | 390.6 | 41ms | 87ms | 88ms |
| `GET /api/v1/media/:id/stream` (Range 64 KiB / 1 MiB) | 60 | 15 | 0 | 416.7 | 34ms | 45ms | 46ms |
| `Argon2id` password verify (`19 MiB / 2 it`) | 6 | 2 | 0 | 6.1 ops/s | 331ms | 338ms | 338ms |

**Identified Bottlenecks:**
1. **Argon2id CPU/Memory Cost (~331ms & 19 MiB per verify):** Intentionally expensive for password security; concurrent logins on small Render instances must stay protected by `DefaultRateLimits.login` (`10/5m`) and `DefaultRateLimits.register` (`5/1h`).
2. **Real Cloud Latency Not Yet Measured:** Network RTT to MongoDB Atlas, Jamendo, LLM providers, and Render container CPU throttling must be measured post-deployment.

---

## 4. Backup, Recovery & Reliability Procedures

- **Graceful Shutdown & Restart:** `bin/server.dart` catches `SIGTERM`/`SIGINT`, drains in-flight HTTP requests (10s ceiling), closes Jamendo/AI/Lyrics HTTP clients, and closes MongoDB (5s ceiling).
- **Database Reconnection:** `MongoConnection.getCollection()` performs single-flight reconnects with a 5s cooldown after transient Atlas outages.
- **External Service Outages:** `CircuitBreaker` (`5` consecutive failures → `30s` open) protects Jamendo, AI providers (with catalog fallback), and Python Lyrics Service.
- **MongoDB Atlas Backup & Recovery Requirements:**
  1. Enable **Atlas Cloud Backups** (daily snapshots, minimum 7-day retention; continuous Point-in-Time Recovery if on M10+ dedicated tier) covering the `cadence_music` database including `cadence_media.files` and `cadence_media.chunks`.
  2. Never run destructive migrations without first taking an on-demand Atlas snapshot.
  3. **Recovery Drill Procedure:** Restore a snapshot into a temporary staging database (never overwrite `cadence_music` blindly), verify collections/indexes/GridFS counts, and only then cut over or selectively restore affected collections.

---

## 5. Remaining Production Risks

1. **In-Memory Rate Limiter & Circuit Breakers:** Per-instance memory state resets on restart and is not shared across multiple horizontal replicas (acceptable for single-instance Render deployment; move to Redis if horizontally scaled).
2. **Pending Cloud Deployment Verification:** Live HTTPS, Atlas network latency, cold-start behavior, and real-world Render CPU/RAM behavior remain to be verified after manual Render deployment.
3. **Free/Starter Render Spin-Down:** Render free-tier web services sleep after inactivity, causing 15–40s cold-start latency on the first request unless upgraded to an always-on instance.
