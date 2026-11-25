import 'package:flutter/material.dart';

/// Selector chips for choosing a target playlist mood.
class MoodSelector extends StatelessWidget {
  const MoodSelector({
    super.key,
    required this.selectedMood,
    this.onMoodSelected,
  });

  final String selectedMood;
  final ValueChanged<String>? onMoodSelected;

  static const List<String> moods = [
    'Chill',
    'Focus',
    'Energetic',
    'Melancholic',
    'Workout',
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: moods.map((mood) {
        return ChoiceChip(
          label: Text(mood),
          selected: mood == selectedMood,
          onSelected: (_) => onMoodSelected?.call(mood),
        );
      }).toList(),
    );
  }
}
