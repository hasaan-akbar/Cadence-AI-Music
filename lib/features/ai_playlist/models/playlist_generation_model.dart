import '../../../shared/enums/music_language.dart';
import '../../music_player/models/track_model.dart';

/// Energy trajectory profiles matching Stitch `cadence_ai_ai_playlist_generator`
/// (`Steady Flow`, `Rising Peak`, `Descending`).
enum PlaylistEnergyArc {
  steady('steady', 'Steady Flow'),
  rising('rising', 'Rising Peak'),
  descending('descending', 'Descending');

  const PlaylistEnergyArc(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PlaylistEnergyArc fromApiValue(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'rising':
      case 'rising_peak':
        return PlaylistEnergyArc.rising;
      case 'descending':
        return PlaylistEnergyArc.descending;
      default:
        return PlaylistEnergyArc.steady;
    }
  }
}

/// Real canonical catalogue track returned inside a backend AI playlist proposal.
class GeneratedTrackItem {
  const GeneratedTrackItem({
    required this.id,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.albumId,
    this.albumTitle,
    this.audioUrl = '',
    this.artworkUrl,
    this.durationSeconds = 0,
    this.language = MusicLanguage.english,
    this.genres = const <String>[],
    this.bpm,
    this.isLossless = false,
    this.isInstrumental = false,
    this.hasStems = false,
    this.audioQuality,
    this.isLiked = false,
    this.matchReason = '',
  });

  final String id;
  final String title;
  final String artistId;
  final String artistName;
  final String? albumId;
  final String? albumTitle;
  final String audioUrl;
  final String? artworkUrl;
  final int durationSeconds;
  final MusicLanguage language;
  final List<String> genres;
  final int? bpm;
  final bool isLossless;
  final bool isInstrumental;
  final bool hasStems;
  final String? audioQuality;
  final bool isLiked;
  final String matchReason;

  Duration get duration => Duration(seconds: durationSeconds);

  TrackModel toTrackModel() {
    return TrackModel(
      id: id,
      title: title,
      artistId: artistId,
      artistName: artistName,
      albumId: albumId,
      albumTitle: albumTitle,
      audioUrl: audioUrl,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
      language: language,
    );
  }

