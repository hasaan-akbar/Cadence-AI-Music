/// Structured representation of an online music track returned by the Jamendo
/// API v3.0 and exposed to the Cadence AI Flutter client.
class OnlineTrack {
  const OnlineTrack({
    required this.id,
    required this.name,
    required this.artistName,
    required this.audioUrl,
    this.sourceTrackId,
    this.artistId,
    this.albumId,
    this.albumName,
    this.albumImage,
    this.durationSeconds = 0,
    this.genre,
    this.genres = const <String>[],
    this.language,
    this.releaseDate,
    this.audioDownloadAllowed = false,
    this.audioDownloadUrl,
    this.licenseName,
    this.licenseUrl,
    this.shareUrl,
    this.attributionText,
    this.source = 'jamendo',
  });

  final String id;
  final String? sourceTrackId;
  final String name;
  final String? artistId;
  final String artistName;
  final String? albumId;
  final String? albumName;
  final String? albumImage;
  final String audioUrl;
  final int durationSeconds;
  final String? genre;
  final List<String> genres;
  final String? language;
  final String? releaseDate;
  final bool audioDownloadAllowed;
  final String? audioDownloadUrl;
  final String? licenseName;
  final String? licenseUrl;
  final String? shareUrl;
  final String? attributionText;
  final String source;

  /// Canonical source-specific track identifier (defaults to [id]).
  String get effectiveSourceTrackId =>
      (sourceTrackId != null && sourceTrackId!.trim().isNotEmpty)
      ? sourceTrackId!.trim()
      : id;

  /// Whether Jamendo provided a non-empty streaming audio URL for this track.
  bool get isStreamable => audioUrl.trim().isNotEmpty;

  /// Derives a concise Creative Commons identifier (e.g. `CC BY-NC-SA 3.0`)
  /// strictly from a validated `creativecommons.org/licenses/<type>/<ver>` URL.
  /// Returns `null` when absent or unrecognized — never fabricates a license.
  static String? deriveLicenseName(String? rawLicenseUrl) {
    final safe = _cleanHttpUrl(rawLicenseUrl);
    if (safe == null) return null;
    final uri = Uri.tryParse(safe);
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (host != 'creativecommons.org' && !host.endsWith('.creativecommons.org')) {
      return null;
    }
    final segments = uri.pathSegments
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    if (segments.length >= 2 && segments[0] == 'publicdomain' && segments[1] == 'zero') {
      final ver = segments.length >= 3 ? segments[2] : '';
      return ver.isNotEmpty ? 'CC0 $ver' : 'CC0';
    }
    if (segments.length >= 2 && segments[0] == 'licenses') {
      final code = segments[1].toUpperCase();
      if (!RegExp(r'^[A-Z0-9\-]+$').hasMatch(code)) return null;
      final version = segments.length >= 3 &&
              RegExp(r'^\d+(\.\d+)?$').hasMatch(segments[2])
          ? ' ${segments[2]}'
          : '';
      return 'CC $code$version';
    }
    return null;
  }

  /// Builds a plain-text attribution summary from verified metadata fields
  /// without fabricating missing license or artist information.
  static String? buildAttributionText({
    required String title,
    required String artistName,
    String? licenseName,
    String source = 'jamendo',
  }) {
    final cleanTitle = title.trim();
    final cleanArtist = artistName.trim();
    if (cleanTitle.isEmpty && cleanArtist.isEmpty) return null;
    final normalizedSource = source.trim().toLowerCase();
    final sourceLabel = normalizedSource == 'jamendo'
        ? 'Jamendo'
        : (normalizedSource == 'audius' ? 'Audius' : source.trim());
    final base = cleanTitle.isNotEmpty && cleanArtist.isNotEmpty
        ? '"$cleanTitle" by $cleanArtist'
        : (cleanTitle.isNotEmpty ? '"$cleanTitle"' : cleanArtist);
    final parts = <String>[
      base,
      if (licenseName != null && licenseName.trim().isNotEmpty)
        licenseName.trim(),
      if (sourceLabel.isNotEmpty) 'via $sourceLabel',
    ];
    return parts.join(' — ');
  }

