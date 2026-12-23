# Cadence AI — Sprint 0, Stage 1 Remediation Report

**Date:** 2026-12-23  
**Scope:** Targeted remediation of **TD-01**, **TD-02**, and **TD-03** from `docs/ENGINEERING_HEALTH_ASSESSMENT.md`.  
**Status:** Complete & Verified — **100% Green across Python (71/71), Dart Backend (260/260), and Flutter (364/364)**.

---

## 1. Executive Summary

All three Sprint 0 Stage 1 technical-debt items have been resolved cleanly with minimal, surgical changes:

- **TD-01 Resolved:** `test/security_frontend_test.dart` now compiles and passes all 3 frontend security tests (route guard redirects, metadata sanitization, and logger secret redaction), bringing full-workspace `flutter analyze` to **0 errors**.
- **TD-02 Resolved:** All 8 pending-timer Flutter test failures are eliminated by hardening `PlayerProvider.dispose()` to be idempotent and registering `addTearDown(playerProvider.dispose)` inside the affected widget tests so `AudioVisualizerService._fallbackTimer` (`45ms`) and `PlayerProvider._persistDebounce` (`400ms`) are cancelled before Flutter's post-test `!timersPending` invariant check. The entire Flutter test suite now passes (**364 passed, 0 failed**).
- **TD-03 Resolved:** `backend/render.yaml` now defines `cadence-python-lyrics-service` alongside `cadence-ai-backend` with `LYRICS_SERVICE_BASE_URL`, `LYRICS_SERVICE_API_KEY`, `LYRICS_SERVICE_TIMEOUT_SECONDS`, and `INTERNAL_API_KEY` (zero hardcoded secrets). `AppConfig.validateForStartup()` now fails fast in production when `LYRICS_SERVICE_BASE_URL` is configured without `LYRICS_SERVICE_API_KEY`, backed by 6 new unit tests in `backend/test/config/lyrics_service_config_validation_test.dart`.

---

## 2. TD-01 — Root Cause & Exact Changes

- **Root Cause:** `LocalMusicPlatformGateway` (`lib/features/local_music/services/local_music_platform_channel.dart:190`) added `Future<Map<String, String?>> extractArtworkBatch(List<ArtworkExtractionRequest> requests)` in Phase 4, but `_StubLocalGateway` in `test/security_frontend_test.dart` was never updated, preventing the entire security test file from compiling.
- **Exact Change (`test/security_frontend_test.dart`):** Implemented the deterministic stub override:
  ```dart
  @override
  Future<Map<String, String?>> extractArtworkBatch(
    List<ArtworkExtractionRequest> requests,
  ) async => const <String, String?>{};
  ```
- **Why Safe:** Zero production code touched; all existing route-guard, control-character sanitization, and log-redaction assertions remain completely intact and now execute in CI.

---

## 3. TD-02 — Root Cause & Lifecycle Changes

- **Root Cause:**
  1. In `test/acoustic_prompt_screen_test.dart`, `test/ai_radio_screen_test.dart`, `test/ai_studio_screen_test.dart`, `test/radio_station_screen_test.dart`, and `test/stem_isolation_screen_test.dart`, `PlayerProvider` was passed via `ChangeNotifierProvider.value` and disposed only in an outer `tearDown(...)` block—which executes **after** `TestWidgetsFlutterBinding.postTest()` asserts `!timersPending`.
  2. In `test/playlist_details_screen_test.dart` and `test/widget_test.dart`, `PlayerProvider` was created directly inside `testWidgets` and never disposed at all.
  3. Consequently, `AudioVisualizerService._fallbackTimer` (`45ms` periodic) and `PlayerProvider._persistDebounce` (`400ms` debounce) remained active at post-test invariant verification.
- **Exact Changes:**
  - `lib/features/music_player/providers/player_provider.dart`: Made `PlayerProvider.dispose()` idempotent (`if (_isDisposed) return;` + `_persistDebounce = null;`) so double-disposal from both `addTearDown` and outer `tearDown` is completely safe.
  - Registered `addTearDown(playerProvider.dispose)` (or `addTearDown(player.dispose)`) inside the widget test bodies of all 7 test files so teardown runs in LIFO order **before** `postTest()` checks `!timersPending`.
- **Why Safe:** Production playback, visualizer fallback animation, session persistence debounce, and background audio behavior are completely unchanged; no timer intervals were altered and no test invariants were weakened.

---

## 4. TD-03 — Deployment & Startup Validation Changes

- **`backend/render.yaml`:**
  - Added `LYRICS_SERVICE_BASE_URL` (`sync: false`), `LYRICS_SERVICE_API_KEY` (`sync: false`), and `LYRICS_SERVICE_TIMEOUT_SECONDS` (`"12"`) to `cadence-ai-backend`.
  - Added `cadence-python-lyrics-service` web service using `../python_lyrics_service/Dockerfile` and `../python_lyrics_service` context, `healthCheckPath: /health/live`, `SERVICE_ENV: production`, `SERVICE_HOST: 0.0.0.0`, `SERVICE_PORT: "8001"`, `INTERNAL_API_KEY` (`sync: false`), `DART_BACKEND_URL` (`sync: false`), `LYRICS_PROVIDER: lrclib`, and `LYRICS_GENERATION_PROVIDER: none`.
  - Validated YAML syntax via Python `yaml.safe_load`: `['cadence-ai-backend', 'cadence-python-lyrics-service']`.
