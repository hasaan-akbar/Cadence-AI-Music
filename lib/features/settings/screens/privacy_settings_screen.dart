import 'package:flutter/material.dart';

import '../widgets/settings_tile.dart';

/// Screen for managing listening activity visibility and data privacy.
class PrivacySettingsScreen extends StatelessWidget {
  const PrivacySettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Settings')),
      body: const SettingsTile(
        title: 'Private Listening Session',
        subtitle: 'Temporarily hide your listening activity.',
      ),
    );
  }
}
