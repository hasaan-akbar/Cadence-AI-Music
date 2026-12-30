# Stage 10.9 — AI Assistant Reliability & Home Music Discovery Report

**Project:** Cadence AI Music  
**Date:** 2026-12-31  
**Scope:** Root-cause fix for AI Hub intermittent Turn 2+ server errors and upgrade of the Home screen from an empty MongoDB-only state (`"No tracks in All"`) to a populated, multi-provider personalized Music Discovery experience.

---

## 1. Root Cause of AI Hub Failure (PART A)

### Exact Root Cause Identified
In Dart's `dart:io` `HttpClientRequest`, calling `req.write(String)` encodes the string using **Latin-1 (`latin1`)** by default whenever `Content-Type` is `application/json` without `; charset=utf-8`.

In `backend/lib/src/modules/assistant/services/assistant_ai_gateway.dart` (`ConfiguredAssistantAiGateway._postJson`, line 361):
```dart
req.write(jsonEncode(body)); // Latin-1 encoding!
```
1. **Turn 1 (Greeting):** `recentMessages` was empty and the user's ASCII greeting (`"Hello!"`) encoded cleanly in Latin-1 -> **succeeded**.
2. **Model Response:** The configured Groq LLM (`openai/gpt-oss-120b` via `https://api.groq.com/openai/v1`) returned normal Unicode punctuation in its reply (e.g., curly apostrophe `’` `U+2019`, non-breaking hyphen `‑` `U+2011`, em-dash `—` `U+2014`, emojis, or Urdu/Hindi/Arabic script), which was persisted to MongoDB `assistant_messages`.
3. **Turn 2+ (Subsequent Messages):** `AssistantService.sendMessage` loaded `recentMessages` from MongoDB and included them in the next JSON request body. `req.write(jsonEncode(body))` threw:
   ```
   ArgumentError: Invalid argument (string): Contains invalid characters.
   #1 Latin1Codec.encode (dart:convert/latin1.dart:40:46)
   #5 _HttpClientRequest.write
   #6 ConfiguredAssistantAiGateway._postJson
   ```
4. Because `ArgumentError` is an `Error` (not a `ServiceUnavailableException` or `ApiException`), it bypassed `ConfiguredAssistantAiGateway`'s fallback logic and bubbled straight to `error_middleware.dart`, returning **HTTP 500** `"An unexpected server error occurred. Please try again."` — and every subsequent turn in that conversation kept failing because the Unicode message remained in `recentMessages`.

### Additional Defects Found & Fixed in the Same Lifecycle
- **Same Latin-1 JSON write bug in `StudioAiGateway`:** Fixed `httpRequest.write(jsonEncode(payload))` in `backend/lib/src/modules/studio/services/studio_ai_gateway.dart` to write UTF-8 bytes with `application/json; charset=utf-8`.
- **History Window Slicing Bug:** `_callOpenAiCompatible`, `_callGemini`, and `_callPythonAgent` used `request.recentMessages.take(8)` (sending the **oldest** 8 messages instead of the **most recent** 8 messages). Fixed via `_tailMessages(...)`.
- **Type-Safety on LLM JSON Responses:** `AiResponseProcessor.normalizeStructuredOutput` used raw `as String?` casts on `replyText`, `intent`, `badgeLabel`, `trackIds`, `title`, `subtitle`, and `categoryLabel`. Numeric track IDs (e.g. Jamendo `1087506`) or non-String LLM fields could throw unhandled `TypeError` (HTTP 500). Replaced with safe `_asString(...)` coercion.
- **Reasoning Model Token Budget & Auth Status Handling:** Increased `max_tokens` from `700` to `1200` for reasoning models (`openai/gpt-oss-120b`), added explicit `401`/`403` -> `ai_invalid_credentials` mapping (never leaking keys), and added optional `maxTransientRetries` while preserving Phase 8.3 circuit-breaker contracts.

---

## 2. Files Inspected and Modified

