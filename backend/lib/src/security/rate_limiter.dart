/// Outcome of a rate-limit check.
class RateLimitDecision {
  const RateLimitDecision({
    required this.allowed,
    required this.remaining,
    required this.retryAfter,
  });

  final bool allowed;
  final int remaining;
  final Duration retryAfter;
}

/// Named fixed policy: at most [maxRequests] within a sliding [window].
class RateLimitPolicy {
  const RateLimitPolicy(this.name, this.maxRequests, this.window);

  final String name;
  final int maxRequests;
  final Duration window;
}

/// In-memory sliding-window limiter with bounded memory.
///
/// Suitable for a single backend instance. For horizontally scaled
/// deployments, front the service with an edge/WAF limiter or back this class
/// with a shared store (Redis) behind the same interface.
class SlidingWindowRateLimiter {
  SlidingWindowRateLimiter({DateTime Function()? clock, this.maxTrackedKeys = 20000})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final int maxTrackedKeys;
  final Map<String, List<DateTime>> _hits = <String, List<DateTime>>{};

  /// Records a hit for [key] under [policy] and reports whether it is allowed.
  RateLimitDecision hit(String key, RateLimitPolicy policy) {
    final now = _clock().toUtc();
    final bucketKey = '${policy.name}|$key';
    final cutoff = now.subtract(policy.window);

    final bucket = _hits.putIfAbsent(bucketKey, () => <DateTime>[]);
    bucket.removeWhere((t) => !t.isAfter(cutoff));

    if (bucket.length >= policy.maxRequests) {
      final oldest = bucket.first;
      final retry = oldest.add(policy.window).difference(now);
      return RateLimitDecision(
        allowed: false,
        remaining: 0,
        retryAfter: retry.isNegative ? const Duration(seconds: 1) : retry,
      );
    }

    bucket.add(now);
    _evictIfNeeded(now);
    return RateLimitDecision(
      allowed: true,
      remaining: policy.maxRequests - bucket.length,
      retryAfter: Duration.zero,
    );
  }

  /// Clears all tracked state for [key] under [policy] (e.g. after success).
  void reset(String key, RateLimitPolicy policy) {
    _hits.remove('${policy.name}|$key');
  }

  void _evictIfNeeded(DateTime now) {
    if (_hits.length <= maxTrackedKeys) return;
    _hits.removeWhere(
      (_, bucket) => bucket.isEmpty || now.difference(bucket.last).inHours >= 1,
    );
    if (_hits.length > maxTrackedKeys) {
      final overflow = _hits.length - maxTrackedKeys;
      final victims = _hits.keys.take(overflow).toList(growable: false);
      for (final key in victims) {
        _hits.remove(key);
      }
    }
  }

  int get trackedKeyCount => _hits.length;
}
