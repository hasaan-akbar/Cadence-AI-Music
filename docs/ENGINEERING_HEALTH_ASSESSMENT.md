# Cadence AI — Comprehensive Engineering Health Assessment, Architecture Review & Technical Debt Evaluation

**Assessment Date:** 2026-12-23  
**Scope:** Full-stack assessment of Cadence AI (Flutter Mobile App, Dart Shelf Backend, MongoDB Atlas Data Layer, Python Lyrics Service, and Legacy AI Service) prior to Phase 7.  
**Mode:** Assessment-only (zero production code modified, zero dependencies upgraded, zero destructive operations executed).

---

## 1. Executive Summary

Cadence AI has a **strong, well-bounded multi-service core**: zero compile errors or warnings exist across all **330 production Flutter files**, **192 Dart Shelf backend files**, and **40 Python Lyrics Service files**. Core Phase 5 (AI Lyrics Engine) and Phase 6 (Real-Time Lyrics Synchronization) workflows are thoroughly covered by **71 Python tests**, **254 Dart backend tests**, and **50 targeted Flutter lyrics tests**—all passing. Security fundamentals (JWT auth, Argon2id hashing, zero committed `.env` or keystore secrets, SSRF URL validation, third-party copyright storage blocking) are solid.

However, before scaling into Phases 7–10, **five concrete high-priority technical debt items** should be remediated first:
1. **Broken frontend security test suite** (`test/security_frontend_test.dart`) failing to compile due to a missing interface override, blinding automated verification of route guards and metadata sanitization.
2. **8 persistent pending-timer test failures** caused by `AudioVisualizerService._startFallbackTimer` (`45ms` periodic) and `PlayerProvider._schedulePersistSession` (`400ms` debounce) remaining active when tests unmount without disposing `PlayerProvider`.
3. **Production deployment gap in `backend/render.yaml`** omitting `LYRICS_SERVICE_BASE_URL`, `LYRICS_SERVICE_API_KEY`, `LYRICS_SERVICE_TIMEOUT_SECONDS`, and a service definition for `python_lyrics_service/`.
4. **Orphaned/unimplemented parallel Python service (`ai_service/`)** sitting alongside the production `python_lyrics_service/` with an empty placeholder `requirements.txt`.
5. **Severe UI & Provider file bloat ("God classes")** with 20+ Flutter files exceeding 1,650 lines (including `lyrics_provider.dart` at 1,718 lines and `stem_isolation_screen.dart` at 2,253 lines).

### Evidence-Based Engineering Health Scorecard

| Dimension | Rating | Evidence Summary |
|---|---|---|
| **Maintainability** | **6.5 / 10** | Clean layer boundaries, but 20+ Flutter files > 1,650 lines, `LyricsProvider` handles 6 responsibilities, and `ai_service/` duplicates Python layout. |
| **Reliability** | **8.0 / 10** | Atomic local persistence, `O(log n)` sync, optimistic concurrency (`409`), safe error envelopes; minor gap in automatic DB reconnect on cold-degraded startup. |
| **Modularity** | **7.0 / 10** | Strong feature-based Flutter & Dart modules, minor drift (`backend/lib/features/music/` vs `lib/src/modules/*`) and monolithic `LyricsProvider`. |
| **Integration Health** | **7.5 / 10** | Flutter ↔ Dart ↔ Python contracts are clean and mock-verified; live MongoDB Atlas & Render multi-service Blueprint wiring remain unverified/incomplete. |
| **Testing & QA** | **7.5 / 10** | 71 Python + 254 Dart + 353 Flutter tests pass; penalized by 1 broken security test file and 8 pending-timer failures. |
| **Security** | **8.5 / 10** | Strong JWT/Argon2id/SSRF/ownership/copyright controls, zero tracked secrets; penalized by uncompiled `security_frontend_test.dart` and unvalidated partial `LYRICS_SERVICE_*` config. |
| **Deployment Readiness** | **6.5 / 10** | Dockerfiles & health probes exist, but `render.yaml` omits `python_lyrics_service` and its env vars; `AppEnvironmentConfig` defaults to a single hardcoded Render host. |

---

## 2. Existing Architecture Overview

