import 'dart:math';

import '../../../shared/exceptions/api_exception.dart';
import '../../home/models/home_feed_model.dart';
import '../dto/radio_station_dto.dart';
import '../models/radio_station_record.dart';
import '../repositories/radio_repository.dart';

/// Application service orchestrating AI Radio stations, category grouping,
/// playable queue resolution, and owner-scoped custom station synthesis
/// (SRS Screen 03, FR-PLAY-01, BR-001, BR-002).
class RadioService {
  RadioService(this._repository, {Random? random})
    : _random = random ?? Random.secure();

  final RadioRepository _repository;
  final Random _random;

  static const Set<String> _stopWords = <String>{
    'the',
    'and',
    'for',
    'with',
    'into',
    'from',
    'mixed',
    'modern',
    'beats',
    'radio',
    'station',
    'music',
    'vibe',
  };

  /// Lists accessible AI radio stations grouped with category counts, featured
  /// station highlight, and artist/seed stations.
  ///
  /// Strictly enforces visibility & ownership boundaries (SRS BR-001, BR-002):
  /// private custom stations are returned only to their authenticated owner.
  Future<Map<String, Object?>> listStations({
    required RadioStationsQueryDto query,
    String? userId,
  }) async {
    final raw = await _repository.fetchAccessibleStations(userId: userId);
    final isAuthenticated = userId != null && userId.isNotEmpty;

    final accessible = raw
        .where(
          (station) =>
              station.isPublic ||
              (isAuthenticated && station.isOwnedBy(userId)),
        )
        .toList(growable: false);

    final counts = <String, int>{
      'all': accessible.length,
      'curated': accessible.where((s) => s.category == 'curated').length,
      'artist_radio': accessible
          .where((s) => s.category == 'artist_radio')
          .length,
      'focus': accessible.where((s) => s.category == 'focus').length,
      'generative': accessible.where((s) => s.category == 'generative').length,
      'custom': isAuthenticated
          ? accessible.where((s) => s.isOwnedBy(userId)).length
          : 0,
    };

    var filtered = accessible.where((station) {
      if (query.category == 'all') return true;
      if (query.category == 'custom') {
        return isAuthenticated && station.isOwnedBy(userId);
      }
      return station.category == query.category;
    }).toList();

    if (query.query.isNotEmpty) {
      final needle = query.query.toLowerCase();
      filtered = filtered.where((station) {
        return station.name.toLowerCase().contains(needle) ||
            (station.description?.toLowerCase().contains(needle) ?? false) ||
            (station.tagLabel?.toLowerCase().contains(needle) ?? false) ||
            station.genres.any((g) => g.toLowerCase().contains(needle));
      }).toList();
    }

    if (filtered.length > query.limit) {
      filtered = filtered.sublist(0, query.limit);
    }

    final featured = _selectFeaturedStation(accessible);

    final categories = <Map<String, Object?>>[
      <String, Object?>{
        'key': 'all',
        'label': 'All Stations',
        'count': counts['all'] ?? 0,
      },
      <String, Object?>{
        'key': 'curated',
        'label': 'Curated',
        'count': counts['curated'] ?? 0,
      },
      <String, Object?>{
        'key': 'artist_radio',
        'label': 'Artist Radios',
        'count': counts['artist_radio'] ?? 0,
      },
      <String, Object?>{
        'key': 'focus',
        'label': 'Focus & Ambient',
        'count': counts['focus'] ?? 0,
      },
      <String, Object?>{
        'key': 'generative',
        'label': 'Generative',
        'count': counts['generative'] ?? 0,
      },
      if (isAuthenticated)
        <String, Object?>{
          'key': 'custom',
          'label': 'Your Stations',
          'count': counts['custom'] ?? 0,
        },
    ];

    return <String, Object?>{
      'isAuthenticated': isAuthenticated,
      'activeCategory': query.category,
      'query': query.query,
      'counts': counts,
      'categories': categories,
      'featured': featured?.toApiJson(currentUserId: userId),
      'stations': filtered
          .map((s) => s.toApiJson(currentUserId: userId))
          .toList(growable: false),
    };
  }

  /// Resolves a single station and its ordered playable track queue from
  /// canonical MongoDB `tracks` (enforcing visibility/ownership boundaries).
  Future<Map<String, Object?>> getStationDetails({
    required String stationId,
    String? userId,
  }) async {
    final normalizedId = stationId.trim();
    if (normalizedId.isEmpty) {
      throw const BadRequestException('stationId is required.');
    }

    final station = await _repository.findStationById(normalizedId);
    if (station == null) {
      throw const NotFoundException('Radio station not found.');
    }

    final isAuthenticated = userId != null && userId.isNotEmpty;
    if (!station.isPublic && !station.isOwnedBy(userId)) {
      if (!isAuthenticated) {
        throw const UnauthorizedException(
          'Sign in to listen to this private custom station.',
        );
      }
      throw const ForbiddenException(
        'You do not have permission to access this private radio station.',
      );
    }

    final tracks = await _resolveTracksForStation(station);
    return <String, Object?>{
      'station': station.toApiJson(
        currentUserId: userId,
        resolvedTrackCount: tracks.length,
      ),
      'tracks': tracks.map((t) => t.toApiJson()).toList(growable: false),
      'trackCount': tracks.length,
    };
  }

