import '../../../shared/exceptions/api_exception.dart';

/// Supported category filters for `GET /api/v1/playlists`.
enum PlaylistsHubFilter {
  all('all'),
  owned('owned'),
  ai('ai'),
  curated('curated');

  const PlaylistsHubFilter(this.apiValue);

  final String apiValue;

  static PlaylistsHubFilter parse(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    switch (normalized) {
      case '':
      case 'all':
        return PlaylistsHubFilter.all;
      case 'owned':
      case 'by_you':
      case 'personal':
        return PlaylistsHubFilter.owned;
      case 'ai':
      case 'ai_generated':
      case 'ai_curated':
        return PlaylistsHubFilter.ai;
      case 'curated':
      case 'editorial':
      case 'public':
        return PlaylistsHubFilter.curated;
      default:
        throw BadRequestException(
          'Invalid playlists filter "$raw". Allowed values: all, owned, ai, curated.',
        );
    }
  }
}

/// Supported sort orders for `GET /api/v1/playlists`.
enum PlaylistsSortOrder {
  recent('recent'),
  alphabetical('alphabetical'),
  mostTracks('most_tracks');

  const PlaylistsSortOrder(this.apiValue);

  final String apiValue;

  static PlaylistsSortOrder parse(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    switch (normalized) {
      case '':
      case 'recent':
      case 'updated':
        return PlaylistsSortOrder.recent;
      case 'alphabetical':
      case 'title':
      case 'name':
        return PlaylistsSortOrder.alphabetical;
      case 'most_tracks':
      case 'tracks':
        return PlaylistsSortOrder.mostTracks;
      default:
        throw BadRequestException(
          'Invalid playlists sort "$raw". Allowed values: recent, alphabetical, most_tracks.',
        );
    }
  }
}

/// Validated query parameters for `GET /api/v1/playlists`.
class PlaylistsHubQueryDto {
  const PlaylistsHubQueryDto({
    this.filter = PlaylistsHubFilter.all,
    this.sort = PlaylistsSortOrder.recent,
    this.query = '',
    this.limit = 50,
  });

  final PlaylistsHubFilter filter;
  final PlaylistsSortOrder sort;
  final String query;
  final int limit;

  factory PlaylistsHubQueryDto.fromQueryParameters(Map<String, String> params) {
    final filter = PlaylistsHubFilter.parse(params['filter']);
    final sort = PlaylistsSortOrder.parse(params['sort']);
    final rawQuery = (params['q'] ?? '').trim();
    if (rawQuery.length > 100) {
      throw const BadRequestException(
        'Search query must be 100 characters or fewer.',
      );
    }

    final rawLimit = params['limit']?.trim();
    var limit = 50;
    if (rawLimit != null && rawLimit.isNotEmpty) {
      final parsed = int.tryParse(rawLimit);
      if (parsed == null || parsed < 1 || parsed > 100) {
        throw const BadRequestException('limit must be between 1 and 100.');
      }
      limit = parsed;
    }

    return PlaylistsHubQueryDto(
      filter: filter,
      sort: sort,
      query: rawQuery,
      limit: limit,
    );
  }
}

/// Validated request payload for `POST /api/v1/playlists` (SRS FR-PL-01, FR-PL-03).
class CreatePlaylistDto {
  const CreatePlaylistDto({
    required this.name,
    this.description,
    this.visibility = 'private',
    this.trackIds = const <String>[],
    this.artworkUrl,
    this.artworkMediaId,
    this.isAiGenerated = false,
  });

  static final RegExp _presetPattern = RegExp(r'^preset:[a-z0-9_]{2,40}$');
  static final RegExp _mediaIdPattern = RegExp(r'^[a-zA-Z0-9_-]{3,80}$');

  final String name;
  final String? description;
  final String visibility;
  final List<String> trackIds;
  final String? artworkUrl;
  final String? artworkMediaId;
  final bool isAiGenerated;