| Layer | Location | Source Files | Stack & Primary Responsibilities |
|---|---|---:|---|
| **Flutter Mobile App** | `lib/` | 330 `.dart` | Flutter 3.50, Provider / ChangeNotifier, `just_audio` + `audio_service`, local audio scanning, atomic JSON local persistence (`PlaybackSessionStorageService`, `LyricsSyncDraftService`), REST client (`ApiClient`). |
| **Dart Shelf Backend** | `backend/lib/` | 192 `.dart` | Dart Shelf + `shelf_router`, MongoDB Atlas (`mongo_dart` + GridFS `cadence_media`), JWT/Argon2id auth, rate limiting, Jamendo online music proxy, personal lyrics CRUD (`user_lyrics`), authenticated gateway to Python Lyrics Service. |
| **Python Lyrics Service** | `python_lyrics_service/app/` | 40 `.py` | FastAPI + Pydantic v2 + HTTPX, `X-Internal-API-Key` auth, LRCLIB & Musixmatch retrieval, Gemini & OpenAI original lyrics generation, 10-language registry, deterministic Urdu ↔ Roman Urdu transliteration. Zero MongoDB access. |
| **Legacy AI Service (Orphaned)** | `ai_service/app/` | 17 `.py` | Older FastAPI Whisper/transcription scaffold with empty `requirements.txt` (`# Python dependencies ... will be introduced in a later stage.`). Not wired into Dart backend or Flutter. |

---

## 3. Service Dependency Diagram

```mermaid
flowchart LR
    Flutter["Flutter App\n(lib/ • Provider + just_audio)"]
    LocalFS["On-Device App Storage\n(Playback Session & Sync Drafts)"]
    LocalAudio["Device Local Audio\n(MethodChannel)"]
    DartBackend["Dart Shelf Backend\n(backend/ • JWT + RateLimit)"]
    MongoDB["MongoDB Atlas\n(cadence_music + GridFS cadence_media)"]
    Jamendo["Jamendo API v3.0"]
    PythonLyrics["Python Lyrics Service\n(python_lyrics_service/ • FastAPI)"]
    ExternalLyrics["LRCLIB / Musixmatch"]
    ExternalAI["Google Gemini / OpenAI"]
    LegacyAI["ai_service/\n(Orphaned • Unwired)"]

    Flutter -->|HTTPS REST + Bearer JWT| DartBackend
    Flutter -->|Atomic JSON Files| LocalFS
    Flutter -->|Platform Channel| LocalAudio
    DartBackend -->|mongo_dart + DoH SRV Fallback| MongoDB
    DartBackend -->|HTTPS + Client ID| Jamendo
    DartBackend -->|HTTP/HTTPS + X-Internal-API-Key| PythonLyrics
    PythonLyrics -->|HTTPS + Timeout| ExternalLyrics
    PythonLyrics -->|HTTPS + API Key| ExternalAI
```

---

## 4. Cross-Service Integration Status

| Connection | Transport & Auth | Timeout & Error Handling | Verification Status | Findings |
|---|---|---|---|---|
| **Flutter → Dart Shelf Backend** | `ApiClient` (`dart:io` shared `HttpClient`, keep-alive pool) + `Authorization: Bearer <jwt>` | Connect/receive timeouts via `ApiConstants`; no auto-retry on mutations (prevents duplicate accounts/saves) | **Mock/Unit Verified** (353 Flutter + 254 Dart tests); live Render untested | `lib/core/network/api_endpoints.dart:182` has dead endpoint `lyricsSync = '/ai/lyrics/sync'`. |
| **Dart Shelf Backend → MongoDB Atlas** | `mongo_dart` via `MongoConnection` with DoH SRV/TXT fallback (`dns.google`, `cloudflare-dns.com`) | Single-flight `ensureConnected()`, `ServiceUnavailableException` (`503`) mapping in repositories | **Unit/Repository Verified**; live Atlas not executed in automated tests | `bin/server.dart` allows degraded startup when Atlas is down, but most repositories call `_connection.collection(...)` synchronously without calling `ensureConnected()`. |
| **Dart Shelf Backend → Python Lyrics Service** | `HttpPythonLyricsGateway` + `X-Internal-API-Key` + `X-Request-Id` propagation | Configurable `LYRICS_SERVICE_TIMEOUT_SECONDS` (default 12s, clamped 1..60s); safe error mapping (`503`/`504`) | **Mock HTTP Verified** (Dart + Python tests) | Env var naming differs across services (`LYRICS_SERVICE_API_KEY` in Dart vs `INTERNAL_API_KEY` in Python); both missing from `backend/render.yaml`. |
| **Python Lyrics Service → LRCLIB / Musixmatch / Gemini / OpenAI** | Async `httpx.AsyncClient` with env-only credentials | Explicit timeouts, `429` rate-limit handling, unavailable-provider states, copyright/licensing enforcement | **Mocked Provider Verified** (71 Python tests); live keys not exercised | Clean separation; no credentials leaked in logs or API payloads. |
| **Dart Shelf Backend → Jamendo** | `JamendoService` + `JAMENDO_CLIENT_ID` | TTL response caching + safe URL validation | **Mock Verified** | Placed in non-standard `backend/lib/features/music/` instead of `backend/lib/src/modules/`. |
| **Flutter → Local Music & Draft Storage** | `LocalMusicPlatformChannel` + `dart:io` atomic `.tmp` rename | Graceful fallback & corruption isolation | **Verified** (isolated temp-dir & mock channel tests) | `kIsWeb` safely bypasses file I/O; mobile physical-device verification pending. |

