/// Application-wide general constants for Cadence AI.
abstract final class AppConstants {
  static const String appName = 'Cadence AI';
  static const String appTagline = 'AI-Powered Music Streaming & Synthesis';
  static const String appVersion = '1.0.0';
  static const int defaultPageSize = 20;
  static const Duration defaultAnimationDuration = Duration(milliseconds: 250);

  /// Minimum time the splash is shown.
  static const Duration splashDelay = Duration(seconds: 2);

  /// Max time the splash waits for auth state before falling back.
  static const Duration splashTimeout = Duration(seconds: 6);
}
