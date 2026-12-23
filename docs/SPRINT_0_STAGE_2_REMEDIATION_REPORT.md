# Cadence AI — Sprint 0, Stage 2 Remediation Report

**Date:** 2026-12-23  
**Scope:** Targeted structural hygiene and backend resilience addressing **TD-04**, **TD-06**, and **Python Lyrics Service dependency locking**.  
**Status:** Complete & Verified — **265/265 Dart Backend**, **71/71 Python Lyrics Service**, **0 remaining synchronous `.collection()` calls across all 25 backend repositories**.

---

## 1. Executive Summary

Sprint 0 Stage 2 resolved all three targeted structural and resilience items without deleting legacy code or introducing regressions:

- **TD-04 (`ai_service/`):** Confirmed via full-repository search and file inspection that `ai_service/` is an unimplemented Phase 5 placeholder with zero runtime/build/deployment references. Retained all files intact, added a clear deprecation notice to `ai_service/README.md` naming `python_lyrics_service/` as the sole active AI Lyrics Service, and documented a safe removal plan awaiting explicit approval.
- **TD-06 (`MongoConnection` & 25 Repositories):** Added centralized asynchronous `MongoConnection.getCollection(String collectionName)` reusing single-flight `ensureConnected()` with retry cooldown and credential-safe `503 ServiceUnavailableException` mapping, migrated **all 25 MongoDB repositories** consistently (`0` remaining synchronous `.collection()` calls), and added 5 dedicated resilience unit tests (`backend/test/database/mongo_connection_resilience_test.dart`).
- **Python Dependency Lockfile:** Generated `python_lyrics_service/requirements.lock` pinning all 23 verified direct and transitive production runtime dependencies (excluding dev/test tools `pytest`/`ruff`), updated `python_lyrics_service/Dockerfile` to install deterministically via `pip install --no-cache-dir --no-deps -r requirements.lock`, and verified cleanly offline.

---

## 2. TD-04 Investigation Findings (`ai_service/`)

- **Contents:** 17 placeholder Python files (`app/main.py` is a 7-line docstring only; `requirements.txt` is a 1-line comment `# Python dependencies for the Cadence AI service will be introduced in a later stage.`).
- **Repository Reference Audit:** Zero references to `ai_service`, `transcription_service`, or `audio_preprocessing` exist in `lib/`, `backend/lib/`, `python_lyrics_service/app/`, `backend/render.yaml`, `backend/Dockerfile`, or `python_lyrics_service/Dockerfile`.
- **Overlap:** Entirely superseded by `python_lyrics_service/` (40 files, 71 passing tests, LRCLIB/Musixmatch, Gemini/OpenAI, 10-language registry, Urdu ↔ Roman Urdu transliteration).

---

## 3. Final Decision Regarding `ai_service/`

- **Classification:** Option 2 — Completely unused and redundant legacy placeholder.
- **Action Taken in Stage 2:** Preserved all files (zero deletions) and added a deprecation header to `ai_service/README.md` clearly identifying `python_lyrics_service/` as the active service.
- **Proposed Removal Plan (Pending Approval):** Once explicitly approved, remove `ai_service/` in a single dedicated cleanup commit (`git rm -r ai_service`) since zero runtime, test, or CI references depend on it.

---

## 4 & 5. TD-06 Root Cause, Implementation & Lifecycle Before vs. After

- **Root Cause:** `bin/server.dart` intentionally allows degraded startup when MongoDB Atlas is temporarily unreachable, and `MongoConnection` already implemented single-flight `ensureConnected()`, yet all 25 repositories called synchronous `_connection.collection(...)`, causing requests to fail even after Atlas recovered unless another caller invoked `ensureConnected()`.
- **Before:** `Repository -> _connection.collection(name) -> db.collection(name)` → threw `StateError` whenever `_db` was null or disconnected.
- **After:** `Repository -> await _connection.getCollection(name) -> await ensureConnected(retryCooldown)` → single-flight reconnect (preserving DoH SRV/TXT fallback and cooldown throttling) → returns fresh `DbCollection`, or throws a credential-free `ServiceUnavailableException(503, 'database_unavailable')` if MongoDB remains unreachable.
- **Safety:** Preserves all repository interfaces, MongoDB collection names, schemas, and indexes; prevents duplicate concurrent connect attempts and unbounded retry storms.

---

## 6. Repository & Core Files Modified / Created

### Created
1. `backend/test/database/mongo_connection_resilience_test.dart` (5 TD-06 resilience tests)
2. `python_lyrics_service/requirements.lock` (23 pinned runtime dependencies)
3. `docs/SPRINT_0_STAGE_2_REMEDIATION_REPORT.md`

