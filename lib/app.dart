import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'core/routing/app_router.dart';
import 'core/routing/route_names.dart';
import 'core/theme/app_theme.dart';
import 'features/audio_settings/providers/audio_settings_provider.dart';
import 'features/authentication/providers/auth_provider.dart';
import 'features/library/providers/library_provider.dart';
import 'features/lyrics/providers/lyrics_provider.dart';
import 'features/music_player/providers/player_provider.dart';
import 'features/music_player/providers/queue_provider.dart';
import 'features/notifications/providers/notification_provider.dart';
import 'features/playlists/providers/playlist_provider.dart';
import 'features/profile/providers/profile_provider.dart';
import 'features/search/providers/search_provider.dart';
import 'features/settings/providers/settings_provider.dart';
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
          create: (_) => SettingsProvider(),
        ),
        ChangeNotifierProvider<AudioSettingsProvider>(
          create: (_) => AudioSettingsProvider(),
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
            readAccessToken: context.read<AuthProvider>().getAccessToken,
          ),
        ),
        ChangeNotifierProvider<LibraryProvider>(
          create: (context) => LibraryProvider(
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
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
        ),
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => ProfileProvider(),
        ),
        ChangeNotifierProvider<SubscriptionProvider>(
          create: (_) => SubscriptionProvider(),
        ),
      ],
      child: MaterialApp(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.dark,
        initialRoute: RouteNames.splash,
        onGenerateRoute: AppRouter.onGenerateRoute,
      ),
    );
  }
}
