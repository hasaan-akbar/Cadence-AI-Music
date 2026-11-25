import 'package:flutter/material.dart';

import '../widgets/settings_tile.dart';

/// Screen for managing cache and downloaded audio storage.
class StorageSettingsScreen extends StatelessWidget {
  const StorageSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Storage Settings')),
      body: const SettingsTile(
        title: 'Clear Audio Cache',
        subtitle: 'Free up temporary cached streaming data.',
      ),
    );
  }
}