  /// Parses a single track item from an official Audius REST API v1 response
  /// (`/tracks/search`, `/tracks/trending`, `/tracks/{id}`, etc.).
  ///
  /// Does NOT store temporary CDN stream URLs; instead assigns a stable
  /// backend stream path (e.g. `/api/v1/music/online/audius/tracks/<id>/stream`)
  /// only when the track is publicly streamable and not gated/restricted.
  /// Never enables unauthorized downloads (`audioDownloadAllowed` is always
  /// `false` and `audioDownloadUrl` is always `null`).
  factory OnlineTrack.fromAudiusJson(
    Map<String, dynamic> json, {
    String? streamEndpointPath,
  }) {
    final id = _cleanString(json['id']);
    final title = _cleanString(json['title'], fallback: 'Untitled Track');

    final user = json['user'];
    String? artistId;
    var artistName = 'Unknown Artist';
    if (user is Map) {
      artistId = _cleanOptionalString(user['id']);
      artistName = _cleanString(
        user['name'] ?? user['handle'],
        fallback: 'Unknown Artist',
      );
    }

    final artworkUrl = _extractAudiusArtwork(json['artwork']);
    final primaryGenre = _cleanOptionalString(json['genre']);
    final genres = _extractAudiusGenres(primaryGenre, json['tags']);
    final releaseDate =
        _cleanOptionalString(json['release_date']) ??
        _cleanOptionalString(json['created_at']);
    final licenseName = _cleanOptionalString(json['license']);

    final permalink = _cleanOptionalString(json['permalink']);
    String? shareUrl;
    if (permalink != null && permalink.startsWith('/')) {
      shareUrl = _cleanHttpUrl('https://audius.co$permalink');
    }

    final streamable = isAudiusTrackStreamable(json);
    final resolvedAudioUrl = (streamable && id.isNotEmpty)
        ? (streamEndpointPath ?? '/api/v1/music/online/audius/tracks/$id/stream')
        : '';

    return OnlineTrack(
      id: id,
      sourceTrackId: id.isNotEmpty ? id : null,
      name: title,
      artistId: artistId,
      artistName: artistName,
      albumImage: artworkUrl,
      audioUrl: resolvedAudioUrl,
      durationSeconds: _parseInt(json['duration']),
      genre: primaryGenre ?? (genres.isNotEmpty ? genres.first : null),
      genres: genres,
      releaseDate: releaseDate,
      audioDownloadAllowed: false,
      audioDownloadUrl: null,
      licenseName: licenseName,
      licenseUrl: null,
      shareUrl: shareUrl,
      attributionText: buildAttributionText(
        title: title,
        artistName: artistName,
        licenseName: licenseName,
        source: 'audius',
      ),
      source: 'audius',
    );
  }

  /// Checks whether an Audius track payload is publicly streamable without
  /// bypassing stream gating, deletion, or access restrictions.
  static bool isAudiusTrackStreamable(Map<String, dynamic> json) {
    final id = _cleanString(json['id']);
    if (id.isEmpty) return false;
    if (_parseBool(json['is_delete'])) return false;
    if (json['is_available'] == false) return false;
    if (json['is_streamable'] == false) return false;
    if (_parseBool(json['is_stream_gated'])) return false;
    if (json['stream_conditions'] != null) return false;
    final access = json['access'];
    if (access is Map && access['stream'] == false) return false;
    return true;
  }

  static String? _extractAudiusArtwork(Object? rawArtwork) {
    if (rawArtwork is Map) {
      return _cleanHttpUrl(rawArtwork['480x480']) ??
          _cleanHttpUrl(rawArtwork['1000x1000']) ??
          _cleanHttpUrl(rawArtwork['150x150']);
    }
    return _cleanHttpUrl(rawArtwork);
  }