### Modified
1. `ai_service/README.md` (TD-04 deprecation notice)
2. `backend/lib/src/database/mongo_connection.dart` (TD-06 `getCollection()` + injectable test `dbConnector`)
3. `python_lyrics_service/Dockerfile` (install from `requirements.lock` with `--no-deps`)
4. **All 25 MongoDB Repositories migrated to `await getCollection(...)`:**
   - `backend/lib/src/modules/albums/repositories/album_details_repository.dart`
   - `backend/lib/src/modules/artists/repositories/artist_profile_repository.dart`
   - `backend/lib/src/modules/assistant/repositories/assistant_repository.dart`
   - `backend/lib/src/modules/auth/repositories/auth_user_repository.dart`
   - `backend/lib/src/modules/auth/repositories/session_repository.dart`
   - `backend/lib/src/modules/discovery/repositories/discovery_radar_repository.dart`
   - `backend/lib/src/modules/downloads/repositories/downloads_repository.dart`
   - `backend/lib/src/modules/home/repositories/home_discovery_repository.dart`
   - `backend/lib/src/modules/insights/repositories/insights_repository.dart`
   - `backend/lib/src/modules/library/repositories/library_repository.dart`
   - `backend/lib/src/modules/lyrics/repositories/lyrics_repository.dart`
   - `backend/lib/src/modules/lyrics/repositories/user_lyrics_repository.dart`
   - `backend/lib/src/modules/media/repositories/media_repository.dart`
   - `backend/lib/src/modules/notifications/repositories/notifications_repository.dart`
   - `backend/lib/src/modules/playlists/repositories/ai_playlist_proposal_repository.dart`
   - `backend/lib/src/modules/playlists/repositories/playlists_repository.dart`
   - `backend/lib/src/modules/radio/repositories/radio_repository.dart`
   - `backend/lib/src/modules/search/repositories/search_repository.dart`
   - `backend/lib/src/modules/social_sync/repositories/social_sync_repository.dart`
   - `backend/lib/src/modules/sponsored_audio/repositories/sponsored_audio_repository.dart`
   - `backend/lib/src/modules/studio/repositories/studio_repository.dart`
   - `backend/lib/src/modules/subscriptions/repositories/subscriptions_repository.dart`
   - `backend/lib/src/modules/users/repositories/user_preferences_repository.dart`
   - `backend/lib/src/modules/users/repositories/user_profile_repository.dart`
   - `backend/lib/src/modules/users/repositories/user_security_repository.dart`

---

## 7. New Tests Added (`backend/test/database/mongo_connection_resilience_test.dart`)

1. Initial connection succeeds and subsequent `getCollection()` reuses active connection without reconnecting.
2. Degraded-startup recovery: initially disconnected `MongoConnection` connects cleanly on first `getCollection()`.
3. Temporary outage & mid-run disconnect recovery: returns `503 database_unavailable` without leaking URI credentials during outage, then reconnects seamlessly once reachable.
4. Concurrent `getCollection()` calls coalesce into a single-flight reconnect attempt (zero duplicate connects).
5. `retryCooldown` throttles repeated reconnect attempts when MongoDB remains unreachable.

---

## 8 & 9. Python Dependency Lockfile & Dockerfile Changes

- Generated `python_lyrics_service/requirements.lock` from the verified `.venv` runtime package set (23 pinned `==` packages matching `requirements.txt`: `fastapi==0.168.4`, `uvicorn==0.58.0`, `pydantic==2.14.4`, `pydantic-settings==2.16.4`, `httpx==0.29.0`, `python-dotenv==1.2.4`, and all transitive dependencies; dev-only `pytest`/`ruff` excluded).
- Updated `python_lyrics_service/Dockerfile` lines 21–23 to `COPY requirements.lock ./` and `RUN pip install --no-cache-dir --no-deps -r requirements.lock`. Preserved non-root `cadence` user, `/health/live` healthcheck, and `uvicorn` startup command.

---

## 10 & 11. Verification Commands & Before/After Comparison

| Layer | Command | Stage 1 Baseline | Stage 2 Result | Delta |
|---|---|---:|---:|---|
| **Dart Shelf Backend** | `dart analyze` & `dart test` | 260 passed; 0 errors/warnings | **265 passed, 0 failed**; 0 errors, 0 warnings; **0 remaining `.collection()` calls in modules** | **+5 TD-06 tests**, 0 regressions |
| **Python Lyrics Service** | `pip check`, `pip install --dry-run --no-deps --no-index -r requirements.lock`, `pytest -q`, `ruff check app tests`, `ruff format --check app tests` | 71 passed | **71 passed, 0 failed**; all 23 locked packages satisfied; Ruff 0 errors, 51 files formatted, `pip check` clean | Deterministic lockfile verified, 0 regressions |
| **Flutter** | Unmodified in Stage 2 | 364 passed, 0 failed | Unmodified (364 passed baseline preserved) | 0 regressions |

---

## 12 & 13. Remaining Technical Debt & Items Requiring Approval

- **Out of Scope / Remaining Debt (from Assessment):** TD-05 (`LyricsProvider` decomposition), TD-07 (large Flutter screens), TD-08 (`backend/lib/features/music/` unification), TD-09 (`material_ui` deprecation infos), TD-10 (minor dead constants/infos).
- **Limitations:**
  - `requirements.lock` pins exact versions without SHA-256 hashes because offline sandboxed environments cannot query PyPI hash digests; hash-verified locking (e.g. `pip-compile --generate-hashes` or `uv pip compile --generate-hashes`) can be added in a networked CI step.
  - Live MongoDB Atlas reconnection was verified via isolated fake `Db` connectors rather than inducing a live Atlas outage.
- **Decision Awaiting Explicit Approval:** Whether to proceed with deleting the deprecated `ai_service/` directory, continue to Sprint 0 Stage 3 / remaining debt, or begin Phase 7.
