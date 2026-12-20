/// Structured representation of an online music track returned by the Jamendo
/// API v3.0 and exposed to the Cadence AI Flutter client.
class OnlineTrack {
  const OnlineTrack({
    required this.id,
    required this.name,
    required this.artistName,
    required this.audioUrl,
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
    this.licenseUrl,
    this.shareUrl,
    this.source = 'jamendo',
  });

  final String id;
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
  final String? licenseUrl;
  final String? shareUrl;
  final String source;

  /// Whether Jamendo provided a non-empty streaming audio URL for this track.
  bool get isStreamable => audioUrl.trim().isNotEmpty;

  /// Parses a single track item from a Jamendo API v3.0 `/tracks/` response.
  factory OnlineTrack.fromJamendoJson(Map<String, dynamic> json) {
    final extractedGenres = _extractGenres(json['musicinfo']);
    final extractedLanguage = _extractLanguage(json['musicinfo']);
    final primaryGenre = extractedGenres.isNotEmpty
        ? extractedGenres.first
        : _cleanOptionalString(json['genre']);

    final rawAlbumImage =
        _cleanOptionalString(json['album_image']) ??
        _cleanOptionalString(json['image']);

    final downloadAllowed = _parseBool(json['audiodownload_allowed']);
    final rawDownloadUrl = _cleanOptionalString(json['audiodownload']);

    return OnlineTrack(
      id: _cleanString(json['id']),
      name: _cleanString(json['name']),
      artistId: _cleanOptionalString(json['artist_id']),
      artistName: _cleanString(json['artist_name'], fallback: 'Unknown Artist'),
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
      licenseUrl: _cleanOptionalString(json['license_ccurl']),
      shareUrl: _cleanOptionalString(json['shareurl']),
      source: 'jamendo',
    );
  }

  /// Deserializes from our normalized backend JSON representation.
  factory OnlineTrack.fromJson(Map<String, dynamic> json) {
    final rawGenres = json['genres'];
    final parsedGenres = rawGenres is List
        ? rawGenres
              .whereType<String>()
              .map((g) => g.trim())
              .where((g) => g.isNotEmpty)
              .toList(growable: false)
        : const <String>[];

    final downloadAllowed = _parseBool(json['audioDownloadAllowed']);
    return OnlineTrack(
      id: _cleanString(json['id']),
      name: _cleanString(json['name'] ?? json['title']),
      artistId: _cleanOptionalString(json['artistId']),
      artistName: _cleanString(json['artistName'], fallback: 'Unknown Artist'),
      albumId: _cleanOptionalString(json['albumId']),
      albumName: _cleanOptionalString(json['albumName']),
      albumImage: _cleanOptionalString(json['albumImage'] ?? json['artworkUrl']),
      audioUrl: _cleanString(json['audioUrl']),
      durationSeconds: _parseInt(json['duration'] ?? json['durationSeconds']),
      genre: _cleanOptionalString(json['genre']) ??
          (parsedGenres.isNotEmpty ? parsedGenres.first : null),
      genres: parsedGenres,
      language: _cleanOptionalString(json['language']),
      releaseDate: _cleanOptionalString(json['releaseDate']),
      audioDownloadAllowed: downloadAllowed,
      audioDownloadUrl: downloadAllowed
          ? _cleanOptionalString(json['audioDownloadUrl'])
          : null,
      licenseUrl: _cleanOptionalString(json['licenseUrl']),
      shareUrl: _cleanOptionalString(json['shareUrl']),
      source: _cleanString(json['source'], fallback: 'jamendo'),
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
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
      'licenseUrl': licenseUrl,
      'shareUrl': shareUrl,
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

  static String _cleanString(Object? value, {String fallback = ''}) {
    if (value == null) return fallback;
    final text = value.toString().trim();
    return text.isEmpty ? fallback : text;
  }

  static String? _cleanOptionalString(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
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