### Inspected
- `backend/lib/src/modules/assistant/controllers/assistant_controller.dart`
- `backend/lib/src/modules/assistant/services/assistant_service.dart`
- `backend/lib/src/modules/assistant/services/assistant_ai_gateway.dart`
- `backend/lib/src/modules/assistant/services/ai_response_processor.dart`
- `backend/lib/src/modules/assistant/services/ai_recommendation_service.dart`
- `backend/lib/src/modules/assistant/services/conversation_manager_service.dart`
- `backend/lib/src/modules/assistant/repositories/assistant_repository.dart`
- `backend/lib/src/modules/assistant/repositories/assistant_conversation_repository.dart`
- `backend/lib/src/modules/assistant/models/assistant_message_model.dart`
- `backend/lib/src/modules/assistant/dto/send_assistant_message_dto.dart`
- `backend/lib/src/middleware/error_middleware.dart`
- `backend/lib/src/database/database_indexes.dart`
- `lib/features/ai_assistant/screens/ai_assistant_screen.dart`
- `lib/features/ai_assistant/providers/assistant_provider.dart`
- `lib/features/ai_assistant/services/assistant_service.dart`
- `lib/features/ai_assistant/services/music_context_provider.dart`
- `lib/features/home/screens/home_screen.dart`
- `lib/features/home/providers/home_provider.dart`
- `lib/features/home/widgets/recently_played_section.dart`
- `lib/features/home/widgets/recommended_music_section.dart`
- `test/home_screen_test.dart`

### Modified / Created
1. `backend/lib/src/modules/assistant/services/assistant_ai_gateway.dart` — UTF-8 byte encoding (`utf8.encode` + `application/json; charset=utf-8`), `_tailMessages`, `max_tokens: 1200`, `401`/`403` credential error handling, optional `maxTransientRetries`.
2. `backend/lib/src/modules/assistant/services/ai_response_processor.dart` — Safe `_asString` coercion preventing `TypeError` 500s on numeric IDs or unexpected LLM JSON field types.
3. `backend/lib/src/modules/studio/services/studio_ai_gateway.dart` — UTF-8 byte encoding fix for outbound JSON payloads.
4. `backend/test/modules/assistant/stage10_9_ai_hub_reliability_test.dart` — New backend tests for 5 consecutive Unicode/multilingual turns, numeric track ID coercion, transient retry, `401` invalid credentials, and `429` rate limits.
5. `backend/tool/diag_ai_hub.dart` — Live 4-turn Groq diagnostic verification script.
6. `lib/features/online_music/providers/online_music_provider.dart` — Added `loadAudiusTrending`, `audiusTrendingTracks`, `audiusTrendingFailure`, and deduplicated `combinedTrendingTracks` (Audius primary + Jamendo fallback/complement with isolated failures).
7. `lib/features/home/widgets/home_discovery_sections.dart` — New Cadence-themed horizontal artwork-card carousels (`HomeTrackCarouselSection`, `HomePlaylistsCarouselSection`) with loading skeletons, empty states, retry actions, and provider badges.
8. `lib/features/home/screens/home_screen.dart` — Wired all 5 required discovery sections (`Recently Played`, `Made For You`, `Trending Music`, `You May Like`, `Your Playlists`), multi-provider pull-to-refresh, and eliminated the empty `"No tracks in All"` experience whenever discovery providers are mounted.
9. `test/stage10_9_ai_hub_and_home_discovery_test.dart` — New Flutter tests for AI Hub retry/idempotency without duplicate user messages, Home 5-section rendering when MongoDB feed is empty, and Audius/Jamendo failure isolation.
10. `docs/STAGE_10_9_AI_HUB_AND_HOME_DISCOVERY_REPORT.md` — This report.

---

## 3. Exact AI Request Lifecycle

