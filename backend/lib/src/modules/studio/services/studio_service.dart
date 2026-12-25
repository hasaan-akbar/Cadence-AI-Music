import 'dart:math';

import '../../../config/app_config.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../home/models/home_feed_model.dart';
import '../../media/repositories/media_repository.dart';
import '../../subscriptions/services/subscriptions_service.dart';
import '../dto/studio_dto.dart';
import '../models/studio_task_record.dart';
import '../repositories/studio_repository.dart';
import 'studio_ai_gateway.dart';

/// Application service orchestrating Cadence AI Studio overview, acoustic taste
/// computation, truthful synthesis & stem isolation execution via the
/// configured AI/audio-processing gateway, MongoDB GridFS media persistence
/// for generated audio/stems, asynchronous job polling/cancellation,
/// idempotency, rate limiting, and owner-scoped `ai_tasks` persistence
/// (SRS Screen 04, Screen 45, §6.4–6.6, §10.1–10.2, BR-001, BR-002, BR-011, BR-012).
class StudioService {
  StudioService({
    required this.repository,
    required this.gateway,
    this.mediaRepository,
    this.entitlementService,
    this.config = const AiProviderConfig(),
    Random? random,
  }) : _random = random ?? Random.secure();

  final StudioRepository repository;
  final StudioAiGateway gateway;
  final MediaRepository? mediaRepository;
  final SubscriptionsService? entitlementService;
  final AiProviderConfig config;
  final Random _random;
  final Map<String, List<DateTime>> _rateWindow = <String, List<DateTime>>{};

  /// Returns Studio capabilities, real Hidden Gem track, selectable catalog
  /// tracks for stem isolation, and — when [userId] is authenticated — the
  /// user's real computed Acoustic Taste Profile and recent persisted `ai_tasks`.
  Future<Map<String, Object?>> getOverview({String? userId}) async {
    final isAuthenticated = userId != null && userId.isNotEmpty;
    final hiddenGem = await repository.findHiddenGemTrack();
    final selectableTracks = await repository.fetchSelectableTracks(limit: 12);

    StudioTasteProfileRecord tasteProfile = const StudioTasteProfileRecord(
      hasProfileData: false,
      sampleCount: 0,
    );
    List<StudioTaskRecord> recentTasks = const <StudioTaskRecord>[];

    if (isAuthenticated) {
      final sampleTracks = await repository.fetchUserTasteSampleTracks(userId);
      tasteProfile = _computeTasteProfile(sampleTracks);
      recentTasks = await repository.fetchUserTasks(userId: userId, limit: 15);
    }

    return <String, Object?>{
      'isAuthenticated': isAuthenticated,
      'capabilities': <String, Object?>{
        'audioSynthesisAvailable': gateway.isAudioEngineConfigured,
        'stemIsolationAvailable': gateway.isStemEngineConfigured,
        'gridFsStorageEnabled': mediaRepository != null,
        'provider': gateway.providerName,
        'modelVersion': gateway.modelVersion,
        'maxPromptLength': SynthesizeStudioDto.maxPromptLength,
        'rateLimitPerMinute': config.rateLimitPerMinute,
        'supportedMoods': SynthesizeStudioDto.allowedMoods.toList(),
        'supportedKeys': SynthesizeStudioDto.allowedKeys.toList(),
        'supportedStems': IsolateStemsDto.allowedStems.toList(),
        'statusMessage': gateway.isAudioEngineConfigured
            ? 'Connected to ${gateway.providerName} (${gateway.modelVersion}).'
            : 'Audio synthesis engine is not configured on this server (AI_AGENT_BASE_URL unset).',
      },
      'tasteProfile': tasteProfile.toApiJson(),
      'hiddenGem': hiddenGem?.toApiJson(),
      'availableTracks': selectableTracks
          .map((t) => t.toApiJson())
          .toList(growable: false),
      'recentTasks': recentTasks
          .map((t) => t.toApiJson())
          .toList(growable: false),
    };
  }

