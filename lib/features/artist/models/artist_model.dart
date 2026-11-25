/// Represents a musical artist profile.
class ArtistModel {
  const ArtistModel({
    required this.id,
    required this.name,
    this.bio,
    this.imageUrl,
    this.monthlyListeners = 0,
    this.genres = const <String>[],
  });

  final String id;
  final String name;
  final String? bio;
  final String? imageUrl;
  final int monthlyListeners;
  final List<String> genres;

  factory ArtistModel.fromMap(Map<String, dynamic> map) {
    return ArtistModel(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      bio: map['bio'] as String?,
      imageUrl: map['imageUrl'] as String?,
      monthlyListeners: map['monthlyListeners'] as int? ?? 0,
      genres: List<String>.from(map['genres'] as Iterable? ?? const <String>[]),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'bio': bio,
      'imageUrl': imageUrl,
      'monthlyListeners': monthlyListeners,
      'genres': genres,
    };
  }
}
