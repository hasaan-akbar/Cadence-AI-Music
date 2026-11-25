import 'package:flutter/material.dart';

import '../widgets/splash_logo.dart';

/// Initial application startup screen.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: SplashLogo()));
  }
}