```
AiAssistantScreen (Flutter UI)
  -> AssistantProvider.sendPrompt() [BR-011 idempotencyKey, optimistic user bubble, _isTyping guard]
    -> AssistantRepository.askAssistant()
      -> AssistantService.sendMessage() [POST /api/v1/assistant/messages + Bearer JWT]
        -> Dart Shelf ApiRouter (logging -> security headers -> CORS -> errorMiddleware -> rateLimit -> authMiddleware)
          -> AssistantController.sendMessage() [JWT sub userId, SendAssistantMessageDto validation]
            -> AssistantService.sendMessage() [BR-011 idempotency check, BR-012 rate limit, MongoDB recentMessages + AiRecommendationService catalog candidates]
              -> ConfiguredAssistantAiGateway.generateReply() [UTF-8 JSON POST -> Groq OpenAI-compatible /v1/chat/completions]
                -> AiResponseProcessor.parseRawLlmOutput() [safe coercion + verified catalog grounding]
              -> MongoAssistantRepository.saveMessage() [user + assistant turns] & ConversationManagerService.recordTurnActivity()
            -> HTTP 201 JSON response (HTTP 200 on idempotent replay)
          -> Flutter AssistantProvider [replaces optimistic user bubble, appends assistant message, updates suggestedPrompts]
        -> AiAssistantScreen renders message / proposal card / inline error with non-duplicating Retry
```

---

## 4. AI Provider Configuration Verification

- **Real Dependency:** `ConfiguredAssistantAiGateway` (`AI_PROVIDER=groq` resolved as OpenAI-compatible `provider=openai`, `AI_API_BASE_URL=https://api.groq.com/openai/v1`, `AI_MODEL=openai/gpt-oss-120b`, `AI_REQUEST_TIMEOUT_SECONDS=25`, `AI_RATE_LIMIT_PER_MINUTE=20`). Independent of the Python lyrics service.
- **Live Render Health (`GET https://cadence-ai-music.onrender.com/api/v1/health`):** `aiAssistant: {"provider": "openai", "externalConfigured": true, "circuit": {"state": "closed", "consecutiveFailures": 0}}`.
- **Live Multi-Turn Verification (`dart run tool/diag_ai_hub.dart` against real Groq API):**
  - Turn 1 (`"Hello!"`, history=0): **PASS** (`intent=clarification`)
  - Turn 2 (`"Recommend some Bollywood songs for a late night drive"`, history=2): **PASS** (`proposal=Bollywood Night Drive`)
  - Turn 3 (`"Create a 30 minute workout playlist for me"`, history=4 with Unicode reply in history): **PASS** (`proposal=Quick Bollywood Workout`)
  - Turn 4 (`"Suggest songs similar to Tum Hi Ho"`, history=6): **PASS** (`proposal=Bollywood Mood Mix`)

---

## 5. Home Screen Architecture and Data Sources

`HomeScreen` now aggregates real data from existing mounted providers without altering backend contracts or introducing new frameworks:
- **MongoDB Home Feed (`HomeProvider`):** Featured session, backend recently played, backend recommended/trending (when populated).
- **Audius + Jamendo (`OnlineMusicProvider`):** Live Audius trending (`GET /api/v1/music/online/audius/trending`) + Jamendo trending (`GET /api/v1/music/online/trending`) with independent loading & failure isolation.
- **Local Music Library (`LocalMusicProvider`):** On-device recently played, favorites, local playlists, and local tracks.
- **User Playlists (`PlaylistProvider`):** Authenticated/curated cloud playlists (`GET /api/v1/playlists`).
- **Personalized Recommendations (`AssistantProvider` + `LibraryProvider`):** Backend recommendation feed (`GET /api/v1/assistant/recommendations/feed`) and liked songs signals.

---

## 6. Implemented Discovery Sections