  factory CreatePlaylistDto.fromJson(Map<String, dynamic> json) {
    final rawName = (json['name'] ?? json['title'])?.toString().trim() ?? '';
    if (rawName.isEmpty) {
      throw const BadRequestException('Playlist name is required.');
    }
    if (rawName.length > 100) {
      throw const BadRequestException(
        'Playlist name must be 100 characters or fewer.',
      );
    }

    final rawDesc = json['description']?.toString().trim();
    final description = (rawDesc != null && rawDesc.isNotEmpty)
        ? rawDesc
        : null;
    if (description != null && description.length > 300) {
      throw const BadRequestException(
        'Playlist description must be 300 characters or fewer.',
      );
    }

    final rawVisibility =
        json['visibility']?.toString().trim().toLowerCase() ??
        (json['isPublic'] == true ? 'public' : 'private');
    if (rawVisibility != 'private' && rawVisibility != 'public') {
      throw const BadRequestException(
        'Playlist visibility must be "private" or "public".',
      );
    }

    final rawTrackIds = json['trackIds'];
    final trackIds = <String>[];
    final seen = <String>{};
    if (rawTrackIds is List) {
      for (final item in rawTrackIds) {
        final id = item?.toString().trim() ?? '';
        if (id.isNotEmpty && seen.add(id)) {
          trackIds.add(id);
        }
      }
    } else if (rawTrackIds != null) {
      throw const BadRequestException('trackIds must be an array of strings.');
    }

    final rawArtwork =
        (json['artworkUrl'] ?? json['coverUrl'] ?? json['artworkRef'])
            ?.toString()
            .trim();
    final artworkUrl = (rawArtwork != null && rawArtwork.isNotEmpty)
        ? rawArtwork
        : null;
    if (artworkUrl != null && !_isValidArtworkRef(artworkUrl)) {
      throw const BadRequestException(
        'artworkUrl must be a valid http(s) URL, /api/v1/media/ stream path, or preset cover key.',
      );
    }

    final rawMediaId = json['artworkMediaId']?.toString().trim();
    final artworkMediaId = (rawMediaId != null && rawMediaId.isNotEmpty)
        ? rawMediaId
        : null;
    if (artworkMediaId != null && !_mediaIdPattern.hasMatch(artworkMediaId)) {
      throw const BadRequestException('Invalid artworkMediaId format.');
    }

    final isAiGenerated = json['isAiGenerated'] == true;

    return CreatePlaylistDto(
      name: rawName,
      description: description,
      visibility: rawVisibility,
      trackIds: trackIds,
      artworkUrl: artworkUrl,
      artworkMediaId: artworkMediaId,
      isAiGenerated: isAiGenerated,
    );
  }

  static bool _isValidArtworkRef(String value) {
    if (value.length > 500) return false;
    if (_presetPattern.hasMatch(value)) return true;
    if (value.startsWith('/api/v1/media/')) return true;
    final uri = Uri.tryParse(value);
    if (uri == null) return false;
    return (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }
}

/// Validated request payload for `PATCH /api/v1/playlists/<playlistId>`
/// (SRS FR-PL-01, FR-PL-02, FR-PL-03).
class UpdatePlaylistDto {
  const UpdatePlaylistDto({
    this.name,
    this.hasDescription = false,
    this.description,
    this.visibility,
    this.hasArtworkUrl = false,
    this.artworkUrl,
    this.artworkMediaId,
    this.trackIds,
  });

  final String? name;
  final bool hasDescription;
  final String? description;
  final String? visibility;
  final bool hasArtworkUrl;
  final String? artworkUrl;
  final String? artworkMediaId;
  final List<String>? trackIds;

