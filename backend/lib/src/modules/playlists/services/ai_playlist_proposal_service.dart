import 'dart:math';

import '../../../config/app_config.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../assistant/models/assistant_message_model.dart';
import '../../assistant/services/assistant_ai_gateway.dart';
import '../dto/ai_playlist_proposal_dto.dart';
import '../repositories/ai_playlist_proposal_repository.dart';

/// Generates honest, catalogue-validated AI playlist proposals
/// (`POST /api/v1/playlists/ai-proposals`) according to SRS Screen 02,
/// FR-PL-04, BR-012, BR-013, and §8.1.
///
/// Key guarantees:
/// - Never fabricates track records; every returned track comes from MongoDB `tracks`.
/// - Returns an honest empty proposal (`tracks: []`) with actionable feedback when
///   no catalogue tracks satisfy the requested constraints.
/// - Proposals are never auto-saved to `playlists`; the user confirms saving
///   separately via `POST /api/v1/playlists`.
class AiPlaylistProposalService {
  AiPlaylistProposalService({
    required this.repository,
    this.gateway,
    this.config = const AiProviderConfig(),
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final AiPlaylistProposalRepository repository;
  final AssistantAiGateway? gateway;
  final AiProviderConfig config;
  final DateTime Function() _clock;

  final Random _random = Random.secure();
  final Map<String, List<DateTime>> _rateLimitBuckets =
      <String, List<DateTime>>{};

  static const Set<String> _stopWords = <String>{
    'the',
    'and',
    'for',
    'with',
    'into',
    'from',
    'that',
    'this',
    'session',
    'playlist',
    'music',
    'tracks',
    'songs',
    'after',
    'state',
    'mixed',
    'rhythm',
  };

  Future<Map<String, Object?>> generateProposal({
    required String userId,
    required AiPlaylistProposalDto dto,
  }) async {
    _enforceRateLimit(userId);

    final candidates = await repository.fetchCandidateTracks(
      losslessOnly: dto.losslessOnly,
      instrumentalOnly: dto.instrumentalOnly,
      customStemsOnly: dto.customStemsOnly,
      limit: 120,
    );
    final likedIds = await repository.fetchUserLikedTrackIds(userId);

    final warnings = <String>[];
    if (dto.customStemsOnly) {
      warnings.add(
        'Stem-ready filter restricts results to tracks with licensed stem metadata.',
      );
    }

    if (candidates.isEmpty) {
      return _buildPayload(
        dto: dto,
        title: _deriveProposalTitle(dto),
        description: 'No catalogue tracks currently match all selected acoustic filters.',
        tracks: const <_ScoredTrack>[],
        likedIds: likedIds,
        warnings: <String>[
          ...warnings,
          'Try disabling strict filters (Lossless, Instrumental, or Stem-Ready) to broaden catalogue matches.',
        ],
        provider: gateway?.activeProvider ?? config.resolvedProvider,
        modelVersion: gateway?.activeModel ?? config.resolvedModel,
      );
    }

    final likedArtists = candidates
        .where((t) => likedIds.contains(t.trackId) && t.artistId.isNotEmpty)
        .map((t) => t.artistId)
        .toSet();

    final promptTokens = _extractTokens(dto.prompt);
    final promptBpm = dto.targetBpm ?? _extractBpmFromPrompt(dto.prompt);

    final scored = candidates.map((track) {
      final result = _scoreTrack(
        track: track,
        dto: dto,
        promptTokens: promptTokens,
        promptBpm: promptBpm,
        likedIds: likedIds,
        likedArtists: likedArtists,
      );
      return result;
    }).toList();

    // Separate familiar anchors vs novel discovery tracks to respect noveltyRatio.
    final familiarPool = scored.where((s) => s.isFamiliar).toList()
      ..sort((a, b) => b.score.compareTo(a.score));
    final novelPool = scored.where((s) => !s.isFamiliar).toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    final targetCount = dto.resolvedTargetTrackCount;
    final targetDurationSeconds = dto.targetDurationMinutes * 60;
    final desiredFamiliarCount =
        ((100 - dto.noveltyRatio) / 100.0 * targetCount).round();
    final desiredNovelCount = (targetCount - desiredFamiliarCount).clamp(
      0,
      targetCount,
    );

    final selected = <_ScoredTrack>[];
    final seenIds = <String>{};

    void takeFrom(List<_ScoredTrack> pool, int maxCount) {
      var taken = 0;
      for (final item in pool) {
        if (taken >= maxCount || selected.length >= targetCount) break;
        if (seenIds.add(item.track.trackId)) {
          selected.add(item);
          taken++;
        }
      }
    }

    takeFrom(familiarPool, desiredFamiliarCount);
    takeFrom(novelPool, desiredNovelCount);

    // Fill remaining slots from highest-scoring remaining candidates while
    // staying close to target duration when enough tracks exist.
    if (selected.length < targetCount) {
      final remaining =
          scored.where((s) => !seenIds.contains(s.track.trackId)).toList()
            ..sort((a, b) => b.score.compareTo(a.score));
      for (final item in remaining) {
        if (selected.length >= targetCount) break;
        final currentDuration = selected.fold<int>(
          0,
          (sum, entry) => sum + entry.track.durationSeconds,
        );
        if (selected.length >= 3 &&
            currentDuration >= targetDurationSeconds &&
            dto.targetTrackCount == null) {
          break;
        }
        seenIds.add(item.track.trackId);
        selected.add(item);
      }
    }

    // Order selected tracks along the requested Cadence Energy Arc using real BPM metadata.
    _orderByEnergyArc(selected, dto.energyArc, targetBpm: promptBpm);

    var proposalTitle = _deriveProposalTitle(dto);
    var proposalDescription = _deriveProposalDescription(
      dto: dto,
      trackCount: selected.length,
    );
    var providerName = 'catalog_playlist_engine';
    var modelVersion = config.resolvedModel;

    // If an external AI provider (Python AI Agent / Gemini / OpenAI) is configured,
    // ask it to refine the title, editorial description, and ordering strictly
    // within our verified MongoDB catalog tracks (never allowing fabricated IDs).
    final activeGateway = gateway;
    if (activeGateway != null && activeGateway.isExternalConfigured) {
      final gatewayCandidates = selected
          .map(
            (s) => AssistantTrackRecord(
              trackId: s.track.trackId,
              title: s.track.title,
              artistId: s.track.artistId,
              artistName: s.track.artistName,
              albumId: s.track.albumId,
              albumTitle: s.track.albumTitle,
              audioUrl: s.track.audioUrl,
              artworkUrl: s.track.artworkUrl,
              durationSeconds: s.track.durationSeconds,
              language: s.track.language,
              bpm: s.track.bpm,
              genres: s.track.genres,
            ),
          )
          .toList(growable: false);

      final acousticSummaryParts = <String>[
        if (dto.secondaryMoods.isNotEmpty)
          'blended moods: ${dto.secondaryMoods.join(', ')}',
        if (dto.targetBpm != null) 'target ${dto.targetBpm} BPM',
        if (dto.harmonicSaturation != null)
          'harmonic saturation ${dto.harmonicSaturation}%',
        if (dto.spatialMode != null) 'spatial ${dto.spatialMode}',
        if (dto.atmosphereSpace != null) 'space ${dto.atmosphereSpace}',
        if (dto.listeningContext != null) 'context ${dto.listeningContext}',
      ];
      final acousticSuffix = acousticSummaryParts.isEmpty
          ? ''
          : ' [${acousticSummaryParts.join('; ')}]';

      final aiResult = await activeGateway.generateReply(
        AssistantGatewayRequest(
          userId: userId,
          requestId: _generateId('plreq'),
          prompt:
              'Curate a ${dto.mood} playlist proposal (~${dto.targetDurationMinutes} min, '
              '${dto.energyArc.label} energy arc, ${dto.noveltyRatio}% discovery)$acousticSuffix '
              'for: ${dto.prompt}',
          recentMessages: const <AssistantMessageRecord>[],
          catalogCandidates: gatewayCandidates,
        ),
      );

      providerName = aiResult.provider;
      modelVersion = aiResult.modelVersion;
      if (aiResult.proposal != null) {
        if (aiResult.proposal!.title.trim().isNotEmpty) {
          proposalTitle = aiResult.proposal!.title.trim();
        }
        if (aiResult.replyText.trim().isNotEmpty) {
          proposalDescription = aiResult.replyText.trim();
        }
      }
    }

    if (selected.length < targetCount) {
      warnings.add(
        'Matched ${selected.length} available catalogue ${selected.length == 1 ? 'track' : 'tracks'} for your criteria.',
      );
    }

    return _buildPayload(
      dto: dto,
      title: proposalTitle,
      description: proposalDescription,
      tracks: selected,
      likedIds: likedIds,
      warnings: warnings,
      provider: providerName,
      modelVersion: modelVersion,
    );
  }

  Map<String, Object?> _buildPayload({
    required AiPlaylistProposalDto dto,
    required String title,
    required String description,
    required List<_ScoredTrack> tracks,
    required Set<String> likedIds,
    required List<String> warnings,
    required String provider,
    required String modelVersion,
  }) {
    var totalDurationSeconds = 0;
    var hasApproximateDuration = false;
    for (final entry in tracks) {
      if (entry.track.durationSeconds > 0) {
        totalDurationSeconds += entry.track.durationSeconds;
      } else {
        hasApproximateDuration = true;
      }
    }

    return <String, Object?>{
      'proposalId': _generateId('prop'),
      'isProposal': true,
      'title': title,
      'description': description,
      'prompt': dto.prompt,
      'mood': dto.mood,
      'secondaryMoods': dto.secondaryMoods,
      'targetDurationMinutes': dto.targetDurationMinutes,
      'energyArc': dto.energyArc.apiValue,
      'energyArcLabel': dto.energyArc.label,
      'noveltyRatio': dto.noveltyRatio,
      'appliedFilters': <String, Object?>{
        'losslessOnly': dto.losslessOnly,
        'instrumentalOnly': dto.instrumentalOnly,
        'includeLikedArtists': dto.includeLikedArtists,
        'customStemsOnly': dto.customStemsOnly,
        if (dto.targetBpm != null) 'targetBpm': dto.targetBpm,
        if (dto.harmonicSaturation != null)
          'harmonicSaturation': dto.harmonicSaturation,
        if (dto.spatialMode != null) 'spatialMode': dto.spatialMode,
        if (dto.atmosphereSpace != null) 'atmosphereSpace': dto.atmosphereSpace,
        if (dto.listeningContext != null)
          'listeningContext': dto.listeningContext,
      },
      'generatedTrackIds': tracks
          .map((t) => t.track.trackId)
          .toList(growable: false),
      'tracks': tracks
          .map(
            (t) => t.track.toProposalJson(
              isLiked: likedIds.contains(t.track.trackId),
              matchReason: t.reason,
            ),
          )
          .toList(growable: false),
      'trackCount': tracks.length,
      'totalDurationSeconds': totalDurationSeconds,
      'hasApproximateDuration': hasApproximateDuration,
      'warnings': warnings,
      'provider': provider,
      'modelVersion': modelVersion,
      'generatedAt': _clock().toIso8601String(),
    };
  }

  _ScoredTrack _scoreTrack({
    required ProposalCatalogTrack track,
    required AiPlaylistProposalDto dto,
    required List<String> promptTokens,
    required int? promptBpm,
    required Set<String> likedIds,
    required Set<String> likedArtists,
  }) {
    var score = 10.0;
    final reasons = <String>[];

    final haystack = <String>[
      track.title,
      track.artistName,
      track.albumTitle ?? '',
      ...track.genres,
      ...track.moods,
      ...track.tags,
      ...track.categories,
    ].join(' ').toLowerCase();

    final lowerMood = dto.mood.toLowerCase();
    if (haystack.contains(lowerMood)) {
      score += 24;
      reasons.add('Matches ${dto.mood} mood');
    }

    for (final blended in dto.secondaryMoods) {
      if (haystack.contains(blended.toLowerCase())) {
        score += 14;
        reasons.add('Blends $blended mood');
      }
    }

    if (dto.listeningContext != null) {
      final ctxTokens = _contextKeywords(dto.listeningContext!);
      if (ctxTokens.any(haystack.contains)) {
        score += 12;
        reasons.add('Fits ${dto.listeningContext}');
      }
    }

    if (dto.harmonicSaturation != null) {
      final sat = dto.harmonicSaturation!;
      if (sat <= 35 &&
          (haystack.contains('acoustic') ||
              haystack.contains('clean') ||
              haystack.contains('piano') ||
              haystack.contains('classical'))) {
        score += 10;
        reasons.add('Clean acoustic texture');
      } else if (sat > 35 &&
          sat <= 70 &&
          (haystack.contains('warm') ||
              haystack.contains('analog') ||
              haystack.contains('synth') ||
              haystack.contains('ambient') ||
              haystack.contains('lofi'))) {
        score += 10;
        reasons.add('Warm harmonic profile');
      } else if (sat > 70 &&
          (haystack.contains('electronic') ||
              haystack.contains('cyber') ||
              haystack.contains('industrial') ||
              haystack.contains('rock') ||
              haystack.contains('pulse'))) {
        score += 10;
        reasons.add('Driven harmonic texture');
      }
    }

    if (dto.atmosphereSpace == 'ethereal_cathedral' &&
        (haystack.contains('ambient') ||
            haystack.contains('atmospheric') ||
            haystack.contains('reverb') ||
            haystack.contains('cinematic') ||
            haystack.contains('dream'))) {
      score += 8;
      reasons.add('Spacious atmosphere');
    } else if (dto.atmosphereSpace == 'punchy_drum_room' &&
        (haystack.contains('drum') ||
            haystack.contains('beat') ||
            haystack.contains('electronic') ||
            haystack.contains('workout') ||
            haystack.contains('groove'))) {
      score += 8;
      reasons.add('Tight rhythmic room');
    }

    if (dto.spatialMode == 'binaural_3d' &&
        (haystack.contains('ambient') ||
            haystack.contains('spatial') ||
            haystack.contains('synthwave'))) {
      score += 5;
    } else if (dto.spatialMode == 'nearfield_studio' &&
        (track.isLossless || haystack.contains('acoustic'))) {
      score += 5;
    }

    var tokenHits = 0;
    for (final token in promptTokens) {
      if (haystack.contains(token)) {
        score += 12;
        tokenHits++;
      }
    }
    if (tokenHits > 0) {
      reasons.add('Matches prompt keywords');
    }

    if (promptBpm != null && track.bpm != null) {
      final delta = (track.bpm! - promptBpm).abs();
      if (delta <= 12) {
        score += 20;
        reasons.add('Near $promptBpm BPM');
      } else if (delta <= 25) {
        score += 8;
      }
    }

    final isLiked = likedIds.contains(track.trackId);
    final isLikedArtist =
        track.artistId.isNotEmpty && likedArtists.contains(track.artistId);
    final isFamiliar = isLiked || isLikedArtist;

    if (dto.includeLikedArtists && isFamiliar) {
      score += 18;
      reasons.add(isLiked ? 'From your liked tracks' : 'Liked artist');
    } else if (isFamiliar && dto.noveltyRatio < 50) {
      score += 10;
      reasons.add('Familiar anchor');
    } else if (!isFamiliar && dto.noveltyRatio >= 50) {
      score += 6;
    }

    score += (track.trendingScore.clamp(0, 100) / 20.0);

    final primaryReason = reasons.isNotEmpty
        ? reasons.first
        : (track.genres.isNotEmpty
              ? '${track.genres.first} catalogue track'
              : 'Catalogue match');

    return _ScoredTrack(
      track: track,
      score: score,
      isFamiliar: isFamiliar,
      reason: primaryReason,
    );
  }

  void _orderByEnergyArc(
    List<_ScoredTrack> tracks,
    PlaylistEnergyArc arc, {
    int? targetBpm,
  }) {
    if (tracks.length <= 1) return;
    switch (arc) {
      case PlaylistEnergyArc.rising:
        tracks.sort(
          (a, b) => (a.track.bpm ?? 100).compareTo(b.track.bpm ?? 100),
        );
      case PlaylistEnergyArc.descending:
        tracks.sort(
          (a, b) => (b.track.bpm ?? 100).compareTo(a.track.bpm ?? 100),
        );
      case PlaylistEnergyArc.steady:
        final anchor = targetBpm ?? _medianBpm(tracks);
        tracks.sort((a, b) {
          final aDiff = ((a.track.bpm ?? anchor) - anchor).abs();
          final bDiff = ((b.track.bpm ?? anchor) - anchor).abs();
          final byBpm = aDiff.compareTo(bDiff);
          if (byBpm != 0) return byBpm;
          return b.score.compareTo(a.score);
        });
    }
  }

  int _medianBpm(List<_ScoredTrack> tracks) {
    final bpms = tracks.map((t) => t.track.bpm).whereType<int>().toList()
      ..sort();
    if (bpms.isEmpty) return 110;
    return bpms[bpms.length ~/ 2];
  }

  List<String> _contextKeywords(String context) {
    final lower = context.toLowerCase();
    if (lower.contains('deep work') || lower.contains('coding')) {
      return const <String>['focus', 'ambient', 'instrumental', 'synthwave'];
    }
    if (lower.contains('sprint') || lower.contains('run')) {
      return const <String>['workout', 'energetic', 'electronic', 'pulse'];
    }
    if (lower.contains('rainy') || lower.contains('commute')) {
      return const <String>['chill', 'ambient', 'lofi', 'late night'];
    }
    if (lower.contains('star') || lower.contains('night')) {
      return const <String>['ambient', 'space', 'cinematic', 'late night'];
    }
    if (lower.contains('espresso') || lower.contains('cafe')) {
      return const <String>['acoustic', 'chill', 'jazz', 'calm'];
    }
    return _extractTokens(context);
  }

  List<String> _extractTokens(String prompt) {
    return prompt
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ')
        .split(RegExp(r'\s+'))
        .where((token) => token.length >= 3 && !_stopWords.contains(token))
        .toSet()
        .take(10)
        .toList(growable: false);
  }

  int? _extractBpmFromPrompt(String prompt) {
    final match = RegExp(
      r'(\d{2,3})\s*bpm',
      caseSensitive: false,
    ).firstMatch(prompt);
    if (match == null) return null;
    final parsed = int.tryParse(match.group(1)!);
    if (parsed == null || parsed < 40 || parsed > 220) return null;
    return parsed;
  }

  String _deriveProposalTitle(AiPlaylistProposalDto dto) {
    final lower = dto.prompt.toLowerCase();
    if (lower.contains('coding') || lower.contains('focus')) {
      return '${dto.mood} Flow — Curated Session';
    }
    if (lower.contains('night') || lower.contains('2 am')) {
      return 'Nocturnal ${dto.mood} Mix';
    }
    if (lower.contains('workout') || lower.contains('run')) {
      return '${dto.mood} Tempo Surge';
    }
    return '${dto.mood} — ${dto.energyArc.label} Proposal';
  }

  String _deriveProposalDescription({
    required AiPlaylistProposalDto dto,
    required int trackCount,
  }) {
    return 'Curated $trackCount-track ${dto.mood.toLowerCase()} proposal '
        '(${dto.energyArc.label}, ${dto.noveltyRatio}% discovery) from the '
        'Cadence catalogue. Review and confirm to save.';
  }

  static const int _maxTrackedRateLimitUsers = 5000;

  void _enforceRateLimit(String userId) {
    final limit = config.rateLimitPerMinute;
    if (limit <= 0) return;

    final now = _clock();
    final cutoff = now.subtract(const Duration(minutes: 1));
    if (_rateLimitBuckets.length >= _maxTrackedRateLimitUsers &&
        !_rateLimitBuckets.containsKey(userId)) {
      _rateLimitBuckets.removeWhere(
        (_, timestamps) => timestamps.every((ts) => ts.isBefore(cutoff)),
      );
      while (_rateLimitBuckets.length >= _maxTrackedRateLimitUsers) {
        _rateLimitBuckets.remove(_rateLimitBuckets.keys.first);
      }
    }
    final bucket = _rateLimitBuckets.putIfAbsent(userId, () => <DateTime>[]);
    bucket.removeWhere((ts) => ts.isBefore(cutoff));
    if (bucket.length >= limit) {
      throw const TooManyRequestsException(
        'Too many playlist generation requests. Please wait a minute and try again.',
      );
    }
    bucket.add(now);
  }

  String _generateId(String prefix) {
    final micros = _clock().microsecondsSinceEpoch.toRadixString(36);
    final rand = _random.nextInt(1 << 30).toRadixString(36);
    return '${prefix}_${micros}_$rand';
  }
}

class _ScoredTrack {
  const _ScoredTrack({
    required this.track,
    required this.score,
    required this.isFamiliar,
    required this.reason,
  });

  final ProposalCatalogTrack track;
  final double score;
  final bool isFamiliar;
  final String reason;
}
