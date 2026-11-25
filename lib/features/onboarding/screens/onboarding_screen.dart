import 'package:flutter/material.dart';

import '../widgets/onboarding_indicator.dart';
import '../widgets/onboarding_page.dart';

/// Multi-step onboarding flow introducing Cadence AI features.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Onboarding')),
      body: const Column(
        children: [
          Expanded(
            child: OnboardingPage(
              title: 'Discover AI-Powered Music',
              description: 'Personalized streaming, intelligent playlists, and creative synthesis.',
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: 24),
            child: OnboardingIndicator(itemCount: 3, currentIndex: 0),
          ),
        ],
      ),
    );
  }
}