  static List<String> _extractAudiusGenres(
    String? primaryGenre,
    Object? rawTags,
  ) {
    final seen = <String>{};
    final result = <String>[];
    if (primaryGenre != null &&
        primaryGenre.isNotEmpty &&
        seen.add(primaryGenre.toLowerCase())) {
      result.add(primaryGenre);
    }
    if (rawTags is String && rawTags.trim().isNotEmpty) {
      for (final raw in rawTags.split(',')) {
        final cleaned = _sanitizeText(raw);
        if (cleaned.isNotEmpty && seen.add(cleaned.toLowerCase())) {
          result.add(cleaned);
        }
      }
    }
    return List<String>.unmodifiable(result);
  }

  /// Parses a single track item from a Jamendo API v3.0 `/tracks/` response.
  factory OnlineTrack.fromJamendoJson(Map<String, dynamic> json) {
    final extractedGenres = _extractGenres(json['musicinfo']);
    final extractedLanguage = _extractLanguage(json['musicinfo']);
    final primaryGenre = extractedGenres.isNotEmpty
        ? extractedGenres.first
        : _cleanOptionalString(json['genre']);

    final rawAlbumImage =
        _cleanHttpUrl(json['album_image']) ?? _cleanHttpUrl(json['image']);

    final downloadAllowed = _parseBool(json['audiodownload_allowed']);
    final rawDownloadUrl = _cleanHttpUrl(json['audiodownload']);
    final id = _cleanString(json['id']);
    final name = _cleanString(json['name']);
    final artistName = _cleanString(
      json['artist_name'],
      fallback: 'Unknown Artist',
    );
    final safeLicenseUrl = _cleanHttpUrl(json['license_ccurl']);
    final derivedLicense = deriveLicenseName(safeLicenseUrl);
    final safeShareUrl = _cleanHttpUrl(json['shareurl']);

    return OnlineTrack(
      id: id,
      sourceTrackId: id.isNotEmpty ? id : null,
      name: name,
      artistId: _cleanOptionalString(json['artist_id']),
      artistName: artistName,
      albumId: _cleanOptionalString(json['album_id']),
      albumName: _cleanOptionalString(json['album_name']),
      albumImage: rawAlbumImage,
      audioUrl: _cleanString(json['audio']),
      durationSeconds: _parseInt(json['duration']),
      genre: primaryGenre,
      genres: extractedGenres,
      language: extractedLanguage,
      releaseDate: _cleanOptionalString(json['releasedate']),
      audioDownloadAllowed: downloadAllowed,
      audioDownloadUrl: downloadAllowed ? rawDownloadUrl : null,
      licenseName: derivedLicense,
      licenseUrl: safeLicenseUrl,
      shareUrl: safeShareUrl,
      attributionText: buildAttributionText(
        title: name,
        artistName: artistName,
        licenseName: derivedLicense,
        source: 'jamendo',
      ),
      source: 'jamendo',
    );
  }

