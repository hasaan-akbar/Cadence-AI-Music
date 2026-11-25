import 'package:flutter/material.dart';

import '../widgets/settings_tile.dart';

/// Screen for managing password and account security options.
class SecuritySettingsScreen extends StatelessWidget {
  const SecuritySettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Security Settings')),
      body: const SettingsTile(
        title: 'Change Password',
        subtitle: 'Update your account credentials.',
      ),
    );
  }
}
