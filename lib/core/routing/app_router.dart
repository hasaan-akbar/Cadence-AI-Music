import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/ai_assistant/screens/ai_assistant_screen.dart';
import '../../features/ai_assistant/screens/mood_activity_discovery_screen.dart';
import '../../features/authentication/providers/auth_provider.dart';
import '../../features/ai_playlist/screens/ai_playlist_generator_screen.dart';
import '../../features/ai_playlist/screens/mood_acoustic_selection_screen.dart';
import '../../features/ai_playlist/screens/playlist_generation_result_screen.dart';
import '../../features/ai_radio/screens/ai_radio_screen.dart';
import '../../features/ai_radio/screens/radio_station_screen.dart';
import '../../features/ai_studio/screens/acoustic_prompt_screen.dart';
import '../../features/ai_studio/screens/ai_studio_screen.dart';
import '../../features/ai_studio/screens/stem_isolation_screen.dart';
import '../../features/album/screens/album_details_screen.dart';
import '../../features/artist/screens/artist_discography_screen.dart';
import '../../features/artist/screens/artist_profile_screen.dart';
import '../../features/audio_settings/screens/audio_settings_screen.dart';
import '../../features/audio_settings/screens/equalizer_screen.dart';
import '../../features/audio_settings/screens/playback_diagnostics_screen.dart';
import '../../features/authentication/screens/create_account_screen.dart';
import '../../features/authentication/screens/forgot_password_screen.dart';
import '../../features/authentication/screens/sign_in_screen.dart';
import '../../features/discovery/screens/discovery_radar_screen.dart';
import '../../features/discovery/screens/recommendations_screen.dart';
import '../../features/discovery/screens/sound_archetypes_screen.dart';
import '../../features/downloads/screens/downloads_screen.dart';
import '../../features/downloads/screens/offline_vault_screen.dart';

import '../../features/library/screens/library_screen.dart';
import '../../features/library/screens/liked_songs_screen.dart';
import '../../features/library/screens/saved_albums_screen.dart';
import '../../features/local_music/screens/local_music_library_screen.dart';
import '../../features/listening_insights/screens/listening_insights_screen.dart';
import '../../features/lyrics/screens/ai_lyrics_generator_screen.dart';
import '../../features/lyrics/screens/lyrics_details_screen.dart';
import '../../features/lyrics/screens/lyrics_editor_screen.dart';
import '../../features/lyrics/screens/lyrics_sync_editor_screen.dart';
import '../../features/lyrics/screens/personal_lyrics_editor_screen.dart';
import '../../features/lyrics/screens/personal_lyrics_library_screen.dart';
import '../../features/lyrics/screens/synchronized_lyrics_screen.dart';
import '../../features/music_player/screens/full_player_screen.dart';
import '../../features/music_player/screens/now_playing_screen.dart';
import '../../features/music_player/screens/playing_queue_screen.dart';
import '../../features/notifications/screens/notifications_screen.dart';
import '../../features/onboarding/screens/onboarding_screen.dart';
import '../../features/onboarding/screens/welcome_screen.dart';
import '../../features/playlists/screens/create_playlist_screen.dart';
import '../../features/playlists/screens/playlist_details_screen.dart';
import '../../features/playlists/screens/playlists_screen.dart';
import '../../features/profile/screens/edit_profile_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/search/screens/recent_searches_screen.dart';
import '../../features/search/screens/search_filter_screen.dart';
import '../../features/search/screens/search_results_screen.dart';
import '../../features/search/screens/search_screen.dart';
import '../../features/settings/screens/permissions_governance_screen.dart';
import '../../features/settings/screens/privacy_settings_screen.dart';
import '../../features/settings/screens/security_settings_screen.dart';
import '../../features/settings/screens/settings_screen.dart';
import '../../features/settings/screens/storage_settings_screen.dart';
import '../../features/social_sync/screens/social_sonic_sync_screen.dart';
import '../../features/splash/screens/splash_screen.dart';
import '../../features/sponsored_audio/screens/sponsored_audio_screen.dart';
import '../../features/subscription/models/subscription_model.dart';
import '../../features/subscription/screens/checkout_screen.dart';
import '../../features/subscription/screens/membership_screen.dart';
import '../../shared/widgets/main_shell.dart';
import '../widgets/app_empty_state.dart';
import 'route_names.dart';

