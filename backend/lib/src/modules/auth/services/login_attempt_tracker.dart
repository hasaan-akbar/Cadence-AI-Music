import '../../../shared/exceptions/api_exception.dart';

/// Per-account brute-force defense.
///
/// Counts failed credential checks per normalized email — including emails
/// that do not exist, so behavior never reveals account existence. Once
/// [maxFailures] failures occur within [window], further attempts are rejected
/// with HTTP 429 until the oldest failure ages out. A successful sign-in clears
/// the counter. Complements the per-IP limiter against distributed guessing.
class LoginAttemptTracker {
  LoginAttemptTracker({
    this.maxFailures = 8,
    this.window = const Duration(minutes: 15),
    this.maxTrackedAccounts = 20000,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int maxFailures;
  final Duration window;
  final int maxTrackedAccounts;
  final DateTime Function() _clock;
  final Map<String, List<DateTime>> _failures = <String, List<DateTime>>{};

  /// Throws [TooManyRequestsException] when [accountKey] is currently locked.
  void assertNotLocked(String accountKey) {
    final failures = _failures[accountKey];
    if (failures == null) return;
    _prune(failures);
    if (failures.isEmpty) {
      _failures.remove(accountKey);
      return;
    }
    if (failures.length >= maxFailures) {
      throw const TooManyRequestsException(
        'Too many failed sign-in attempts. Please try again later.',
      );
    }
  }

  void recordFailure(String accountKey) {
    final failures = _failures.putIfAbsent(accountKey, () => <DateTime>[]);
    _prune(failures);
    failures.add(_clock().toUtc());
    if (_failures.length > maxTrackedAccounts) {
      _failures.removeWhere((_, list) {
        _prune(list);
        return list.isEmpty;
      });
      while (_failures.length > maxTrackedAccounts) {
        _failures.remove(_failures.keys.first);
      }
    }
  }

  void recordSuccess(String accountKey) => _failures.remove(accountKey);

  void _prune(List<DateTime> failures) {
    final cutoff = _clock().toUtc().subtract(window);
    failures.removeWhere((t) => !t.isAfter(cutoff));
  }
}
