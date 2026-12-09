import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/route_names.dart';
import '../../features/ai_assistant/screens/ai_assistant_screen.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/library/screens/library_screen.dart';
import '../../features/music_player/providers/player_provider.dart';
import '../../features/music_player/widgets/mini_player.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/search/screens/search_screen.dart';
import 'app_bottom_navigation.dart';

/// App shell hosting the five primary tabs, the mini-player slot and the
/// bottom navigation bar.
///
/// Tabs are built lazily on first visit and kept alive afterwards.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  /// Order must match the destinations in [AppBottomNavigation].
  static const List<Widget> _tabs = <Widget>[
    HomeScreen(),
    SearchScreen(),
    AiAssistantScreen(),
    LibraryScreen(),
    ProfileScreen(),
  ];

  int _currentIndex = 0;
  final Set<int> _visitedTabs = <int>{0};

  void _onTabSelected(int index) {
    if (index == _currentIndex) return;
    setState(() {
      _currentIndex = index;
      _visitedTabs.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final playback = context.select((PlayerProvider p) => p.state);
    final track = playback.currentTrack;

    return PopScope(
      canPop: _currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _currentIndex = 0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _currentIndex,
          children: <Widget>[
            for (var i = 0; i < _tabs.length; i++)
              _visitedTabs.contains(i) ? _tabs[i] : const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (track != null)
              MiniPlayer(
                title: track.title,
                artistName: track.artistName,
                onTap: () =>
                    Navigator.of(context).pushNamed(RouteNames.fullPlayer),
                onPlayPause: () {
                  final player = context.read<PlayerProvider>();
                  if (playback.status.isActive) {
                    player.pause();
                  } else {
                    player.playTrack(track);
                  }
                },
              ),
            AppBottomNavigation(
              currentIndex: _currentIndex,
              onTap: _onTabSelected,
            ),
          ],
        ),
      ),
    );
  }
}
