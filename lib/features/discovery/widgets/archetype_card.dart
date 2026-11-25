import 'package:flutter/material.dart';

/// Card describing a listener sound archetype profile.
class ArchetypeCard extends StatelessWidget {
  const ArchetypeCard({
    super.key,
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.radar),
        title: Text(title),
        subtitle: Text(description),
      ),
    );
  }
}
