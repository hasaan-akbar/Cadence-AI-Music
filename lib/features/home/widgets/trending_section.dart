import 'package:flutter/material.dart';

import '../../../shared/widgets/section_header.dart';

/// Displays trending tracks on Cadence AI.
class TrendingSection extends StatelessWidget {
  const TrendingSection({super.key});

  @override
  Widget build(BuildContext context) {
    return const SectionHeader(title: 'Trending Now');
  }
}
