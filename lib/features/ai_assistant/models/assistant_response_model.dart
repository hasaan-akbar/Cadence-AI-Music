import '../../../shared/enums/music_language.dart';
import '../../music_player/models/track_model.dart';
import 'chat_message_model.dart';

/// Canonical track summary returned inside an AI assistant proposal.
class AssistantRecommendedTrack {
  const AssistantRecommendedTrack({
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
    this.bpm,
    this.genres = const <String>[],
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
  final int? bpm;
  final List<String> genres;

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

  factory AssistantRecommendedTrack.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'];
    return AssistantRecommendedTrack(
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
      bpm: (map['bpm'] as num?)?.toInt(),
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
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
      'bpm': bpm,
      'genres': genres,
    };
  }
}

/// Playlist or track-arc proposal returned by the AI assistant.
///
/// Remains a proposal until the user confirms saving or loading it into the
/// playback queue (SRS FR-PL-04, BR-013).
class AssistantPlaylistProposal {
  const AssistantPlaylistProposal({
    required this.title,
    this.subtitle,
    this.categoryLabel = 'Playlist Proposal',
    this.tracks = const <AssistantRecommendedTrack>[],
    this.totalDurationSeconds = 0,
    this.hasApproximateDuration = false,
  });

  final String title;
  final String? subtitle;
  final String categoryLabel;
  final List<AssistantRecommendedTrack> tracks;
  final int totalDurationSeconds;
  final bool hasApproximateDuration;

  int get trackCount => tracks.length;

  Duration get totalDuration => Duration(seconds: totalDurationSeconds);

