# Cadence AI Music

Cadence AI Music is a Flutter mobile application backed by a Dart Shelf + MongoDB Atlas backend (`backend/`) and an independent Python FastAPI AI Lyrics microservice (`python_lyrics_service/`).

---

## Phase 6 — Stage 1: Real-Time Lyrics Synchronization Core & Playback Integration

### Architecture Overview

```text
Audio Engine (just_audio via PlayerRepository)
  └── positionStream / statusStream / completedStream
        └── PlayerProvider (playback state, seek, pause, resume, completion)
              └── LyricsProvider (ChangeNotifier)
                    ├── LyricsTimingIndex (pre-sorted immutable index, built once per track/doc)
                    ├── LyricsSyncService / LyricsSynchronizationService (O(log n) binary search)
                    └── LyricsSyncSnapshot (position, activeLineIndex, nextLineIndex, status, progress)
                          └── SynchronizedLyricsScreen → LyricsLineWidget (RTL/LTR + Urdu/Roman Urdu)
```

### Synchronization Engine (`lib/features/lyrics/services/lyrics_sync_service.dart`)

- **`LyricsTimingIndex`**: Built once per loaded `LyricsModel` or `UserLyricsModel` without reordering or mutating the underlying lyrics list. Invalid negative timestamps are skipped safely.
- **Timestamp Matching (`O(log n)` Binary Search)**: `LyricsSyncService.evaluate(...)` uses an upper-bound binary search over the pre-sorted index to resolve:
  - `activeLineIndex` (`-1` before the first timestamp; deterministic last-line ordering on duplicate identical timestamps)
  - `nextLineIndex` (next upcoming timed line, or `-1` at the end)
  - `lineProgress` (`[0.0, 1.0]` within the active line interval)
  - `status` (`LyricsSyncStatus`: `idle`, `unsynchronized`, `waitingForFirstLine`, `syncing`, `paused`, `completed`)
- **LRC Compatibility**: `parseLrc(String rawLrc)` preserves `[ti:]`, `[ar:]`, `[al:]`, `[offset:]` headers, `[mm:ss.xx]` & `[mm:ss.xxx]`, multi-timestamp lines, blank lines, and Unicode (Urdu, Hindi, Arabic, Roman Urdu, etc.), while safely ignoring malformed timestamps.

### Playback State & Provider Integration (`LyricsProvider` & `PlayerProvider`)

- **Real Playback Position**: `PlayerProvider` forwards real audio engine position ticks, `pause()`, `resume()`, `seek(..., isSeek: true)`, status transitions, and track completion directly to `LyricsProvider` without introducing periodic timers or duplicate audio engines.
- **Stream Binding**: `LyricsProvider.bindPlaybackStreams(...)` / `unbindPlaybackStreams()` / `dispose()` safely manage direct stream subscriptions, cancelling any prior subscriptions to prevent duplicates or memory leaks.
- **Pause & Seek Behaviour**: While paused, stray non-seek position events keep the active line frozen with zero redundant `notifyListeners()` calls. Explicit seeks (`isSeek: true`) recalculate immediately forward or backward.
- **Track Changes**: `LyricsProvider.onTrackChanged(...)` resets synchronization state immediately and increments the async request token so late responses from the previous track cannot overwrite the new track.
- **Rebuild Minimization**: `LyricsProvider.syncToPosition(...)` only calls `notifyListeners()` when `activeLineIndex`, `nextLineIndex`, `syncStatus`, or `lineProgress` (delta >= `0.02`) meaningfully changes.

### Known Limitations (Stage 1 Scope)

- Stage 1 focuses on the synchronization core and playback integration foundation. Advanced real-time highlighting / auto-scroll animations (Stage 2) and manual timing adjustment editor UI (Stage 3) are intentionally out of scope for this stage.

### Running Synchronization & Regression Tests

```powershell
# Phase 6 Stage 1 + targeted lyrics test suite
Set-Location 'd:\My Items\mydocx\6th semester\All Labs\AI_Music\app\cadence_ai'
flutter test test/phase6_stage1_lyrics_sync_test.dart test/stage6_lyrics_editor_and_library_test.dart test/roman_urdu_transliteration_test.dart test/multilingual_lyrics_test.dart test/ai_lyrics_generator_screen_test.dart test/lyrics_identification_test.dart test/synchronized_lyrics_screen_test.dart

# Full Flutter suite
flutter test
```

