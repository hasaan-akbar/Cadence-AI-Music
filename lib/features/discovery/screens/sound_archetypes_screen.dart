import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../widgets/archetype_card.dart';

/// Screen showcasing the user's musical sound archetypes.
class SoundArchetypesScreen extends StatelessWidget {
  const SoundArchetypesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sound Archetypes')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: ArchetypeCard(
          title: 'Atmospheric Explorer',
          description: 'Drawn to ambient textures and melodic progressions.',
        ),
      ),
    );
  }
}