- **`backend/lib/src/config/app_config.dart`:**
  - In `AppConfig.validateForStartup()` (when `isProduction` is true), added paired validation throwing `StateError` if `lyricsService.baseUrl.trim().isNotEmpty && lyricsService.apiKey.trim().isEmpty`.
  - Preserved optional-integration behavior when `LYRICS_SERVICE_BASE_URL` is absent and preserved local development behavior (`APP_ENV=development`).
- **`backend/README.md`:** Documented production `LYRICS_SERVICE_*` and matching `INTERNAL_API_KEY` / `DART_BACKEND_URL` Render variables.
- **`backend/test/config/lyrics_service_config_validation_test.dart`:** Added 6 focused unit tests verifying optional omission, missing API key rejection, API-key-only optional policy, valid HTTPS+key pass, insecure HTTP rejection, and local dev HTTP allowance.

---

## 5. Complete List of Created & Modified Files

### Created
1. `backend/test/config/lyrics_service_config_validation_test.dart`
2. `docs/SPRINT_0_STAGE_1_REMEDIATION_REPORT.md`

### Modified
1. `test/security_frontend_test.dart` (TD-01)
2. `lib/features/music_player/providers/player_provider.dart` (TD-02 — idempotent `dispose()` guard)
3. `test/acoustic_prompt_screen_test.dart` (TD-02)
4. `test/ai_radio_screen_test.dart` (TD-02)
5. `test/ai_studio_screen_test.dart` (TD-02)
6. `test/playlist_details_screen_test.dart` (TD-02)
7. `test/radio_station_screen_test.dart` (TD-02)
8. `test/stem_isolation_screen_test.dart` (TD-02)
9. `test/widget_test.dart` (TD-02)
10. `backend/render.yaml` (TD-03)
11. `backend/lib/src/config/app_config.dart` (TD-03)
12. `backend/README.md` (TD-03)

---

## 6 & 7. Verification Commands & Before/After Comparison

| Layer | Command | Before (Assessment Baseline) | After (Sprint 0 Stage 1) | Delta |
|---|---|---:|---:|---|
| **Python Lyrics Service** | `pytest -q`, `ruff check app tests`, `ruff format --check app tests`, `pip check` | 71 passed, Ruff 0 errors, `pip check` clean | **71 passed, 0 failed**; Ruff 0 errors, 51 files formatted, `pip check` clean | 0 regressions |
| **Dart Shelf Backend** | `dart analyze` & `dart test` | 254 passed; 0 errors, 0 warnings, 9 infos | **260 passed, 0 failed**; 0 errors, 0 warnings, 9 infos | **+6 TD-03 config tests**, 0 regressions |
| **Render YAML Check** | `python -c "import yaml; yaml.safe_load(open('../backend/render.yaml'))"` | Missing `python_lyrics_service` & `LYRICS_SERVICE_*` | **Valid YAML** (`cadence-ai-backend`, `cadence-python-lyrics-service`) | Fixed |
| **Flutter Static Analysis** | `flutter analyze` | 1 error, 2 warnings, 249 infos | **0 errors**, 2 pre-existing test warnings, 249 infos | **Error eliminated** |
| **Flutter Full Suite** | `flutter test` | 353 passed, 9 pre-existing failures | **364 passed, 0 failed** (`All tests passed!`) | **All 9 failures resolved (+11 passing tests)** |

---

## 8. Remaining Failures or Limitations

- **0 test failures** remain across Python, Dart Backend, and Flutter.
- Out-of-scope items from the Engineering Health Assessment (**TD-04** through **TD-10**, including the 2 pre-existing test warnings in `online_music_test.dart` and `widget_test.dart` and the 249 Flutter 3.50 `material.dart` deprecation infos) were intentionally left untouched per Sprint 0 Stage 1 boundaries.

---

## 9. Security Considerations

- Zero hardcoded API keys, JWT secrets, or MongoDB credentials were added to `backend/render.yaml`, `backend/README.md`, or any test file (`sync: false` used for all Render secrets).
- `security_frontend_test.dart` now actively executes in CI, verifying protected route redirects and local metadata control-character sanitization.
- Production backend startup now rejects incomplete `LYRICS_SERVICE_BASE_URL` without `LYRICS_SERVICE_API_KEY`.

---

## 10. Non-Deployment & Non-Destructive Confirmation

- **No live deployment** was performed to Render or any cloud provider.
- **No destructive operations** were executed against MongoDB Atlas or local user data.
- **TD-04 through TD-10 and Phase 7 have NOT been started.**
