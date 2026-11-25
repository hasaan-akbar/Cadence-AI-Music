/// Represents a music album or single release.
class AlbumModel {
  const AlbumModel({
    required this.id,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.coverUrl,
    this.releaseYear,
    this.trackIds = const <String>[],
  });

  final String id;
  final String title;
  final String artistId;
  final String artistName;
  final String? coverUrl;
  final int? releaseYear;
  final List<String> trackIds;

  factory AlbumModel.fromMap(Map<String, dynamic> map) {
    return AlbumModel(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      artistId: map['artistId'] as String? ?? '',
      artistName: map['artistName'] as String? ?? '',
      coverUrl: map['coverUrl'] as String?,
      releaseYear: map['releaseYear'] as int?,
      trackIds: List<String>.from(
        map['trackIds'] as Iterable? ?? const <String>[],
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'artistId': artistId,
      'artistName': artistName,
      'coverUrl': coverUrl,
      'releaseYear': releaseYear,
      'trackIds': trackIds,
    };
  }
}
