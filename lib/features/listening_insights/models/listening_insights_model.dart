/// Aggregated listening statistics and analytics for a user.
class ListeningInsightsModel {
  const ListeningInsightsModel({
    required this.userId,
    this.totalMinutesListened = 0,
    this.topGenres = const <String>[],
    this.topArtistIds = const <String>[],
  });

  final String userId;
  final int totalMinutesListened;
  final List<String> topGenres;
  final List<String> topArtistIds;

  factory ListeningInsightsModel.fromMap(Map<String, dynamic> map) {
    return ListeningInsightsModel(
      userId: map['userId'] as String? ?? '',
      totalMinutesListened: map['totalMinutesListened'] as int? ?? 0,
      topGenres: List<String>.from(
        map['topGenres'] as Iterable? ?? const <String>[],
      ),
      topArtistIds: List<String>.from(
        map['topArtistIds'] as Iterable? ?? const <String>[],
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'userId': userId,
      'totalMinutesListened': totalMinutesListened,
      'topGenres': topGenres,
      'topArtistIds': topArtistIds,
    };
  }
}
