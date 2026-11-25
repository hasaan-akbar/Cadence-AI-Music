import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';

/// Visual bar distribution widget for weekly listening activity.
class ListeningChart extends StatelessWidget {
  const ListeningChart({super.key, this.values = const <double>[]});

  final List<double> values;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 160,
      padding: const EdgeInsets.all(AppDimensions.md),
      alignment: Alignment.center,
      child: const Text('Activity Distribution'),
    );
  }
}
