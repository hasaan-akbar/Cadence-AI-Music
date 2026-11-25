import 'package:flutter/material.dart';

import '../../../shared/widgets/section_header.dart';

/// Displays AI-recommended tracks tailored to the user.
class RecommendedMusicSection extends StatelessWidget {
  const RecommendedMusicSection({super.key});

  @override
  Widget build(BuildContext context) {
    return const SectionHeader(title: 'Recommended for You');
  }
}
