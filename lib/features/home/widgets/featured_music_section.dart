import 'package:flutter/material.dart';

import '../../../shared/widgets/section_header.dart';

/// Displays featured releases and editorial picks.
class FeaturedMusicSection extends StatelessWidget {
  const FeaturedMusicSection({super.key});

  @override
  Widget build(BuildContext context) {
    return const SectionHeader(title: 'Featured Music');
  }
}
