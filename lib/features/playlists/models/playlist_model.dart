/// Represents a user-created or curated music playlist.
class PlaylistModel {
  const PlaylistModel({
    required this.id,
    required this.title,
    required this.ownerId,
    this.description,
    this.coverUrl,
    this.trackIds = const <String>[],
    this.isPublic = true,
  });

  final String id;
  final String title;
  final String ownerId;
  final String? description;
  final String? coverUrl;
  final List<String> trackIds;
  final bool isPublic;

  factory PlaylistModel.fromMap(Map<String, dynamic> map) {
    return PlaylistModel(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      ownerId: map['ownerId'] as String? ?? '',
      description: map['description'] as String?,
      coverUrl: map['coverUrl'] as String?,
      trackIds: List<String>.from(
        map['trackIds'] as Iterable? ?? const <String>[],
      ),
      isPublic: map['isPublic'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'ownerId': ownerId,
      'description': description,
      'coverUrl': coverUrl,
      'trackIds': trackIds,
      'isPublic': isPublic,
    };
  }
}