  factory UpdatePlaylistDto.fromJson(Map<String, dynamic> json) {
    String? name;
    if (json.containsKey('name') || json.containsKey('title')) {
      final rawName = (json['name'] ?? json['title'])?.toString().trim() ?? '';
      if (rawName.isEmpty) {
        throw const BadRequestException('Playlist name cannot be empty.');
      }
      if (rawName.length > 100) {
        throw const BadRequestException(
          'Playlist name must be 100 characters or fewer.',
        );
      }
      name = rawName;
    }

    var hasDescription = false;
    String? description;
    if (json.containsKey('description')) {
      hasDescription = true;
      final rawDesc = json['description']?.toString().trim();
      description = (rawDesc != null && rawDesc.isNotEmpty) ? rawDesc : null;
      if (description != null && description.length > 300) {
        throw const BadRequestException(
          'Playlist description must be 300 characters or fewer.',
        );
      }
    }

    String? visibility;
    if (json.containsKey('visibility') || json.containsKey('isPublic')) {
      final rawVisibility = json.containsKey('visibility')
          ? json['visibility']?.toString().trim().toLowerCase()
          : (json['isPublic'] == true ? 'public' : 'private');
      if (rawVisibility != 'private' && rawVisibility != 'public') {
        throw const BadRequestException(
          'Playlist visibility must be "private" or "public".',
        );
      }
      visibility = rawVisibility;
    }

    var hasArtworkUrl = false;
    String? artworkUrl;
    if (json.containsKey('artworkUrl') ||
        json.containsKey('coverUrl') ||
        json.containsKey('artworkRef')) {
      hasArtworkUrl = true;
      final rawArtwork =
          (json['artworkUrl'] ?? json['coverUrl'] ?? json['artworkRef'])
              ?.toString()
              .trim();
      artworkUrl = (rawArtwork != null && rawArtwork.isNotEmpty)
          ? rawArtwork
          : null;
      if (artworkUrl != null &&
          !CreatePlaylistDto._isValidArtworkRef(artworkUrl)) {
        throw const BadRequestException(
          'artworkUrl must be a valid http(s) URL, /api/v1/media/ stream path, or preset cover key.',
        );
      }
    }

    String? artworkMediaId;
    if (json.containsKey('artworkMediaId')) {
      final rawMediaId = json['artworkMediaId']?.toString().trim();
      if (rawMediaId != null && rawMediaId.isNotEmpty) {
        if (!CreatePlaylistDto._mediaIdPattern.hasMatch(rawMediaId)) {
          throw const BadRequestException('Invalid artworkMediaId format.');
        }
        artworkMediaId = rawMediaId;
      }
    }

    List<String>? trackIds;
    if (json.containsKey('trackIds')) {
      final rawIds = json['trackIds'];
      if (rawIds is! List) {
        throw const BadRequestException(
          'trackIds must be an array of strings.',
        );
      }
      final deduped = <String>[];
      final seen = <String>{};
      for (final item in rawIds) {
        final id = item?.toString().trim() ?? '';
        if (id.isNotEmpty && seen.add(id)) {
          deduped.add(id);
        }
      }
      trackIds = deduped;
    }

    if (name == null &&
        !hasDescription &&
        visibility == null &&
        !hasArtworkUrl &&
        artworkMediaId == null &&
        trackIds == null) {
      throw const BadRequestException(
        'Provide at least one playlist field to update.',
      );
    }

    return UpdatePlaylistDto(
      name: name,
      hasDescription: hasDescription,
      description: description,
      visibility: visibility,
      hasArtworkUrl: hasArtworkUrl,
      artworkUrl: artworkUrl,
      artworkMediaId: artworkMediaId,
      trackIds: trackIds,
    );
  }
}

/// Validated request payload for `POST /api/v1/playlists/<playlistId>/tracks`.
class AddPlaylistTrackDto {
  const AddPlaylistTrackDto({required this.trackId});

  final String trackId;

  factory AddPlaylistTrackDto.fromJson(Map<String, dynamic> json) {
    final trackId = json['trackId']?.toString().trim() ?? '';
    if (trackId.isEmpty) {
      throw const BadRequestException('trackId is required.');
    }
    return AddPlaylistTrackDto(trackId: trackId);
  }
}