---

## Phase 6 — Stage 3: Manual Lyrics Timing Adjustment & Synchronization Editor

### Architecture

- **`LyricsSyncEditorController`** (`lib/features/lyrics/services/lyrics_sync_editor_controller.dart`): Separates all timing-edit state, validation, undo history, batch offsetting, and persistence rules from UI widgets. Never mutates source `LyricsModel` or `UserLyricsModel` objects in place.
- **`LyricsSyncEditorScreen`** (`lib/features/lyrics/screens/lyrics_sync_editor_screen.dart`, route `/lyrics/sync-editor`): Mobile-friendly dark editor wired into `PlayerProvider` and `LyricsProvider`, also launchable directly from `PersonalLyricsEditorScreen` via the **Adjust Lyrics Timing** action.

### Capabilities & Safeguards

- **Individual Line Adjustment:** Configurable step (`50ms`, `100ms` default, `250ms`), backward/forward shifting clamped at `>= 0ms`, and **Sync to Current Position** reading real playback position from `PlayerProvider`.
- **Batch Adjustment:** Multi-line selection or **Select All Timed** with step shifts and custom millisecond offsets; preserves relative spacing, clamps safely at `>= 0ms`, leaves unselected lines untouched, and supports single-step batch Undo.
- **Undo & Reset:** Bounded undo stack for individual and batch edits, **Reset Line**, **Reset All**, and `PopScope` unsaved-changes confirmation dialog.
- **Preview Synchronization:** Delegates live preview directly to Stage 1's `LyricsSyncService.evaluate(...)` (`O(log n)` binary search) with Stage 2 smooth auto-scroll and manual-scroll **Resume Auto-Scroll** support.
- **Persistence & Copyright Policy:** Saves eligible personal/AI lyrics (`user_created`, `ai_generated`, `user_edited`) via existing Phase 5 Stage 6 `PUT /api/v1/lyrics/:id` with optimistic concurrency (`409 Conflict` + reload). Strictly blocks persisting third-party provider lyrics (`lrclib`, `musixmatch`, etc.), offering preview-only mode with an explicit notice.

### Running Stage 3 Tests

```powershell
Set-Location 'd:\My Items\mydocx\6th semester\All Labs\AI_Music\app\cadence_ai'
flutter test test/phase6_stage3_lyrics_sync_editor_test.dart test/phase6_stage2_lyrics_highlighting_test.dart test/phase6_stage1_lyrics_sync_test.dart test/stage6_lyrics_editor_and_library_test.dart test/roman_urdu_transliteration_test.dart test/multilingual_lyrics_test.dart test/ai_lyrics_generator_screen_test.dart test/lyrics_identification_test.dart test/synchronized_lyrics_screen_test.dart
```

---

## Phase 6 — Stage 4: Synchronization Persistence & Recovery Enhancements

### Draft Storage Architecture (`LyricsSyncDraftService`)

- **`LyricsSyncDraftService`** (`lib/features/lyrics/services/lyrics_sync_draft_service.dart`): Reuses Cadence AI's app-private JSON file persistence pattern (atomic `.tmp` write-then-rename, zero new external dependencies, completely separate from MongoDB Atlas).
- **Minimal, Safe Payload:** Stores only `draftKey`, `trackId`, `lyricsId`, `userId`, `lyricsSource`, `originalVersion`, language/script/romanization metadata, `modifiedAt`, and per-line `originalStartTimeMs`/`originalEndTimeMs`/`modifiedStartTimeMs`/`modifiedEndTimeMs`/`text`/`transliteratedText`. Never stores JWT tokens or credentials.
- **Validation & Isolation:** Rejects corrupted JSON, invalid negative timestamps, `endTimeMs <= startTimeMs`, mismatched line counts, and drafts belonging to a different user, track, or lyrics document.

### Autosave, Recovery & Conflict Handling

