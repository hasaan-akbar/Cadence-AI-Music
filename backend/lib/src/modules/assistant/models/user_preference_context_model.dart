/// Server-assembled user preference and listening-taste context used to
/// personalize AI Assistant replies and recommendations while strictly honoring
/// privacy toggles (`personalizationEnabled`, `privateSession`,
/// `aiCopilotEnabled`, `saveListeningHistory`) (Phase 7.1–7.3).
class UserPreferenceContext {
  const UserPreferenceContext({
    required this.userId,
    this.favoriteGenres = const <String>[],
    this.preferredLanguage = 'en',
    this.aiCopilotEnabled = true,
    this.personalizationEnabled = true,
    this.privateSession = false,
    this.saveListeningHistory = true,
    this.likedTrackIds = const <String>[],
    this.followedArtistIds = const <String>[],
    this.followedArtistNames = const <String>[],
    this.recentTrackIds = const <String>[],
    this.recentArtistNames = const <String>[],
    this.completedTrackIds = const <String>[],
    this.skippedTrackIds = const <String>[],
    this.dislikedTrackIds = const <String>[],
    this.playlistTrackIds = const <String>[],
    this.topGenres = const <String>[],
    this.artistAffinityScores = const <String, double>{},
    this.genreAffinityScores = const <String, double>{},
    this.preferredBpmMin,
    this.preferredBpmMax,
  });

  final String userId;
  final List<String> favoriteGenres;
  final String preferredLanguage;
  final bool aiCopilotEnabled;
  final bool personalizationEnabled;
  final bool privateSession;
  final bool saveListeningHistory;
  final List<String> likedTrackIds;
  final List<String> followedArtistIds;
  final List<String> followedArtistNames;
  final List<String> recentTrackIds;
  final List<String> recentArtistNames;
  final List<String> completedTrackIds;
  final List<String> skippedTrackIds;
  final List<String> dislikedTrackIds;
  final List<String> playlistTrackIds;
  final List<String> topGenres;
  final Map<String, double> artistAffinityScores;
  final Map<String, double> genreAffinityScores;
  final int? preferredBpmMin;
  final int? preferredBpmMax;

  /// Personalization signals may only be applied when the user has enabled
  /// personalization and is not currently in a private listening session.
  bool get canPersonalize => personalizationEnabled && !privateSession;

  /// True when the user has any usable taste or listening history signal.
  bool get hasSufficientSignals =>
      canPersonalize &&
      (favoriteGenres.isNotEmpty ||
          topGenres.isNotEmpty ||
          likedTrackIds.isNotEmpty ||
          followedArtistIds.isNotEmpty ||
          followedArtistNames.isNotEmpty ||
          recentTrackIds.isNotEmpty ||
          recentArtistNames.isNotEmpty ||
          playlistTrackIds.isNotEmpty ||
          artistAffinityScores.isNotEmpty ||
          genreAffinityScores.isNotEmpty);

  /// Combined set of track IDs the user is already familiar with.
  Set<String> get familiarTrackIds => <String>{
    ...likedTrackIds,
    ...recentTrackIds,
    ...completedTrackIds,
    ...playlistTrackIds,
  };

  /// Effective combined genres prioritizing explicit favorites then inferred
  /// listening-taste genres when personalization is active.
  List<String> get effectiveGenres {
    if (!canPersonalize) return const <String>[];
    final combined = <String>[];
    for (final genre in <String>[...favoriteGenres, ...topGenres]) {
      final clean = genre.trim();
      if (clean.isEmpty) continue;
      if (!combined.any((g) => g.toLowerCase() == clean.toLowerCase())) {
        combined.add(clean);
      }
      if (combined.length >= 8) break;
    }
    return List<String>.unmodifiable(combined);
  }

  /// Privacy-safe summary safe to pass to server-side AI providers or Python
  /// AI agents. Never leaks raw identifiers or behavioral history when
  /// [canPersonalize] is false.
  Map<String, Object?> toSanitizedPromptContext() {
    if (!canPersonalize) {
      return <String, Object?>{
        'preferredLanguage': preferredLanguage,
        'personalizationEnabled': false,
        'privateSession': privateSession,
      };
    }

    return <String, Object?>{
      'preferredLanguage': preferredLanguage,
      'personalizationEnabled': true,
      'privateSession': false,
      if (effectiveGenres.isNotEmpty) 'favoriteGenres': effectiveGenres,
      if (followedArtistNames.isNotEmpty)
        'followedArtists': followedArtistNames.take(5).toList(growable: false),
      if (recentArtistNames.isNotEmpty)
        'recentArtists': recentArtistNames.take(5).toList(growable: false),
      if (preferredBpmMin != null) 'preferredBpmMin': preferredBpmMin,
      if (preferredBpmMax != null) 'preferredBpmMax': preferredBpmMax,
      'likedTrackCount': likedTrackIds.length,
      'playlistTrackCount': playlistTrackIds.length,
    };
  }
}
