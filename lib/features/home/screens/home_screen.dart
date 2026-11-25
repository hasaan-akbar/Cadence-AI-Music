import 'package:flutter/material.dart';

import '../widgets/featured_music_section.dart';
import '../widgets/home_header.dart';
import '../widgets/recently_played_section.dart';
import '../widgets/recommended_music_section.dart';
import '../widgets/trending_section.dart';

/// Primary landing screen after authentication.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          children: const [
            HomeHeader(greeting: 'Good Evening'),
            FeaturedMusicSection(),
            RecentlyPlayedSection(),
            RecommendedMusicSection(),
            TrendingSection(),
          ],
        ),
      ),
    );
  }
}