- **Debounced Autosave:** `LyricsSyncEditorController` debounces timing edits (`800ms` default) before writing drafts, displaying live status badges (`Unsaved Changes`, `Saving Draft`, `Draft Saved`, `Recovery Available`, `Save Failed`).
- **Crash & Restart Recovery:** Reopening `LyricsSyncEditorScreen` checks for a valid draft and displays a confirmation dialog (**Restore Draft** / **Discard Draft**) without silently overwriting saved lyrics.
- **Final Save & HTTP 409 Conflicts:** Deletes the local draft only after confirmed successful persistence via `LyricsProvider.updateUserLyrics`. On backend failure or `409 Conflict`, preserves the local draft, surfaces a **Retry** or **Reload** action, and prevents duplicate in-flight saves. Third-party provider lyrics remain strictly preview-only.

### Known Limitations (Stage 4 Scope)

- Automated tests verify file-based restart recovery in isolated temporary directories and mock backend APIs; live MongoDB Atlas persistence verification requires running the Dart Shelf backend against a configured Atlas database.

### Running Stage 4 & Targeted Lyrics Regression Tests

```powershell
Set-Location 'd:\My Items\mydocx\6th semester\All Labs\AI_Music\app\cadence_ai'
flutter test test/phase6_stage5_lyrics_integration_test.dart test/phase6_stage4_lyrics_sync_recovery_test.dart test/phase6_stage3_lyrics_sync_editor_test.dart test/phase6_stage2_lyrics_highlighting_test.dart test/phase6_stage1_lyrics_sync_test.dart test/stage6_lyrics_editor_and_library_test.dart test/roman_urdu_transliteration_test.dart test/multilingual_lyrics_test.dart test/ai_lyrics_generator_screen_test.dart test/lyrics_identification_test.dart test/synchronized_lyrics_screen_test.dart
```

---

## Phase 6 — Final Module Structure & Verified Quality Summary

### Final Phase 6 Module Structure (`lib/features/lyrics/`)

- `services/lyrics_sync_service.dart` — `LyricsSyncService` / `LyricsSynchronizationService`, `LyricsTimingIndex` (`O(log n)` binary search), `LyricsSyncSnapshot`, `LyricsSyncStatus`, `parseLrc`
- `services/lyrics_sync_draft_service.dart` — `LyricsSyncDraftService`, `LyricsSyncDraft`, `LyricsSyncDraftLine` (atomic app-private JSON draft storage & validation)
- `services/lyrics_sync_editor_controller.dart` — `LyricsSyncEditorController`, `LyricsSyncDraftStatus` (individual/batch edits, undo/reset, debounced autosave, crash/restart recovery, HTTP 409 conflict resilience, copyright policy)
- `providers/lyrics_provider.dart` — Unified `ChangeNotifier` managing lyrics retrieval, AI generation, Urdu/Roman Urdu transliteration, personal lyrics CRUD, and real-time playback synchronization
- `widgets/lyrics_line_widget.dart` — Per-line `RepaintBoundary` widget with active, upcoming, past, and unsynchronized states plus RTL/LTR directionality
- `screens/synchronized_lyrics_screen.dart` — Live synchronized playback view with smooth viewport-centered auto-scroll, manual-scroll pause, and **Resume Auto-Scroll**
- `screens/lyrics_sync_editor_screen.dart` — Manual timing adjustment & synchronization preview editor (`/lyrics/sync-editor`)

### Final Phase 6 Verified Automated Test Results

| Layer | Command | Verified Result |
|---|---|---|
| **Python Lyrics Service** | `pytest -q`, `ruff check`, `ruff format --check`, `pip check` | **71 passed, 0 failed**; Ruff 0 errors, 51 files formatted, `pip check` clean |
| **Dart Shelf Backend** | `dart analyze` & `dart test` | **254 passed, 0 failed**; 0 errors, 0 warnings (1 pre-existing info) |
| **Flutter Targeted Lyrics Suite (11 files)** | `flutter test test/phase6_* ...` | **50 passed, 0 failed** |
| **Flutter Full Suite** | `flutter test` | **353 passed, 9 pre-existing failures** (0 new failures) |

> **Verification Scope Note:** Automated tests use isolated fakes/mocks and temporary local directories. Live MongoDB Atlas persistence, live external API calls, and physical device playback verification must be performed separately against configured production/staging credentials.



