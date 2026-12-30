# Cadence AI Music — Audius REST API v1 Integration Report

**Date:** 2026-12-31  
**Scope:** Incremental integration of the official Audius REST API v1 (`https://api.audius.co/v1`) as an additional online music catalog provider alongside the existing Jamendo v3.0 integration.  
**Overall Assessment:** **PASS**

---

## 1. Files Inspected

### Backend (`cadence_ai/backend/`)
- `backend/.env.example`
- `backend/bin/server.dart`
- `backend/lib/backend.dart`
- `backend/lib/src/config/jamendo_environment.dart`
- `backend/lib/src/modules/music/models/online_track.dart`
- `backend/lib/src/modules/music/services/jamendo_service.dart`
- `backend/lib/src/modules/music/controllers/music_controller.dart`
- `backend/lib/src/modules/music/routes/music_routes.dart`
- `backend/lib/src/routing/api_router.dart`
- `backend/test/features/music/online_music_test.dart`

### Flutter Frontend (`cadence_ai/lib/` & `cadence_ai/test/`)
- `lib/core/network/api_endpoints.dart`
- `lib/shared/enums/audio_source_type.dart`
- `lib/features/music_player/models/track_model.dart`
- `lib/features/music_player/providers/player_provider.dart`
- `lib/features/music_player/repositories/player_repository.dart`
- `lib/features/music_player/services/audio_player_service.dart`
- `lib/features/music_player/services/playback_session_storage_service.dart`
- `lib/features/music_player/services/stream_security_policy.dart`
- `lib/features/online_music/models/online_track_model.dart`
- `lib/features/online_music/providers/online_music_provider.dart`
- `lib/features/online_music/services/online_music_service.dart`
- `lib/features/online_music/widgets/online_music_discovery_section.dart`
- `lib/features/online_music/screens/online_artist_detail_screen.dart`
- `lib/features/online_music/screens/online_album_detail_screen.dart`
- `lib/features/search/screens/search_screen.dart`
- `test/online_music_test.dart`
- `test/phase3_stage5_discovery_test.dart`

---

## 2. Files Created or Modified

### Created
1. `backend/lib/src/config/audius_environment.dart` — Server-side environment loader & validator for `AUDIUS_API_KEY`, `AUDIUS_API_BASE_URL`, and `AUDIUS_TIMEOUT_SECONDS`.
2. `backend/lib/src/modules/music/services/audius_service.dart` — Dedicated Audius REST API v1 client using `x-api-key`, isolated `CircuitBreaker`, bounded TTL metadata caches, gating/access filtering, and on-demand stream resolution.
3. `backend/test/features/music/audius_music_test.dart` — Backend unit & HTTP integration tests covering config, normalization, stream resolution, gating, error handling, and Jamendo isolation.
4. `backend/tool/audius_live_audit.dart` — Reproducible live audit harness for the 8 language queries and 50+ track actual audio byte/codec verification.
5. `test/audius_music_test.dart` — Flutter unit & integration tests covering Audius `OnlineTrackModel`/`TrackModel` mapping, `OnlineMusicProvider` provider switching, on-demand stream resolution, `PersistedPlaybackSession` non-persistence of temporary CDN URLs, and `StreamSecurityPolicy`.
6. `docs/AUDIUS_INTEGRATION_REPORT.md` — This report.

