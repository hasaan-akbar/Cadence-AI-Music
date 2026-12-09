/// Discrete startup phases displayed on the Cadence AI Splash Screen.
enum SplashStage {
  initializingEngine,
  checkingServices,
  verifyingSession,
  ready,
  fallback,
}

/// Result of a lightweight backend health check during application startup.
class BackendHealthSnapshot {
  const BackendHealthSnapshot({
    required this.isReachable,
    this.status,
    this.errorMessage,
  });

  final bool isReachable;
  final String? status;
  final String? errorMessage;
}

/// Immutable presentation state for [SplashScreen].
class SplashState {
  const SplashState({
    this.stage = SplashStage.initializingEngine,
    this.progress = 0.25,
    this.statusMessage = 'Initializing Neural Synthesis Engine...',
    this.backendHealth,
    this.targetRoute,
    this.errorMessage,
  });

  final SplashStage stage;
  final double progress;
  final String statusMessage;
  final BackendHealthSnapshot? backendHealth;
  final String? targetRoute;
  final String? errorMessage;

  bool get isReadyToNavigate => targetRoute != null;

  SplashState copyWith({
    SplashStage? stage,
    double? progress,
    String? statusMessage,
    BackendHealthSnapshot? backendHealth,
    String? targetRoute,
    String? errorMessage,
  }) {
    return SplashState(
      stage: stage ?? this.stage,
      progress: progress ?? this.progress,
      statusMessage: statusMessage ?? this.statusMessage,
      backendHealth: backendHealth ?? this.backendHealth,
      targetRoute: targetRoute ?? this.targetRoute,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}