  /// Creates an authenticated user's custom prompt radio station grounded
  /// strictly in canonical MongoDB `tracks` (never fabricating fake tracks).
  Future<Map<String, Object?>> createCustomStation({
    required String userId,
    required CreateCustomStationDto dto,
  }) async {
    final keywords = _extractKeywords(dto.prompt);
    final matchedTracks = await _repository.findTracksForStation(
      keywords: keywords,
      minBpm: dto.minBpm,
      maxBpm: dto.maxBpm,
      limit: 15,
    );

    if (matchedTracks.isEmpty) {
      throw const NotFoundException(
        'No matching tracks were found in the Cadence catalogue for that station prompt. Try a broader genre, mood, or tempo range.',
      );
    }

    final now = DateTime.now().toUtc();
    final stationName = dto.name ?? _deriveStationName(dto.prompt);
    final coverUrl = matchedTracks
        .map((t) => t.artworkUrl)
        .firstWhere(
          (url) => url != null && url.trim().isNotEmpty,
          orElse: () => null,
        );

    final station = RadioStationRecord(
      stationId: _generateStationId(),
      name: stationName,
      category: 'custom',
      categoryLabel: 'Your Custom Stations',
      description: dto.prompt,
      coverUrl: coverUrl,
      tagLabel: '${dto.minBpm}–${dto.maxBpm} BPM',
      seedPrompt: dto.prompt,
      trackIds: matchedTracks.map((t) => t.trackId).toList(growable: false),
      minBpm: dto.minBpm,
      maxBpm: dto.maxBpm,
      noveltyRatio: dto.noveltyRatio,
      isFeatured: false,
      visibility: 'private',
      ownerId: userId,
      createdAt: now,
      updatedAt: now,
    );

    final saved = await _repository.createStation(station);
    return <String, Object?>{
      'station': saved.toApiJson(
        currentUserId: userId,
        resolvedTrackCount: matchedTracks.length,
      ),
      'tracks': matchedTracks.map((t) => t.toApiJson()).toList(growable: false),
      'trackCount': matchedTracks.length,
    };
  }

  /// Deletes a private custom station owned strictly by [userId].
  Future<Map<String, Object?>> deleteCustomStation({
    required String userId,
    required String stationId,
  }) async {
    final trimmed = stationId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException('stationId is required.');
    }
    final existing = await _repository.findStationById(trimmed);
    if (existing == null) {
      throw const NotFoundException('Radio station not found.');
    }
    if (!existing.isOwnedBy(userId)) {
      throw const ForbiddenException(
        'You can only delete custom radio stations owned by your account.',
      );
    }
    await _repository.deleteStation(stationId: trimmed, ownerId: userId);
    return <String, Object?>{'deleted': true, 'stationId': trimmed};
  }

  Future<List<CatalogTrackRecord>> _resolveTracksForStation(
    RadioStationRecord station,
  ) async {
    if (station.trackIds.isNotEmpty) {
      final byIds = await _repository.findTracksByIds(station.trackIds);
      if (byIds.isNotEmpty) return byIds;
    }

    final keywords = <String>[
      ...station.genres,
      ...station.moods,
      if (station.seedPrompt != null) ..._extractKeywords(station.seedPrompt!),
    ];
    return _repository.findTracksForStation(
      artistId: station.artistId,
      keywords: keywords,
      minBpm: station.minBpm,
      maxBpm: station.maxBpm,
      limit: 15,
    );
  }

  RadioStationRecord? _selectFeaturedStation(List<RadioStationRecord> items) {
    if (items.isEmpty) return null;
    for (final station in items) {
      if (station.isFeatured && station.isPublic) return station;
    }
    for (final station in items) {
      if (station.isPublic) return station;
    }
    return items.first;
  }

  List<String> _extractKeywords(String prompt) {
    return prompt
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.length >= 3 && !_stopWords.contains(w))
        .toSet()
        .take(6)
        .toList(growable: false);
  }

  String _deriveStationName(String prompt) {
    final words = prompt
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(3)
        .map(
          (w) => '${w[0].toUpperCase()}${w.length > 1 ? w.substring(1) : ''}',
        )
        .join(' ');
    if (words.isEmpty) return 'Custom AI Radio';
    return '$words Radio';
  }

  String _generateStationId() {
    final buffer = StringBuffer('rad_');
    for (var i = 0; i < 8; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
