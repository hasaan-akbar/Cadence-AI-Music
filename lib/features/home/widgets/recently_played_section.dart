import 'package:flutter/material.dart';

import '../../../shared/widgets/section_header.dart';

/// Horizontal list of recently played tracks.
class RecentlyPlayedSection extends StatelessWidget {
  const RecentlyPlayedSection({super.key});

  @override
  Widget build(BuildContext context) {
    return const SectionHeader(title: 'Recently Played');
  }
}
