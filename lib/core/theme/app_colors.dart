import 'package:flutter/material.dart';

/// Color palette for Cadence AI (Dark Purple + Electric Blue, dark-first).
abstract final class AppColors {
  // Brand
  static const Color primary = Color(0xFF8B5CF6);
  static const Color primaryDark = Color(0xFF6D28D9);
  static const Color primaryLight = Color(0xFFA78BFA);
  static const Color secondary = Color(0xFF3B82F6);
  static const Color secondaryLight = Color(0xFF60A5FA);
  static const Color accent = Color(0xFF60A5FA);

  // Dark surfaces
  static const Color backgroundDark = Color(0xFF0B0B14);
  static const Color surfaceDark = Color(0xFF14141F);
  static const Color cardDark = Color(0xFF1C1C2B);
  static const Color cardHighDark = Color(0xFF26263A);

  // Light surfaces
  static const Color backgroundLight = Color(0xFFF8F9FC);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color cardLight = Color(0xFFEEF1F8);

  // Text
  static const Color textPrimaryDark = Color(0xFFF4F4FA);
  static const Color textSecondaryDark = Color(0xFFA0A0B8);
  static const Color textDisabled = Color(0xFF6B6B80);
  static const Color textPrimaryLight = Color(0xFF1E272E);
  static const Color textSecondaryLight = Color(0xFF57606F);

  // Borders / dividers
  static const Color border = Color(0xFF2A2A3D);
  static const Color divider = Color(0xFF22223A);
  static const Color borderLight = Color(0xFFD9DEEA);
  static const Color dividerLight = Color(0xFFE6E9F2);

  // Status
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
}
