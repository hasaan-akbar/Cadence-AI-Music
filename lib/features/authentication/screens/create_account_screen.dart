import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../widgets/auth_header.dart';

/// Screen for new user registration.
class CreateAccountScreen extends StatelessWidget {
  const CreateAccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: AuthHeader(
          title: 'Create Your Account',
          subtitle: 'Join Cadence AI for personalized music discovery.',
        ),
      ),
    );
  }
}