---

## 5. Maintainability Findings

1. **Monolithic Flutter Screens (20+ files > 1,650 lines):**
   - `lib/features/ai_studio/screens/stem_isolation_screen.dart` (2,253 lines)
   - `lib/features/ai_studio/screens/ai_studio_screen.dart` (2,089 lines)
   - `lib/features/local_music/screens/local_music_library_screen.dart` (2,083 lines)
   - `lib/features/library/screens/library_screen.dart` (2,067 lines)
   - `lib/features/artist/screens/artist_discography_screen.dart` (1,968 lines)
   - `lib/features/music_player/screens/playing_queue_screen.dart` (1,967 lines)
   - `lib/features/lyrics/screens/synchronized_lyrics_screen.dart` (1,547 lines)
2. **God-Class Providers:**
   - `lib/features/lyrics/providers/lyrics_provider.dart` (**1,718 lines**): combines 6 distinct domains (track lyrics, Stage 2 identification, Stage 3 AI generation, Stage 5 transliteration + cache, Stage 6 personal library CRUD/pagination, and Phase 6 real-time sync).
   - `lib/features/music_player/providers/player_provider.dart` (**1,452 lines**): combines playback engine streams, queue transitions, crossfade, visualizer coordination, session persistence, and MediaSession updates.
3. **Orphaned Parallel Python Service (`ai_service/`):** 17 files with empty `requirements.txt` duplicating FastAPI structure alongside `python_lyrics_service/`.
4. **Backend Structural Drift:** Online music lives under `backend/lib/features/music/`, `backend/lib/routes/music_routes.dart`, and `backend/lib/config/environment.dart`, whereas all other 20+ domains live under `backend/lib/src/modules/<feature>/`.
5. **Dead Code & Minor Analyzer Warnings:**
   - `lib/core/network/api_endpoints.dart:182` (`lyricsSync = '/ai/lyrics/sync'`).
   - `test/online_music_test.dart:7` (unused import), `test/widget_test.dart:79` (unused optional parameter `resetError`).

---

## 6. Technical Debt Inventory

