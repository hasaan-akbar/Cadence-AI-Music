/// Canonical roles for persisted AI assistant conversation turns.
abstract final class AssistantMessageRole {
  static const String user = 'user';
  static const String assistant = 'assistant';
  static const String system = 'system';
}

/// Canonical intent classifications for AI assistant turns.
abstract final class AssistantIntent {
  static const String userPrompt = 'user_prompt';
  static const String general = 'general';
  static const String playlistProposal = 'playlist_proposal';
  static const String trackRecommendation = 'track_recommendation';
  static const String stemPreview = 'stem_preview';
  static const String musicInfo = 'music_info';
  static const String clarification = 'clarification';
  static const String personalization = 'personalization';
}

/// Track summary attached to an AI assistant recommendation or playlist proposal.
class AssistantTrackRecord {
  const AssistantTrackRecord({
    required this.trackId,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.albumId,
    this.albumTitle,
    this.audioUrl = '',
    this.artworkUrl,
    this.durationSeconds = 0,
    this.language = 'en',
    this.bpm,
    this.genres = const <String>[],
  });

  final String trackId;
  final String title;
  final String artistId;
  final String artistName;
  final String? albumId;
  final String? albumTitle;
  final String audioUrl;
  final String? artworkUrl;
  final int durationSeconds;
  final String language;
  final int? bpm;
  final List<String> genres;

  factory AssistantTrackRecord.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'];
    return AssistantTrackRecord(
      trackId: (map['trackId'] as String?) ?? (map['id'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      artistId: (map['artistId'] as String?) ?? '',
      artistName: (map['artistName'] as String?) ?? 'Unknown Artist',
      albumId: map['albumId'] as String?,
      albumTitle: map['albumTitle'] as String?,
      audioUrl: (map['audioUrl'] as String?) ?? '',
      artworkUrl: map['artworkUrl'] as String?,
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      language: (map['language'] as String?) ?? 'en',
      bpm: (map['bpm'] as num?)?.toInt(),
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': trackId,
      'trackId': trackId,
      'title': title,
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'albumTitle': albumTitle,
      'audioUrl': audioUrl,
      'artworkUrl': artworkUrl,
      'durationSeconds': durationSeconds,
      'language': language,
      'bpm': bpm,
      'genres': genres,
    };
  }
}

/// Structured playlist or track-arc proposal returned by the AI assistant.
///
/// Per SRS FR-PL-04 and BR-013, this remains a proposal until the user
/// explicitly confirms saving or loading it into the playback queue.
class AssistantProposalRecord {
  const AssistantProposalRecord({
    required this.title,
    this.subtitle,
    this.categoryLabel = 'Playlist Proposal',
    this.tracks = const <AssistantTrackRecord>[],
    this.totalDurationSeconds = 0,
    this.hasApproximateDuration = false,
  });

  final String title;
  final String? subtitle;
  final String categoryLabel;
  final List<AssistantTrackRecord> tracks;
  final int totalDurationSeconds;
  final bool hasApproximateDuration;