/// Centralized route generator for Cadence AI.
abstract final class AppRouter {
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case RouteNames.splash:
        return _page(const SplashScreen(), settings);
      case RouteNames.welcome:
        return _page(const WelcomeScreen(), settings);
      case RouteNames.onboarding:
        return _page(const OnboardingScreen(), settings);
      case RouteNames.signIn:
        return _page(const SignInScreen(), settings);
      case RouteNames.createAccount:
        return _page(const CreateAccountScreen(), settings);
      case RouteNames.forgotPassword:
        return _page(const ForgotPasswordScreen(), settings);
      case RouteNames.home:
        return _protectedPage(const MainShell(), settings);
      case RouteNames.fullPlayer:
        return _page(const FullPlayerScreen(), settings);
      case RouteNames.nowPlaying:
        return _page(const NowPlayingScreen(), settings);
      case RouteNames.playingQueue:
        return _page(const PlayingQueueScreen(), settings);
      case RouteNames.synchronizedLyrics:
        return _page(const SynchronizedLyricsScreen(), settings);
      case RouteNames.aiLyricsGenerator:
        return _protectedPage(const AiLyricsGeneratorScreen(), settings);
      case RouteNames.personalLyricsLibrary:
        return _protectedPage(const PersonalLyricsLibraryScreen(), settings);
      case RouteNames.personalLyricsEditor:
        return _protectedPage(const PersonalLyricsEditorScreen(), settings);
      case RouteNames.lyricsSyncEditor:
        return _protectedPage(const LyricsSyncEditorScreen(), settings);
      case RouteNames.lyricsEditor:
        return _protectedPage(const LyricsEditorScreen(), settings);
      case RouteNames.lyricsDetails:
        return _page(const LyricsDetailsScreen(), settings);
      case RouteNames.search:
        return _page(const SearchScreen(), settings);
      case RouteNames.searchResults:
        return _page(const SearchResultsScreen(), settings);
      case RouteNames.recentSearches:
        return _page(const RecentSearchesScreen(), settings);
      case RouteNames.searchFilter:
        return _page(const SearchFilterScreen(), settings);
      case RouteNames.library:
        return _page(const LibraryScreen(), settings);
      case RouteNames.likedSongs:
        return _protectedPage(const LikedSongsScreen(), settings);
      case RouteNames.savedAlbums:
        return _protectedPage(const SavedAlbumsScreen(), settings);
      case RouteNames.localMusic:
        return _page(const LocalMusicLibraryScreen(), settings);
      case RouteNames.playlists:
        return _page(const PlaylistsScreen(), settings);
      case RouteNames.playlistDetails:
        return _page(const PlaylistDetailsScreen(), settings);
      case RouteNames.createPlaylist:
        return _protectedPage(const CreatePlaylistScreen(), settings);
      case RouteNames.aiAssistant:
        return _protectedPage(const AiAssistantScreen(), settings);
      case RouteNames.moodActivityDiscovery:
        return _protectedPage(const MoodActivityDiscoveryScreen(), settings);
      case RouteNames.aiPlaylistGenerator:
        return _page(const AiPlaylistGeneratorScreen(), settings);
      case RouteNames.moodAcousticSelection:
        final applyOnly = settings.arguments == true;
        return _page(
          MoodAcousticSelectionScreen(applyOnly: applyOnly),
          settings,
        );
      case RouteNames.playlistGenerationResult:
        return _page(const PlaylistGenerationResultScreen(), settings);
      case RouteNames.aiRadio:
        return _page(const AiRadioScreen(), settings);
      case RouteNames.radioStation:
        return _page(const RadioStationScreen(), settings);
      case RouteNames.aiStudio:
        return _page(const AiStudioScreen(), settings);
      case RouteNames.acousticPrompt:
        return _protectedPage(const AcousticPromptScreen(), settings);
      case RouteNames.stemIsolation:
        return _protectedPage(const StemIsolationScreen(), settings);
      case RouteNames.discoveryRadar:
        return _page(const DiscoveryRadarScreen(), settings);
      case RouteNames.recommendations:
        return _page(const RecommendationsScreen(), settings);
      case RouteNames.soundArchetypes:
        return _page(const SoundArchetypesScreen(), settings);
      case RouteNames.artistProfile:
        return _page(const ArtistProfileScreen(), settings);
      case RouteNames.artistDiscography:
        return _page(const ArtistDiscographyScreen(), settings);
      case RouteNames.albumDetails:
        return _page(const AlbumDetailsScreen(), settings);
      case RouteNames.listeningInsights:
        return _protectedPage(const ListeningInsightsScreen(), settings);
      case RouteNames.downloads:
        return _protectedPage(const DownloadsScreen(), settings);
      case RouteNames.offlineVault:
        return _protectedPage(const OfflineVaultScreen(), settings);
      case RouteNames.audioSettings:
        return _page(const AudioSettingsScreen(), settings);
      case RouteNames.equalizer:
        return _page(const EqualizerScreen(), settings);
      case RouteNames.playbackDiagnostics:
        return _page(const PlaybackDiagnosticsScreen(), settings);
      case RouteNames.notifications:
        return _protectedPage(const NotificationsScreen(), settings);
      case RouteNames.membership:
        return _protectedPage(const MembershipScreen(), settings);
      case RouteNames.checkout:
        final args = settings.arguments is CheckoutRouteArgs
            ? settings.arguments as CheckoutRouteArgs
            : const CheckoutRouteArgs();
        return _protectedPage(
          CheckoutScreen(
            initialPlanId: args.planId,
            initialBillingCycle: args.billingCycle,
          ),
          settings,
        );
      case RouteNames.sponsoredAudio:
        return _page(const SponsoredAudioScreen(), settings);
      case RouteNames.socialSonicSync:
        return _protectedPage(const SocialSonicSyncScreen(), settings);
      case RouteNames.profile:
        return _protectedPage(const ProfileScreen(), settings);
      case RouteNames.editProfile:
        return _protectedPage(const EditProfileScreen(), settings);
      case RouteNames.settings:
        return _protectedPage(const SettingsScreen(), settings);
      case RouteNames.privacySettings:
        return _protectedPage(const PrivacySettingsScreen(), settings);
      case RouteNames.securitySettings:
        return _protectedPage(const SecuritySettingsScreen(), settings);
      case RouteNames.storageSettings:
        return _protectedPage(const StorageSettingsScreen(), settings);
      case RouteNames.permissionsGovernance:
        return _protectedPage(const PermissionsGovernanceScreen(), settings);
      default:
        return _page(_NotFoundScreen(routeName: settings.name), settings);
    }
  }

  static MaterialPageRoute<dynamic> _page(
    Widget child,
    RouteSettings settings,
  ) {
    return MaterialPageRoute<dynamic>(
      builder: (_) => child,
      settings: settings,
    );
  }

  static MaterialPageRoute<dynamic> _protectedPage(
    Widget child,
    RouteSettings settings,
  ) {
    return MaterialPageRoute<dynamic>(
      builder: (_) => _ProtectedRouteGuard(child: child),
      settings: settings,
    );
  }
}