| ID | Priority | Type | Module & File Path | Description & Impact | Recommended Remediation | Complexity |
|---|---|---|---|---|---|---|
| **TD-01** | **High** | Confirmed Defect | Flutter Security Tests (`test/security_frontend_test.dart:25`) | `_StubLocalGateway` fails to compile (`extractArtworkBatch` missing), disabling automated verification of route guards and metadata sanitization. | Implement `extractArtworkBatch` stub on `_StubLocalGateway`. | Low |
| **TD-02** | **High** | Confirmed Defect | Playback / Visualizer Tests (`lib/features/music_player/services/audio_visualizer_service.dart:343`, `player_provider.dart:341`, 8 widget tests) | 8 widget tests fail post-test `!timersPending` invariant because `AudioVisualizerService._startFallbackTimer` (`45ms`) and `_persistDebounce` (`400ms`) outlive widget tree disposal when `PlayerProvider` is not disposed. | Ensure test harnesses call `addTearDown(playerProvider.dispose)` or bind visualizer lifecycle to widget/provider teardown cleanly. | Medium |
| **TD-03** | **High** | Confirmed Defect | Deployment Config (`backend/render.yaml`, `backend/lib/src/config/app_config.dart:220-285`) | `render.yaml` omits `python_lyrics_service` and `LYRICS_SERVICE_*` env vars; `validateForStartup()` does not fail fast when `LYRICS_SERVICE_BASE_URL` is set without `LYRICS_SERVICE_API_KEY`. | Add `python_lyrics_service` + `LYRICS_SERVICE_*` to `render.yaml`; validate paired URL/API-key in `AppConfig.validateForStartup()`. | Low |
| **TD-04** | **High** | Confirmed Debt | Legacy Python Service (`ai_service/`) | Orphaned FastAPI scaffold with empty `requirements.txt` creates architectural confusion alongside `python_lyrics_service/`. | Archive or explicitly document deprecation/removal plan before Phase 7. | Low |
| **TD-05** | **High** | Confirmed Debt | Lyrics State (`lib/features/lyrics/providers/lyrics_provider.dart` — 1,718 lines) | Single `ChangeNotifier` aggregates 6 domains; increases coupling and risk of unintended rebuilds across unrelated lyrics screens. | Incrementally split into focused providers (`LyricsPlaybackSyncProvider`, `LyricsGenerationProvider`, `PersonalLyricsLibraryProvider`) or keep `LyricsProvider` as a thin facade. | High |
| **TD-06** | **Medium** | Potential Risk | MongoDB Repositories (`backend/lib/src/database/mongo_connection.dart`, `backend/lib/src/modules/*/repositories/*.dart`) | If Atlas is temporarily down at startup (`bin/server.dart` enters degraded mode), repositories calling `_connection.collection(...)` synchronously do not invoke `await _connection.ensureConnected()`. | Add an async `getCollection()` helper on `MongoConnection` calling `ensureConnected()` before returning `db.collection(...)`. | Medium |
| **TD-07** | **Medium** | Confirmed Debt | Monolithic Flutter Screens (20+ screens > 1,650 lines, e.g. `stem_isolation_screen.dart`, `ai_studio_screen.dart`, `synchronized_lyrics_screen.dart`) | Difficult to navigate, review, and test isolated UI states; increases merge conflicts in Phases 7–10. | Extract cohesive sub-widgets incrementally when touching those features. | Medium–High |
| **TD-08** | **Medium** | Confirmed Debt | Backend Folder Consistency (`backend/lib/features/music/`, `backend/lib/routes/`, `backend/lib/config/`) | Jamendo module breaks the `backend/lib/src/modules/<name>/` convention used by all other modules. | Consolidate under `backend/lib/src/modules/music/` in a dedicated refactor PR. | Medium |
| **TD-09** | **Medium** | Potential Risk | Flutter 3.50 Deprecation Noise (249 analyzer infos across `lib/` & `test/`) | `package:flutter/material.dart` deprecation infos clutter `flutter analyze` output, making real warnings easy to miss in CI. | Plan a controlled migration to `package:material_ui/material_ui.dart` or configure CI to fail on `--fatal-warnings` while tracking migration. | Medium |
| **TD-10** | **Low** | Confirmed Debt | Dead Constants & Test Warnings (`lib/core/network/api_endpoints.dart:182`, `test/online_music_test.dart:7`, `test/widget_test.dart:79`, 9 `prefer_initializing_formals` infos in `backend/`) | Minor unused imports/parameters/constants and lint infos. | Remove dead constant/imports and apply initializing formals during cleanup. | Low |

---

## 7. Dependency & Package Health

| Layer | Manifest | Lockfile / Check | Findings |
|---|---|---|---|
| **Flutter** | `pubspec.yaml` (`provider ^6.1.5+1`, `just_audio ^0.10.6`, `audio_session ^0.2.4`, `audio_service ^0.18.19`, `cupertino_icons ^1.0.8`) | `pubspec.lock` present | Lean, minimal dependency footprint (zero bloated state/DB packages). Flutter 3.50 deprecates `package:flutter/material.dart` (249 infos). Online advisory/outdated check not run offline. |
| **Dart Backend** | `backend/pubspec.yaml` (`cryptography ^2.7.0`, `dart_jsonwebtoken ^3.2.0`, `dotenv ^4.2.0`, `mongo_dart ^0.10.4`, `shelf ^1.4.2`, `shelf_router ^1.1.4`) | `backend/pubspec.lock` present | Clean, minimal server dependencies. `mongo_dart ^0.10.4` requires the existing DoH SRV fallback (already implemented in `MongoConnection`). |
| **Python Lyrics Service** | `python_lyrics_service/requirements.txt` (`fastapi`, `uvicorn[standard]`, `pydantic`, `pydantic-settings`, `httpx`, `python-dotenv`) | `pip check`: **No broken requirements** | Clean, well-bounded ranges; lacks a pinned lockfile (`requirements.lock` / `uv.lock`) for deterministic Docker builds. Minor `StarletteDeprecationWarning` on `httpx` in `TestClient`. |
| **Legacy `ai_service/`** | `ai_service/requirements.txt` | Empty placeholder comment | Non-runnable in current state; orphaned. |

