# Phase 7.1 — AI Music Assistant & Personalization Architecture

## 1. Architectural Overview

Phase 7.1 establishes a modular, privacy-aware, production-oriented architecture for the Cadence AI Music Assistant and Personalization foundation without disrupting existing playback, authentication, library, or the independent Python Lyrics Service (`cadence_ai/python_lyrics_service`).

### Communication Flow

```text
Flutter Client (Provider / ChangeNotifier)
  ├── MusicContextProvider (read-only adapter over PlayerProvider + QueueProvider)
  ├── UserPreferenceContextBuilder (read-only adapter over SettingsProvider)
  ├── AssistantProvider ──► AssistantRepository ──► AssistantService (ApiClient + JWT)
  └── AiResponseProcessor (client display normalization)
          │
          │ HTTPS JSON + Bearer JWT (/api/v1/assistant/*)
          ▼
Dart Shelf Backend (`backend/lib/src/modules/assistant/`)
  ├── AssistantRoutes (authenticationMiddleware JWT guard)
  ├── AssistantController (strict JWT `sub` userId extraction + DTO validation)
  ├── AssistantService (orchestration, BR-011 idempotency, BR-012 rate limit, logging)
  │     ├── ConversationManagerService ──► MongoAssistantConversationRepository
  │     ├── UserPreferenceContextService ──► UserPreferencesRepository + Signals
  │     ├── AiRecommendationService ──► MongoAssistantRepository (`tracks`)
  │     └── ConfiguredAssistantAiGateway ──► AiResponseProcessor
  │               ├── Python AI Agent (`AI_AGENT_BASE_URL`, optional)
  │               ├── Gemini / OpenAI-compatible LLM (`AI_API_KEY`, optional)
  │               └── Deterministic Catalog-Grounded Fallback (`catalog_assistant`)
  └── MongoDB Atlas
        ├── `assistant_conversations` (owner-scoped threads)
        ├── `assistant_messages` (owner-scoped + optional `conversationId`)
        ├── `users` (`preferences` subdocument — reused, never duplicated)
        ├── `tracks`, `liked_tracks`, `listening_history` (read-only grounding)
```

> **Service Independence:** The Python Lyrics Service (`python_lyrics_service`) remains completely independent and unmodified.

---

## 2. Component Responsibilities

| Component | Backend File(s) | Flutter File(s) | Responsibility |
| :--- | :--- | :--- | :--- |
| **AI Assistant Service** | `services/assistant_service.dart`, `services/assistant_ai_gateway.dart` | `services/assistant_service.dart`, `repositories/assistant_repository.dart`, `providers/assistant_provider.dart` | Orchestrates authenticated turns, idempotency (BR-011), per-user rate limiting (BR-012), provider dispatch, and structured logging. |
| **Conversation Management** | `services/conversation_manager_service.dart`, `repositories/assistant_conversation_repository.dart`, `models/assistant_conversation_model.dart`, `dto/assistant_conversation_dto.dart` | `models/assistant_conversation_model.dart`, `providers/assistant_provider.dart` | Manages multi-thread conversation lifecycle (create, list, fetch, rename, archive, cascade-delete), auto-titling, and strict 403/404 `userId` isolation. |
| **Chat Message Models** | `models/assistant_message_model.dart`, `dto/send_assistant_message_dto.dart` | `models/chat_message_model.dart`, `models/assistant_response_model.dart` | Strongly typed roles (`ChatMessageRole` / `AssistantMessageRole`), canonical intents (`AssistantIntent`), optional `conversationId`, `personalizationApplied`, `processingLatencyMs`, proposals, and stem previews. |
| **Music Context Provider** | `dto/send_assistant_message_dto.dart` (`AssistantPlaybackContextDto`) | `services/music_context_provider.dart`, `models/music_context_model.dart` | Read-only adapter capturing active track, playback status, upcoming queue IDs, and context label from `PlayerProvider` & `QueueProvider` without modifying or duplicating player state. |
| **User Preference Context** | `services/user_preference_context_service.dart`, `models/user_preference_context_model.dart` | `services/user_preference_context_builder.dart`, `models/user_preference_context_model.dart` | Reuses canonical `UserPreferencesRepository` / `SettingsProvider` and enforces privacy toggles (`aiCopilotEnabled`, `personalizationEnabled`, `privateSession`, `saveListeningHistory`). |
| **AI Recommendation Service** | `services/ai_recommendation_service.dart`, `models/assistant_recommendation_model.dart`, `dto/assistant_recommendation_dto.dart` | `models/assistant_recommendation_model.dart` | Extracts query signals (keywords, BPM, language), fetches verified MongoDB `tracks`, and ranks with explainable personalization signals (zero fabricated track IDs). |
| **AI Response Processing** | `services/ai_response_processor.dart` | `services/ai_response_processor.dart` | Parses raw/fenced LLM JSON, strips control characters, validates intents/badges/prompts, filters track IDs against verified catalog candidates, and enforces `stemPreview.isPreviewOnly = true`. |

---

## 3. REST API Contracts (`/api/v1/assistant`)

All endpoints require `Authorization: Bearer <accessToken>` (JWT verified by `authenticationMiddleware`; `userId` derived strictly from `sub`).

### 3.1 Messages (Backward-Compatible + Optional Threading)

- **`GET /api/v1/assistant/messages?limit=50&conversationId=<optional>`** → `200 OK`
  - Returns `{ messages, totalCount, suggestedPrompts, providerStatus, conversationId? }`.
