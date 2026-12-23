# Cadence AI — Python Lyrics Service (Phase 5, Stage 5)

Independent Python FastAPI microservice for **Cadence AI Music** providing:
- **Stage 1:** Security, configuration, health monitoring, and schema foundation.
- **Stage 2:** Lyrics identification & authorized retrieval (`LRCLIB` / `Musixmatch`).
- **Stage 3:** AI original lyrics generation (`Google Gemini` / `OpenAI`) with copyright & originality safeguards.
- **Stage 4:** Multilingual language & script registry, native-script generation, RTL/Unicode validation, and post-retrieval language matching.
- **Stage 5:** Deterministic offline Urdu ↔ Roman Urdu transliteration (`cadence_standard` / `phonetic_simple`).

## Architectural Boundaries

```text
Flutter Application (Provider / ChangeNotifier)
        │
        ▼  (JWT-authenticated HTTPS REST API: POST /api/v1/lyrics/identify)
Existing Dart Shelf Backend (cadence_ai/backend)
        │  - User authentication & JWT verification
        │  - User authorization & MongoDB Atlas access
        │  - Holds LYRICS_SERVICE_API_KEY server-side only
        ▼  (Authenticated Internal API: POST /internal/v1/lyrics + X-Internal-API-Key)
Python Lyrics Service (cadence_ai/python_lyrics_service)
        │  1. Metadata normalization (Unicode, punctuation, featured artists)
        │  2. In-memory TTL cache + in-flight request deduplication
        │  3. Official provider query (LRCLIB / Musixmatch / disabled)
        │  4. Weighted song matching (ISRC > provider ID > title/artist/album/duration)
        │  5. Licensing & copyright enforcement
        ▼
Structured JSON Response → Dart Shelf Backend → Flutter Application
```

**Strict Boundaries:**
- Flutter **never** calls this Python service directly and **never** holds `INTERNAL_API_KEY` or provider credentials.
- Python **never** connects directly to MongoDB Atlas and does **not** duplicate user authentication.
- Stage 2 does **not** generate AI lyrics, translate, transliterate, or persist third-party copyrighted lyrics to MongoDB.

## Lyrics Identification Workflow

1. **Receive & Validate:** `POST /internal/v1/lyrics` validates `LyricsRequest` with Pydantic (`extra="forbid"`).
2. **Normalize Metadata:** Trims whitespace, collapses spaces, applies NFKC/NFKD Unicode folding, normalizes punctuation, extracts featured artists (`feat.`, `ft.`, `featuring`, `with`, `&`, `,`) without stripping meaningful title words, and preserves original metadata for display.
3. **Sufficiency Check:** Requires an exact `isrc` OR both a meaningful title and meaningful artist (rejects empty / `"Unknown Artist"` placeholders with `status: insufficient_metadata`).
4. **In-Memory Cache & Coalescing:** Looks up normalized `(isrc | title, artist, album, duration_bucket)` in a bounded TTL/LRU cache and coalesces concurrent identical requests.
5. **Provider Query:** Queries the configured official provider via `BaseLyricsProvider`.
6. **Candidate Matching (`SongMatcher`):**
   - Exact `ISRC` match (`0.99`) and exact provider track ID match (`0.98`) take priority over text similarity.
   - Weighted metadata matching blends title (`0.45`), primary/featured artist (`0.35`), optional album (`0.10`), and optional duration compatibility (`0.10`).
   - Enforces independent minimums for both title (`>= 0.65`) and artist (`>= 0.60`) so title-only collisions are rejected.
   - Penalizes large duration mismatches (`> 35s`).
   - Rejects near-tied distinct recordings (`margin <= 0.04`) with `status: ambiguous_match`.
7. **Licensing Enforcement:** Returns full lyrics only when explicitly permitted; never returns restricted lyrics; marks free-tier snippets as `status: not_licensed` with attribution and external link.

## Supported Lyrics Providers & Licensing

### 1. LRCLIB (Default — `LYRICS_PROVIDER=lrclib`)
- **Official Documentation:** https://lrclib.net/docs
- **Endpoints Used:** `GET /api/get` (exact lookup) and `GET /api/search` (candidate search).
- **Authentication:** No API key required; sends a descriptive `User-Agent` / `Lrclib-Client` header as required by LRCLIB guidelines.
- **Rate Limits:** Dynamic per-IP limits; honors `Retry-After` on HTTP `429` (`provider_rate_limited`) and caches permitted responses in memory to avoid unnecessary repeated calls.
- **Licensing & Limitations:** Community-maintained open lyrics database. Stage 2 keeps `allows_persistence=false` (in-memory TTL cache only; no MongoDB storage of third-party lyrics). Instrumental tracks return `status: not_found` with `metadata.is_instrumental: true`.

