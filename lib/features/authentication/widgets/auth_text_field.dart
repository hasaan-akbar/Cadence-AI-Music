import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_text_field.dart';

/// Labelled input field for authentication forms (label above the field,
/// optional leading icon and optional trailing status badge). Password fields
/// ([obscureText]) get a show/hide toggle.
class AuthTextField extends StatefulWidget {
  const AuthTextField({
    super.key,
    required this.label,
    this.trailingLabel,
    this.hint,
    this.icon,
    this.controller,
    this.obscureText = false,
    this.keyboardType,
    this.validator,
  });

  final String label;
  final String? trailingLabel;
  final String? hint;
  final IconData? icon;
  final TextEditingController? controller;
  final bool obscureText;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;

  @override
  State<AuthTextField> createState() => _AuthTextFieldState();
}

class _AuthTextFieldState extends State<AuthTextField> {
  late bool _obscured = widget.obscureText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: AppDimensions.xs,
            right: AppDimensions.xs,
            bottom: AppDimensions.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  style: theme.textTheme.labelMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (widget.trailingLabel != null)
                Text(
                  widget.trailingLabel!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFD0BCFF),
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
        Semantics(
          label: widget.label,
          child: AppTextField(
            controller: widget.controller,
            hintText: widget.hint,
            obscureText: _obscured,
            keyboardType: widget.keyboardType,
            validator: widget.validator,
            prefixIcon: widget.icon != null ? Icon(widget.icon) : null,
            suffixIcon: widget.obscureText
                ? IconButton(
                    tooltip: _obscured ? 'Show password' : 'Hide password',
                    onPressed: () => setState(() => _obscured = !_obscured),
                    icon: Icon(
                      _obscured
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}
