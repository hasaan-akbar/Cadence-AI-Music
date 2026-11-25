import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../widgets/auth_header.dart';

/// Screen for initiating password recovery.
class ForgotPasswordScreen extends StatelessWidget {
  const ForgotPasswordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Forgot Password')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: AuthHeader(
          title: 'Reset Password',
          subtitle: 'Enter your email address to receive a reset link.',
        ),
      ),
    );
  }
}