### 2. Musixmatch (Optional — `LYRICS_PROVIDER=musixmatch`)
- **Official Documentation:** https://developer.musixmatch.com/documentation
- **Endpoints Used:** `GET /ws/1.1/track.search` and `GET /ws/1.1/track.lyrics.get`.
- **Authentication:** Requires `LYRICS_PROVIDER_API_KEY` via environment variable.
- **Licensing & Limitations:**
  - Free developer tier is non-commercial and returns ~30% truncated snippets only (`content_access: snippet`, `status: not_licensed`, `allows_full_lyrics: false`, `allows_caching: false`, `allows_persistence: false`, with `copyright_notice`, `attribution`, and `external_url`).
  - Restricted tracks (`restricted == 1`) return `lyrics_text: null` and `status: not_licensed`.
  - Full commercial lyrics require an upgraded commercial Musixmatch license.

### 3. Disabled Mode (`LYRICS_PROVIDER=none`)
- Returns `status: provider_unavailable` cleanly without making outbound calls or fabricating lyrics.

## Implemented Endpoints

| Method | Path | Auth | Description |
| --- | --- | --- | --- |
| `GET` | `/health` | Public | Service metadata (`service_name`, `status`, `version`, `environment`) |
| `GET` | `/health/live` | Public | Process liveness probe |
| `GET` | `/health/ready` | Public | Local readiness probe (`200` when started & `INTERNAL_API_KEY` set; `503` otherwise) |
| `GET` | `/internal/v1/status` | `X-Internal-API-Key` | Authenticated internal connectivity & capability check |
| `GET` | `/internal/v1/languages` | `X-Internal-API-Key` | Authoritative Stage 4 language, script, and direction registry |
| `POST` | `/internal/v1/lyrics/validate` | `X-Internal-API-Key` | Validates and normalizes `LyricsRequest` without external provider calls |
| `POST` | `/internal/v1/lyrics` | `X-Internal-API-Key` | Identifies song and retrieves permitted lyrics |
| `POST` | `/internal/v1/lyrics/generate` | `X-Internal-API-Key` | Generates original structured AI lyrics with copyright safeguards |
| `POST` | `/internal/v1/lyrics/transliterate` | `X-Internal-API-Key` | Deterministic Urdu ↔ Roman Urdu transliteration (preserves LRC & original text) |

## Result States (`data.status`)

- `found` — Confident match found and full lyrics are permitted.
- `not_found` — No candidates, low-confidence rejection, instrumental track, or metadata-only match.
- `ambiguous_match` — Multiple distinct recordings matched with nearly identical confidence.
- `insufficient_metadata` — Missing meaningful title/artist (and no ISRC).
- `provider_unavailable` — Provider disabled, unconfigured, unreachable, or timed out.
- `provider_rate_limited` — Provider returned HTTP 429 (`Retry-After` honored).
- `provider_error` — Provider authentication failure or malformed response.
- `not_licensed` — Song matched, but full lyrics are restricted or limited to a preview snippet under provider terms.

## Example Request & Response

### Request (`POST /internal/v1/lyrics`)
```json
{
  "track_id": "trk_101",
  "song": {
    "track_id": "trk_101",
    "title": "Blinding Lights",
    "artist": "The Weeknd",
    "album": "After Hours",
    "duration_seconds": 200.0,
    "isrc": "USUG11904206"
  },
  "preferred_language": "en"
}
```

### Response (`200 OK`)
```json
{
  "success": true,
  "data": {
    "track_id": "trk_101",
    "song": { "track_id": "trk_101", "title": "Blinding Lights", "artist": "The Weeknd", "album": "After Hours", "duration_seconds": 200.0, "isrc": "USUG11904206" },
    "lyrics_text": "Yeah, I've been tryna call...",
    "synced_lyrics": "[00:27.10] Yeah, I've been tryna call...",
    "metadata": { "source": "lrclib", "status": "found", "is_synced": true, "is_instrumental": false },
    "match": { "matched_title": "Blinding Lights", "matched_artist": "The Weeknd", "provider": "lrclib", "confidence": 1.0, "status": "matched" },
    "license": { "content_access": "full", "allows_full_lyrics": true, "allows_caching": true, "allows_persistence": false, "attribution": "Lyrics provided by LRCLIB (https://lrclib.net)" },
    "status": "found",
    "message": "Lyrics identified and retrieved successfully.",
    "cached": false
  },
  "request_id": "..."
}
```