  /// Lists owner-scoped Studio tasks from `ai_tasks`.
  Future<Map<String, Object?>> listTasks({
    required String userId,
    int limit = 20,
  }) async {
    final clamped = limit.clamp(1, 50);
    final tasks = await repository.fetchUserTasks(
      userId: userId,
      limit: clamped,
    );
    return <String, Object?>{
      'tasks': tasks.map((t) => t.toApiJson()).toList(growable: false),
      'count': tasks.length,
    };
  }

  /// Reads a single task enforcing strict owner isolation (SRS BR-002).
  ///
  /// When the task is still in progress (`queued` / `processing_audio`) and
  /// bound to an external upstream job ID, refreshes status asynchronously from
  /// [gateway] and persists any newly completed audio/stem files to GridFS.
  Future<Map<String, Object?>> getTask({
    required String userId,
    required String taskId,
  }) async {
    final trimmed = taskId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException('taskId is required.');
    }
    final existing = await repository.findTaskById(trimmed);
    if (existing == null) {
      throw const NotFoundException('Studio task not found.');
    }
    if (!existing.isOwnedBy(userId)) {
      throw const ForbiddenException(
        'You do not have permission to access this studio task.',
      );
    }

    var current = existing;
    if (current.isInProgress &&
        current.externalJobId != null &&
        current.externalJobId!.isNotEmpty &&
        gateway.isStemEngineConfigured) {
      try {
        final upstream = await gateway.fetchJobStatus(current.externalJobId!);
        if (upstream != null) {
          final stored = await _persistGatewayMediaToGridFs(
            userId: userId,
            taskId: current.taskId,
            result: upstream,
          );
          current = current.copyWith(
            status: upstream.status,
            title: upstream.title ?? current.title,
            outputAudioUrl: stored.audioUrl ?? current.outputAudioUrl,
            outputMediaId: stored.mediaId ?? current.outputMediaId,
            outputArtworkUrl: upstream.artworkUrl ?? current.outputArtworkUrl,
            outputStems: stored.stems.isNotEmpty
                ? stored.stems
                : current.outputStems,
            outputStemMediaIds: stored.stemMediaIds.isNotEmpty
                ? stored.stemMediaIds
                : current.outputStemMediaIds,
            provider: upstream.provider,
            modelVersion: upstream.modelVersion,
            errorCode: upstream.errorCode,
            errorMessage: upstream.errorMessage,
            updatedAt: DateTime.now().toUtc(),
          );
          await repository.updateTask(current);
        }
      } on ApiException catch (e) {
        current = current.copyWith(
          status: 'failed',
          errorCode: e.code,
          errorMessage: e.message,
          updatedAt: DateTime.now().toUtc(),
        );
        await repository.updateTask(current);
      }
    }

