import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'core/routing/app_router.dart';
import 'core/routing/route_names.dart';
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
import 'features/lyrics/providers/lyrics_provider.dart';
import 'features/music_player/providers/player_provider.dart';
import 'features/music_player/providers/queue_provider.dart';
import 'features/notifications/providers/notification_provider.dart';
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
  const CadenceApp({super.key});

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
        ChangeNotifierProvider<LyricsProvider>(
          create: (context) => LyricsProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<PlayerProvider>(
          create: (context) => PlayerProvider(
            queueProvider: context.read<QueueProvider>(),
            lyricsProvider: context.read<LyricsProvider>(),
            audioSettingsProvider: context.read<AudioSettingsProvider>(),
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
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
          ),
        ),
        ChangeNotifierProvider<SearchProvider>(
          create: (context) => SearchProvider(
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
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
      child: Consumer<SettingsProvider>(
        builder: (context, settingsProvider, _) {
          return MaterialApp(
            title: AppConstants.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: settingsProvider.settings.darkMode
                ? ThemeMode.dark
                : ThemeMode.light,
            initialRoute: RouteNames.splash,
            onGenerateRoute: AppRouter.onGenerateRoute,
          );
        },
      ),
    );
  }
}