## Environment Variables

| Variable | Default | Description |
| --- | --- | --- |
| `SERVICE_NAME` | `cadence-python-lyrics-service` | Service identifier |
| `SERVICE_VERSION` | `0.2.0` | Service version |
| `SERVICE_HOST` | `127.0.0.1` | Bind host (`0.0.0.0` in Docker) |
| `SERVICE_PORT` | `8001` | Listening port |
| `SERVICE_ENV` | `development` | `development`, `staging`, `production`, or `test` |
| `INTERNAL_API_KEY` | *(empty)* | Shared secret with Dart Shelf backend (`>= 32` chars in prod) |
| `DART_BACKEND_URL` | `http://127.0.0.1:8080` | Existing Dart backend URL (`https://`, non-local in prod) |
| `REQUEST_TIMEOUT` | `15.0` | Max request handling timeout in seconds |
| `LYRICS_PROVIDER` | `lrclib` | `lrclib`, `musixmatch`, or `none` |
| `LYRICS_PROVIDER_API_KEY` | *(empty)* | Required only when `LYRICS_PROVIDER=musixmatch` |
| `LYRICS_PROVIDER_BASE_URL` | *(provider default)* | Optional override (`https://` required in prod) |
| `LYRICS_PROVIDER_USER_AGENT` | `CadenceAI/0.2.0 (...)` | Client identification header sent to LRCLIB |
| `LYRICS_REQUEST_TIMEOUT_SECONDS` | `8.0` | Outbound provider HTTP timeout |
| `LYRICS_MATCH_CONFIDENCE_THRESHOLD` | `0.72` | Minimum confidence score (`0.5..1.0`) to accept a match |
| `LYRICS_CACHE_TTL_SECONDS` | `300` | In-memory cache TTL (`0` disables caching) |
| `LYRICS_CACHE_MAX_ENTRIES` | `512` | Maximum cached entries (LRU eviction) |
| `LYRICS_GENERATION_PROVIDER` | `gemini` | `gemini`, `openai`, or `none` |
| `LYRICS_GENERATION_API_KEY` | *(empty)* | Required for live AI generation (never exposed to Flutter) |
| `LYRICS_GENERATION_MODEL` | `gemini-2.0-flash` / `gpt-4o-mini` | Model identifier override |
| `LYRICS_GENERATION_BASE_URL` | *(provider default)* | Optional HTTPS override |
| `LYRICS_GENERATION_TIMEOUT_SECONDS` | `25.0` | Outbound AI provider timeout |
| `LYRICS_GENERATION_MAX_OUTPUT_TOKENS` | `1024` | Max tokens per generation (`128..4096`) |
| `LYRICS_GENERATION_TEMPERATURE` | `0.85` | Sampling temperature (`0.0..1.5`) |

## Stage 3: AI Original Lyrics Generation

### Flow
```text
Flutter AI Lyrics Generator Screen (Provider / ChangeNotifier)
        │  POST /api/v1/lyrics/generate (Bearer JWT)
        ▼
Existing Dart Shelf Backend (JWT Auth + Validation + Internal Key)
        │  POST /internal/v1/lyrics/generate (X-Internal-API-Key + X-Request-ID)
        ▼
Python Lyrics Service (LyricsGenerationService)
        │  1. Pydantic input validation (theme, genre, mood, structure, length, English)
        │  2. Originality & copyright policy guard (blocks song copying & artist imitation)
        │  3. Structured songwriting prompt builder
        │  4. Async AI provider call (Google Gemini or OpenAI-compatible)
        │  5. Output validation & section normalization
        ▼
Structured JSON Response → Dart Shelf Backend → Flutter Session State (no DB save in Stage 3)
```

### Supported AI Providers & Official Documentation
- **Google Gemini (Default — `LYRICS_GENERATION_PROVIDER=gemini`, model `gemini-2.0-flash`):**
  - Official docs: https://ai.google.dev/api/generate-content
  - Authenticates via `x-goog-api-key` HTTP header (never in URL query strings).
- **OpenAI Chat Completions (Optional — `LYRICS_GENERATION_PROVIDER=openai`, model `gpt-4o-mini`):**
  - Official docs: https://platform.openai.com/docs/api-reference/chat
  - Authenticates via `Authorization: Bearer <key>`.
