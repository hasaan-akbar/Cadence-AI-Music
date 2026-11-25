import 'package:flutter/material.dart';

import '../../../core/widgets/app_empty_state.dart';

/// Screen for playing downloaded music without an internet connection.
class OfflineVaultScreen extends StatelessWidget {
  const OfflineVaultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Offline Vault')),
      body: const AppEmptyState(
        title: 'Offline Vault is Empty',
        subtitle: 'Download tracks to listen without a network connection.',
        icon: Icons.offline_pin_outlined,
      ),
    );
  }
}
