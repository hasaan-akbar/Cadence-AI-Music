import 'package:cadence_ai/features/ai_assistant/models/personalization_model.dart';
import 'package:cadence_ai/features/ai_assistant/providers/assistant_provider.dart';
import 'package:cadence_ai/features/ai_assistant/repositories/assistant_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _Phase75FakeRepository extends AssistantRepository {
  final List<ListeningEventInput> recorded = <ListeningEventInput>[];
  bool cleared = false;

  @override
  Future<int> recordPersonalizationEvents({
    required String accessToken,
    required List<ListeningEventInput> events,
  }) async {
    recorded.addAll(events);
    return events.length;
  }

  @override
  Future<UserMusicProfileModel> fetchUserMusicProfile({
    required String accessToken,
  }) async {
    return const UserMusicProfileModel(
      preferredGenres: <String>['Lo-Fi', 'Ambient'],
      favoriteArtistNames: <String>['Nadia Noor'],
      preferredCategories: <String>['focus'],
      totalEvents: 5,
      totalPlays: 3,
      completedPlays: 3,
      skipCount: 0,
      completionRate: 1.0,
    );
  }

  @override
  Future<PersonalMusicInsightsModel> fetchPersonalInsights({
    required String accessToken,
    int windowDays = 30,
  }) async {
    return const PersonalMusicInsightsModel(
      windowDays: 30,
      hasData: true,
      totalInteractions: 5,
      mostPlayedArtists: <Map<String, dynamic>>[
        <String, dynamic>{'artistName': 'Nadia Noor', 'playCount': 3},
      ],
      favoriteGenres: <Map<String, dynamic>>[
        <String, dynamic>{'genre': 'Lo-Fi', 'score': 6.0, 'eventCount': 3},
      ],
    );
  }

  @override
  Future<int> clearPersonalizationHistory({required String accessToken}) async {
    cleared = true;
    recorded.clear();
    return 5;
  }
}

void main() {
  test(
    'AssistantProvider tracks events non-blockingly, loads profile & insights, and clears history cleanly',
    () async {
      final repo = _Phase75FakeRepository();
      final provider = AssistantProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );

      final count = await provider.recordListeningEvents(const [
        ListeningEventInput(
          eventType: ListeningEventType.songPlayed,
          trackId: 'trk_1',
          artistName: 'Nadia Noor',
          genres: <String>['Lo-Fi'],
        ),
        ListeningEventInput(
          eventType: ListeningEventType.songLiked,
          trackId: 'trk_1',
          artistName: 'Nadia Noor',
          genres: <String>['Lo-Fi'],
        ),
      ]);
      expect(count, 2);
      expect(repo.recorded.length, 2);

      final profile = await provider.loadUserMusicProfile();
      expect(profile, isNotNull);
      expect(provider.userMusicProfile?.preferredGenres, contains('Lo-Fi'));
      expect(provider.userMusicProfile?.completionRate, 1.0);

      final insights = await provider.loadPersonalInsights(windowDays: 30);
      expect(insights, isNotNull);
      expect(provider.personalInsights?.hasData, isTrue);

      final cleared = await provider.clearPersonalizationHistory();
      expect(cleared, isTrue);
      expect(repo.cleared, isTrue);
      expect(provider.userMusicProfile, isNull);
      expect(provider.personalInsights, isNull);
    },
  );
}
