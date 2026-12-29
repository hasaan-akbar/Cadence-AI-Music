import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'core/routing/app_router.dart';
import 'core/routing/route_names.dart';
import 'core/services/permission_service.dart';
import 'core/theme/app_theme.dart';
import 'features/ai_assistant/providers/assistant_provider.dart';
import 'features/ai_playlist/providers/ai_playlist_provider.dart';
import 'features/ai_radio/providers/radio_provider.dart';
import 'features/ai_studio/providers/studio_provider.dart';
import 'features/audio_settings/providers/audio_settings_provider.dart';
import 'features/authentication/providers/auth_provider.dart';
import 'features/downloads/providers/download_provider.dart';
import 'features/library/providers/library_provider.dart';
import 'features/listening_insights/providers/insights_provider.dart';
import 'features/local_music/providers/local_music_provider.dart';
import 'features/lyrics/providers/lyrics_provider.dart';
import 'features/music_player/providers/player_provider.dart';
import 'features/music_player/providers/queue_provider.dart';
import 'features/music_player/services/cadence_audio_handler.dart';
import 'features/notifications/providers/notification_provider.dart';
import 'features/online_music/providers/online_music_provider.dart';
import 'features/playlists/providers/playlist_provider.dart';
import 'features/profile/providers/profile_provider.dart';
import 'features/search/providers/search_provider.dart';
import 'features/settings/providers/permissions_provider.dart';
import 'features/settings/providers/security_provider.dart';
import 'features/settings/providers/settings_provider.dart';
import 'features/social_sync/providers/social_sync_provider.dart';
import 'features/sponsored_audio/providers/sponsored_audio_provider.dart';
import 'features/subscription/providers/subscription_provider.dart';

/// Root widget for the Cadence AI application.
class CadenceApp extends StatelessWidget {
  const CadenceApp({super.key, this.audioHandler});

  /// Native Android/iOS background `MediaSession` handler initialized in
  /// [main] before `runApp`. Null in headless tests or unsupported platforms.
  final BackgroundMediaBridge? audioHandler;

