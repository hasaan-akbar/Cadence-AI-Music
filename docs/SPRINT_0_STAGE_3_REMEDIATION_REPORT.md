# Cadence AI — Sprint 0, Stage 3 Remediation Report

**Date:** 2026-12-23  
**Scope:** Maintainability, modular architecture, and technical debt cleanup addressing **TD-05**, **TD-07**, **TD-08**, **TD-09**, and **TD-10** from `docs/ENGINEERING_HEALTH_ASSESSMENT.md`.  
**Status:** Complete & Verified — **367/367 Flutter**, **265/265 Dart Shelf Backend**, **71/71 Python Lyrics Service**, **0 Dart Backend analyzer issues**, **0 Flutter errors / 0 warnings / 0 non-`material.dart` infos**.

---

## 1. Executive Summary

Sprint 0 Stage 3 resolved all five maintainability and structural consistency items while preserving 100% of existing user-visible behavior, API contracts, Provider/ChangeNotifier state management, and cross-service boundaries:

- **TD-05 (`LyricsProvider` Modularization):** Decomposed the 1,718-line `LyricsProvider` monolith into three focused, independently testable `ChangeNotifier` providers (`LyricsPlaybackSyncProvider`, `LyricsGenerationProvider`, `PersonalLyricsLibraryProvider`) while preserving `LyricsProvider` (~680 lines) as a zero-duplication backward-compatible facade. Added 3 focused unit tests in `test/td05_lyrics_provider_modularization_test.dart`.
- **TD-07 (Large Flutter Screen Modularization):** Extracted **3,441 lines** of cohesive, self-contained UI widgets, dialogs, and custom painters out of 5 of the largest Flutter screens (`library_screen.dart`, `artist_discography_screen.dart`, `playing_queue_screen.dart`, `ai_studio_screen.dart`, `local_music_library_screen.dart`) into dedicated feature `widgets/` modules without redesigning or altering UI behavior.
- **TD-08 (Backend Music Module Consistency):** Consolidated the legacy top-level `backend/lib/features/music/`, `backend/lib/routes/music_routes.dart`, and `backend/lib/config/environment.dart` into the canonical `backend/lib/src/modules/music/` and `backend/lib/src/config/jamendo_environment.dart` layout, removing the legacy directories while preserving all public exports in `backend/lib/backend.dart` and all `/api/v1/music/online/*` routes.
- **TD-09 (Flutter Analyzer Deprecation Investigation):** Audited all 251 baseline `flutter analyze` diagnostics. Migrated the 1 real non-material deprecated API (`SliverReorderableList.onReorder` → `onReorderItem` in `playing_queue_screen.dart`), eliminated all 2 pre-existing test warnings and all 8 style infos, and documented the remaining 245 Flutter 3.47+ `package:flutter/material.dart` → `package:material_ui/material_ui.dart` SDK deprecation infos as planned framework debt (not introducing an unapproved package dependency or broad framework rewrite).
- **TD-10 (Dead Constants & Minor Cleanup):** Verified zero references to `ApiEndpoints.lyricsSync` (`/ai/lyrics/sync`) and removed it; removed unused import in `test/online_music_test.dart` and unused `resetError` parameter in `test/widget_test.dart`; resolved all 12 Dart backend `prefer_initializing_formals` infos and all 7 Flutter `prefer_initializing_formals` + 1 `unnecessary_underscores` infos.

---

## 2. TD-05 — `LyricsProvider` Architecture Before & After

### Before
- Single file: `lib/features/lyrics/providers/lyrics_provider.dart` (**1,718 lines**) combining:
  1. Track lyrics retrieval, Stage 2 identification, and personal track versions.
  2. Stage 3 AI original lyrics generation + Stage 5 Urdu ↔ Roman Urdu transliteration & in-memory caching.
  3. Stage 6 Personal Lyrics Library CRUD, pagination, search/sort/favorites filtering, and HTTP 409 conflict handling.
  4. Phase 6 real-time `LyricsTimingIndex` synchronization and playback stream subscriptions.

