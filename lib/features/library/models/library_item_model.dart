/// Represents a saved item in the user's personal music library.
class LibraryItemModel {
  const LibraryItemModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    this.artworkUrl,
    this.savedAt,
  });

  final String id;
  final String title;
  final String subtitle;
  final String category;
  final String? artworkUrl;
  final DateTime? savedAt;

  factory LibraryItemModel.fromMap(Map<String, dynamic> map) {
    return LibraryItemModel(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      subtitle: map['subtitle'] as String? ?? '',
      category: map['category'] as String? ?? 'song',
      artworkUrl: map['artworkUrl'] as String?,
      savedAt: DateTime.tryParse(map['savedAt'] as String? ?? ''),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'category': category,
      'artworkUrl': artworkUrl,
      'savedAt': savedAt?.toIso8601String(),
    };
  }
}
