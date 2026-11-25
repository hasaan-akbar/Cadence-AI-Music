import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../widgets/auth_header.dart';

/// Screen allowing existing users to sign in.
class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign In')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: AuthHeader(
          title: 'Welcome Back',
          subtitle: 'Sign in to continue listening on Cadence AI.',
        ),
      ),
    );
  }
}