  factory GeneratedTrackItem.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'];
    return GeneratedTrackItem(
      id: (map['id'] as String?) ?? (map['trackId'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      artistId: (map['artistId'] as String?) ?? '',
      artistName: (map['artistName'] as String?) ?? 'Unknown Artist',
      albumId: map['albumId'] as String?,
      albumTitle: map['albumTitle'] as String?,
      audioUrl: (map['audioUrl'] as String?) ?? '',
      artworkUrl: map['artworkUrl'] as String?,
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      language: MusicLanguage.fromCode(map['language'] as String?),
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
      bpm: (map['bpm'] as num?)?.toInt(),
      isLossless: (map['isLossless'] as bool?) ?? false,
      isInstrumental: (map['isInstrumental'] as bool?) ?? false,
      hasStems: (map['hasStems'] as bool?) ?? false,
      audioQuality: map['audioQuality'] as String?,
      isLiked: (map['isLiked'] as bool?) ?? false,
      matchReason: (map['matchReason'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'albumTitle': albumTitle,
      'audioUrl': audioUrl,
      'artworkUrl': artworkUrl,
      'durationSeconds': durationSeconds,
      'language': language.code,
      'genres': genres,
      'bpm': bpm,
      'isLossless': isLossless,
      'isInstrumental': isInstrumental,
      'hasStems': hasStems,
      if (audioQuality != null) 'audioQuality': audioQuality,
      'isLiked': isLiked,
      'matchReason': matchReason,
    };
  }
}

/// Request parameters and backend proposal payload for AI playlist generation
/// and Mood & Acoustic Selection (SRS Screen 02, Screen 25, FR-PL-04, BR-013,
/// US-12, §8.1).
class PlaylistGenerationModel {
  const PlaylistGenerationModel({
    required this.prompt,
    required this.mood,
    this.secondaryMoods = const <String>[],
    this.targetDurationMinutes = 60,
    this.targetTrackCount,
    this.energyArc = PlaylistEnergyArc.steady,
    this.noveltyRatio = 70,
    this.losslessOnly = false,
    this.instrumentalOnly = false,
    this.includeLikedArtists = false,
    this.customStemsOnly = false,
    this.targetBpm,
    this.harmonicSaturation,
    this.spatialMode,
    this.atmosphereSpace,
    this.listeningContext,
    this.proposalId,
    this.title,
    this.description,
    this.generatedTrackIds = const <String>[],
    this.tracks = const <GeneratedTrackItem>[],
    this.totalDurationSeconds = 0,
    this.hasApproximateDuration = false,
    this.warnings = const <String>[],
    this.provider,
    this.modelVersion,
    this.isProposal = true,
  });

  final String prompt;
  final String mood;
  final List<String> secondaryMoods;
  final int targetDurationMinutes;
  final int? targetTrackCount;
  final PlaylistEnergyArc energyArc;
  final int noveltyRatio;
  final bool losslessOnly;
  final bool instrumentalOnly;
  final bool includeLikedArtists;
  final bool customStemsOnly;
  final int? targetBpm;
  final int? harmonicSaturation;
  final String? spatialMode;
  final String? atmosphereSpace;
  final String? listeningContext;

  // Backend proposal response fields
  final String? proposalId;
  final String? title;
  final String? description;
  final List<String> generatedTrackIds;
  final List<GeneratedTrackItem> tracks;
  final int totalDurationSeconds;
  final bool hasApproximateDuration;
  final List<String> warnings;
  final String? provider;
  final String? modelVersion;
  final bool isProposal;

  Duration get totalDuration => Duration(seconds: totalDurationSeconds);

  PlaylistGenerationModel copyWith({
    String? prompt,
    String? mood,
    List<String>? secondaryMoods,
    int? targetDurationMinutes,
    int? targetTrackCount,
    PlaylistEnergyArc? energyArc,
    int? noveltyRatio,
    bool? losslessOnly,
    bool? instrumentalOnly,
    bool? includeLikedArtists,
    bool? customStemsOnly,
    int? targetBpm,
    int? harmonicSaturation,
    String? spatialMode,
    String? atmosphereSpace,
    String? listeningContext,
    String? proposalId,
    String? title,
    String? description,
    List<String>? generatedTrackIds,
    List<GeneratedTrackItem>? tracks,
    int? totalDurationSeconds,
    bool? hasApproximateDuration,
    List<String>? warnings,
    String? provider,
    String? modelVersion,
    bool? isProposal,
  }) {
    return PlaylistGenerationModel(
      prompt: prompt ?? this.prompt,
      mood: mood ?? this.mood,
      secondaryMoods: secondaryMoods ?? this.secondaryMoods,
      targetDurationMinutes:
          targetDurationMinutes ?? this.targetDurationMinutes,
      targetTrackCount: targetTrackCount ?? this.targetTrackCount,
      energyArc: energyArc ?? this.energyArc,
      noveltyRatio: noveltyRatio ?? this.noveltyRatio,
      losslessOnly: losslessOnly ?? this.losslessOnly,
      instrumentalOnly: instrumentalOnly ?? this.instrumentalOnly,
      includeLikedArtists: includeLikedArtists ?? this.includeLikedArtists,
      customStemsOnly: customStemsOnly ?? this.customStemsOnly,
      targetBpm: targetBpm ?? this.targetBpm,
      harmonicSaturation: harmonicSaturation ?? this.harmonicSaturation,
      spatialMode: spatialMode ?? this.spatialMode,
      atmosphereSpace: atmosphereSpace ?? this.atmosphereSpace,
      listeningContext: listeningContext ?? this.listeningContext,
      proposalId: proposalId ?? this.proposalId,
      title: title ?? this.title,
      description: description ?? this.description,
      generatedTrackIds: generatedTrackIds ?? this.generatedTrackIds,
      tracks: tracks ?? this.tracks,
      totalDurationSeconds: totalDurationSeconds ?? this.totalDurationSeconds,
      hasApproximateDuration:
          hasApproximateDuration ?? this.hasApproximateDuration,
      warnings: warnings ?? this.warnings,
      provider: provider ?? this.provider,
      modelVersion: modelVersion ?? this.modelVersion,
      isProposal: isProposal ?? this.isProposal,
    );
  }

  factory PlaylistGenerationModel.fromMap(Map<String, dynamic> map) {
    final rawTracks = map['tracks'];
    final tracks = rawTracks is List
        ? rawTracks
              .whereType<Map>()
              .map(
                (item) =>
                    GeneratedTrackItem.fromMap(Map<String, dynamic>.from(item)),
              )
              .toList(growable: false)
        : const <GeneratedTrackItem>[];

    final rawTrackIds = map['generatedTrackIds'];
    final trackIds = rawTrackIds is List
        ? rawTrackIds.whereType<String>().toList(growable: false)
        : tracks.map((t) => t.id).toList(growable: false);

    final rawFilters = map['appliedFilters'] is Map
        ? Map<String, dynamic>.from(map['appliedFilters'] as Map)
        : const <String, dynamic>{};

    final rawWarnings = map['warnings'];
    final computedDuration = tracks.fold<int>(
      0,
      (sum, t) => sum + (t.durationSeconds > 0 ? t.durationSeconds : 0),
    );

    final rawSecondaryMoods = map['secondaryMoods'];
    final secondaryMoods = rawSecondaryMoods is List
        ? rawSecondaryMoods.whereType<String>().toList(growable: false)
        : const <String>[];

    return PlaylistGenerationModel(
      prompt: (map['prompt'] as String?) ?? '',
      mood: (map['mood'] as String?) ?? 'Focus',
      secondaryMoods: secondaryMoods,
      targetDurationMinutes:
          (map['targetDurationMinutes'] as num?)?.toInt() ?? 60,
      targetTrackCount: (map['targetTrackCount'] as num?)?.toInt(),
      energyArc: PlaylistEnergyArc.fromApiValue(map['energyArc'] as String?),
      noveltyRatio: (map['noveltyRatio'] as num?)?.toInt() ?? 70,
      losslessOnly:
          (map['losslessOnly'] as bool?) ??
          (rawFilters['losslessOnly'] as bool?) ??
          false,
      instrumentalOnly:
          (map['instrumentalOnly'] as bool?) ??
          (rawFilters['instrumentalOnly'] as bool?) ??
          false,
      includeLikedArtists:
          (map['includeLikedArtists'] as bool?) ??
          (rawFilters['includeLikedArtists'] as bool?) ??
          false,
      customStemsOnly:
          (map['customStemsOnly'] as bool?) ??
          (rawFilters['customStemsOnly'] as bool?) ??
          false,
      targetBpm:
          (map['targetBpm'] as num?)?.toInt() ??
          (rawFilters['targetBpm'] as num?)?.toInt(),
      harmonicSaturation:
          (map['harmonicSaturation'] as num?)?.toInt() ??
          (rawFilters['harmonicSaturation'] as num?)?.toInt(),
      spatialMode:
          (map['spatialMode'] as String?) ??
          (rawFilters['spatialMode'] as String?),
      atmosphereSpace:
          (map['atmosphereSpace'] as String?) ??
          (rawFilters['atmosphereSpace'] as String?),
      listeningContext:
          (map['listeningContext'] as String?) ??
          (rawFilters['listeningContext'] as String?),
      proposalId: map['proposalId'] as String?,
      title: map['title'] as String?,
      description: map['description'] as String?,
      generatedTrackIds: trackIds,
      tracks: tracks,
      totalDurationSeconds:
          (map['totalDurationSeconds'] as num?)?.toInt() ?? computedDuration,
      hasApproximateDuration: (map['hasApproximateDuration'] as bool?) ?? false,
      warnings: rawWarnings is List
          ? rawWarnings.whereType<String>().toList(growable: false)
          : const <String>[],
      provider: map['provider'] as String?,
      modelVersion: map['modelVersion'] as String?,
      isProposal: (map['isProposal'] as bool?) ?? true,
    );
  }

  /// Request body serialized for `POST /api/v1/playlists/ai-proposals`.
  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'prompt': prompt,
      'mood': mood,
      if (secondaryMoods.isNotEmpty) 'secondaryMoods': secondaryMoods,
      'targetDurationMinutes': targetDurationMinutes,
      if (targetTrackCount != null) 'targetTrackCount': targetTrackCount,
      'energyArc': energyArc.apiValue,
      'noveltyRatio': noveltyRatio,
      'losslessOnly': losslessOnly,
      'instrumentalOnly': instrumentalOnly,
      'includeLikedArtists': includeLikedArtists,
      'customStemsOnly': customStemsOnly,
      if (targetBpm != null) 'targetBpm': targetBpm,
      if (harmonicSaturation != null) 'harmonicSaturation': harmonicSaturation,
      if (spatialMode != null && spatialMode!.isNotEmpty)
        'spatialMode': spatialMode,
      if (atmosphereSpace != null && atmosphereSpace!.isNotEmpty)
        'atmosphereSpace': atmosphereSpace,
      if (listeningContext != null && listeningContext!.isNotEmpty)
        'listeningContext': listeningContext,
    };
  }
}