    return <String, Object?>{'task': current.toApiJson()};
  }

  /// Cancels an in-progress owner-scoped Studio task (SRS §6.6 `cancelled`).
  Future<Map<String, Object?>> cancelTask({
    required String userId,
    required String taskId,
  }) async {
    final trimmed = taskId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException('taskId is required.');
    }
    final existing = await repository.findTaskById(trimmed);
    if (existing == null) {
      throw const NotFoundException('Studio task not found.');
    }
    if (!existing.isOwnedBy(userId)) {
      throw const ForbiddenException(
        'You do not have permission to cancel this studio task.',
      );
    }
    if (!existing.isInProgress) {
      throw ConflictException(
        'Cannot cancel studio task because it is already ${existing.status}.',
      );
    }

    final cancelled = existing.copyWith(
      status: 'cancelled',
      updatedAt: DateTime.now().toUtc(),
    );
    await repository.updateTask(cancelled);
    return <String, Object?>{'task': cancelled.toApiJson()};
  }

  /// Dispatches a real soundscape synthesis request to the configured
  /// [StudioAiGateway], stores any returned binary audio in MongoDB GridFS,
  /// enforces BR-011 idempotency & BR-012 rate limiting, and persists the
  /// truthful result (or failure) in `ai_tasks`.
  Future<({StudioTaskRecord task, bool replayed})> synthesize({
    required String userId,
    required SynthesizeStudioDto dto,
  }) async {
    if (dto.idempotencyKey != null) {
      final existing = await repository.findByIdempotencyKey(
        userId: userId,
        idempotencyKey: dto.idempotencyKey!,
      );
      if (existing != null) {
        return (task: existing, replayed: true);
      }
    }

    _enforceRateLimit(userId);

    final taskId = _generateTaskId();
    final now = DateTime.now().toUtc();
    final expiresAt = now.add(const Duration(days: 30));

    try {
      final result = await gateway.synthesizeAudio(
        StudioSynthesisRequest(
          requestId: taskId,
          userId: userId,
          prompt: dto.prompt,
          moods: dto.moods,
          bpm: dto.bpm,
          musicalKey: dto.musicalKey,
          durationSeconds: dto.durationSeconds,
          coherence: dto.coherence,
          saturation: dto.saturation,
          spatialStage: dto.spatialStage,
          atmosphereSpace: dto.atmosphereSpace,
          listeningContext: dto.listeningContext,
          stemLevels: dto.stemLevels,
          idempotencyKey: dto.idempotencyKey,
        ),
      );

      final stored = await _persistGatewayMediaToGridFs(
        userId: userId,
        taskId: taskId,
        result: result,
      );

      final saved = await repository.saveTask(
        StudioTaskRecord(
          taskId: taskId,
          userId: userId,
          taskType: 'studio_synthesis',
          status: result.status,
          prompt: dto.prompt,
          title: result.title,
          moods: dto.moods,
          bpm: dto.bpm,
          musicalKey: dto.musicalKey,
          durationSeconds: dto.durationSeconds,
          coherence: dto.coherence,
          saturation: dto.saturation,
          spatialStage: dto.spatialStage,
          atmosphereSpace: dto.atmosphereSpace,
          listeningContext: dto.listeningContext,
          stemLevels: dto.stemLevels,
          externalJobId: result.externalJobId,
          outputAudioUrl: stored.audioUrl,
          outputMediaId: stored.mediaId,
          outputArtworkUrl: result.artworkUrl,
          outputStems: stored.stems,
          outputStemMediaIds: stored.stemMediaIds,
          provider: result.provider,
          modelVersion: result.modelVersion,
          idempotencyKey: dto.idempotencyKey,
          errorCode: result.errorCode,
          errorMessage: result.errorMessage,
          createdAt: now,
          updatedAt: DateTime.now().toUtc(),
          expiresAt: expiresAt,
        ),
      );
      return (task: saved, replayed: false);
    } on ApiException catch (e) {
      await repository.saveTask(
        StudioTaskRecord(
          taskId: taskId,
          userId: userId,
          taskType: 'studio_synthesis',
          status: 'failed',
          prompt: dto.prompt,
          moods: dto.moods,
          bpm: dto.bpm,
          musicalKey: dto.musicalKey,
          durationSeconds: dto.durationSeconds,
          coherence: dto.coherence,
          saturation: dto.saturation,
          spatialStage: dto.spatialStage,
          atmosphereSpace: dto.atmosphereSpace,
          listeningContext: dto.listeningContext,
          stemLevels: dto.stemLevels,
          provider: gateway.providerName,
          modelVersion: gateway.modelVersion,
          idempotencyKey: dto.idempotencyKey,
          errorCode: e.code,
          errorMessage: e.message,
          createdAt: now,
          updatedAt: DateTime.now().toUtc(),
          expiresAt: expiresAt,
        ),
      );
      rethrow;
    }
  }

  /// Dispatches stem isolation (from a verified catalog track OR a prompt)
  /// via the configured [StudioAiGateway], stores any returned binary stem
  /// files in MongoDB GridFS, and persists the task record in `ai_tasks`.
  Future<({StudioTaskRecord task, bool replayed})> isolateStems({
    required String userId,
    required IsolateStemsDto dto,
  }) async {
    if (dto.idempotencyKey != null) {
      final existing = await repository.findByIdempotencyKey(
        userId: userId,
        idempotencyKey: dto.idempotencyKey!,
      );
      if (existing != null) {
        return (task: existing, replayed: true);
      }
    }

    _enforceRateLimit(userId);
    if (entitlementService != null) {
      await entitlementService!.requireStemIsolationQuota(userId);
    }

    CatalogTrackRecord? sourceTrack;
    if (dto.trackId != null) {
      sourceTrack = await repository.findTrackById(dto.trackId!);
      if (sourceTrack == null) {
        throw const NotFoundException('Source track not found in catalogue.');
      }
    }

    final taskId = _generateTaskId();
    final now = DateTime.now().toUtc();
    final expiresAt = now.add(const Duration(days: 30));
    final resolvedPrompt =
        dto.prompt ?? 'Stem isolation: ${sourceTrack!.title}';
    final defaultTitle = sourceTrack != null
        ? '${sourceTrack.title} (Stems)'
        : _derivePromptTitle(dto.prompt ?? 'Stem Session');

    try {
      final result = await gateway.isolateStems(
        StudioStemRequest(
          requestId: taskId,
          userId: userId,
          trackId: sourceTrack?.trackId,
          audioUrl: sourceTrack?.audioUrl,
          prompt: dto.prompt,
          selectedStems: dto.selectedStems,
          bpm: sourceTrack?.bpm ?? dto.bpm,
          musicalKey: dto.musicalKey,
          durationSeconds:
              (sourceTrack != null && sourceTrack.durationSeconds > 0)
              ? sourceTrack.durationSeconds
              : dto.durationSeconds,
          coherence: dto.coherence,
          stemLevels: dto.stemLevels,
          idempotencyKey: dto.idempotencyKey,
        ),
      );

      final stored = await _persistGatewayMediaToGridFs(
        userId: userId,
        taskId: taskId,
        result: result,
      );

      final saved = await repository.saveTask(
        StudioTaskRecord(
          taskId: taskId,
          userId: userId,
          taskType: 'stem_isolation',
          status: result.status,
          prompt: resolvedPrompt,
          title: result.title ?? defaultTitle,
          bpm: sourceTrack?.bpm ?? dto.bpm,
          musicalKey: dto.musicalKey,
          durationSeconds:
              (sourceTrack != null && sourceTrack.durationSeconds > 0)
              ? sourceTrack.durationSeconds
              : dto.durationSeconds,
          coherence: dto.coherence,
          stemLevels: dto.stemLevels,
          selectedStems: dto.selectedStems,
          sourceTrackId: sourceTrack?.trackId,
          externalJobId: result.externalJobId,
          outputAudioUrl: stored.audioUrl,
          outputMediaId: stored.mediaId,
          outputArtworkUrl: result.artworkUrl ?? sourceTrack?.artworkUrl,
          outputStems: stored.stems,
          outputStemMediaIds: stored.stemMediaIds,
          provider: result.provider,
          modelVersion: result.modelVersion,
          idempotencyKey: dto.idempotencyKey,
          errorCode: result.errorCode,
          errorMessage: result.errorMessage,
          createdAt: now,
          updatedAt: DateTime.now().toUtc(),
          expiresAt: expiresAt,
        ),
      );
      return (task: saved, replayed: false);
    } on ApiException catch (e) {
      await repository.saveTask(
        StudioTaskRecord(
          taskId: taskId,
          userId: userId,
          taskType: 'stem_isolation',
          status: 'failed',
          prompt: resolvedPrompt,
          title: defaultTitle,
          bpm: sourceTrack?.bpm ?? dto.bpm,
          musicalKey: dto.musicalKey,
          durationSeconds: dto.durationSeconds,
          coherence: dto.coherence,
          stemLevels: dto.stemLevels,
          selectedStems: dto.selectedStems,
          sourceTrackId: sourceTrack?.trackId,
          provider: gateway.providerName,
          modelVersion: gateway.modelVersion,
          idempotencyKey: dto.idempotencyKey,
          errorCode: e.code,
          errorMessage: e.message,
          createdAt: now,
          updatedAt: DateTime.now().toUtc(),
          expiresAt: expiresAt,
        ),
      );
      rethrow;
    }
  }

  /// Deletes a user-owned studio task record (strictly owner-scoped).
  Future<Map<String, Object?>> deleteTask({
    required String userId,
    required String taskId,
  }) async {
    final trimmed = taskId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException('taskId is required.');
    }
    final existing = await repository.findTaskById(trimmed);
    if (existing == null) {
      throw const NotFoundException('Studio task not found.');
    }
    if (!existing.isOwnedBy(userId)) {
      throw const ForbiddenException(
        'You can only delete studio tasks owned by your account.',
      );
    }
    await repository.deleteTask(taskId: trimmed, userId: userId);
    return <String, Object?>{'deleted': true, 'taskId': trimmed};
  }

  /// Stores any raw binary audio/stem buffers returned by the upstream audio
  /// engine into MongoDB GridFS (`cadence_media` + `media_metadata`) and maps
  /// them to canonical `/api/v1/media/<mediaId>/stream` URLs.
  Future<
    ({
      String? audioUrl,
      String? mediaId,
      Map<String, String> stems,
      Map<String, String> stemMediaIds,
    })
  >
  _persistGatewayMediaToGridFs({
    required String userId,
    required String taskId,
    required StudioGatewayResult result,
  }) async {
    var audioUrl = result.audioUrl;
    var mediaId = result.mediaId;
    final stems = Map<String, String>.from(result.stems);
    final stemMediaIds = <String, String>{};

    final mediaRepo = mediaRepository;
    if (mediaRepo != null) {
      final now = DateTime.now().toUtc();
      final extension = _extensionForMime(result.audioMimeType);

      if (result.audioBytes != null && result.audioBytes!.isNotEmpty) {
        final generatedMediaId = _generateMediaId();
        final record = await mediaRepo.storeMedia(
          mediaId: generatedMediaId,
          ownerId: userId,
          fileName: '${taskId}_mix.$extension',
          mimeType: result.audioMimeType,
          purpose: 'studio_audio',
          bytes: result.audioBytes!,
          createdAt: now,
        );
        mediaId = record.mediaId;
        audioUrl = '/api/v1/media/${record.mediaId}/stream';
      }

      for (final entry in result.stemAudioBytes.entries) {
        if (entry.value.isEmpty) continue;
        final stemKey = entry.key.trim().toLowerCase();
        final generatedMediaId = _generateMediaId();
        final record = await mediaRepo.storeMedia(
          mediaId: generatedMediaId,
          ownerId: userId,
          fileName: '${taskId}_$stemKey.$extension',
          mimeType: result.audioMimeType,
          purpose: 'studio_stem',
          bytes: entry.value,
          createdAt: now,
        );
        stemMediaIds[stemKey] = record.mediaId;
        stems[stemKey] = '/api/v1/media/${record.mediaId}/stream';
      }
    }

    return (
      audioUrl: audioUrl,
      mediaId: mediaId,
      stems: stems,
      stemMediaIds: stemMediaIds,
    );
  }

  StudioTasteProfileRecord _computeTasteProfile(
    List<CatalogTrackRecord> tracks,
  ) {
    if (tracks.isEmpty) {
      return const StudioTasteProfileRecord(
        hasProfileData: false,
        sampleCount: 0,
      );
    }

    final genreCounts = <String, int>{};
    var electronicHits = 0;
    var melodicHits = 0;
    var bpmSum = 0;
    var bpmCount = 0;

    for (final track in tracks) {
      if (track.bpm != null && track.bpm! > 0) {
        bpmSum += track.bpm!;
        bpmCount++;
      }
      final loweredGenres = track.genres.map((g) => g.toLowerCase()).toList();
      for (final genre in track.genres) {
        if (genre.trim().isNotEmpty) {
          genreCounts[genre.trim()] = (genreCounts[genre.trim()] ?? 0) + 1;
        }
      }
      if (loweredGenres.any(
        (g) =>
            g.contains('synth') ||
            g.contains('electronic') ||
            g.contains('techno') ||
            g.contains('house') ||
            g.contains('cyber') ||
            g.contains('ambient'),
      )) {
        electronicHits++;
      }
      if (loweredGenres.any(
        (g) =>
            g.contains('ambient') ||
            g.contains('acoustic') ||
            g.contains('classical') ||
            g.contains('jazz') ||
            g.contains('lo-fi') ||
            g.contains('soul') ||
            g.contains('melodic'),
      )) {
        melodicHits++;
      }
    }

    final sortedGenres = genreCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final distinctGenreRatio = (genreCounts.length / (tracks.length * 1.5))
        .clamp(0.15, 1.0);

    final electronicResonance = ((electronicHits / tracks.length) * 100)
        .round()
        .clamp(10, 100);
    final melodicDensity = ((melodicHits / tracks.length) * 100).round().clamp(
      10,
      100,
    );
    final harmonicComplexity = (distinctGenreRatio * 100).round().clamp(
      15,
      100,
    );

    return StudioTasteProfileRecord(
      hasProfileData: true,
      sampleCount: tracks.length,
      melodicDensity: melodicDensity,
      electronicResonance: electronicResonance,
      harmonicComplexity: harmonicComplexity,
      topGenres: sortedGenres.take(4).map((e) => e.key).toList(growable: false),
      averageBpm: bpmCount > 0 ? (bpmSum / bpmCount).round() : null,
    );
  }

  static const int _maxTrackedRateLimitUsers = 5000;

  void _enforceRateLimit(String userId) {
    final limit = config.rateLimitPerMinute;
    if (limit <= 0) return;
    final now = DateTime.now().toUtc();
    final cutoff = now.subtract(const Duration(minutes: 1));
    if (_rateWindow.length >= _maxTrackedRateLimitUsers &&
        !_rateWindow.containsKey(userId)) {
      _rateWindow.removeWhere(
        (_, timestamps) => timestamps.every((ts) => !ts.isAfter(cutoff)),
      );
      while (_rateWindow.length >= _maxTrackedRateLimitUsers) {
        _rateWindow.remove(_rateWindow.keys.first);
      }
    }
    final entries = (_rateWindow[userId] ?? <DateTime>[])
        .where((ts) => ts.isAfter(cutoff))
        .toList();
    if (entries.length >= limit) {
      _rateWindow[userId] = entries;
      throw const TooManyRequestsException(
        'Studio generation rate limit exceeded. Please wait a moment and try again.',
      );
    }
    entries.add(now);
    _rateWindow[userId] = entries;
  }

  String _derivePromptTitle(String prompt) {
    final words = prompt
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(3)
        .map(
          (w) => '${w[0].toUpperCase()}${w.length > 1 ? w.substring(1) : ''}',
        )
        .join(' ');
    return words.isEmpty ? 'Stem Session' : '$words (Stems)';
  }

  String _extensionForMime(String mimeType) {
    final lower = mimeType.toLowerCase();
    if (lower.contains('wav')) return 'wav';
    if (lower.contains('flac')) return 'flac';
    if (lower.contains('ogg')) return 'ogg';
    return 'mp3';
  }

  String _generateTaskId() {
    final buffer = StringBuffer('stu_');
    for (var i = 0; i < 8; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  String _generateMediaId() {
    final buffer = StringBuffer('med_');
    for (var i = 0; i < 8; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