  @override
  Widget build(BuildContext context) {
    // App-level providers only (state shared across tabs/screens).
    // Screen-scoped providers are added at route level per feature.
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
        ChangeNotifierProvider<SettingsProvider>(
          create: (context) => SettingsProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<SecurityProvider>(
          create: (context) => SecurityProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<PermissionsProvider>(
          create: (_) => PermissionsProvider(),
        ),
        ChangeNotifierProvider<AudioSettingsProvider>(
          create: (context) => AudioSettingsProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<QueueProvider>(create: (_) => QueueProvider()),
        ChangeNotifierProvider<LocalMusicProvider>(
          create: (_) => LocalMusicProvider()..loadLibrary(),
        ),
        ChangeNotifierProvider<LyricsProvider>(
          create: (context) => LyricsProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
            readPreferredLanguage: () => context
                .read<SettingsProvider>()
                .settings
                .preferredLanguage
                .code,
          ),
        ),
        ChangeNotifierProvider<PlayerProvider>(
          create: (context) {
            final permissionsProvider = context.read<PermissionsProvider>();
            return PlayerProvider(
              queueProvider: context.read<QueueProvider>(),
              lyricsProvider: context.read<LyricsProvider>(),
              audioSettingsProvider: context.read<AudioSettingsProvider>(),
              mediaBridge: audioHandler ?? CadenceAudioHandler.instance,
              readAccessToken: context.read<AuthProvider>().getAccessToken,
              verifyLocalTrackAccessible:
                  context.read<LocalMusicProvider>().ensureTrackAccessible,
              onLocalDurationDecoded:
                  context.read<LocalMusicProvider>().syncDecodedDuration,
              onLocalTrackStarted:
                  context.read<LocalMusicProvider>().recordRecentlyPlayed,
              ensureNotificationPermission: () async {
                await permissionsProvider.refreshAll(silent: true);
                if (permissionsProvider.statusFor(
                      AppPermissionType.notifications,
                    ) ==
                    AppPermissionStatus.notDetermined) {
                  await permissionsProvider.requestPermission(
                    AppPermissionType.notifications,
                  );
                }
              },
            );
          },
        ),
        ChangeNotifierProvider<LibraryProvider>(
          create: (context) => LibraryProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<DownloadProvider>(
          create: (context) => DownloadProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
            readDefaultQuality: () =>
                context.read<AudioSettingsProvider>().settings.downloadQuality,
          ),
        ),
        ChangeNotifierProvider<InsightsProvider>(
          create: (context) => InsightsProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<PlaylistProvider>(
          create: (context) => PlaylistProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
            localMusicProvider: context.read<LocalMusicProvider>(),
          ),
        ),
        ChangeNotifierProvider<SearchProvider>(
          create: (context) => SearchProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<OnlineMusicProvider>(
          create: (_) => OnlineMusicProvider(),
        ),
        ChangeNotifierProvider<AssistantProvider>(
          create: (context) => AssistantProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<AiPlaylistProvider>(
          create: (context) => AiPlaylistProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<RadioProvider>(
          create: (context) => RadioProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<StudioProvider>(
          create: (context) => StudioProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<NotificationProvider>(
          create: (context) => NotificationProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<ProfileProvider>(
          create: (context) => ProfileProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<SubscriptionProvider>(
          create: (context) => SubscriptionProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<SponsoredAudioProvider>(
          create: (context) => SponsoredAudioProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<SocialSyncProvider>(
          create: (context) => SocialSyncProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
      ],
      child: const _CadenceLifecycleShell(),
    );
  }
}

/// Coordinates Android/iOS application lifecycle events (`paused`, `inactive`,
/// `resumed`) with background `MediaSession` synchronization, background
/// session revalidation, and centralized sign-out cleanup across all
/// user-scoped providers.
class _CadenceLifecycleShell extends StatefulWidget {
  const _CadenceLifecycleShell();

  @override
  State<_CadenceLifecycleShell> createState() => _CadenceLifecycleShellState();
}

class _CadenceLifecycleShellState extends State<_CadenceLifecycleShell>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  AuthProvider? _boundAuth;
  FutureOr<void> Function()? _signOutCleanup;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _registerSignOutHook());
  }

  void _registerSignOutHook() {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    _boundAuth = auth;
    _signOutCleanup = _clearAllUserSessionState;
    auth.addSignOutListener(_signOutCleanup!);
    // Restore the user's last persisted queue & playback position cleanly
    // in paused state (never blasting audio unexpectedly on cold start).
    unawaited(context.read<PlayerProvider>().restorePersistedSession());
  }

  Future<void> _clearAllUserSessionState() async {
    if (!mounted) return;
    await context.read<PlayerProvider>().clearForSignOut();
    if (!mounted) return;
    context.read<ProfileProvider>().clearForSignOut();
    context.read<LibraryProvider>().clearForSignOut();
    context.read<PlaylistProvider>().clearForSignOut();
    context.read<NotificationProvider>().clearForSignOut();
    context.read<InsightsProvider>().clearForSignOut();
    context.read<SecurityProvider>().clearForSignOut();
    context.read<AudioSettingsProvider>().clearForSignOut();
    context.read<AssistantProvider>().clearForSignOut();
    context.read<AiPlaylistProvider>().clearForSignOut();
    context.read<RadioProvider>().clearForSignOut();
    context.read<StudioProvider>().clearForSignOut();
    context.read<SocialSyncProvider>().clearForSignOut();
    context.read<SponsoredAudioProvider>().clearForSignOut();
    context.read<SubscriptionProvider>().clearForSignOut();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        // Never pause music when minimizing or locking the screen: push an
        // exact MediaSession snapshot and flush current playback position.
        final player = context.read<PlayerProvider>();
        player.setVisualizerForeground(false);
        player.syncMediaSessionNow();
        unawaited(player.persistSessionNow());
      case AppLifecycleState.resumed:
        final player = context.read<PlayerProvider>();
        player.setVisualizerForeground(true);
        player.syncMediaSessionNow(refreshArtworkIfMissing: true);
        unawaited(_refreshNotificationPermissionsOnResume());
        unawaited(player.onNetworkPossiblyRestored());
        unawaited(_revalidateOfflineSessionOnResume());
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _refreshNotificationPermissionsOnResume() async {
    if (!mounted) return;
    final permissions = context.read<PermissionsProvider>();
    final availability = await permissions.refreshNotificationAvailability();
    if (!mounted) return;
    if (availability.isAvailable) {
      context.read<PlayerProvider>().syncMediaSessionNow(
        refreshArtworkIfMissing: true,
      );
    }
  }

  Future<void> _revalidateOfflineSessionOnResume() async {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    if (!auth.isSessionPendingRevalidation) return;
    final stillValid = await auth.revalidateSessionIfNeeded();
    if (!stillValid && mounted) {
      _navigatorKey.currentState?.pushNamedAndRemoveUntil(
        RouteNames.signIn,
        (_) => false,
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_signOutCleanup != null) {
      _boundAuth?.removeSignOutListener(_signOutCleanup!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Selector<SettingsProvider, bool>(
      selector: (_, settingsProvider) => settingsProvider.settings.darkMode,
      builder: (context, darkMode, _) {
        return MaterialApp(
          navigatorKey: _navigatorKey,
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: darkMode ? ThemeMode.dark : ThemeMode.light,
          initialRoute: RouteNames.splash,
          onGenerateRoute: AppRouter.onGenerateRoute,
        );
      },
    );
  }
}