- **Disabled / Missing Credentials:** Returns `status: provider_unavailable` honestly without fabricating lyrics.

### Copyright & Originality Safeguards
- Input policy validation rejects requests asking to reproduce, copy, continue, finish, or paraphrase copyrighted lyrics (`422`, `code: copyright_policy_violation`) and rejects requests asking to imitate a specific living artist (`422`, `code: artist_imitation_policy_violation`).
- General descriptive style instructions (e.g., `"emotional pop songwriting"`, `"dreamy acoustic atmosphere"`) are allowed.
- Automated policy checks are limited input filters and are explicitly documented as **not** constituting a legal guarantee of originality.

### Example Generation Request (`POST /internal/v1/lyrics/generate`)
```json
{
  "theme": "Long-distance relationship across different time zones",
  "genre": "Pop",
  "mood": "Emotional",
  "song_title": "Across the Distance",
  "style_description": "Dreamy and poetic modern pop songwriting",
  "structure": ["Verse 1", "Pre-Chorus", "Chorus", "Verse 2", "Bridge", "Final Chorus"],
  "length": "medium",
  "creative_instructions": "Focus on late-night phone calls and city lights.",
  "language": "English"
}
```

### Example Generation Response (`200 OK`)
```json
{
  "success": true,
  "data": {
    "status": "generated",
    "title": "Across the Distance",
    "lyrics": "[Verse 1]\n...",
    "genre": "Pop",
    "mood": "Emotional",
    "language": "English",
    "structure": ["Verse 1", "Pre-Chorus", "Chorus", "Verse 2", "Bridge", "Final Chorus"],
    "provider": "gemini",
    "model": "gemini-2.0-flash",
    "generated_at": "2026-12-22T09:30:00Z",
    "metadata": {
      "length": "medium",
      "section_count": 6,
      "word_count": 195,
      "policy_check_passed": true,
      "policy_note": "Automated input policy check passed; this is a limited policy filter and does not constitute a legal guarantee of originality."
    },
    "message": "Original lyrics generated successfully."
  },
  "request_id": "..."
}
```

## Stage 4: Multilingual Language Support

### Centralized Language Registry (`app/core/languages.py`)
Authoritative configuration for all 10 initial languages (Roman Urdu and other transliteration features are intentionally excluded from Stage 4 and belong to Stage 5):

| Code | Language | Native Name | Supported Script(s) | Direction | Generation | Retrieval |
| --- | --- | --- | --- | --- | --- | --- |
| `en` | English | English | `Latin` | LTR | Supported | Post-retrieval filter |
| `ur` | Urdu | اردو | `Urdu` | RTL | Supported | Post-retrieval filter |
| `hi` | Hindi | हिन्दी | `Devanagari` | LTR | Supported | Post-retrieval filter |
| `ar` | Arabic | العربية | `Arabic` | RTL | Supported | Post-retrieval filter |
| `pa` | Punjabi | ਪੰਜਾਬੀ / پنجابی | `Gurmukhi` (LTR, default), `Shahmukhi` (RTL) | LTR / RTL | Supported | Post-retrieval filter |
| `es` | Spanish | Español | `Latin` | LTR | Supported | Post-retrieval filter |
| `fr` | French | Français | `Latin` | LTR | Supported | Post-retrieval filter |
| `de` | German | Deutsch | `Latin` | LTR | Supported | Post-retrieval filter |
| `tr` | Turkish | Türkçe | `Latin` | LTR | Supported | Post-retrieval filter |
| `pt` | Portuguese | Português | `Latin` | LTR | Supported | Post-retrieval filter |

### Generation & Validation Behaviour
- Requests accept `language` (ISO code or English name, defaulting to `en`) and optional explicit `script` (mandatory to disambiguate multi-script languages like Punjabi `Gurmukhi` vs `Shahmukhi`; defaults to `Gurmukhi`).
- Unsupported languages or mismatched language/script combinations (e.g., Urdu + Devanagari) are rejected with `422` (`validation_error`) — never silently falling back to English.
- Output validation checks script family consistency non-destructively (preserving accents `áéíóúñ`, umlauts/ß, Turkish `İ`/`ı`, Arabic/Urdu combining marks, Devanagari/Gurmukhi matras, and line breaks). Clear script mismatches fail safely with `status: generation_failed`.

