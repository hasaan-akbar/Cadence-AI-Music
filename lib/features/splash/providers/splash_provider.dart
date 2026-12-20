import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/routing/route_names.dart';
import '../../authentication/providers/auth_provider.dart';
import '../models/splash_state.dart';
import '../repositories/splash_repository.dart';

/// Coordinates splash initialization, backend readiness check, session status,
/// minimum splash display duration, and SRS-mandated fail-safe timeout.
class SplashProvider extends ChangeNotifier {
  SplashProvider({
    required this.authProvider,
    SplashRepository? repository,
    Duration? minDisplayDuration,
    Duration? timeoutDuration,
    this.enableBackendHealthCheck = true,
  }) : _repository = repository ?? SplashRepository(),
       _minDisplayDuration = minDisplayDuration ?? AppConstants.splashDelay,
       _timeoutDuration = timeoutDuration ?? AppConstants.splashTimeout;

  final AuthProvider authProvider;
  final SplashRepository _repository;
  final Duration _minDisplayDuration;
  final Duration _timeoutDuration;
  final bool enableBackendHealthCheck;

  SplashState _state = const SplashState();
  Timer? _minDelayTimer;
  Timer? _failSafeTimer;
  Timer? _stageTimer;
  bool _delayElapsed = false;
  bool _started = false;
  bool _disposed = false;

  SplashState get state => _state;

  /// Begins startup checks once; safe to call multiple times (idempotent).
  void initialize() {
    if (_started || _disposed) return;
    _started = true;

    authProvider.addListener(_onAuthChanged);

    _stageTimer = Timer(
      Duration(milliseconds: _minDisplayDuration.inMilliseconds ~/ 3),
      () {
        if (_disposed || _state.isReadyToNavigate) return;
        _updateState(
          _state.copyWith(
            stage: SplashStage.checkingServices,
            progress: 0.55,
            statusMessage: 'Calibrating Spatial Acoustic Matrix...',
          ),
        );
      },
    );

    _minDelayTimer = Timer(_minDisplayDuration, () {
      _delayElapsed = true;
      if (!_disposed &&
          !_state.isReadyToNavigate &&
          !authProvider.isInitialized) {
        _updateState(
          _state.copyWith(
            stage: SplashStage.verifyingSession,
            progress: 0.85,
            statusMessage: 'Verifying Acoustic Session...',
          ),
        );
      }
      _tryResolveDestination();
    });

    _failSafeTimer = Timer(_timeoutDuration, _resolveOnTimeout);

    if (enableBackendHealthCheck) {
      unawaited(_probeBackendHealth());
    }
  }

  Future<void> _probeBackendHealth() async {
    final snapshot = await _repository.checkBackendAvailability();
    if (_disposed || _state.isReadyToNavigate) return;
    _updateState(
      _state.copyWith(
        backendHealth: snapshot,
        errorMessage: snapshot.isReachable ? null : snapshot.errorMessage,
      ),
    );
  }

  void _onAuthChanged() {
    if (_disposed || _state.isReadyToNavigate) return;
    if (authProvider.isInitialized) {
      _tryResolveDestination();
    }
  }

  String _resolveRoute() {
    if (!authProvider.isAuthenticated) {
      return authProvider.isReturningLoggedOutUser
          ? RouteNames.signIn
          : RouteNames.welcome;
    }
    return authProvider.requiresOnboarding
        ? RouteNames.onboarding
        : RouteNames.home;
  }

  void _tryResolveDestination() {
    if (_disposed || _state.isReadyToNavigate) return;
    if (!_delayElapsed || !authProvider.isInitialized) return;

    final destination = _resolveRoute();
    _cancelTimers();
    _updateState(
      _state.copyWith(
        stage: SplashStage.ready,
        progress: 1.0,
        statusMessage: 'Audio Pipeline Synchronized',
        targetRoute: destination,
      ),
    );
  }

  void _resolveOnTimeout() {
    if (_disposed || _state.isReadyToNavigate) return;
    final destination = _resolveRoute();
    _cancelTimers();
    _updateState(
      _state.copyWith(
        stage: SplashStage.fallback,
        progress: 1.0,
        statusMessage: 'Continuing to Cadence...',
        targetRoute: destination,
        errorMessage: _state.errorMessage ?? 'Startup session check timed out.',
      ),
    );
  }

  void _updateState(SplashState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  void _cancelTimers() {
    _stageTimer?.cancel();
    _minDelayTimer?.cancel();
    _failSafeTimer?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    authProvider.removeListener(_onAuthChanged);
    _cancelTimers();
    super.dispose();
  }
}