- **`POST /api/v1/assistant/messages`** → `201 Created` (`200 OK` on BR-011 idempotent replay)
  - Request:
    ```json
    {
      "prompt": "Build a warm lo-fi study mix around 96 bpm",
      "conversationId": "conv_optional_id",
      "idempotencyKey": "idem_optional_key",
      "context": {
        "activeTrackId": "trk_1",
        "activeTrackTitle": "Sub-Atmospheric Entry",
        "activeArtistName": "Kaelen Vance",
        "activeAlbumTitle": "Silicon Dusk",
        "activeLanguage": "en",
        "playbackStatus": "playing",
        "queueTrackIds": ["trk_2"],
        "recentTrackTitles": ["Tape Reverie"],
        "contextLabel": "Focus Queue"
      }
    }
    ```
  - Response `data`: `{ conversationId?, userMessage, assistantMessage, replyText, recommendedTrackIds, suggestedPrompts, proposal?, stemPreview?, intent, badgeLabel, provider, modelVersion, personalizationApplied, processingLatencyMs, replayed }`.
  - Errors: `400` (`empty_prompt`, `prompt_too_long`, `invalid_conversation_id`, `invalid_idempotency_key`), `401`, `403` (`ai_copilot_disabled` or foreign conversation), `404` (unknown conversation), `429` (per-user rate limit), `503` (AI provider unavailable/timeout).
- **`DELETE /api/v1/assistant/messages?conversationId=<optional>`** → `200 OK`
- **`DELETE /api/v1/assistant/messages/<messageId>`** → `200 OK` (`403`/`404` on ownership mismatch)

### 3.2 Conversations (Phase 7.1)

- **`GET /api/v1/assistant/conversations?limit=20&includeArchived=false`** → `200 OK`
  - Returns `{ conversations: AssistantConversationRecord[], totalCount }`.
- **`POST /api/v1/assistant/conversations`** → `201 Created`
  - Request: `{ "title": "Optional title (max 120 chars)" }`
  - Returns `{ conversation }`.
- **`GET /api/v1/assistant/conversations/<conversationId>?limit=50`** → `200 OK`
  - Returns `{ conversation, messages, totalCount }`. Enforces `403`/`404` ownership.
- **`PATCH /api/v1/assistant/conversations/<conversationId>`** → `200 OK`
  - Request: `{ "title": "New Title", "isArchived": false }` (at least one required).
  - Returns `{ conversation }`.
- **`DELETE /api/v1/assistant/conversations/<conversationId>`** → `200 OK`
  - Cascade-deletes the conversation and all messages scoped to it. Returns `{ deleted: true, conversationId, deletedMessageCount }`.

### 3.3 Personalized Recommendations (Phase 7.1)

- **`POST /api/v1/assistant/recommendations`** → `200 OK`
  - Request:
    ```json
    {
      "seedPrompt": "Late-night instrumental study",
      "mood": "focus",
      "genres": ["Ambient", "Lo-Fi"],
      "language": "en",
      "minBpm": 80,
      "maxBpm": 115,
      "limit": 6,
      "context": { "activeTrackId": "trk_1", "activeArtistName": "Kaelen Vance" }
    }
    ```
  - Response `data`:
    ```json
    {
      "items": [
        {
          "track": { "id": "trk_lofi_2", "title": "Tape Reverie", "...": "..." },
          "score": 2.15,
          "reason": "Matches your request and favorite genres",
          "matchedSignals": ["query_match", "favorite_genre", "recent_artist_affinity"]
        }
      ],
      "totalCount": 1,
      "strategy": "personalized_catalog",
      "personalizationApplied": true,
      "extractedKeywords": ["Ambient", "Lo-Fi", "focus"],
      "targetBpmMin": 80,
      "targetBpmMax": 115,
      "languageFilter": "en"
    }
    ```

---

## 4. MongoDB Collections & Indexes

- `assistant_conversations`:
  - `idx_assistant_conversations_id_unique`: `{ conversationId: 1 }` (`unique: true`)
  - `idx_assistant_conversations_user_updated`: `{ userId: 1, updatedAt: -1 }`
- `assistant_messages`:
  - `idx_assistant_messages_message_id_unique`: `{ messageId: 1 }` (`unique: true`)
  - `idx_assistant_messages_user_created`: `{ userId: 1, createdAt: 1 }`
  - `idx_assistant_messages_user_idempotency`: `{ userId: 1, idempotencyKey: 1 }` (`sparse: true`)
  - `idx_assistant_messages_user_conversation_created`: `{ userId: 1, conversationId: 1, createdAt: 1 }` (`sparse: true`)

---

## 5. Environment Variables (`backend/.env`)

- `AI_PROVIDER` (`auto` | `python_agent` | `gemini` | `openai` | `catalog_assistant`)
- `AI_AGENT_BASE_URL`, `AI_AGENT_SERVICE_TOKEN`
- `AI_API_BASE_URL`, `AI_API_KEY`, `AI_MODEL`
- `AI_REQUEST_TIMEOUT_SECONDS` (default `25`)
- `AI_MAX_PROMPT_LENGTH` (default `1000`)
- `AI_RATE_LIMIT_PER_MINUTE` (default `20`)
- `AI_CONVERSATION_HISTORY_LIMIT` (default `12`, clamped `1..50`)
- `AI_RECOMMENDATION_LIMIT` (default `6`, clamped `1..20`)
- `AI_PERSONALIZATION_ENABLED` (default `true`)
