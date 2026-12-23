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
    final sourceLabel = source.trim().toLowerCase() == 'jamendo'
        ? 'Jamendo'
        : source.trim();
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