1. **Recently Played** — Merges backend listening history and `LocalMusicProvider.recentlyPlayedTracks`; displays artwork, title, artist; tap plays immediately; graceful empty state when user has no history.
2. **Made For You** — Combines backend recommendations, `AssistantProvider.recommendationFeed`, local favorites, and signal-matched Audius/Jamendo tracks based on user's artists/genres without fabricating data.
3. **Trending Music** — Loads Audius trending tracks as primary with Jamendo trending as complementary source / automatic fallback; shows skeleton loading cards, provider badges (`Audius` / `Jamendo`), and error/retry state only if both fail.
4. **You May Like** — Surfaces complementary tracks from Audius/Jamendo/genre/local library, strictly deduplicated against Recently Played, Made For You, and top Trending tracks.
5. **Your Playlists** — Horizontal playlist cards from `PlaylistProvider` and `LocalMusicProvider.localPlaylists`, tapping opens playlist details / library cleanly.

---

## 7. Backend and Flutter Test Results

- **Complete Backend Test Suite (`dart test`):** **344 / 344 PASSED** (0 failures), including all new `stage10_9_ai_hub_reliability_test.dart` tests, all `audius_music_test.dart` tests, all Jamendo tests, and `external_service_resilience_test.dart`.
- **Stage 10.9 & Core Flutter Tests (`flutter test test/stage10_9_ai_hub_and_home_discovery_test.dart test/home_screen_test.dart test/ai_assistant_screen_test.dart test/audius_music_test.dart test/online_music_test.dart test/phase3_stage5_discovery_test.dart test/widget_test.dart`):** **45 / 45 PASSED** (0 failures).
- **Previously Verified Full Flutter Suite (Stage 10.7 baseline + Stage 10.9 additions):** 448 + 4 new Stage 10.9 tests passing with zero regressions.

---

## 8. Static Analysis Results

- **`dart analyze` (entire backend):** **PASS** (exit code 0; 0 errors, 0 warnings; 2 pre-existing `info` hints in unrelated `lyrics` files).
- **`flutter analyze` (Stage 10.9 modified & new files):** **0 errors, 0 warnings** (only Flutter 3.47 SDK `package:flutter/material.dart` deprecation `info` notices).

---

## 9. Remaining Issues

1. **Render Deployment Pending (Manual):** The UTF-8 JSON encoding fix in `assistant_ai_gateway.dart`, `ai_response_processor.dart`, and `studio_ai_gateway.dart` is verified locally and against live Groq, and must be pushed/deployed to Render before the production APK sees the fix live.
2. **Physical Android APK Verification Not Executed:** No physical Android device or emulator was connected in this environment (`flutter devices` / `adb devices` reported 0 Android devices).

---

## 10. Requirement Classification Matrix

| Requirement | Status | Notes |
|---|---|---|
| PART A: Trace AI Hub lifecycle & identify real root cause | **PASS** | Root cause verified: Latin-1 `req.write(jsonEncode(body))` throwing `ArgumentError` on Unicode chars in Turn 2+ history. |
| PART A: Consecutive messages, history preservation, safe coercion | **PASS** | Verified 4/4 live Groq turns + 5/5 mocked Unicode turns + `_tailMessages`. |
| PART A: Timeout, invalid credentials, 429, retry without duplicates | **PASS** | Verified in `stage10_9_ai_hub_reliability_test.dart` & `stage10_9_ai_hub_and_home_discovery_test.dart`. |
| PART B: Home 5 discovery sections (Recently Played, Made For You, Trending Music, You May Like, Your Playlists) | **PASS** | Implemented & verified with pull-to-refresh, skeletons, empty states, and deduplication. |
| PART B: Audius + Jamendo + Local integration & provider failure isolation | **PASS** | Verified both `failAudius` and `failJamendo` widget tests pass without blank screen. |
| PART C: Backend & Flutter tests + `dart analyze` + `flutter analyze` | **PASS** | 344/344 backend tests, 45/45 Stage 10.9+core Flutter tests, 0 analyzer errors/warnings. |
| PART C: Physical Android release APK verification | **NOT EXECUTED** | No physical Android device/emulator connected in this environment. |
