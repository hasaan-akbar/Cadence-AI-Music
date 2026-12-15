import 'dart:math';

import '../../../shared/exceptions/api_exception.dart';
import '../dto/download_dto.dart';
import '../models/download_record_model.dart';
import '../repositories/downloads_repository.dart';

/// Result returned when registering a track download request.
class RegisterDownloadResult {
  const RegisterDownloadResult({required this.record, required this.created});

  final DownloadRecordModel record;
  final bool created;
}

/// Business logic for offline download eligibility (FR-DL-01) and cross-session
/// metadata synchronization (FR-DL-02).
class DownloadsService {
  DownloadsService(this._repository, {DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  final DownloadsRepository _repository;
  final DateTime Function() _clock;
  final Random _random = Random.secure();

  Future<Map<String, Object?>> listDownloads({
    required String userId,
    required DownloadsQueryDto query,
  }) async {
    final allRecords = await _repository.listUserDownloads(userId);
    final downloadedTrackIds = allRecords.map((r) => r.trackId).toSet();

    var filtered = allRecords.where((record) {
      if (query.category != null && record.category != query.category) {
        return false;
      }
      if (query.status != null && record.status != query.status) {
        return false;
      }
      if (query.searchQuery != null) {
        final needle = query.searchQuery!.toLowerCase();
        final matchesTitle = record.title.toLowerCase().contains(needle);
        final matchesArtist = record.artistName.toLowerCase().contains(needle);
        final matchesAlbum =
            record.albumTitle?.toLowerCase().contains(needle) ?? false;
        if (!matchesTitle && !matchesArtist && !matchesAlbum) {
          return false;
        }
      }
      return true;
    }).toList();

    switch (query.sort) {
      case 'size':
        filtered.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
      case 'title':
        filtered.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case 'recent':
      default:
        filtered.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }

    var totalCompletedBytes = 0;
    var completedCount = 0;
    for (final record in allRecords) {
      if (record.status == DownloadStatusValues.completed) {
        completedCount++;
        totalCompletedBytes += record.sizeBytes;
      }
    }

    final availableCatalog = query.includeAvailable
        ? (await _repository.listDownloadableCatalog())
              .where((track) => !downloadedTrackIds.contains(track.trackId))
              .map((track) => track.toApiJson())
              .toList(growable: false)
        : const <Map<String, Object?>>[];

    return <String, Object?>{
      'items': filtered.map((r) => r.toApiJson()).toList(growable: false),
      'summary': <String, Object?>{
        'totalRecords': allRecords.length,
        'completedCount': completedCount,
        'totalBytes': totalCompletedBytes,
      },
      'availableTracks': availableCatalog,
    };
  }

  /// Validates track existence and offline licensing eligibility (SRS FR-DL-01)
  /// before recording an owner-scoped download metadata entry.
  Future<RegisterDownloadResult> registerDownload({
    required String userId,
    required RegisterDownloadDto dto,
  }) async {
    final track = await _repository.findTrackCandidate(dto.trackId);
    if (track == null) {
      throw const NotFoundException('Track not found in catalog.');
    }

    if (!track.canDownloadOffline) {
      throw const ApiException(
        statusCode: 403,
        code: 'download_not_permitted',
        message: 'This track is not licensed for offline downloads or has no downloadable audio stream.',
      );
    }

    final now = _clock();
    final existing = await _repository.findUserDownload(
      userId: userId,
      trackId: track.trackId,
    );

    final record = DownloadRecordModel(
      downloadId: existing?.downloadId ?? _generateId(),
      userId: userId,
      trackId: track.trackId,
      title: track.title,
      artistId: track.artistId,
      artistName: track.artistName,
      albumId: track.albumId,
      albumTitle: track.albumTitle,
      artworkUrl: track.artworkUrl,
      audioUrl: track.audioUrl,
      durationSeconds: track.durationSeconds,
      language: track.language,
      category: dto.category,
      quality: dto.quality,
      status: DownloadStatusValues.queued,
      sizeBytes: existing?.sizeBytes ?? 0,
      downloadedAt: existing?.downloadedAt,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final saved = await _repository.upsertDownload(record);
    return RegisterDownloadResult(record: saved, created: existing == null);
  }

  /// Updates an owner-scoped download metadata record with completion status
  /// and actual local file byte size.
  Future<DownloadRecordModel> updateDownload({
    required String userId,
    required String trackId,
    required UpdateDownloadStatusDto dto,
  }) async {
    final normalizedTrackId = trackId.trim();
    if (normalizedTrackId.isEmpty) {
      throw const BadRequestException('Track ID is required.');
    }

    final existing = await _repository.findUserDownload(
      userId: userId,
      trackId: normalizedTrackId,
    );
    if (existing == null) {
      throw const NotFoundException('Download record not found.');
    }

    final now = _clock();
    final nextStatus = dto.status ?? existing.status;
    final nextDownloadedAt = nextStatus == DownloadStatusValues.completed
        ? now
        : existing.downloadedAt;

    final updated = existing.copyWith(
      status: nextStatus,
      sizeBytes: dto.sizeBytes ?? existing.sizeBytes,
      quality: dto.quality ?? existing.quality,
      downloadedAt: nextDownloadedAt,
      updatedAt: now,
    );

    return _repository.upsertDownload(updated);
  }

  Future<Map<String, Object?>> removeDownload({
    required String userId,
    required String trackId,
  }) async {
    final normalizedTrackId = trackId.trim();
    if (normalizedTrackId.isEmpty) {
      throw const BadRequestException('Track ID is required.');
    }
    final removed = await _repository.deleteDownload(
      userId: userId,
      trackId: normalizedTrackId,
    );
    return <String, Object?>{'trackId': normalizedTrackId, 'removed': removed};
  }

  Future<Map<String, Object?>> clearDownloads({required String userId}) async {
    final removedCount = await _repository.clearUserDownloads(userId);
    return <String, Object?>{'removedCount': removedCount};
  }

  String _generateId() {
    final buffer = StringBuffer('dl_');
    for (var i = 0; i < 16; i++) {
      buffer.write(_random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }
}
