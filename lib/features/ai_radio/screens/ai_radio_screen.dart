import 'package:flutter/material.dart';

import '../widgets/radio_category_section.dart';

/// Main screen for browsing AI-curated radio stations.
class AiRadioScreen extends StatelessWidget {
  const AiRadioScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI Radio')),
      body: ListView(
        children: const [
          RadioCategorySection(categoryTitle: 'Mood Stations'),
          RadioCategorySection(categoryTitle: 'Genre Blends'),
        ],
      ),
    );
  }
}
