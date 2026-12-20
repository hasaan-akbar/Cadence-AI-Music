import 'package:flutter/material.dart';

import 'cadence_logo_widget.dart';

/// Centered loading indicator with optional Cadence AI brand emblem and status message.
class AppLoader extends StatelessWidget {
  const AppLoader({super.key, this.message, this.showLogo = true});

  final String? message;
  final bool showLogo;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLogo) ...[
            const CadenceLogoWidget(
              width: 48,
              height: 48,
              circular: true,
              showFrame: true,
              showGlow: true,
              padding: EdgeInsets.all(2),
            ),
            const SizedBox(height: 16),
          ],
          const CircularProgressIndicator(),
          if (message != null) ...[const SizedBox(height: 12), Text(message!)],
        ],
      ),
    );
  }
}
