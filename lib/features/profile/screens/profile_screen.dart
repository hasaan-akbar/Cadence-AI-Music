import 'package:flutter/material.dart';

import '../widgets/profile_header.dart';

/// User profile overview screen.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: const Center(child: ProfileHeader(displayName: 'Cadence Listener')),
    );
  }
}