  /// Deserializes from our normalized backend JSON representation.
  factory OnlineTrack.fromJson(Map<String, dynamic> json) {
    final rawGenres = json['genres'];
    final parsedGenres = rawGenres is List
        ? rawGenres
              .whereType<String>()
              .map((g) => _sanitizeText(g))
              .where((g) => g.isNotEmpty)
              .toList(growable: false)
        : const <String>[];

    final downloadAllowed = _parseBool(json['audioDownloadAllowed']);
    final id = _cleanString(json['id']);
    final name = _cleanString(json['name'] ?? json['title']);
    final artistName = _cleanString(
      json['artistName'],
      fallback: 'Unknown Artist',
    );
    final source = _cleanString(json['source'], fallback: 'jamendo').toLowerCase();
    final safeLicenseUrl = _cleanHttpUrl(json['licenseUrl']);
    final licenseName =
        _cleanOptionalString(json['licenseName']) ??
        deriveLicenseName(safeLicenseUrl);
    final attributionText =
        _cleanOptionalString(json['attributionText']) ??
        buildAttributionText(
          title: name,
          artistName: artistName,
          licenseName: licenseName,
          source: source,
        );

    return OnlineTrack(
      id: id,
      sourceTrackId: _cleanOptionalString(json['sourceTrackId']) ??
          (id.isNotEmpty ? id : null),
      name: name,
      artistId: _cleanOptionalString(json['artistId']),
      artistName: artistName,
      albumId: _cleanOptionalString(json['albumId']),
      albumName: _cleanOptionalString(json['albumName']),
      albumImage: _cleanHttpUrl(json['albumImage'] ?? json['artworkUrl']),
      audioUrl: _cleanString(json['audioUrl']),
      durationSeconds: _parseInt(json['duration'] ?? json['durationSeconds']),
      genre:
          _cleanOptionalString(json['genre']) ??
          (parsedGenres.isNotEmpty ? parsedGenres.first : null),
      genres: parsedGenres,
      language: _cleanOptionalString(json['language']),
      releaseDate: _cleanOptionalString(json['releaseDate']),
      audioDownloadAllowed: downloadAllowed,
      audioDownloadUrl: downloadAllowed
          ? _cleanHttpUrl(json['audioDownloadUrl'])
          : null,
      licenseName: licenseName,
      licenseUrl: safeLicenseUrl,
      shareUrl: _cleanHttpUrl(json['shareUrl']),
      attributionText: attributionText,
      source: source,
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'sourceTrackId': effectiveSourceTrackId,
      'name': name,
      'title': name,
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'albumName': albumName,
      'albumImage': albumImage,
      'artworkUrl': albumImage,
      'audioUrl': audioUrl,
      'duration': durationSeconds,
      'durationSeconds': durationSeconds,
      'genre': genre,
      'genres': genres,
      'language': language,
      'releaseDate': releaseDate,
      'audioDownloadAllowed': audioDownloadAllowed,
      if (audioDownloadAllowed && audioDownloadUrl != null)
        'audioDownloadUrl': audioDownloadUrl,
      'licenseName': licenseName,
      'licenseUrl': licenseUrl,
      'shareUrl': shareUrl,
      'attributionText': attributionText,
      'source': source,
      'isStreamable': isStreamable,
    };
  }

  static String? _extractLanguage(Object? musicInfo) {
    if (musicInfo is! Map) return null;
    final raw = musicInfo['lang'];
    return _cleanOptionalString(raw)?.toLowerCase();
  }

  static List<String> _extractGenres(Object? musicInfo) {
    if (musicInfo is! Map) return const <String>[];
    final tags = musicInfo['tags'];
    if (tags is! Map) return const <String>[];
    final rawGenres = tags['genres'];
    if (rawGenres is! List) return const <String>[];
    final seen = <String>{};
    final result = <String>[];
    for (final item in rawGenres) {
      if (item is String) {
        final cleaned = item.trim();
        if (cleaned.isNotEmpty && seen.add(cleaned.toLowerCase())) {
          result.add(cleaned);
        }
      }
    }
    return List<String>.unmodifiable(result);
  }