---

## 8. Database & Data Integrity Findings

- **Strengths:** Centralized `DatabaseCollections` (22 collections, including `user_lyrics` and `lyrics`), declarative idempotent `DatabaseIndexes` (5 indexes on `user_lyrics`: unique `lyricsId`, `userId`, `userId + updatedAt`, `userId + createdAt`, `userId + title`), strict JWT `sub` ownership enforcement, `404` on cross-user access, optimistic concurrency (`version` → `409 Conflict`), and copyright policy rejecting `lrclib`/`musixmatch` persistence (`403`).
- **Risks:**
  - **No automated migration/index check at startup:** Indexes rely on manually running `dart run scripts/create_indexes.dart`.
  - **Degraded startup reconnect:** As noted in **TD-06**, repositories do not automatically trigger `ensureConnected()` on demand.
  - **Live Atlas verification:** Not executed in automated CI tests (unit tests use isolated in-memory repositories).

---

## 9. API Contract Consistency

- **Verified Aligned:** Flutter `ApiEndpoints` ↔ Dart Shelf `RouteRegistry` / `LyricsRoutes` ↔ Python `internal.py` (`/internal/v1/lyrics`, `/generate`, `/transliterate`, `/languages`, `/status`) match cleanly on HTTP methods, snake_case/camelCase payloads, `ApiResponse` envelopes, and error codes (`lyrics_persistence_not_permitted`, `version_conflict`, `database_unavailable`).
- **Gap:** `ApiEndpoints.lyricsSync = '/ai/lyrics/sync'` is an unreferenced legacy constant not backed by any Dart Shelf route.
- **Opportunity:** Add a lightweight shared contract fixture test verifying Dart-serialized JSON matches Python Pydantic schemas directly (without live HTTP).

---

## 10. Security & Configuration Health

- **Verified Strengths:**
  - `git ls-files` confirms **zero** `.env`, `.jks`, `.keystore`, or `key.properties` files are tracked in git (only `android/key.properties.example`).
  - `AppEnvironmentConfig` enforces `https://` and blocks loopback/LAN IPs in Flutter release builds.
  - `AppConfig.validateForStartup()` enforces non-loopback `MONGODB_URI`, >= 32-char `JWT_SECRET`, and SSRF-hardened outbound URLs (`UrlSafety.validateOutboundUrl`).
  - `python_lyrics_service` never connects to MongoDB, never stores user passwords/JWT secrets, requires `X-Internal-API-Key`, and never leaks prompts/keys in responses.
- **Gaps to Address:**
  - **TD-01:** `test/security_frontend_test.dart` does not compile, leaving frontend route guards untested in CI.
  - **TD-03:** Partial `LYRICS_SERVICE_BASE_URL` without `LYRICS_SERVICE_API_KEY` is not rejected at production startup.

---

## 11. Test & Regression Results (Reproduced & Verified)

| Component | Command Executed | Baseline (Phase 6 Stage 5) | Current Verified Result | Status |
|---|---|---:|---:|---|
| **Python Lyrics Service** | `pytest -q`, `ruff check app tests`, `ruff format --check app tests`, `pip check` | 71 passed | **71 passed, 0 failed**; Ruff 0 errors, 51 files formatted, `pip check` clean | Healthy |
| **Dart Shelf Backend** | `dart analyze` & `dart test` | 254 passed | **254 passed, 0 failed**; `dart analyze`: **0 errors, 0 warnings, 9 infos** | Healthy |
| **Flutter Static Analysis (Full)** | `flutter analyze` | — | **1 error** (`security_frontend_test.dart`), **2 warnings** (test files), **249 infos** (`0` errors/warnings in `lib/`) | Action needed on 1 test error |
| **Flutter Targeted Lyrics Suite** | `flutter test` (11 lyrics test files) | 50 passed | **50 passed, 0 failed** | Healthy |
| **Flutter Full Suite** | `flutter test` | 353 passed, 9 pre-existing | **353 passed, 9 pre-existing failures** (reproduced: 8 `AudioVisualizerService` timer + 1 `security_frontend_test.dart` compile error) | Action needed on 9 pre-existing failures |