### After
- **`lib/features/lyrics/providers/lyrics_playback_sync_provider.dart`** (~225 lines): Owns `LyricsTimingIndex`, `LyricsSyncSnapshot`, `PlaybackStatus`, `O(log n)` `syncToPosition`, `bindPlaybackStreams` / `unbindPlaybackStreams`, and stream cleanup on `dispose()`.
- **`lib/features/lyrics/providers/lyrics_generation_provider.dart`** (~340 lines): Owns AI generation state, validation, error classification, and Urdu ↔ Roman Urdu transliteration + session cache (`_transliterationCache`, `_syncedRomanLinesByTrack`).
- **`lib/features/lyrics/providers/personal_lyrics_library_provider.dart`** (~375 lines): Owns Stage 6 `user_lyrics` CRUD, pagination, search/sort/favorites, `activeUserLyrics`, and HTTP 409 optimistic concurrency conflict state.
- **`lib/features/lyrics/providers/lyrics_provider.dart`** (~680 lines): Clean facade & track-lyrics/versions orchestrator. Composes (or accepts injected) child providers, forwards notifications without duplicating state, exposes `playbackSync`, `generation`, and `library` accessors, and properly removes listeners and disposes only owned child instances in `dispose()`.

---

## 3. New Provider & Test Files (TD-05)

1. `lib/features/lyrics/providers/lyrics_playback_sync_provider.dart`
2. `lib/features/lyrics/providers/lyrics_generation_provider.dart`
3. `lib/features/lyrics/providers/personal_lyrics_library_provider.dart`
4. `test/td05_lyrics_provider_modularization_test.dart` (3 unit tests verifying standalone sync + stream cleanup, generation validation/clear, and facade delegation without disposing external child providers)

---

## 4. Existing Public APIs Preserved

All public getters, methods, and constructor parameters on `LyricsProvider` remain 100% backward compatible across all existing screens (`SynchronizedLyricsScreen`, `LyricsDetailsScreen`, `AiLyricsGeneratorScreen`, `PersonalLyricsLibraryScreen`, `LyricsEditorScreen`, `LyricsSyncEditorScreen`), `PlayerProvider`, `app.dart`, and all existing lyrics test suites.

---

## 5. TD-07 — Large Flutter Screen Extraction Details

| Screen File | Before (Lines) | After (Lines) | Reduction | Extracted Widget Module |
|---|---:|---:|---:|---|
| `lib/features/library/screens/library_screen.dart` | 2,067 | 685 | **-1,382** | `lib/features/library/widgets/library_vault_widgets.dart` |
| `lib/features/artist/screens/artist_discography_screen.dart` | 1,968 | 835 | **-1,133** | `lib/features/artist/widgets/artist_discography_widgets.dart` |
| `lib/features/music_player/screens/playing_queue_screen.dart` | 1,967 | 1,568 | **-399** | `lib/features/music_player/widgets/playing_queue_dialogs.dart` |
| `lib/features/ai_studio/screens/ai_studio_screen.dart` | 2,089 | 1,731 | **-358** | `lib/features/ai_studio/widgets/ai_studio_components.dart` |
| `lib/features/local_music/screens/local_music_library_screen.dart` | 2,083 | 1,910 | **-173** | `lib/features/local_music/widgets/local_music_library_widgets.dart` |
| **Total Extracted** | **10,174** | **6,729** | **-3,445** | **5 focused widget modules** |

*Note:* `stem_isolation_screen.dart` and `synchronized_lyrics_screen.dart` were inspected; their build methods are tightly coupled to local `StatefulWidget` animation/scroll controllers without standalone private widget classes at file scope, so they were intentionally left untouched rather than performing risky forced splits.

---

## 6. Screens & Widgets Modified / Created (TD-07)

### Created Widget Modules
1. `lib/features/library/widgets/library_vault_widgets.dart` (`LibraryVaultHeader`, `PinnedVaultHubGrid`, `PersonalArchiveBentoCard`, `FollowedArtistsCarousel`, `LibraryCollectionView`, `LibrarySyncSummaryCard`, `LibraryViewToggleButton`, `LibraryLoadingSkeleton`, `LocalMusicEntryCard`)
2. `lib/features/artist/widgets/artist_discography_widgets.dart` (`DiscographyArtistHeader`, `CatalogTimelineCard`, `DiscographyFilterRibbon`, `YearGroupedReleasesFeed`, `FlatReleasesFeed`, `DiscographyLayoutToggleBtn`, `DiscographyLoadingSkeleton`)
3. `lib/features/music_player/widgets/playing_queue_dialogs.dart` (`SaveQueueAsPlaylistDialog`, `AddTracksToQueueSheet`, `MiniEqBars`)
4. `lib/features/ai_studio/widgets/ai_studio_components.dart` (`TasteMetricRow`, `AcousticRadarPainter`, `StudioTaskCard`, `StudioTagChip`)
5. `lib/features/local_music/widgets/local_music_library_widgets.dart` (`RecentlyAddedLocalCard`, `LocalMusicScanProgressBanner`)

