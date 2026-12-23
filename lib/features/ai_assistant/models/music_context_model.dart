/// Immutable snapshot of the user's live playback, queue, local/online music,
/// saved playlists, and favorite tracks sent as grounding context to the
/// Cadence AI Assistant backend (Phase 7.1 + 7.2).
///
/// Only includes fields that are genuinely available in the current session.
class MusicContextSnapshot {
  const MusicContextSnapshot({
    this.activeTrackId,
    this.activeTrackTitle,
    this.activeArtistName,
    this.activeAlbumTitle,
    this.activeLanguage,
    this.playbackStatus,
    this.queueTrackIds = const <String>[],
    this.recentTrackTitles = const <String>[],
    this.contextLabel,
    this.localTrackCount,
    this.localTrackSamples = const <String>[],
    this.onlineTrackCount,
    this.onlineGenres = const <String>[],
    this.onlineTrackSamples = const <String>[],
    this.savedPlaylistNames = const <String>[],
    this.favoriteTrackSamples = const <String>[],
  });

  final String? activeTrackId;
  final String? activeTrackTitle;
  final String? activeArtistName;
  final String? activeAlbumTitle;
  final String? activeLanguage;
  final String? playbackStatus;
  final List<String> queueTrackIds;
  final List<String> recentTrackTitles;
  final String? contextLabel;
  final int? localTrackCount;
  final List<String> localTrackSamples;
  final int? onlineTrackCount;
  final List<String> onlineGenres;
  final List<String> onlineTrackSamples;
  final List<String> savedPlaylistNames;
  final List<String> favoriteTrackSamples;

  bool get hasActiveTrack =>
      activeTrackId != null &&
      activeTrackId!.trim().isNotEmpty &&
      activeTrackTitle != null &&
      activeTrackTitle!.trim().isNotEmpty;

  bool get isEmpty =>
      !hasActiveTrack &&
      queueTrackIds.isEmpty &&
      recentTrackTitles.isEmpty &&
      (contextLabel == null || contextLabel!.trim().isEmpty) &&
      (localTrackCount == null || localTrackCount! <= 0) &&
      localTrackSamples.isEmpty &&
      (onlineTrackCount == null || onlineTrackCount! <= 0) &&
      onlineGenres.isEmpty &&
      onlineTrackSamples.isEmpty &&
      savedPlaylistNames.isEmpty &&
      favoriteTrackSamples.isEmpty;

  /// Serializes into the `context` JSON object accepted by
  /// `POST /api/v1/assistant/messages` and `/api/v1/assistant/recommendations`.
  Map<String, dynamic> toApiJson() {
    return <String, dynamic>{
      if (activeTrackId != null && activeTrackId!.trim().isNotEmpty)
        'activeTrackId': activeTrackId!.trim(),
      if (activeTrackTitle != null && activeTrackTitle!.trim().isNotEmpty)
        'activeTrackTitle': activeTrackTitle!.trim(),
      if (activeArtistName != null && activeArtistName!.trim().isNotEmpty)
        'activeArtistName': activeArtistName!.trim(),
      if (activeAlbumTitle != null && activeAlbumTitle!.trim().isNotEmpty)
        'activeAlbumTitle': activeAlbumTitle!.trim(),
      if (activeLanguage != null && activeLanguage!.trim().isNotEmpty)
        'activeLanguage': activeLanguage!.trim(),
      if (playbackStatus != null && playbackStatus!.trim().isNotEmpty)
        'playbackStatus': playbackStatus!.trim(),
      if (queueTrackIds.isNotEmpty)
        'queueTrackIds': queueTrackIds.take(20).toList(growable: false),
      if (recentTrackTitles.isNotEmpty)
        'recentTrackTitles': recentTrackTitles.take(10).toList(growable: false),
      if (contextLabel != null && contextLabel!.trim().isNotEmpty)
        'contextLabel': contextLabel!.trim(),
      if (localTrackCount != null && localTrackCount! > 0)
        'localTrackCount': localTrackCount,
      if (localTrackSamples.isNotEmpty)
        'localTrackSamples': localTrackSamples.take(8).toList(growable: false),
      if (onlineTrackCount != null && onlineTrackCount! > 0)
        'onlineTrackCount': onlineTrackCount,
      if (onlineGenres.isNotEmpty)
        'onlineGenres': onlineGenres.take(8).toList(growable: false),
      if (onlineTrackSamples.isNotEmpty)
        'onlineTrackSamples': onlineTrackSamples
            .take(8)
            .toList(growable: false),
      if (savedPlaylistNames.isNotEmpty)
        'savedPlaylistNames': savedPlaylistNames
            .take(10)
            .toList(growable: false),
      if (favoriteTrackSamples.isNotEmpty)
        'favoriteTrackSamples': favoriteTrackSamples
            .take(10)
            .toList(growable: false),
    };
  }
}
