import 'dart:collection';

import '../models/lyrics_model.dart';

/// Lightweight internal diagnostics for [LyricsLruCache] (Stage 10.8).
///
/// Never contains user lyrics text, prompts, tokens, or private content.
class LyricsCacheMetrics {
  const LyricsCacheMetrics({
    this.hits = 0,
    this.misses = 0,
    this.evictions = 0,
    this.invalidations = 0,
    this.deduplicatedRequests = 0,
    this.size = 0,
    this.maxEntries = LyricsLruCache.defaultMaxEntries,
  });

  final int hits;
  final int misses;
  final int evictions;
  final int invalidations;
  final int deduplicatedRequests;
  final int size;
  final int maxEntries;

  double get hitRate {
    final total = hits + misses;
    if (total == 0) return 0.0;
    return hits / total;
  }

  Map<String, Object> toDiagnosticMap() => <String, Object>{
    'hits': hits,
    'misses': misses,
    'evictions': evictions,
    'invalidations': invalidations,
    'deduplicatedRequests': deduplicatedRequests,
    'size': size,
    'maxEntries': maxEntries,
    'hitRate': double.parse(hitRate.toStringAsFixed(4)),
  };
}

/// Bounded in-memory LRU (Least Recently Used) cache for [LyricsModel] variants
/// (Phase 10 Stage 10.8).
///
/// Backed by Dart's insertion-ordered [LinkedHashMap] for O(1) lookup, O(1)
/// access-order promotion, and O(1) eviction of the least recently used entry.
/// Keeps original and translated variants strictly separated per track and
/// display language, rejects incomplete/empty models, and supports granular
/// invalidation without touching unrelated language variants.
class LyricsLruCache {
  LyricsLruCache({this.maxEntries = defaultMaxEntries})
    : assert(maxEntries > 0, 'maxEntries must be greater than 0');

  /// Default bounded capacity balancing instant revisit performance with low
  /// mobile memory overhead.
  static const int defaultMaxEntries = 50;

  final int maxEntries;

  // Insertion-ordered map: oldest (least recently used) entry is always first,
  // most recently used entry is always last.
  final LinkedHashMap<String, LyricsModel> _entries =
      LinkedHashMap<String, LyricsModel>();

  int _hits = 0;
  int _misses = 0;
  int _evictions = 0;
  int _invalidations = 0;
  int _deduplicatedRequests = 0;

  int get length => _entries.length;
  bool get isEmpty => _entries.isEmpty;

  LyricsCacheMetrics get metrics => LyricsCacheMetrics(
    hits: _hits,
    misses: _misses,
    evictions: _evictions,
    invalidations: _invalidations,
    deduplicatedRequests: _deduplicatedRequests,
    size: _entries.length,
    maxEntries: maxEntries,
  );

  /// Builds a deterministic composite key separating track identity, display
  /// language, and original vs translated variant kind.
  static String buildKey({
    required String trackId,
    String? displayLanguage,
    bool isTranslation = false,
  }) {
    final normTrack = trackId.trim().toLowerCase();
    final normLang = (displayLanguage ?? 'default').trim().toLowerCase();
    final kind = isTranslation ? 'tr' : 'orig';
    return '$normTrack|$kind|${normLang.isEmpty ? 'default' : normLang}';
  }

  /// Looks up a cached [LyricsModel] by composite key, promoting it to most
  /// recently used on hit.
  LyricsModel? get(String key) {
    final existing = _entries.remove(key);
    if (existing == null) {
      _misses++;
      return null;
    }
    _entries[key] = existing;
    _hits++;
    return existing;
  }

  /// Returns `true` if [key] is present without updating LRU access order or
  /// hit/miss counters.
  bool containsKey(String key) => _entries.containsKey(key);

  /// Inserts or updates a valid, non-empty [LyricsModel] in the cache,
  /// evicting the least recently used entry if capacity is exceeded.
  ///
  /// Incomplete or empty models (empty `trackId` or empty `lines`) are never
  /// cached.
  bool put(String key, LyricsModel value) {
    if (key.trim().isEmpty ||
        value.trackId.trim().isEmpty ||
        value.lines.isEmpty) {
      return false;
    }

    // Re-insert at the tail so it becomes most recently used.
    _entries.remove(key);
    _entries[key] = value;

    while (_entries.length > maxEntries) {
      final oldestKey = _entries.keys.first;
      _entries.remove(oldestKey);
      _evictions++;
    }
    return true;
  }

  /// Records a deduplicated in-flight request for internal observability.
  void recordDeduplicatedRequest() {
    _deduplicatedRequests++;
  }

  /// Invalidates a single specific variant key without touching unrelated
  /// language variants for the same track.
  bool invalidateVariant({
    required String trackId,
    String? displayLanguage,
    bool isTranslation = false,
  }) {
    final key = buildKey(
      trackId: trackId,
      displayLanguage: displayLanguage,
      isTranslation: isTranslation,
    );
    final removed = _entries.remove(key);
    if (removed != null) {
      _invalidations++;
      return true;
    }
    return false;
  }

  /// Invalidates all cached variants (original and translated) for [trackId].
  int invalidateTrack(String trackId) {
    final prefix = '${trackId.trim().toLowerCase()}|';
    if (prefix == '|') return 0;
    final keysToRemove = _entries.keys
        .where((k) => k.startsWith(prefix))
        .toList(growable: false);
    for (final key in keysToRemove) {
      _entries.remove(key);
    }
    _invalidations += keysToRemove.length;
    return keysToRemove.length;
  }

  /// Removes user-specific personal lyrics variants (e.g. on user logout)
  /// while retaining shared public entries if desired.
  int invalidateUserSpecificEntries() {
    final keysToRemove = _entries.entries
        .where((entry) => entry.value.hasPersonalVersion)
        .map((entry) => entry.key)
        .toList(growable: false);
    for (final key in keysToRemove) {
      _entries.remove(key);
    }
    _invalidations += keysToRemove.length;
    return keysToRemove.length;
  }

  /// Clears all cached entries (e.g. full session reset / logout).
  void clear() {
    if (_entries.isEmpty) return;
    _invalidations += _entries.length;
    _entries.clear();
  }
}