### Modified
1. `backend/.env.example` — Documented `AUDIUS_API_KEY`, `AUDIUS_API_BASE_URL`, and `AUDIUS_TIMEOUT_SECONDS`.
2. `backend/lib/backend.dart` — Exported `AudiusEnvironment` and `AudiusService`.
3. `backend/lib/src/modules/music/models/online_track.dart` — Added `OnlineTrack.fromAudiusJson`, `OnlineTrack.isAudiusTrackStreamable`, `OnlineArtist.fromAudiusJson`, and `OnlinePlaylist` (`fromAudiusJson`).
4. `backend/lib/src/modules/music/controllers/music_controller.dart` — Added optional `AudiusService`, `?provider=jamendo|audius|all` support on search/trending with isolated failure handling, and dedicated Audius controller actions including `302` / `?format=json` stream resolution.
5. `backend/lib/src/modules/music/routes/music_routes.dart` — Registered `/api/v1/music/online/audius/*` routes while keeping all existing Jamendo routes intact.
6. `backend/bin/server.dart` — Loaded & validated `AudiusEnvironment`, wired `AudiusService` into `MusicController`, `HealthController`, and graceful shutdown.
7. `lib/shared/enums/audio_source_type.dart` — Added `AudioSourceType.audius`.
8. `lib/core/network/api_endpoints.dart` — Added Audius backend endpoint constants.
9. `lib/features/music_player/models/track_model.dart` — Added `isAudius` getter and Audius attribution badge/summary formatting.
10. `lib/features/online_music/models/online_track_model.dart` — Added `isAudius`, `canonicalTrackId` (`audius_<id>` / `jamendo_<id>`), relative `/api/` playability support, and `OnlinePlaylistModel`.
11. `lib/features/online_music/services/online_music_service.dart` — Added optional `provider` parameter on `searchTracks`, plus `getAudiusTrendingTracks`, `getAudiusTrackDetails`, `resolveAudiusStreamUrl`, `searchAudiusArtists`, `searchAudiusPlaylists`, and `getAudiusPlaylistTracks`.
12. `lib/features/online_music/providers/online_music_provider.dart` — Added `searchProvider` (`all`, `jamendo`, `audius`), `setSearchProvider`, canonical ID deduplication, and provider-aware `fetchTrackDetails`.
13. `lib/features/music_player/services/stream_security_policy.dart` — Added `isValidAudiusStreamUri` and `isAudius` validation while preserving strict credential stripping on external CDNs.
14. `lib/features/music_player/services/audio_player_service.dart` — Passed `isAudius: track.isAudius` to `StreamSecurityPolicy.validateStreamUri`.
15. `lib/features/music_player/repositories/player_repository.dart` — Excluded Audius tracks from receiving Cadence Bearer JWT headers.
16. `lib/features/music_player/providers/player_provider.dart` — Added single-retry on-demand Audius stream URL recovery (`_refreshAudiusTrack`) for expired/failed streams.
17. `lib/features/music_player/services/playback_session_storage_service.dart` — Guaranteed Audius tracks never persist temporary CDN URLs (always serializing `/api/v1/music/online/audius/tracks/<sourceTrackId>/stream`).
18. `lib/features/search/screens/search_screen.dart` — Preserved existing Search UI, added compact `All / Jamendo / Audius` source filter chips in `_OnlineSearchResultsSection`, displayed source badge per track, and highlighted active tracks for both Jamendo and Audius.

---

## 3. Architecture and Integration Details

- **Zero Architecture Drift:** Preserved Flutter + `Provider`/`ChangeNotifier`, Dart Shelf backend, MongoDB Atlas, and existing `just_audio` playback engine. No new frameworks or secondary backends were introduced.
- **Credential Security:** `AUDIUS_API_KEY` is read strictly on the Dart Shelf backend from `.env`/environment via `AudiusEnvironment`, sent exclusively via the `x-api-key` HTTP header, never logged, never returned in error payloads, and never shipped to Flutter. Read-only catalog endpoints do not require a Bearer Token.
- **No Persistent Temporary Stream URLs:** Every Audius `OnlineTrack` normalizes its `audioUrl` to the stable backend path `/api/v1/music/online/audius/tracks/<id>/stream`. When played (immediately or later from Favorites, Recently Played, Playlists, or restored playback sessions), the backend resolves a fresh live redirect (`302 Found`, `Cache-Control: no-store`) from Audius on demand. `PersistedPlaybackSession.toMap()` also enforces that temporary CDN URLs are never written to disk.
- **Provider Isolation:** `AudiusService` owns an independent `CircuitBreaker` and `HttpClient`. Combined searches (`?provider=all`) isolate failures per provider and report `providerStatus: { jamendo, audius }`, ensuring an Audius outage never degrades Jamendo.

---

## 4. Official Audius API Endpoints Verified

All endpoints were verified live against `https://api.audius.co/v1` using `x-api-key`:

| Audius Endpoint | Backend Route | Live Status | Verified Behavior |
|---|---|---|---|
| `GET /tracks/search?query=...` | `GET /api/v1/music/online/audius/search` (and `/online/search?provider=audius\|all`) | HTTP 200 | Returns `{ data: [...] }` with `id`, `title`, `duration`, `artwork`, `user`, `is_streamable`, `is_stream_gated`, `access`, `license`. |
| `GET /tracks/{track_id}` | `GET /api/v1/music/online/audius/tracks/<id>` | HTTP 200 | Returns `{ data: { ... } }` full track metadata. |
| `GET /tracks/{track_id}/stream` | `GET /api/v1/music/online/audius/tracks/<id>/stream` | HTTP 302 -> CDN 206/200 | Redirects to Audius content node (`https://creatornode.audius.co/...` or validator mirror) serving `audio/mpeg` (`mp3_id3v2`). |
| `GET /tracks/trending` | `GET /api/v1/music/online/audius/trending` (and `/online/trending?provider=audius\|all`) | HTTP 200 | Returned 10/10 streamable trending tracks (`time=week`). |
| `GET /users/search?query=...` | `GET /api/v1/music/online/audius/artists/search` | HTTP 200 | Returned 5 matching artists for `"Arijit"`. |
| `GET /users/{user_id}` | `GET /api/v1/music/online/audius/artists/<id>` | HTTP 200 | Verified full artist profile normalization. |
| `GET /users/{user_id}/tracks` | `GET /api/v1/music/online/audius/artists/<id>/tracks` | HTTP 200 | Verified paginated artist track listing. |
| `GET /playlists/search?query=...` | `GET /api/v1/music/online/audius/playlists/search` | HTTP 200 | Returned 5 playlists for `"Bollywood"`. |
| `GET /playlists/{playlist_id}` | `GET /api/v1/music/online/audius/playlists/<id>` | HTTP 200 | Verified playlist metadata normalization. |
| `GET /playlists/{playlist_id}/tracks` | `GET /api/v1/music/online/audius/playlists/<id>/tracks` | HTTP 200 | Verified playlist track listing. |

