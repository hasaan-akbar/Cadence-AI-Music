import 'package:flutter/material.dart';

import '../../../core/widgets/app_button.dart';

/// Button for third-party identity provider sign-in.
class SocialLoginButton extends StatelessWidget {
  const SocialLoginButton({
    super.key,
    required this.providerLabel,
    required this.onPressed,
    this.icon = Icons.login,
  });

  final String providerLabel;
  final VoidCallback? onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return AppButton(
      label: providerLabel,
      icon: icon,
      isOutlined: true,
      onPressed: onPressed,
    );
  }
}
