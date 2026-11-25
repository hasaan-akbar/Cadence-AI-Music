/// Represents a curated content shelf on the home feed.
class HomeSectionModel {
  const HomeSectionModel({
    required this.id,
    required this.title,
    this.subtitle,
    this.itemIds = const <String>[],
  });

  final String id;
  final String title;
  final String? subtitle;
  final List<String> itemIds;

  factory HomeSectionModel.fromMap(Map<String, dynamic> map) {
    return HomeSectionModel(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      subtitle: map['subtitle'] as String?,
      itemIds: List<String>.from(
        map['itemIds'] as Iterable? ?? const <String>[],
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'itemIds': itemIds,
    };
  }
}