### Modified Screens
- `lib/features/library/screens/library_screen.dart`
- `lib/features/artist/screens/artist_discography_screen.dart`
- `lib/features/music_player/screens/playing_queue_screen.dart`
- `lib/features/ai_studio/screens/ai_studio_screen.dart`
- `lib/features/local_music/screens/local_music_library_screen.dart`

---

## 7. TD-08 — Backend Music Module Structure Before & After

### Before
```
backend/lib/
  config/environment.dart
  features/music/
    controllers/music_controller.dart
    models/online_track.dart
    services/jamendo_service.dart
  routes/music_routes.dart
```

### After
```
backend/lib/src/
  config/jamendo_environment.dart
  modules/music/
    controllers/music_controller.dart
    models/online_track.dart
    routes/music_routes.dart
    services/jamendo_service.dart
```

- Removed legacy `backend/lib/config/`, `backend/lib/features/`, and `backend/lib/routes/` directories (zero duplication).
- Updated `backend/lib/backend.dart` exports so all external consumers (`bin/server.dart`, `test/features/music/*`) remain 100% compatible with zero API or route changes.

---

## 8. TD-09 — Flutter Analyzer Investigation & Findings

### Baseline Diagnostic Breakdown (`flutter analyze` before Stage 3: 251 issues)
1. **240 `deprecated_member_use` infos (`package:flutter/material.dart`):** Flutter 3.47+ SDK notice suggesting `package:material_ui/material_ui.dart`. `material_ui` is not currently a dependency in `pubspec.yaml`; migrating 240+ files across the entire app is a high-risk framework migration explicitly deferred as planned technical debt rather than introducing an external package to silence infos.
2. **1 real non-material deprecation (`playing_queue_screen.dart:420`):** `SliverReorderableList.onReorder` deprecated after Flutter v3.41.0 in favor of `onReorderItem` (which natively adjusts `newIndex` for removed items). **Fixed safely** in Stage 3 and verified with `playing_queue_screen_test.dart`.
3. **2 test warnings:** Unused import in `test/online_music_test.dart:7` and unused optional parameter `resetError` in `test/widget_test.dart:79`. **Fixed.**
4. **8 style infos:** 7 `prefer_initializing_formals` and 1 `unnecessary_underscores` (`search_screen.dart:1603`). **Fixed.**

### Post-Stage 3 `flutter analyze` Result
- **0 errors, 0 warnings, 0 non-`material.dart` infos.**
- **245** `package:flutter/material.dart` SDK deprecation infos (+5 corresponding to the 5 newly extracted widget files importing `material.dart`).

---

## 9. TD-10 — Dead Constants & Minor Cleanup Details

- Removed unreferenced `ApiEndpoints.lyricsSync = '/ai/lyrics/sync'` from `lib/core/network/api_endpoints.dart` after verifying zero references across `lib/`, `test/`, and `backend/`.
- Removed unused `online_track_model.dart` import from `test/online_music_test.dart`.
- Removed unused `resetError` parameter/field from `_ScriptedAuthRepository` in `test/widget_test.dart`.
- Replaced `(_, __)` with `(_, _)` in `lib/features/search/screens/search_screen.dart`.
- Applied Dart 3.13 `prefer_initializing_formals` across 5 Flutter files (`connectivity_service.dart`, `lyrics_sync_editor_controller.dart`, `player_provider.dart`, `media_artwork_cache_service.dart`, `playback_session_storage_service.dart`) and all 6 Dart backend files (`music_controller.dart`, `jamendo_service.dart`, `music_routes.dart`, `mongo_connection.dart`, `lyrics_service.dart`, `mongo_connection_resilience_test.dart`), bringing `backend/` `dart analyze` from 12 infos to **0 issues found**.

---

## 10. Complete Modified / Created / Moved File List

### Created
- `lib/features/lyrics/providers/lyrics_playback_sync_provider.dart`
- `lib/features/lyrics/providers/lyrics_generation_provider.dart`
- `lib/features/lyrics/providers/personal_lyrics_library_provider.dart`
- `lib/features/library/widgets/library_vault_widgets.dart`
- `lib/features/artist/widgets/artist_discography_widgets.dart`
- `lib/features/music_player/widgets/playing_queue_dialogs.dart`
- `lib/features/ai_studio/widgets/ai_studio_components.dart`
- `lib/features/local_music/widgets/local_music_library_widgets.dart`
- `test/td05_lyrics_provider_modularization_test.dart`
- `docs/SPRINT_0_STAGE_3_REMEDIATION_REPORT.md`

