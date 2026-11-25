/// Represents a continuous AI-curated radio station.
class RadioStationModel {
  const RadioStationModel({
    required this.id,
    required this.name,
    required this.category,
    this.description,
    this.coverUrl,
  });

  final String id;
  final String name;
  final String category;
  final String? description;
  final String? coverUrl;

  factory RadioStationModel.fromMap(Map<String, dynamic> map) {
    return RadioStationModel(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      category: map['category'] as String? ?? '',
      description: map['description'] as String?,
      coverUrl: map['coverUrl'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'category': category,
      'description': description,
      'coverUrl': coverUrl,
    };
  }
}
