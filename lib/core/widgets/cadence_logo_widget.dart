import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Official Cadence AI brand logo widget referencing `screens/logo.png`.
///
/// Preserves the logo's original aspect ratio via [BoxFit.contain] by default
/// and optionally frames the dark-canvas logo with a subtle purple-to-electric-
/// blue border and ambient glow so it integrates seamlessly across both dark
/// and light themes.
class CadenceLogoWidget extends StatelessWidget {
  const CadenceLogoWidget({
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.borderRadius,
    this.circular = false,
    this.showFrame = false,
    this.showGlow = false,
    this.padding = EdgeInsets.zero,
    this.semanticLabel = 'Cadence AI logo',
  });

  /// Exact registered asset path for the official Cadence AI logo.
  static const String assetPath = 'screens/logo.png';

  static const Color _darkBackdrop = Color(0xFF0D0D16);
  static const Color _brandPurple = Color(0xFFA078FF);
  static const Color _brandElectricBlue = Color(0xFF0566D9);

  final double? width;
  final double? height;
  final BoxFit fit;
  final double? borderRadius;
  final bool circular;
  final bool showFrame;
  final bool showGlow;
  final EdgeInsetsGeometry padding;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedRadius =
        borderRadius ?? (width != null ? (width! * 0.24).clamp(6.0, 22.0) : 12.0);

    final image = Image.asset(
      assetPath,
      width: showFrame ? null : width,
      height: showFrame ? null : height,
      fit: fit,
      filterQuality: FilterQuality.high,
      semanticLabel: semanticLabel,
      errorBuilder: (context, error, stackTrace) {
        final fallbackSize = (width ?? height ?? 32) * 0.55;
        return Center(
          child: Icon(
            Icons.graphic_eq_rounded,
            size: fallbackSize.clamp(14.0, 48.0),
            color: AppColors.primaryLight,
          ),
        );
      },
    );

    if (!showFrame) {
      if (circular) {
        return SizedBox(
          width: width,
          height: height,
          child: ClipOval(
            child: Padding(padding: padding, child: image),
          ),
        );
      }
      if (borderRadius != null) {
        return SizedBox(
          width: width,
          height: height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(resolvedRadius),
            child: Padding(padding: padding, child: image),
          ),
        );
      }
      if (padding != EdgeInsets.zero) {
        return Padding(padding: padding, child: image);
      }
      return image;
    }

    final frameDecoration = BoxDecoration(
      color: _darkBackdrop,
      shape: circular ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circular ? null : BorderRadius.circular(resolvedRadius),
      border: Border.all(
        color: (isDark ? _brandPurple : _brandElectricBlue).withValues(
          alpha: isDark ? 0.42 : 0.32,
        ),
        width: 1.1,
      ),
      boxShadow: showGlow
          ? <BoxShadow>[
              BoxShadow(
                color: _brandPurple.withValues(alpha: isDark ? 0.28 : 0.20),
                blurRadius: 20,
                spreadRadius: 1,
              ),
              BoxShadow(
                color: _brandElectricBlue.withValues(
                  alpha: isDark ? 0.16 : 0.12,
                ),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ]
          : <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.14),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
    );

    final innerContent = Padding(padding: padding, child: image);

    return Container(
      width: width,
      height: height,
      decoration: frameDecoration,
      child: circular
          ? ClipOval(child: innerContent)
          : ClipRRect(
              borderRadius: BorderRadius.circular(
                (resolvedRadius - 1.0).clamp(0.0, resolvedRadius),
              ),
              child: innerContent,
            ),
    );
  }
}
