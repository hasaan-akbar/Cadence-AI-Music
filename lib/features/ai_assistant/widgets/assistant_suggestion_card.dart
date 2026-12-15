import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';

/// Suggestion prompt surface supporting both the compact horizontal shortcut
/// pills from Stitch (`compact: true`) and editorial starter cards for empty
/// conversation states (`compact: false`).
class AssistantSuggestionCard extends StatelessWidget {
  const AssistantSuggestionCard({
    super.key,
    required this.prompt,
    this.subtitle,
    this.icon = Icons.auto_awesome,
    this.compact = false,
    this.enabled = true,
    this.onTap,
  });

  final String prompt;
  final String? subtitle;
  final IconData icon;
  final bool compact;
  final bool enabled;
  final VoidCallback? onTap;

  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Material(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '✦',
                  style: TextStyle(
                    color: _primaryViolet,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  prompt,
                  style: TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: enabled
                        ? _textPrimary
                        : _textSecondary.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: _surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _surfaceHigh,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _borderColor),
                ),
                child: Icon(icon, size: 18, color: _primaryViolet),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      prompt,
                      style: const TextStyle(
                        fontFamily: AppFonts.primary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: _textPrimary,
                        height: 1.3,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          fontFamily: AppFonts.interactive,
                          fontSize: 11,
                          color: _textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: _textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