### Moved (TD-08)
- `backend/lib/config/environment.dart` → `backend/lib/src/config/jamendo_environment.dart`
- `backend/lib/features/music/controllers/music_controller.dart` → `backend/lib/src/modules/music/controllers/music_controller.dart`
- `backend/lib/features/music/models/online_track.dart` → `backend/lib/src/modules/music/models/online_track.dart`
- `backend/lib/features/music/services/jamendo_service.dart` → `backend/lib/src/modules/music/services/jamendo_service.dart`
- `backend/lib/routes/music_routes.dart` → `backend/lib/src/modules/music/routes/music_routes.dart`

### Modified
- `lib/features/lyrics/providers/lyrics_provider.dart`
- `lib/features/library/screens/library_screen.dart`
- `lib/features/artist/screens/artist_discography_screen.dart`
- `lib/features/music_player/screens/playing_queue_screen.dart`
- `lib/features/ai_studio/screens/ai_studio_screen.dart`
- `lib/features/local_music/screens/local_music_library_screen.dart`
- `lib/core/network/api_endpoints.dart`
- `lib/core/services/connectivity_service.dart`
- `lib/features/lyrics/services/lyrics_sync_editor_controller.dart`
- `lib/features/music_player/providers/player_provider.dart`
- `lib/features/music_player/services/media_artwork_cache_service.dart`
- `lib/features/music_player/services/playback_session_storage_service.dart`
- `lib/features/search/screens/search_screen.dart`
- `test/online_music_test.dart`
- `test/widget_test.dart`
- `backend/lib/backend.dart`
- `backend/lib/src/database/mongo_connection.dart`
- `backend/lib/src/modules/lyrics/services/lyrics_service.dart`
- `backend/test/database/mongo_connection_resilience_test.dart`

---

## 11 & 12. Tests Executed & Before/After Comparison

| Component | Command | Stage 2 Baseline | Stage 3 Verified Result | Delta |
|---|---|---:|---:|---|
| **Flutter Static Analysis** | `flutter analyze` | 0 errors, 2 warnings, 249 infos (9 non-material) | **0 errors, 0 warnings, 0 non-material infos** (245 `material.dart` SDK infos) | **-2 warnings, -9 non-material infos** |
| **Flutter Full Suite** | `flutter test -r compact` | 364 passed, 0 failed | **367 passed, 0 failed** (`All tests passed!`) | **+3 TD-05 tests**, 0 regressions |
| **Dart Backend Analysis** | `dart analyze` | 0 errors, 0 warnings, 12 infos | **No issues found! (0 errors, 0 warnings, 0 infos)** | **-12 infos** |
| **Dart Backend Full Suite** | `dart test -r compact` | 265 passed, 0 failed | **265 passed, 0 failed** (`All tests passed!`) | 0 regressions |
| **Python Lyrics Service** | `pytest -q`, `ruff check app tests` | 71 passed, Ruff clean | **71 passed, 0 failed**, Ruff `All checks passed!` | 0 regressions |

---

## 13 & 14. Remaining Technical Debt, Risks & Recommendations

- **Planned Framework Debt (TD-09):** `package:flutter/material.dart` → `package:material_ui/material_ui.dart` migration (245 SDK infos) should be evaluated as a dedicated SDK upgrade task once `material_ui` stabilizes across Flutter 3.50+ and `pubspec.yaml` dependencies.
- **Additional Screen Modularization (Optional Future Work):** `stem_isolation_screen.dart` (2,253 lines) and `local_music_library_screen.dart` (1,910 lines) still contain large `State` build helpers coupled to animation/filter state; further extraction can be performed incrementally when those features are next modified.
- **Legacy `ai_service/` (TD-04):** Remains intact and deprecated per Stage 2, awaiting explicit approval for deletion.
- **Note on Transient Disk Timing:** During one parallel run of 11 test files, `phase6_stage4_lyrics_sync_recovery_test.dart` showed a transient Windows file-lock timing flake on temp directory cleanup; it passed cleanly both standalone and in the full 367-test suite run.

---

## 15. Out-of-Scope Confirmation

- **Phase 7** was **not** started.
- `ai_service/` was **not** deleted or archived.
- No database schemas, MongoDB collections, indexes, authentication/JWT flows, API contracts, lyrics generation/sync algorithms, or playback/background audio engines were altered.
- No new state management frameworks, external UI libraries, or deployments were introduced.
