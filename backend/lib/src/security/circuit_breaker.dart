/// Circuit breaker states for outbound third-party service calls.
enum CircuitBreakerState { closed, open, halfOpen }

/// Lightweight, deterministic circuit breaker for external HTTP dependencies
/// (Jamendo, AI providers, Python Lyrics Service).
///
/// Opens after [failureThreshold] consecutive transient failures and stays open
/// for [resetTimeout] before allowing a single half-open probe request.
class CircuitBreaker {
  CircuitBreaker({
    this.failureThreshold = 5,
    this.resetTimeout = const Duration(seconds: 30),
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final int failureThreshold;
  final Duration resetTimeout;
  final DateTime Function() _clock;

  int _consecutiveFailures = 0;
  DateTime? _openedAt;

  int get consecutiveFailures => _consecutiveFailures;

  CircuitBreakerState get state {
    final opened = _openedAt;
    if (opened == null) return CircuitBreakerState.closed;
    if (_clock().difference(opened) >= resetTimeout) {
      return CircuitBreakerState.halfOpen;
    }
    return CircuitBreakerState.open;
  }

  /// Returns `true` when an outbound request is permitted (`closed` or
  /// `halfOpen`), and `false` when the circuit is actively `open`.
  bool allowRequest() => state != CircuitBreakerState.open;

  /// Records a successful upstream response and closes the circuit.
  void recordSuccess() {
    _consecutiveFailures = 0;
    _openedAt = null;
  }

  /// Records a transient upstream failure and opens the circuit once
  /// [failureThreshold] consecutive failures have occurred.
  void recordFailure() {
    _consecutiveFailures++;
    if (_consecutiveFailures >= failureThreshold) {
      _openedAt = _clock();
    }
  }

  /// Resets the breaker back to `closed`.
  void reset() {
    _consecutiveFailures = 0;
    _openedAt = null;
  }

  /// Sanitized status snapshot safe for health endpoints and structured logs.
  Map<String, Object?> toStatusJson() => <String, Object?>{
    'state': state.name,
    'consecutiveFailures': _consecutiveFailures,
  };
}
