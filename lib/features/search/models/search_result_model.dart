/// Represents a unified search result item (track, artist, album, or playlist).
class SearchResultModel {
  const SearchResultModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.type,
    this.imageUrl,
  });

  final String id;
  final String title;
  final String subtitle;
  final String type;
  final String? imageUrl;

  factory SearchResultModel.fromMap(Map<String, dynamic> map) {
    return SearchResultModel(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      subtitle: map['subtitle'] as String? ?? '',
      type: map['type'] as String? ?? 'track',
      imageUrl: map['imageUrl'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'type': type,
      'imageUrl': imageUrl,
    };
  }
}
