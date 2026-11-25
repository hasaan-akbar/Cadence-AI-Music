import 'package:flutter/material.dart';

import '../../../core/widgets/app_text_field.dart';

/// Specialized input field for authentication forms.
class AuthTextField extends StatelessWidget {
  const AuthTextField({
    super.key,
    required this.label,
    this.controller,
    this.obscureText = false,
    this.keyboardType,
    this.validator,
  });

  final String label;
  final TextEditingController? controller;
  final bool obscureText;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      controller: controller,
      labelText: label,
      obscureText: obscureText,
      keyboardType: keyboardType,
      validator: validator,
    );
  }
}