---

## 12. Performance Findings

- **Flutter:** `LyricsTimingIndex` (`O(log n)` binary search), `LyricsSyncSnapshot` notification gating, `RepaintBoundary` on lyric lines, and shared `ApiClient` keep-alive pool are strong. Potential future bottleneck: `SynchronizedLyricsScreen` and `LyricsSyncEditorScreen` use `SingleChildScrollView` + `Column` (fine for typical 40–150 line songs; consider sliver virtualization only if multi-hundred-line documents become common).
- **Dart Backend:** Non-blocking async Shelf handlers, indexed MongoDB queries, Jamendo TTL cache.
- **Python Lyrics Service:** Async FastAPI + `httpx.AsyncClient` with explicit timeouts and deterministic offline Urdu transliteration (zero network latency).

---

## 13. Build & Deployment Readiness

- **Ready:** `backend/Dockerfile` (AOT executable), `python_lyrics_service/Dockerfile` (non-root user + healthcheck), `/health`, `/ready`, `/health/live`, `/health/ready` probes.
- **Blockers Before Production Multi-Service Deploy:**
  1. `backend/render.yaml` lacks `python_lyrics_service` service definition and `LYRICS_SERVICE_BASE_URL` / `LYRICS_SERVICE_API_KEY` / `LYRICS_SERVICE_TIMEOUT_SECONDS` environment variables.
  2. `python_lyrics_service` lacks a pinned lockfile (`requirements.lock`) for deterministic container rebuilds.
  3. Live end-to-end Atlas + Render + physical Android/iOS device smoke test has not yet been executed in this local environment.

---

## 14–16. Recommended Remediation Roadmap (Ordered)

1. **Sprint 0 — Quick High-Impact Fixes (Before Phase 7, ~0.5 day):**
   - Fix **TD-01** (`test/security_frontend_test.dart` stub) to restore security test coverage and bring `flutter analyze` to **0 errors**.
   - Fix **TD-02** (8 `AudioVisualizerService` / `PlayerProvider` pending-timer failures) to achieve a **100% green Flutter test suite (362/362)**.
   - Fix **TD-03** (`backend/render.yaml` + paired `LYRICS_SERVICE_*` validation in `AppConfig`) and **TD-10** (dead `ApiEndpoints.lyricsSync` + 2 test warnings).
2. **Sprint 1 — Structural Hygiene (Parallel with or right before Phase 7, ~1–2 days):**
   - Resolve **TD-04** (archive/remove orphaned `ai_service/` after confirming no external dependency).
   - Fix **TD-06** (on-demand `ensureConnected()` helper in `MongoConnection` for degraded-startup resilience).
   - Add a pinned lockfile for `python_lyrics_service/`.
3. **Sprint 2 — Incremental Refactoring (Ongoing across Phases 7–8):**
   - Address **TD-05** (decompose `LyricsProvider` 1,718 lines into cohesive sub-providers or facade).
   - Address **TD-07** & **TD-08** (extract sub-widgets from >1,650-line screens when touched; unify `backend/lib/features/music/` into `backend/lib/src/modules/music/`).
   - Address **TD-09** (plan `package:material_ui/material_ui.dart` migration to eliminate 249 Flutter 3.50 infos).

---

## 17. Phase 7 Readiness Assessment

**Verdict: CONDITIONALLY READY FOR PHASE 7.**

- **Architecture & Core Features:** Ready — Phase 5 and Phase 6 are cleanly layered, well-tested, and regression-free.
- **Recommended Gate Before Starting Phase 7:** Complete **Sprint 0** (**TD-01**, **TD-02**, **TD-03**) first. Fixing those three small, surgical items restores security test compilation, eliminates all 9 pre-existing Flutter test failures (giving you a clean 100%-green CI baseline before Phase 7 begins), and closes the production Render deployment gap.