  static String _sanitizeText(String raw) {
    // Strip ASCII control characters and collapse excessive whitespace.
    return raw
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static bool _isPlaceholderLiteral(String value) {
    final lower = value.toLowerCase();
    return lower == 'null' || lower == 'undefined' || lower == 'n/a';
  }

  static String _cleanString(Object? value, {String fallback = ''}) {
    if (value == null) return fallback;
    final text = _sanitizeText(value.toString());
    if (text.isEmpty || _isPlaceholderLiteral(text)) return fallback;
    return text;
  }

  static String? _cleanOptionalString(Object? value) {
    if (value == null) return null;
    final text = _sanitizeText(value.toString());
    if (text.isEmpty || _isPlaceholderLiteral(text)) return null;
    return text;
  }

  /// Validates an external metadata URL (`http` or `https` with a non-empty
  /// host) so `javascript:`, `data:`, or malformed strings are never accepted.
  static String? _cleanHttpUrl(Object? value) {
    final text = _cleanOptionalString(value);
    if (text == null) return null;
    final uri = Uri.tryParse(text);
    if (uri == null || !uri.hasScheme || uri.host.trim().isEmpty) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return null;
    return uri.toString();
  }

  static int _parseInt(Object? value) {
    if (value is int) return value < 0 ? 0 : value;
    if (value is num) return value.toInt() < 0 ? 0 : value.toInt();
    if (value is String) {
      final parsed = int.tryParse(value.trim());
      return (parsed != null && parsed >= 0) ? parsed : 0;
    }
    return 0;
  }

  static bool _parseBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final lower = value.trim().toLowerCase();
      return lower == 'true' || lower == '1' || lower == 'yes';
    }
    return false;
  }
}

/// Represents a real genre tag discovered from Jamendo track metadata.
class OnlineGenre {
  const OnlineGenre({
    required this.id,
    required this.name,
    required this.trackCount,
    this.sampleArtworkUrl,
  });

  final String id;
  final String name;
  final int trackCount;
  final String? sampleArtworkUrl;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'trackCount': trackCount,
      'sampleArtworkUrl': sampleArtworkUrl,
    };
  }
}

/// Represents an online artist returned by the official Jamendo API v3.0
/// `/artists/` endpoint. Only exposes fields actually provided by Jamendo;
/// never fabricates biographies, follower counts, or synthetic popularity stats.
class OnlineArtist {
  const OnlineArtist({
    required this.id,
    required this.name,
    this.image,
    this.joinDate,
    this.website,
    this.shareUrl,
    this.source = 'jamendo',
  });

  final String id;
  final String name;
  final String? image;
  final String? joinDate;
  final String? website;
  final String? shareUrl;
  final String source;

  factory OnlineArtist.fromJamendoJson(Map<String, dynamic> json) {
    return OnlineArtist(
      id: OnlineTrack._cleanString(json['id']),
      name: OnlineTrack._cleanString(json['name'], fallback: 'Unknown Artist'),
      image: OnlineTrack._cleanHttpUrl(json['image']),
      joinDate: OnlineTrack._cleanOptionalString(json['joindate']),
      website: OnlineTrack._cleanHttpUrl(json['website']),
      shareUrl: OnlineTrack._cleanHttpUrl(json['shareurl']),
      source: 'jamendo',
    );
  }

  factory OnlineArtist.fromAudiusJson(Map<String, dynamic> json) {
    final handle = OnlineTrack._cleanOptionalString(json['handle']);
    final shareUrl = handle != null
        ? OnlineTrack._cleanHttpUrl('https://audius.co/$handle')
        : null;
    return OnlineArtist(
      id: OnlineTrack._cleanString(json['id']),
      name: OnlineTrack._cleanString(
        json['name'] ?? handle,
        fallback: 'Unknown Artist',
      ),
      image: OnlineTrack._extractAudiusArtwork(json['profile_picture']),
      joinDate: OnlineTrack._cleanOptionalString(json['created_at']),
      website: OnlineTrack._cleanHttpUrl(json['website']),
      shareUrl: shareUrl,
      source: 'audius',
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'sourceArtistId': id,
      'name': name,
      'image': image,
      'joinDate': joinDate,
      'website': website,
      'shareUrl': shareUrl,
      'source': source,
    };
  }
}