/// Prevents unauthenticated access to protected application routes when
/// [AuthProvider] has initialized and reports no active user session.
class _ProtectedRouteGuard extends StatefulWidget {
  const _ProtectedRouteGuard({required this.child});

  final Widget child;

  @override
  State<_ProtectedRouteGuard> createState() => _ProtectedRouteGuardState();
}

class _ProtectedRouteGuardState extends State<_ProtectedRouteGuard> {
  bool _redirectScheduled = false;

  @override
  Widget build(BuildContext context) {
    AuthProvider? auth;
    try {
      auth = context.watch<AuthProvider>();
    } on ProviderNotFoundException {
      return widget.child;
    }

    if (auth.isInitialized && !auth.isAuthenticated) {
      if (!_redirectScheduled) {
        _redirectScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.of(context).pushNamedAndRemoveUntil(
            RouteNames.signIn,
            (_) => false,
          );
        });
      }
      return const Scaffold(
        backgroundColor: Color(0xFF13121C),
        body: Center(child: CircularProgressIndicator()),
      );
    }

    _redirectScheduled = false;
    return widget.child;
  }
}

class _NotFoundScreen extends StatelessWidget {
  const _NotFoundScreen({this.routeName});

  final String? routeName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Not Found')),
      body: AppEmptyState(
        title: 'Page not found',
        subtitle: routeName == null
            ? 'This screen does not exist.'
            : 'No screen is registered for "$routeName".',
        icon: Icons.explore_off_outlined,
        action: ElevatedButton(
          onPressed: () =>
              Navigator.of(context)
                  .pushNamedAndRemoveUntil(RouteNames.home, (route) => false),
          child: const Text('Go to Home'),
        ),
      ),
    );
  }
}
