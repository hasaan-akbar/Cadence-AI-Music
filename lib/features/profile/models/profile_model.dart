/// Represents a user's public and editable profile attributes.
class ProfileModel {
  const ProfileModel({
    required this.userId,
    required this.displayName,
    this.bio,
    this.avatarUrl,
    this.favoriteGenres = const <String>[],
  });

  final String userId;
  final String displayName;
  final String? bio;
  final String? avatarUrl;
  final List<String> favoriteGenres;

  factory ProfileModel.fromMap(Map<String, dynamic> map) {
    return ProfileModel(
      userId: map['userId'] as String? ?? '',
      displayName: map['displayName'] as String? ?? '',
      bio: map['bio'] as String?,
      avatarUrl: map['avatarUrl'] as String?,
      favoriteGenres: List<String>.from(
        map['favoriteGenres'] as Iterable? ?? const <String>[],
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'userId': userId,
      'displayName': displayName,
      'bio': bio,
      'avatarUrl': avatarUrl,
      'favoriteGenres': favoriteGenres,
    };
  }
}
