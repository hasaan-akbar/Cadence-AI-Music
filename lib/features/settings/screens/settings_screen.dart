import 'package:flutter/material.dart';

import '../widgets/settings_section.dart';
import '../widgets/settings_tile.dart';

/// Main application settings screen.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: const [
          SettingsSection(
            title: 'Account & Preferences',
            children: [
              SettingsTile(
                title: 'Privacy Settings',
                leadingIcon: Icons.privacy_tip_outlined,
              ),
              SettingsTile(
                title: 'Security Settings',
                leadingIcon: Icons.security_outlined,
              ),
              SettingsTile(
                title: 'Storage Settings',
                leadingIcon: Icons.storage_outlined,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
