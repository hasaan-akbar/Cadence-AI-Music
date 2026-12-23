import '../../../config/app_config.dart';
import '../../users/models/user_preferences_model.dart';
import '../../users/repositories/user_preferences_repository.dart';
import '../models/personalization_models.dart';
import '../models/user_preference_context_model.dart';
import '../repositories/assistant_conversation_repository.dart';
import 'personalization_engine_service.dart';

/// Resolves the authenticated user's music preference and privacy context by
/// reusing the existing [UserPreferencesRepository], read-only listening
/// signals, and Phase 7.5 [PersonalizationEngineService] without duplicating
/// user settings storage (Phase 7.1–7.5).
class UserPreferenceContextService {
  const UserPreferenceContextService({
    this.preferencesRepository,
    this.signalsRepository,
    this.personalizationEngine,
    this.config = const AiProviderConfig(),
  });

  final UserPreferencesRepository? preferencesRepository;
  final AssistantUserSignalsRepository? signalsRepository;
  final PersonalizationEngineService? personalizationEngine;
  final AiProviderConfig config;

  /// Builds a privacy-aware [UserPreferenceContext] for [userId].
  ///
  /// When [AiProviderConfig.personalizationEnabled] is false, or the user has
  /// disabled personalization or enabled `privateSession`, behavioral signals
  /// are not queried or attached.
  Future<UserPreferenceContext> resolveForUser(String userId) async {
    final prefs = preferencesRepository != null
        ? await _loadPreferencesSafely(userId)
        : null;

    final userPersonalizationEnabled = prefs?.personalizationEnabled ?? true;
    final privateSession = prefs?.privateSession ?? false;
    final aiCopilotEnabled = prefs?.aiCopilotEnabled ?? true;
    final saveListeningHistory = prefs?.saveListeningHistory ?? true;
    final effectivePersonalization =
        config.personalizationEnabled &&
        userPersonalizationEnabled &&
        !privateSession;

    UserListeningSignals signals = const UserListeningSignals();
    if (effectivePersonalization && signalsRepository != null) {
      signals = await _loadSignalsSafely(
        userId,
        includeListeningHistory: saveListeningHistory,
      );
    }

    UserMusicProfile? profile;
    if (effectivePersonalization &&
        saveListeningHistory &&
        personalizationEngine != null) {
      profile = await _loadProfileSafely(userId);
    }

    final mergedLiked = <String>{
      ...signals.likedTrackIds,
      if (profile != null) ...profile.favoriteTracks.map((t) => t.trackId),
    }.toList(growable: false);
    final mergedSkipped = <String>{
      ...signals.skippedTrackIds,
      if (profile != null) ...profile.repeatedlySkippedTrackIds,
    }.toList(growable: false);
    final mergedRecentArtists = <String>[...signals.recentArtistNames];
    if (profile != null) {
      for (final artist in profile.favoriteArtists) {
        if (!mergedRecentArtists.any(
          (a) => a.toLowerCase() == artist.artistName.toLowerCase(),
        )) {
          mergedRecentArtists.add(artist.artistName);
        }
      }
    }

    return UserPreferenceContext(
      userId: userId,
      favoriteGenres: prefs?.favoriteGenres ?? const <String>[],
      preferredLanguage: prefs?.preferredLanguage ?? 'en',
      aiCopilotEnabled: aiCopilotEnabled,
      personalizationEnabled: effectivePersonalization,
      privateSession: privateSession,
      saveListeningHistory: saveListeningHistory,
      likedTrackIds: mergedLiked,
      followedArtistIds: signals.followedArtistIds,
      followedArtistNames: signals.followedArtistNames,
      recentTrackIds: signals.recentTrackIds,
      recentArtistNames: List<String>.unmodifiable(mergedRecentArtists),
      completedTrackIds: signals.completedTrackIds,
      skippedTrackIds: mergedSkipped,
      dislikedTrackIds: profile?.dislikedTrackIds ?? const <String>[],
      playlistTrackIds: signals.playlistTrackIds,
      topGenres: profile?.preferredGenres ?? const <String>[],
      artistAffinityScores:
          profile?.artistAffinityScores ?? const <String, double>{},
      genreAffinityScores:
          profile?.genreAffinityScores ?? const <String, double>{},
    );
  }

  Future<UserPreferencesModel?> _loadPreferencesSafely(String userId) async {
    try {
      return await preferencesRepository!.findPreferencesByUserId(userId);
    } catch (_) {
      return null;
    }
  }

  Future<UserListeningSignals> _loadSignalsSafely(
    String userId, {
    required bool includeListeningHistory,
  }) async {
    try {
      return await signalsRepository!.fetchUserListeningSignals(
        userId,
        includeListeningHistory: includeListeningHistory,
      );
    } catch (_) {
      return const UserListeningSignals();
    }
  }

  Future<UserMusicProfile?> _loadProfileSafely(String userId) async {
    try {
      return await personalizationEngine!.buildUserMusicProfile(userId);
    } catch (_) {
      return null;
    }
  }
}