  factory AssistantProposalRecord.fromMap(Map<String, dynamic> map) {
    final rawTracks = map['tracks'];
    final tracks = rawTracks is List
        ? rawTracks
              .whereType<Map<Object?, Object?>>()
              .map(
                (item) => AssistantTrackRecord.fromMap(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <AssistantTrackRecord>[];
    return AssistantProposalRecord(
      title: (map['title'] as String?) ?? 'Suggested Playlist',
      subtitle: map['subtitle'] as String?,
      categoryLabel: (map['categoryLabel'] as String?) ?? 'Playlist Proposal',
      tracks: tracks,
      totalDurationSeconds: (map['totalDurationSeconds'] as num?)?.toInt() ?? 0,
      hasApproximateDuration: (map['hasApproximateDuration'] as bool?) ?? false,
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'title': title,
      'subtitle': subtitle,
      'categoryLabel': categoryLabel,
      'tracks': tracks.map((t) => t.toJson()).toList(growable: false),
      'trackCount': tracks.length,
      'totalDurationSeconds': totalDurationSeconds,
      'hasApproximateDuration': hasApproximateDuration,
    };
  }
}

/// Preview-only stem recommendation entry.
///
/// Per SRS Screen 01 and FR-STUDIO-03, unsupported real-time stem separation
/// must be clearly labeled as preview-only rather than claiming audio mutation.
class AssistantStemControlRecord {
  const AssistantStemControlRecord({
    required this.name,
    required this.label,
    required this.status,
  });

  final String name;
  final String label;
  final String status; // 'boosted' | 'neutral' | 'attenuated' | 'muted'

  factory AssistantStemControlRecord.fromMap(Map<String, dynamic> map) {
    return AssistantStemControlRecord(
      name: (map['name'] as String?) ?? '',
      label: (map['label'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'neutral',
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{'name': name, 'label': label, 'status': status};
  }
}

/// Preview-only stem matrix suggestion attached when the user requests stem or
/// mix adjustments (SRS Screen 01, FR-AI-03, FR-STUDIO-03).
class AssistantStemPreviewRecord {
  const AssistantStemPreviewRecord({
    required this.notice,
    this.isPreviewOnly = true,
    this.stems = const <AssistantStemControlRecord>[],
  });

  final String notice;
  final bool isPreviewOnly;
  final List<AssistantStemControlRecord> stems;

  factory AssistantStemPreviewRecord.fromMap(Map<String, dynamic> map) {
    final rawStems = map['stems'];
    return AssistantStemPreviewRecord(
      notice: (map['notice'] as String?) ?? 'Preview only — real-time stem separation requires a licensed stem-capable track.',
      isPreviewOnly: (map['isPreviewOnly'] as bool?) ?? true,
      stems: rawStems is List
          ? rawStems
                .whereType<Map<Object?, Object?>>()
                .map(
                  (item) => AssistantStemControlRecord.fromMap(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList(growable: false)
          : const <AssistantStemControlRecord>[],
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'notice': notice,
      'isPreviewOnly': isPreviewOnly,
      'stems': stems.map((s) => s.toJson()).toList(growable: false),
    };
  }
}

/// Persisted user or assistant conversation message stored in MongoDB
/// `assistant_messages`, strictly scoped to [userId] (SRS FR-SEC-01, BR-002).
class AssistantMessageRecord {
  const AssistantMessageRecord({
    required this.messageId,
    required this.userId,
    required this.role,
    required this.content,
    required this.createdAt,
    this.conversationId,
    this.intent = AssistantIntent.general,
    this.badgeLabel,
    this.idempotencyKey,
    this.proposal,
    this.stemPreview,
    this.suggestedPrompts = const <String>[],
    this.provider,
    this.modelVersion,
    this.personalizationApplied = false,
    this.processingLatencyMs,
    this.metadata,
  });

  final String messageId;
  final String userId;
  final String? conversationId;
  final String role; // 'user' | 'assistant' | 'system'
  final String content;
  final DateTime createdAt;
  final String intent;
  final String? badgeLabel;
  final String? idempotencyKey;
  final AssistantProposalRecord? proposal;
  final AssistantStemPreviewRecord? stemPreview;
  final List<String> suggestedPrompts;
  final String? provider;
  final String? modelVersion;
  final bool personalizationApplied;
  final int? processingLatencyMs;
  final Map<String, Object?>? metadata;

  bool get isUser => role == AssistantMessageRole.user;

  List<String> get recommendedTrackIds =>
      proposal?.tracks.map((t) => t.trackId).toList(growable: false) ??
      const <String>[];

  factory AssistantMessageRecord.fromDocument(Map<String, dynamic> doc) {
    final rawCreated = doc['createdAt'];
    final createdAt = rawCreated is DateTime
        ? rawCreated.toUtc()
        : (rawCreated is String
              ? DateTime.tryParse(rawCreated)?.toUtc() ?? DateTime.now().toUtc()
              : DateTime.now().toUtc());
    final rawProposal = doc['proposal'];
    final rawStem = doc['stemPreview'];
    final rawPrompts = doc['suggestedPrompts'];
    final rawMetadata = doc['metadata'];

    return AssistantMessageRecord(
      messageId: (doc['messageId'] as String?) ?? '',
      userId: (doc['userId'] as String?) ?? '',
      conversationId: doc['conversationId'] as String?,
      role: (doc['role'] as String?) ?? AssistantMessageRole.assistant,
      content: (doc['content'] as String?) ?? '',
      createdAt: createdAt,
      intent: (doc['intent'] as String?) ?? AssistantIntent.general,
      badgeLabel: doc['badgeLabel'] as String?,
      idempotencyKey: doc['idempotencyKey'] as String?,
      proposal: rawProposal is Map
          ? AssistantProposalRecord.fromMap(
              Map<String, dynamic>.from(rawProposal),
            )
          : null,
      stemPreview: rawStem is Map
          ? AssistantStemPreviewRecord.fromMap(
              Map<String, dynamic>.from(rawStem),
            )
          : null,
      suggestedPrompts: rawPrompts is List
          ? rawPrompts.whereType<String>().toList(growable: false)
          : const <String>[],
      provider: doc['provider'] as String?,
      modelVersion: doc['modelVersion'] as String?,
      personalizationApplied: (doc['personalizationApplied'] as bool?) ?? false,
      processingLatencyMs: (doc['processingLatencyMs'] as num?)?.toInt(),
      metadata: rawMetadata is Map
          ? Map<String, Object?>.from(rawMetadata)
          : null,
    );
  }

  Map<String, dynamic> toDocument() {
    return <String, dynamic>{
      'messageId': messageId,
      'userId': userId,
      if (conversationId != null) 'conversationId': conversationId,
      'role': role,
      'content': content,
      'intent': intent,
      if (badgeLabel != null) 'badgeLabel': badgeLabel,
      if (idempotencyKey != null) 'idempotencyKey': idempotencyKey,
      if (proposal != null) 'proposal': proposal!.toJson(),
      if (stemPreview != null) 'stemPreview': stemPreview!.toJson(),
      'suggestedPrompts': suggestedPrompts,
      if (provider != null) 'provider': provider,
      if (modelVersion != null) 'modelVersion': modelVersion,
      'personalizationApplied': personalizationApplied,
      if (processingLatencyMs != null)
        'processingLatencyMs': processingLatencyMs,
      if (metadata != null && metadata!.isNotEmpty) 'metadata': metadata,
      'createdAt': createdAt.toUtc(),
    };
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': messageId,
      'messageId': messageId,
      if (conversationId != null) 'conversationId': conversationId,
      'role': role,
      'isUser': isUser,
      'content': content,
      'intent': intent,
      'badgeLabel': badgeLabel,
      'proposal': proposal?.toJson(),
      'stemPreview': stemPreview?.toJson(),
      'recommendedTrackIds': recommendedTrackIds,
      'suggestedPrompts': suggestedPrompts,
      'provider': provider,
      'modelVersion': modelVersion,
      'personalizationApplied': personalizationApplied,
      if (processingLatencyMs != null)
        'processingLatencyMs': processingLatencyMs,
      if (metadata != null && metadata!.isNotEmpty) 'metadata': metadata,
      'timestamp': createdAt.toUtc().toIso8601String(),
    };
  }
}