  factory AssistantPlaylistProposal.fromMap(Map<String, dynamic> map) {
    final rawTracks = map['tracks'];
    final tracks = rawTracks is List
        ? rawTracks
              .whereType<Map>()
              .map(
                (item) => AssistantRecommendedTrack.fromMap(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <AssistantRecommendedTrack>[];
    final computedDuration = tracks.fold<int>(
      0,
      (sum, track) =>
          sum + (track.durationSeconds > 0 ? track.durationSeconds : 0),
    );
    return AssistantPlaylistProposal(
      title: (map['title'] as String?) ?? 'Proposed Playlist',
      subtitle: map['subtitle'] as String?,
      categoryLabel: (map['categoryLabel'] as String?) ?? 'Playlist Proposal',
      tracks: tracks,
      totalDurationSeconds:
          (map['totalDurationSeconds'] as num?)?.toInt() ?? computedDuration,
      hasApproximateDuration: (map['hasApproximateDuration'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'title': title,
      'subtitle': subtitle,
      'categoryLabel': categoryLabel,
      'tracks': tracks.map((t) => t.toMap()).toList(growable: false),
      'totalDurationSeconds': totalDurationSeconds,
      'hasApproximateDuration': hasApproximateDuration,
    };
  }
}

/// Preview-only stem chip item inside [AssistantStemPreview].
class AssistantStemControl {
  const AssistantStemControl({
    required this.name,
    required this.label,
    required this.status,
  });

  final String name;
  final String label;
  final String status; // 'boosted' | 'neutral' | 'attenuated' | 'muted'

  factory AssistantStemControl.fromMap(Map<String, dynamic> map) {
    return AssistantStemControl(
      name: (map['name'] as String?) ?? '',
      label: (map['label'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'neutral',
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{'name': name, 'label': label, 'status': status};
  }
}

/// Preview-only stem matrix payload (SRS Screen 01, FR-AI-03, FR-STUDIO-03).
class AssistantStemPreview {
  const AssistantStemPreview({
    required this.notice,
    this.isPreviewOnly = true,
    this.stems = const <AssistantStemControl>[],
  });

  final String notice;
  final bool isPreviewOnly;
  final List<AssistantStemControl> stems;

  factory AssistantStemPreview.fromMap(Map<String, dynamic> map) {
    final rawStems = map['stems'];
    return AssistantStemPreview(
      notice: (map['notice'] as String?) ?? 'Preview only — real-time stem separation requires a licensed stem-capable track.',
      isPreviewOnly: (map['isPreviewOnly'] as bool?) ?? true,
      stems: rawStems is List
          ? rawStems
                .whereType<Map>()
                .map(
                  (item) => AssistantStemControl.fromMap(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList(growable: false)
          : const <AssistantStemControl>[],
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'notice': notice,
      'isPreviewOnly': isPreviewOnly,
      'stems': stems.map((s) => s.toMap()).toList(growable: false),
    };
  }
}

/// Non-secret backend AI provider metadata reported by the Dart API.
class AssistantProviderStatus {
  const AssistantProviderStatus({
    this.provider = 'catalog_assistant',
    this.modelVersion = 'cadence-catalog-v1',
    this.externalConfigured = false,
  });

  final String provider;
  final String modelVersion;
  final bool externalConfigured;

  String get displayLabel {
    switch (provider) {
      case 'python_agent':
        return 'Python AI Agent';
      case 'gemini':
        return 'Gemini AI';
      case 'openai':
        return 'AI Engine';
      default:
        return 'Catalogue Assistant';
    }
  }

  factory AssistantProviderStatus.fromMap(Map<String, dynamic> map) {
    return AssistantProviderStatus(
      provider: (map['provider'] as String?) ?? 'catalog_assistant',
      modelVersion: (map['modelVersion'] as String?) ?? 'cadence-catalog-v1',
      externalConfigured: (map['externalConfigured'] as bool?) ?? false,
    );
  }
}

/// Payload returned by `GET /api/v1/assistant/messages`.
class AssistantHistoryPayload {
  const AssistantHistoryPayload({
    this.messages = const <ChatMessageModel>[],
    this.suggestedPrompts = const <String>[],
    this.providerStatus = const AssistantProviderStatus(),
  });

  final List<ChatMessageModel> messages;
  final List<String> suggestedPrompts;
  final AssistantProviderStatus providerStatus;

  factory AssistantHistoryPayload.fromMap(Map<String, dynamic> map) {
    final rawMessages = map['messages'];
    final rawPrompts = map['suggestedPrompts'];
    final rawStatus = map['providerStatus'];
    return AssistantHistoryPayload(
      messages: rawMessages is List
          ? rawMessages
                .whereType<Map>()
                .map(
                  (item) =>
                      ChatMessageModel.fromMap(Map<String, dynamic>.from(item)),
                )
                .toList(growable: false)
          : const <ChatMessageModel>[],
      suggestedPrompts: rawPrompts is List
          ? rawPrompts.whereType<String>().toList(growable: false)
          : const <String>[],
      providerStatus: rawStatus is Map
          ? AssistantProviderStatus.fromMap(
              Map<String, dynamic>.from(rawStatus),
            )
          : const AssistantProviderStatus(),
    );
  }
}

/// Structured response returned by `POST /api/v1/assistant/messages`.
class AssistantResponseModel {
  const AssistantResponseModel({
    required this.replyText,
    this.conversationId,
    this.userMessage,
    this.assistantMessage,
    this.recommendedTrackIds = const <String>[],
    this.suggestedPrompts = const <String>[],
    this.proposal,
    this.stemPreview,
    this.intent = 'general',
    this.badgeLabel,
    this.provider,
    this.modelVersion,
    this.personalizationApplied = false,
    this.processingLatencyMs,
    this.replayed = false,
  });

  final String replyText;
  final String? conversationId;
  final ChatMessageModel? userMessage;
  final ChatMessageModel? assistantMessage;
  final List<String> recommendedTrackIds;
  final List<String> suggestedPrompts;
  final AssistantPlaylistProposal? proposal;
  final AssistantStemPreview? stemPreview;
  final String intent;
  final String? badgeLabel;
  final String? provider;
  final String? modelVersion;
  final bool personalizationApplied;
  final int? processingLatencyMs;
  final bool replayed;

  factory AssistantResponseModel.fromMap(Map<String, dynamic> map) {
    final rawUser = map['userMessage'];
    final rawAssistant = map['assistantMessage'];
    final rawProposal = map['proposal'];
    final rawStem = map['stemPreview'];
    final assistantMsg = rawAssistant is Map
        ? ChatMessageModel.fromMap(Map<String, dynamic>.from(rawAssistant))
        : null;
    final userMsg = rawUser is Map
        ? ChatMessageModel.fromMap(Map<String, dynamic>.from(rawUser))
        : null;
    final proposal = rawProposal is Map
        ? AssistantPlaylistProposal.fromMap(
            Map<String, dynamic>.from(rawProposal),
          )
        : assistantMsg?.proposal;
    final stemPreview = rawStem is Map
        ? AssistantStemPreview.fromMap(Map<String, dynamic>.from(rawStem))
        : assistantMsg?.stemPreview;

    return AssistantResponseModel(
      replyText: (map['replyText'] as String?) ?? assistantMsg?.content ?? '',
      conversationId:
          (map['conversationId'] as String?) ?? assistantMsg?.conversationId,
      userMessage: userMsg,
      assistantMessage: assistantMsg,
      recommendedTrackIds: List<String>.from(
        map['recommendedTrackIds'] as Iterable? ??
            assistantMsg?.recommendedTrackIds ??
            const <String>[],
      ),
      suggestedPrompts: List<String>.from(
        map['suggestedPrompts'] as Iterable? ??
            assistantMsg?.suggestedPrompts ??
            const <String>[],
      ),
      proposal: proposal,
      stemPreview: stemPreview,
      intent: (map['intent'] as String?) ?? assistantMsg?.intent ?? 'general',
      badgeLabel: (map['badgeLabel'] as String?) ?? assistantMsg?.badgeLabel,
      provider: (map['provider'] as String?) ?? assistantMsg?.provider,
      modelVersion:
          (map['modelVersion'] as String?) ?? assistantMsg?.modelVersion,
      personalizationApplied:
          (map['personalizationApplied'] as bool?) ??
          assistantMsg?.personalizationApplied ??
          false,
      processingLatencyMs:
          (map['processingLatencyMs'] as num?)?.toInt() ??
          assistantMsg?.processingLatencyMs,
      replayed: (map['replayed'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'replyText': replyText,
      if (conversationId != null) 'conversationId': conversationId,
      'recommendedTrackIds': recommendedTrackIds,
      'suggestedPrompts': suggestedPrompts,
      'intent': intent,
      if (badgeLabel != null) 'badgeLabel': badgeLabel,
      if (proposal != null) 'proposal': proposal!.toMap(),
      if (stemPreview != null) 'stemPreview': stemPreview!.toMap(),
      if (provider != null) 'provider': provider,
      if (modelVersion != null) 'modelVersion': modelVersion,
      'personalizationApplied': personalizationApplied,
      if (processingLatencyMs != null)
        'processingLatencyMs': processingLatencyMs,
      'replayed': replayed,
    };
  }
}