---

## 5. Language-Wise Catalog Search Results (Live API Audit)

Executed live via `dart run tool/audius_live_audit.dart` (`limit=20` per query, 7 unique tracks probed per query = **56 unique tracks**):

| Query | Raw Results | Playable (Non-Gated) | Valid Metadata | Artwork Available | Tracks Probed | Stream Statuses | Verified Playable Audio |
|---|---:|---:|---:|---:|---:|---|---:|
| **Bollywood** | 20 | 20 | 20/20 | 20/20 | 7 | 6× HTTP 206, 1× HTTP 200 | **7 / 7** |
| **Hindi** | 20 | 16 *(4 gated/restricted filtered)* | 16/16 | 16/16 | 7 | 7× HTTP 206 | **7 / 7** |
| **Urdu** | 20 | 20 | 20/20 | 20/20 | 7 | 7× HTTP 206 | **7 / 7** |
| **Punjabi** | 20 | 20 | 20/20 | 20/20 | 7 | 7× HTTP 206 | **7 / 7** |
| **English** | 20 | 20 | 20/20 | 20/20 | 7 | 7× HTTP 206 | **7 / 7** |
| **Arabic** | 20 | 20 | 20/20 | 20/20 | 7 | 7× HTTP 206 | **7 / 7** |
| **Turkish** | 20 | 20 | 20/20 | 20/20 | 7 | 6× HTTP 206, 1× HTTP 200 | **7 / 7** |
| **Spanish** | 20 | 19 *(1 gated/restricted filtered)* | 19/19 | 19/19 | 7 | 7× HTTP 206 | **7 / 7** |
| **Total** | **160** | **155** | **155/155** | **155/155** | **56** | **54× HTTP 206, 2× HTTP 200** | **56 / 56 (100%)** |

---

## 6. Successful vs. Failed Playback Tests

Playback verification went beyond HTTP 200 checks: for every probed track, the backend resolved the live `302` redirect via `AudiusService.resolveStreamUrl`, fetched the first 16 KB of actual audio bytes from the resolved content node with `Range: bytes=0-16383`, and inspected container/codec magic bytes and MIME headers for compatibility with Flutter's `just_audio` (ExoPlayer / AVPlayer):

- **Total Unique Tracks Probed:** **56**
- **Verified Playable Audio:** **56 / 56 (100%)**
- **Failed Playback Probes:** **0 / 56 (0%)**
- **Detected Audio Codec:** `mp3_id3v2` (`49 44 33` ID3v2 header) on **56 / 56** tracks — natively supported by `just_audio` across Android, iOS, macOS, and Web.
- **Content-Type:** `audio/mpeg` on **54 / 56** tracks; `application/octet-stream` on **2 / 56** tracks (still valid `mp3_id3v2` payloads).
- **Byte-Range Seeking (`HTTP 206 Partial Content`):** Supported on **54 / 56** tracks; **2 / 56** tracks returned `HTTP 200` (progressive streaming without range seeking).

---

## 7. API Limits and Error Handling

All required failure scenarios were tested via unit/integration tests and live probes:

| Scenario | Handling & Result |
|---|---|
| **Missing `AUDIUS_API_KEY`** | `AudiusEnvironment.validate()` throws `StateError`; runtime routes return `503 Service Unavailable` (`audius_not_configured`). |
| **Invalid API Key** | Live Audius API currently permits public read fallback (returned HTTP 200) for unauthenticated/invalid-key read queries, while upstream `401`/`403` responses are mapped cleanly by `AudiusService` to `503` (`audius_invalid_credentials`) without leaking credentials. |
| **API Timeout** | Retried up to 2 transient attempts with backoff, records circuit-breaker failure, returns `503` (`audius_timeout`). |
| **Rate Limiting (`429`)** | Retried with backoff; if still throttled, returns `429 Too Many Requests`. |
| **Empty Search Results** | Verified live (`zzzxq99887766nonexistentcadencetrack`) and in unit tests: returns `200 OK` with `tracks: []`. |
| **Unavailable / Gated Tracks** | Tracks with `is_stream_gated: true`, `stream_conditions != null`, `is_streamable: false`, `is_available: false`, `is_delete: true`, or `access.stream == false` are excluded from search/trending results (5 live tracks filtered across Hindi/Spanish) and rejected with `403 Forbidden` on `/stream`. |
| **Expired / Failed Stream URLs** | Backend resolves fresh stream URLs on demand (`Cache-Control: no-store`); Flutter `PlayerProvider` performs a single controlled retry via `_refreshAudiusTrack` on recoverable `403`/`404`/`410`/source errors. |
| **Provider Failure Without Affecting Jamendo** | Verified in `audius_music_test.dart`: when Audius throws `SocketException`, `?provider=all` returns Jamendo tracks with `providerStatus: { jamendo: 'ok', audius: 'error' }`, and default Jamendo routes remain 100% operational. |

---

## 8. Licensing and Catalog Restrictions

Inspection of the 56 live verified Audius tracks revealed the following real-world license distribution:

- **`All rights reserved`:** 33 tracks (58.9%)
- **Unspecified (`null`):** 21 tracks (37.5%)
- **`Attribution-NonCommercial-ShareAlike CC BY-NC-SA`:** 1 track (1.8%)
- **`Attribution-NonCommercial-NoDerivs CC BY-NC-ND`:** 1 track (1.8%)
- **Commercial Creative Commons (`CC BY` / `CC0`):** 0 tracks (0%)

**Compliance Measures Implemented:**
1. Cadence never assumes Audius tracks are commercially reusable and never fabricates license strings.
2. `audioDownloadAllowed` is strictly `false` and `audioDownloadUrl` is always `null` for Audius tracks — no unauthorized downloads or permanent audio caching are implemented.
3. Gated content (`is_stream_gated`, `stream_conditions`, `access.stream == false`) is never bypassed.
4. Verified artist attribution and license labels (when provided by Audius) are preserved in `OnlineTrack` and `TrackModel` (`via Audius`).

---

## 9. Backend and Flutter Test Results

### Backend (`cadence_ai/backend/`)
- `dart test test/features/music/ test/security/external_service_resilience_test.dart test/middleware/production_readiness_test.dart`: **46 / 46 tests PASSED** (including all new `audius_music_test.dart` tests and all existing Jamendo `online_music_test.dart`, `stage5_discovery_test.dart`, circuit-breaker resilience, and production readiness tests).

### Flutter (`cadence_ai/`)
- `flutter test test/audius_music_test.dart test/online_music_test.dart test/phase3_stage2_streaming_security_test.dart test/phase3_stage3_metadata_licensing_test.dart test/phase3_stage4_queue_persistence_test.dart test/phase3_stage5_discovery_test.dart test/phase4_stage2_library_organization_test.dart test/phase4_stage3_favorites_recently_played_test.dart`: **43 / 43 tests PASSED** (verifying Audius integration, Jamendo continuity, streaming security, metadata/licensing, queue persistence, discovery, local music library organization, favorites, and recently played).

---

## 10. Remaining Issues & Limitations

1. **Commercial Licensing:** The vast majority of Audius tracks in the tested catalog are marked `All rights reserved` or have no explicit license. Commercial redistribution or offline downloading must remain disabled unless explicitly licensed per track.
2. **Decentralized Content Node Variance:** 2 of 56 probed tracks returned `application/octet-stream` with `HTTP 200` (no byte-range `206` support), which still plays in `just_audio` but may have slower seek behavior on those specific content nodes.
3. **Device-Level Audio Decoding:** Automated verification validated real HTTP streaming, byte-range transfer, `audio/mpeg` headers, and `mp3_id3v2` container bytes across 56 tracks; physical Android/iOS speaker playback should still be spot-checked on a connected device/emulator during manual QA.
4. **Live Invalid-Key Behavior:** Audius's public REST gateway currently falls back to public rate-limited reads even when an unrecognized `x-api-key` is supplied; production deployments should monitor key validity via the Audius Developer Portal.

---

## Final Assessment

**PASS** — The official Audius REST API v1 is cleanly integrated as an incremental, server-authenticated music catalog provider alongside Jamendo, with 56/56 live multi-language tracks verified for real MP3 audio streaming, strict gating/licensing compliance, zero credential exposure in Flutter, and 100% passing backend (46/46) and Flutter (43/43) test suites.
