import 'dart:math';

import '../../users/models/user_preferences_model.dart';
import '../../users/repositories/user_preferences_repository.dart';
import '../dto/personalization_event_dto.dart';
import '../models/personalization_models.dart';
import '../repositories/personalization_repository.dart';

/// Phase 7.5 User Personalization & Listening Intelligence Engine.
///
/// Responsibilities:
/// - Records batched listening interactions while strictly honoring user
///   privacy flags (`privateSession`, `saveListeningHistory`).
/// - Aggregates a transparent, explainable [UserMusicProfile] in a single pass
///   (preferred genres, favorite artists/tracks, frequently/recently played,
///   preferred categories, disliked & repeatedly skipped signals).
/// - Computes honest [PersonalMusicInsights] strictly from collected data.
/// - Supports owner-scoped history clearing without affecting other users.
class PersonalizationEngineService {
  PersonalizationEngineService({
    required this.repository,
    this.preferencesRepository,
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final PersonalizationRepository repository;
  final UserPreferencesRepository? preferencesRepository;
  final DateTime Function() _clock;
  final Random _random = Random.secure();

  /// Records a single or batched set of user listening interactions.
  /// Returns `{ recordedCount: 0, skippedReason: 'privacy_disabled' }` when
  /// the user has enabled `privateSession` or disabled `saveListeningHistory`.
  Future<Map<String, Object?>> recordEvents({
    required String userId,
    required RecordListeningEventsDto dto,
  }) async {
    final prefs = preferencesRepository != null
        ? await _loadPrefsSafely(userId)
        : null;
    if (prefs != null &&
        (prefs.privateSession || !prefs.saveListeningHistory)) {
      return <String, Object?>{
        'recordedCount': 0,
        'skippedReason': 'privacy_disabled',
      };
    }

    final now = _clock();
    final records = dto.events
        .map(
          (item) => ListeningInteractionEvent(
            eventId: _generateEventId(),
            userId: userId,
            eventType: item.eventType,
            occurredAt: item.occurredAt ?? now,
            trackId: item.trackId,
            trackTitle: item.trackTitle,
            artistId: item.artistId,
            artistName: item.artistName,
            genres: item.genres,
            category: item.category,
            searchQuery: item.searchQuery,
            listenedSeconds: item.listenedSeconds,
          ),
        )
        .toList(growable: false);

    final inserted = await repository.insertEvents(records);
    return <String, Object?>{'recordedCount': inserted};
  }

  /// Builds the authenticated user's personalized [UserMusicProfile] in a
  /// single pass over collected events + explicit user preferences.
  Future<UserMusicProfile> buildUserMusicProfile(String userId) async {
    final prefs = preferencesRepository != null
        ? await _loadPrefsSafely(userId)
        : null;
    final events = await repository.fetchEvents(userId: userId, limit: 500);

    final genreScores = <String, double>{};
    final artistScores = <String, double>{};
    final artistPlayCounts = <String, int>{};
    final artistIdByKey = <String, String>{};
    final artistNameByKey = <String, String>{};

    final trackPlayCounts = <String, int>{};
    final trackTitleById = <String, String>{};
    final trackArtistById = <String, String>{};
    final trackLastPlayed = <String, DateTime>{};
    final likedTrackIds = <String>{};
    final dislikedTrackIds = <String>{};
    final skipCountsByTrack = <String, int>{};
    final categoryCounts = <String, int>{};
    final hourCounts = <int, int>{};

    var totalPlays = 0;
    var completedPlays = 0;
    var skipCount = 0;

    // Seed explicit favorite genres from user preferences
    for (final g in prefs?.favoriteGenres ?? const <String>[]) {
      final clean = g.trim();
      if (clean.isNotEmpty) {
        genreScores[clean] = (genreScores[clean] ?? 0.0) + 2.5;
      }
    }

    for (final event in events) {
      final hour = event.occurredAt.toUtc().hour;
      hourCounts[hour] = (hourCounts[hour] ?? 0) + 1;

      final weight = _weightForEventType(event.eventType);
      final trackId = event.trackId?.trim() ?? '';
      final artistName = event.artistName?.trim() ?? '';
      final artistId = event.artistId?.trim() ?? '';
      final artistKey = artistName.toLowerCase();

      if (trackId.isNotEmpty) {
        if (event.trackTitle != null && event.trackTitle!.trim().isNotEmpty) {
          trackTitleById.putIfAbsent(trackId, () => event.trackTitle!.trim());
        }
        if (artistName.isNotEmpty) {
          trackArtistById.putIfAbsent(trackId, () => artistName);
        }
      }

      if (artistKey.isNotEmpty) {
        artistNameByKey.putIfAbsent(artistKey, () => artistName);
        if (artistId.isNotEmpty) {
          artistIdByKey.putIfAbsent(artistKey, () => artistId);
        }
        artistScores[artistKey] = (artistScores[artistKey] ?? 0.0) + weight;
      }

      for (final genre in event.genres) {
        final clean = genre.trim();
        if (clean.isEmpty) continue;
        genreScores[clean] = (genreScores[clean] ?? 0.0) + weight;
      }

      if (event.category != null && event.category!.trim().isNotEmpty) {
        final cat = event.category!.trim();
        categoryCounts[cat] = (categoryCounts[cat] ?? 0) + 1;
      }

      switch (event.eventType) {
        case ListeningEventType.songPlayed:
          totalPlays++;
          if (trackId.isNotEmpty) {
            trackPlayCounts[trackId] = (trackPlayCounts[trackId] ?? 0) + 1;
            trackLastPlayed.putIfAbsent(trackId, () => event.occurredAt);
          }
          if (artistKey.isNotEmpty) {
            artistPlayCounts[artistKey] =
                (artistPlayCounts[artistKey] ?? 0) + 1;
          }
        case ListeningEventType.songCompleted:
          completedPlays++;
          if (trackId.isNotEmpty) {
            trackPlayCounts.putIfAbsent(trackId, () => 1);
            trackLastPlayed.putIfAbsent(trackId, () => event.occurredAt);
          }
        case ListeningEventType.songSkipped:
          skipCount++;
          if (trackId.isNotEmpty) {
            skipCountsByTrack[trackId] = (skipCountsByTrack[trackId] ?? 0) + 1;
          }
        case ListeningEventType.songLiked:
          if (trackId.isNotEmpty) {
            likedTrackIds.add(trackId);
            dislikedTrackIds.remove(trackId);
          }
        case ListeningEventType.songDisliked:
          if (trackId.isNotEmpty) {
            dislikedTrackIds.add(trackId);
            likedTrackIds.remove(trackId);
          }
      }
    }

    final preferredGenres =
        genreScores.entries.where((e) => e.value > 0).toList()
          ..sort((a, b) => b.value.compareTo(a.value));

    final favoriteArtists =
        artistScores.entries
            .where((e) => e.value > 0)
            .map(
              (e) => ArtistAffinitySummary(
                artistId: artistIdByKey[e.key] ?? '',
                artistName: artistNameByKey[e.key] ?? e.key,
                playCount: artistPlayCounts[e.key] ?? 0,
                affinityScore: e.value,
              ),
            )
            .toList()
          ..sort((a, b) => b.affinityScore.compareTo(a.affinityScore));

    final favoriteTracks = likedTrackIds
        .map(
          (id) => TrackActivitySummary(
            trackId: id,
            title: trackTitleById[id] ?? id,
            artistName: trackArtistById[id] ?? 'Unknown Artist',
            playCount: trackPlayCounts[id] ?? 0,
            isLiked: true,
            lastPlayedAt: trackLastPlayed[id],
          ),
        )
        .toList(growable: false);

    final frequentlyPlayed =
        trackPlayCounts.entries
            .map(
              (e) => TrackActivitySummary(
                trackId: e.key,
                title: trackTitleById[e.key] ?? e.key,
                artistName: trackArtistById[e.key] ?? 'Unknown Artist',
                playCount: e.value,
                isLiked: likedTrackIds.contains(e.key),
                lastPlayedAt: trackLastPlayed[e.key],
              ),
            )
            .toList()
          ..sort((a, b) => b.playCount.compareTo(a.playCount));

    final recentlyPlayed =
        trackLastPlayed.entries
            .map(
              (e) => TrackActivitySummary(
                trackId: e.key,
                title: trackTitleById[e.key] ?? e.key,
                artistName: trackArtistById[e.key] ?? 'Unknown Artist',
                playCount: trackPlayCounts[e.key] ?? 1,
                isLiked: likedTrackIds.contains(e.key),
                lastPlayedAt: e.value,
              ),
            )
            .toList()
          ..sort(
            (a, b) => (b.lastPlayedAt ?? DateTime(0)).compareTo(
              a.lastPlayedAt ?? DateTime(0),
            ),
          );

    final preferredCategories = categoryCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final repeatedlySkipped = skipCountsByTrack.entries
        .where((e) => e.value >= 2)
        .map((e) => e.key)
        .toList(growable: false);

    int? peakHour;
    if (hourCounts.isNotEmpty) {
      final sortedHours = hourCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      peakHour = sortedHours.first.key;
    }

    return UserMusicProfile(
      userId: userId,
      preferredGenres: preferredGenres
          .take(8)
          .map((e) => e.key)
          .toList(growable: false),
      favoriteArtists: favoriteArtists.take(10).toList(growable: false),
      favoriteTracks: favoriteTracks.take(15).toList(growable: false),
      recentlyPlayedTracks: recentlyPlayed.take(10).toList(growable: false),
      frequentlyPlayedTracks: frequentlyPlayed.take(10).toList(growable: false),
      preferredCategories: preferredCategories
          .take(6)
          .map((e) => e.key)
          .toList(growable: false),
      dislikedTrackIds: List<String>.unmodifiable(dislikedTrackIds),
      repeatedlySkippedTrackIds: List<String>.unmodifiable(repeatedlySkipped),
      artistAffinityScores: Map<String, double>.unmodifiable(artistScores),
      genreAffinityScores: Map<String, double>.unmodifiable(<String, double>{
        for (final entry in genreScores.entries)
          entry.key.toLowerCase(): entry.value,
      }),
      totalEvents: events.length,
      totalPlays: totalPlays,
      completedPlays: completedPlays,
      skipCount: skipCount,
      peakHourUtc: peakHour,
    );
  }

  /// Computes honest, data-backed [PersonalMusicInsights] over the requested
  /// trailing [windowDays] (clamped `1..365`).
  Future<PersonalMusicInsights> computePersonalInsights({
    required String userId,
    int windowDays = 30,
  }) async {
    final safeDays = windowDays.clamp(1, 365);
    final sinceUtc = _clock().subtract(Duration(days: safeDays));
    final events = await repository.fetchEvents(
      userId: userId,
      sinceUtc: sinceUtc,
      limit: 500,
    );

    if (events.isEmpty) {
      return PersonalMusicInsights(windowDays: safeDays, hasData: false);
    }

    final artistCounts = <String, int>{};
    final artistIds = <String, String>{};
    final artistDisplay = <String, String>{};
    final genreCounts = <String, int>{};
    final genreScores = <String, double>{};
    final trackCounts = <String, int>{};
    final trackTitles = <String, String>{};
    final trackArtists = <String, String>{};
    final firstSeenTrack = <String, DateTime>{};
    final dailyPlays = <String, int>{};
    final dailyCompleted = <String, int>{};
    final dailySkips = <String, int>{};

    for (final event in events) {
      final dateKey = _formatUtcDate(event.occurredAt);
      final weight = _weightForEventType(event.eventType);

      if (event.eventType == ListeningEventType.songPlayed) {
        dailyPlays[dateKey] = (dailyPlays[dateKey] ?? 0) + 1;
      } else if (event.eventType == ListeningEventType.songCompleted) {
        dailyCompleted[dateKey] = (dailyCompleted[dateKey] ?? 0) + 1;
      } else if (event.eventType == ListeningEventType.songSkipped) {
        dailySkips[dateKey] = (dailySkips[dateKey] ?? 0) + 1;
      }

      final artistName = event.artistName?.trim() ?? '';
      final artistKey = artistName.toLowerCase();
      if (artistKey.isNotEmpty) {
        artistDisplay.putIfAbsent(artistKey, () => artistName);
        if (event.artistId != null && event.artistId!.trim().isNotEmpty) {
          artistIds.putIfAbsent(artistKey, () => event.artistId!.trim());
        }
        if (event.eventType == ListeningEventType.songPlayed ||
            event.eventType == ListeningEventType.songCompleted) {
          artistCounts[artistKey] = (artistCounts[artistKey] ?? 0) + 1;
        }
      }

      for (final g in event.genres) {
        final clean = g.trim();
        if (clean.isEmpty) continue;
        genreCounts[clean] = (genreCounts[clean] ?? 0) + 1;
        genreScores[clean] = (genreScores[clean] ?? 0.0) + weight;
      }

      final trackId = event.trackId?.trim() ?? '';
      if (trackId.isNotEmpty) {
        if (event.trackTitle != null && event.trackTitle!.trim().isNotEmpty) {
          trackTitles.putIfAbsent(trackId, () => event.trackTitle!.trim());
        }
        if (artistName.isNotEmpty) {
          trackArtists.putIfAbsent(trackId, () => artistName);
        }
        if (event.eventType == ListeningEventType.songPlayed) {
          trackCounts[trackId] = (trackCounts[trackId] ?? 0) + 1;
        }
        final existingFirst = firstSeenTrack[trackId];
        if (existingFirst == null || event.occurredAt.isBefore(existingFirst)) {
          firstSeenTrack[trackId] = event.occurredAt;
        }
      }
    }

    final mostPlayedArtists =
        artistCounts.entries
            .map(
              (e) => ArtistAffinitySummary(
                artistId: artistIds[e.key] ?? '',
                artistName: artistDisplay[e.key] ?? e.key,
                playCount: e.value,
                affinityScore: e.value.toDouble(),
              ),
            )
            .toList()
          ..sort((a, b) => b.playCount.compareTo(a.playCount));

    final favoriteGenres =
        genreScores.entries
            .where((e) => e.value > 0)
            .map(
              (e) => <String, Object?>{
                'genre': e.key,
                'score': double.parse(e.value.toStringAsFixed(2)),
                'eventCount': genreCounts[e.key] ?? 0,
              },
            )
            .toList()
          ..sort(
            (a, b) => (b['score'] as double).compareTo(a['score'] as double),
          );

    final mostListenedTracks =
        trackCounts.entries
            .map(
              (e) => TrackActivitySummary(
                trackId: e.key,
                title: trackTitles[e.key] ?? e.key,
                artistName: trackArtists[e.key] ?? 'Unknown Artist',
                playCount: e.value,
              ),
            )
            .toList()
          ..sort((a, b) => b.playCount.compareTo(a.playCount));

    final allDates = <String>{
      ...dailyPlays.keys,
      ...dailyCompleted.keys,
      ...dailySkips.keys,
    }.toList()..sort();

    final timeline = allDates
        .map(
          (d) => PersonalizationActivityBucket(
            date: d,
            playCount: dailyPlays[d] ?? 0,
            completedCount: dailyCompleted[d] ?? 0,
            skipCount: dailySkips[d] ?? 0,
          ),
        )
        .toList(growable: false);

    final discovered =
        firstSeenTrack.entries
            .map(
              (e) => TrackActivitySummary(
                trackId: e.key,
                title: trackTitles[e.key] ?? e.key,
                artistName: trackArtists[e.key] ?? 'Unknown Artist',
                playCount: trackCounts[e.key] ?? 1,
                lastPlayedAt: e.value,
              ),
            )
            .toList()
          ..sort(
            (a, b) => (b.lastPlayedAt ?? DateTime(0)).compareTo(
              a.lastPlayedAt ?? DateTime(0),
            ),
          );

    return PersonalMusicInsights(
      windowDays: safeDays,
      mostPlayedArtists: mostPlayedArtists.take(8).toList(growable: false),
      favoriteGenres: favoriteGenres.take(8).toList(growable: false),
      mostListenedTracks: mostListenedTracks.take(8).toList(growable: false),
      listeningActivityOverTime: timeline,
      recentlyDiscoveredMusic: discovered.take(8).toList(growable: false),
      totalInteractions: events.length,
      hasData: true,
    );
  }

  /// Clears all personalization interaction events strictly for [userId].
  Future<Map<String, Object?>> clearUserHistory(String userId) async {
    final deleted = await repository.clearUserEvents(userId);
    return <String, Object?>{'deletedCount': deleted};
  }

  static double _weightForEventType(String eventType) {
    switch (eventType) {
      case ListeningEventType.songLiked:
        return 3.0;
      case ListeningEventType.artistFollowed:
        return 3.0;
      case ListeningEventType.songAddedToPlaylist:
        return 2.5;
      case ListeningEventType.songCompleted:
        return 2.0;
      case ListeningEventType.songPlayed:
        return 1.0;
      case ListeningEventType.musicSearched:
        return 0.75;
      case ListeningEventType.songSkipped:
        return -1.25;
      case ListeningEventType.songDisliked:
        return -3.0;
      default:
        return 0.0;
    }
  }

  static String _formatUtcDate(DateTime dt) {
    final u = dt.toUtc();
    return '${u.year.toString().padLeft(4, '0')}-'
        '${u.month.toString().padLeft(2, '0')}-'
        '${u.day.toString().padLeft(2, '0')}';
  }

  Future<UserPreferencesModel?> _loadPrefsSafely(String userId) async {
    try {
      return await preferencesRepository!.findPreferencesByUserId(userId);
    } catch (_) {
      return null;
    }
  }

  String _generateEventId() {
    final micros = _clock().microsecondsSinceEpoch.toRadixString(36);
    final rand = _random.nextInt(1 << 30).toRadixString(36);
    return 'evt_${micros}_$rand';
  }
}