### Retrieval Behaviour & Provider Limitations
- Neither **LRCLIB** nor **Musixmatch** free search provides a native language filter query parameter; Musixmatch's `track.lyrics.get` exposes `lyrics_language` when available.
- When `preferred_language` (and optional `preferred_script`) is supplied on `POST /internal/v1/lyrics`, the service prefers compatible candidates and performs explicit post-retrieval language/script verification, returning `status: language_mismatch` instead of wrong-language lyrics.
- Tracks with unknown language are handled safely without guessing from artist nationality or title.

### RTL Handling
- Response payloads include `text_direction` (`ltr` or `rtl`) and `script`.
- Flutter applies `Directionality(textDirection: ...)` strictly to the lyrics content widgets (never forcing global RTL across the app).

## Stage 5: Roman Urdu & Transliteration

### Supported Directions & Engine
- **Engine:** `cadence_deterministic_urdu_v1` — pure-Python, offline, deterministic transliteration behind `BaseTransliterator` (`app/services/transliteration/`), requiring zero external AI calls or additional third-party dependencies.
- **Urdu → Roman Urdu (`Urdu` → `Roman Urdu`):** High-frequency Pakistani Urdu poetic/conversational lexicon + aspirated compound & context-aware phonetic rules. Preserves `[Section]` headers, LRC `[mm:ss.xx]` timestamps, mixed English words, numbers, emojis, punctuation, spacing, and blank lines. Never translates Urdu into English or Hindi.
- **Roman Urdu → Urdu (`Roman Urdu` → `Urdu`):** Best-effort lexicon reverse conversion with explicit ambiguity warnings. Because Roman Urdu spelling is inherently ambiguous, low-confidence inputs (`confidence < 0.50`) return `status: low_confidence` with the original Roman Urdu text preserved rather than inventing unrelated Urdu words.

### Default Romanization Convention (`cadence_standard`)
- Aspirated consonants: `بھ→bh`, `پھ→ph`, `تھ/ٹھ→th`, `جھ→jh`, `چھ→chh`, `دھ/ڈھ→dh`, `کھ→kh`, `گھ→gh`.
- Distinctive Urdu sounds: `خ→kh`, `غ→gh`, `ق→q`, `ش→sh`, `چ→ch`, `ژ→zh`, `ں→n`, `ے→e`.
- Optional `phonetic_simple` convention simplifies doubled long vowels (`aa→a`, `oo→u`, `ee→i`).

### Example Request (`POST /internal/v1/lyrics/transliterate`)
```json
{
  "text": "[00:05.00] رات کی خاموشی میں تیری یاد آئی ہے",
  "source_language": "ur",
  "source_script": "Urdu",
  "target_script": "Roman Urdu",
  "romanization": "cadence_standard"
}
```

### Example Response (`200 OK`)
```json
{
  "success": true,
  "data": {
    "original_text": "[00:05.00] رات کی خاموشی میں تیری یاد آئی ہے",
    "transliterated_text": "[00:05.00] raat ki khamoshi mein teri yaad aayi hai",
    "source_language": "ur",
    "source_script": "Urdu",
    "target_script": "Roman Urdu",
    "source_direction": "rtl",
    "target_direction": "ltr",
    "romanization": "cadence_standard",
    "status": "transliterated",
    "confidence": 1.0,
    "warnings": [],
    "engine": "cadence_deterministic_urdu_v1"
  },
  "request_id": "..."
}
```

### Flutter Script Toggle
- Both `AiLyricsGeneratorScreen` (when Urdu is generated) and `SynchronizedLyricsScreen` (when Urdu lyrics are displayed) expose an `اردو` / `Roman Urdu` toggle.
- Switching scripts operates on a derived copy cached in `LyricsProvider` memory, switches `Directionality` (`RTL` ↔ `LTR`) strictly on the lyrics content, keeps original Urdu lyrics and LRC timestamps unmodified, and never interrupts playback or resets playback position.

### Running Transliteration Tests
```powershell
# Python
cd cadence_ai\python_lyrics_service
.\.venv\Scripts\pytest.exe tests/test_transliteration.py

# Dart Backend
cd cadence_ai\backend
dart test test/modules/lyrics/python_lyrics_transliteration_test.dart

# Flutter
cd cadence_ai
flutter test test/roman_urdu_transliteration_test.dart
```

## Local Development & Testing

```powershell
# From cadence_ai/python_lyrics_service
Copy-Item .env.example .env
.\.venv\Scripts\Activate.ps1

# Run service locally
uvicorn app.main:app --host 127.0.0.1 --port 8001 --reload

# Run automated tests and quality checks
pytest
ruff check app tests
ruff format --check app tests
pip check
```
