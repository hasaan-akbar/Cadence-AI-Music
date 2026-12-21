import 'package:flutter/material.dart';

/// Consistent Cadence AI fallback cover displayed whenever a local or online
/// track has no artwork or its cached artwork file is missing/corrupted.
class CadenceArtworkFallback extends StatelessWidget {
  const CadenceArtworkFallback({
    super.key,
    this.width,
    this.height,
    this.borderRadius = 8.0,
  });

  final double? width;
  final double? height;
  final double borderRadius;

  static const List<Color> _cadenceGradient = <Color>[
    Color(0xFF39286A),
    Color(0xFF21183D),
    Color(0xFF141322),
  ];

  @override
  Widget build(BuildContext context) {
    final minDim = (width != null && height != null)
        ? (width! < height! ? width! : height!)
        : (width ?? height ?? 56.0);
    final iconSize = (minDim * 0.42).clamp(18.0, 64.0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        key: const Key('cadence_artwork_fallback'),
        width: width,
        height: height,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: _cadenceGradient,
          ),
        ),
        child: Center(
          child: Icon(
            Icons.music_note_rounded,
            size: iconSize,
            color: const Color(0xFFD0BCFF),
          ),
        ),
      ),
    );
  }
}
