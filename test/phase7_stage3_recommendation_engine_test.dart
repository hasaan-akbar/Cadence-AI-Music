import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_recommendation_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_response_model.dart';
import 'package:cadence_ai/features/ai_assistant/providers/assistant_provider.dart';
import 'package:cadence_ai/features/ai_assistant/repositories/assistant_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _Phase73FakeRepository extends AssistantRepository {
  bool failNextFeed = false;
  bool expireNextSimilar = false;
  int? lastFeedPage;
  String? lastFeedCategory;

  @override
  Future<RecommendationFeedPayload> fetchRecommendationFeed({
    required String accessToken,
    String? category,
    int limit = 6,
    int page = 1,
  }) async {
    lastFeedCategory = category;
    lastFeedPage = page;
    if (failNextFeed) {
      failNextFeed = false;
      throw const NetworkException('Recommendation service unavailable.');
    }
    return RecommendationFeedPayload.fromMap(<String, dynamic>{
      'personalizationApplied': true,
      'isFallback': false,
      'generatedAt': DateTime.utc(2026, 12, 23).toIso8601String(),
      'sections': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'recommended_for_you',
          'title': 'Recommended For You',
          'subtitle': 'Personalized from your favorites and listening history',
          'totalCount': 12,
          'page': page,
          'limit': limit,
          'hasMore': page == 1,
          'strategy': 'personalized_catalog',
          'items': <Map<String, dynamic>>[
            <String, dynamic>{
              'score': 2.1,
              'reason': 'Matches your favorite genres',
              'matchedSignals': <String>['favorite_genre'],
              'isFamiliar': false,
              'track': <String, dynamic>{
                'id': 'trk_similar_1',
                'title': 'Drift Horizon',
                'artistId': 'art_2',
                'artistName': 'Nadia Noor',
                'audioUrl': 'https://cdn.cadence.local/drift.mp3',
                'durationSeconds': 210,
                'bpm': 112,
              },
            },
          ],
        },
        <String, dynamic>{
          'id': 'discover_new_artists',
          'title': 'Discover New Artists',
          'subtitle': 'Fresh artists aligned with your genres',
          'totalCount': 4,
          'page': page,
          'limit': limit,
          'hasMore': false,
          'strategy': 'new_artist_discovery',
          'items': const <Map<String, dynamic>>[],
        },
      ],
    });
  }

  @override
  Future<AssistantRecommendationResult> fetchSimilarTracks({
    required String trackId,
    required String accessToken,
    int limit = 6,
    int page = 1,
  }) async {
    if (expireNextSimilar) {
      expireNextSimilar = false;
      throw const UnauthorizedNetworkException('Session expired.');
    }
    return const AssistantRecommendationResult(
      items: <AssistantRecommendationItem>[
        AssistantRecommendationItem(
          track: AssistantRecommendedTrack(
            id: 'trk_similar_1',
            title: 'Drift Horizon',
            artistId: 'art_2',
            artistName: 'Nadia Noor',
            audioUrl: 'https://cdn.cadence.local/drift.mp3',
            durationSeconds: 210,
            bpm: 112,
          ),
          score: 1.9,
          reason: 'Shares genres with "Silicon Dusk"',
          matchedSignals: <String>['similar_genre', 'tempo_match'],
        ),
      ],
      strategy: 'similar_metadata',
      personalizationApplied: true,
      totalCount: 1,
      page: 1,
      limit: 6,
      hasMore: false,
      seedTrack: AssistantRecommendedTrack(
        id: 'trk_fav_1',
        title: 'Silicon Dusk',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
      ),
    );
  }
}

void main() {
  group('Phase 7.3 Flutter Recommendation Engine Client', () {
    test(
      'loads paginated recommendation feed sections and similar tracks independently of UI',
      () async {
        final repo = _Phase73FakeRepository();
        final provider = AssistantProvider(
          repository: repo,
          readAccessToken: () async => 'valid-jwt',
        );

        final feed = await provider.loadRecommendationFeed(
          category: 'recommended_for_you',
          page: 1,
          limit: 6,
        );
        expect(feed, isNotNull);
        expect(repo.lastFeedCategory, 'recommended_for_you');
        expect(repo.lastFeedPage, 1);
        expect(provider.recommendationFeed?.sections.length, 2);
        expect(provider.recommendationFeed!.sections.first.hasMore, isTrue);
        expect(
          provider.recommendationFeed!.sections.first.items.first.track.title,
          'Drift Horizon',
        );

        final similar = await provider.loadSimilarTracks('trk_fav_1');
        expect(similar, isNotNull);
        expect(similar!.seedTrack?.id, 'trk_fav_1');
        expect(similar.items.first.reason, contains('Silicon Dusk'));

        provider.clearForSignOut();
        expect(provider.recommendationFeed, isNull);
        expect(provider.latestRecommendations, isNull);
      },
    );

    test('handles network errors and 401 session expiration cleanly', () async {
      final repo = _Phase73FakeRepository()
        ..failNextFeed = true
        ..expireNextSimilar = true;
      final provider = AssistantProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );

      final failedFeed = await provider.loadRecommendationFeed();
      expect(failedFeed, isNull);
      expect(provider.errorMessage, 'Recommendation service unavailable.');

      final expiredSimilar = await provider.loadSimilarTracks('trk_fav_1');
      expect(expiredSimilar, isNull);
      expect(provider.isSessionExpired, isTrue);
    });
  });
}
