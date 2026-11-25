import 'package:flutter/material.dart';

/// Screen displaying the currently tuned AI radio station.
class RadioStationScreen extends StatelessWidget {
  const RadioStationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Live Station')),
      body: const Center(child: Text('AI Radio Stream')),
    );
  }
}