/// Represents an online album returned by the official Jamendo API v3.0
/// `/albums/` endpoint. Preserves verified artist attribution and release date
/// without fabricating missing fields.
class OnlineAlbum {
  const OnlineAlbum({
    required this.id,
    required this.name,
    required this.artistName,
    this.artistId,
    this.releaseDate,
    this.image,
    this.shareUrl,
    this.source = 'jamendo',
  });

  final String id;
  final String name;
  final String? artistId;
  final String artistName;
  final String? releaseDate;
  final String? image;
  final String? shareUrl;
  final String source;

  factory OnlineAlbum.fromJamendoJson(Map<String, dynamic> json) {
    return OnlineAlbum(
      id: OnlineTrack._cleanString(json['id']),
      name: OnlineTrack._cleanString(json['name'], fallback: 'Untitled Album'),
      artistId: OnlineTrack._cleanOptionalString(json['artist_id']),
      artistName: OnlineTrack._cleanString(
        json['artist_name'],
        fallback: 'Unknown Artist',
      ),
      releaseDate: OnlineTrack._cleanOptionalString(json['releasedate']),
      image: OnlineTrack._cleanHttpUrl(json['image']),
      shareUrl: OnlineTrack._cleanHttpUrl(json['shareurl']),
      source: 'jamendo',
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'sourceAlbumId': id,
      'name': name,
      'artistId': artistId,
      'artistName': artistName,
      'releaseDate': releaseDate,
      'image': image,
      'shareUrl': shareUrl,
      'source': source,
    };
  }
}

/// Represents an online playlist returned by the official Audius REST API v1
/// (`/playlists/search`, `/playlists/{id}`).
class OnlinePlaylist {
  const OnlinePlaylist({
    required this.id,
    required this.name,
    required this.creatorName,
    this.creatorId,
    this.description,
    this.image,
    this.trackCount = 0,
    this.isAlbum = false,
    this.releaseDate,
    this.shareUrl,
    this.source = 'audius',
  });

  final String id;
  final String name;
  final String? creatorId;
  final String creatorName;
  final String? description;
  final String? image;
  final int trackCount;
  final bool isAlbum;
  final String? releaseDate;
  final String? shareUrl;
  final String source;

  factory OnlinePlaylist.fromAudiusJson(Map<String, dynamic> json) {
    final user = json['user'];
    String? creatorId;
    var creatorName = 'Unknown Creator';
    if (user is Map) {
      creatorId = OnlineTrack._cleanOptionalString(user['id']);
      creatorName = OnlineTrack._cleanString(
        user['name'] ?? user['handle'],
        fallback: 'Unknown Creator',
      );
    }
    final permalink = OnlineTrack._cleanOptionalString(json['permalink']);
    final shareUrl = (permalink != null && permalink.startsWith('/'))
        ? OnlineTrack._cleanHttpUrl('https://audius.co$permalink')
        : null;

    return OnlinePlaylist(
      id: OnlineTrack._cleanString(json['id']),
      name: OnlineTrack._cleanString(
        json['playlist_name'],
        fallback: 'Untitled Playlist',
      ),
      creatorId: creatorId ?? OnlineTrack._cleanOptionalString(json['user_id']),
      creatorName: creatorName,
      description: OnlineTrack._cleanOptionalString(json['description']),
      image: OnlineTrack._extractAudiusArtwork(json['artwork']),
      trackCount: OnlineTrack._parseInt(json['track_count']),
      isAlbum: OnlineTrack._parseBool(json['is_album']),
      releaseDate:
          OnlineTrack._cleanOptionalString(json['release_date']) ??
          OnlineTrack._cleanOptionalString(json['created_at']),
      shareUrl: shareUrl,
      source: 'audius',
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'sourcePlaylistId': id,
      'name': name,
      'creatorId': creatorId,
      'creatorName': creatorName,
      'description': description,
      'image': image,
      'trackCount': trackCount,
      'isAlbum': isAlbum,
      'releaseDate': releaseDate,
      'shareUrl': shareUrl,
      'source': source,
    };
  }
}
