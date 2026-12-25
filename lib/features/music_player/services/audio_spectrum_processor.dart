import 'dart:math' as math;

/// Immutable frame produced by [AudioSpectrumProcessor] containing smoothed
/// spectrum bar levels, peak-hold caps, and real-signal low-frequency onset
/// (beat) intensity.
class SpectrumFrame {
  const SpectrumFrame({
    required this.bars,
    required this.peaks,
    required this.bassEnergy,
    required this.midEnergy,
    required this.trebleEnergy,
    required this.beatIntensity,
    required this.isBeat,
  });

  factory SpectrumFrame.zero(int bandCount) {
    final zeros = List<double>.filled(bandCount, 0.0, growable: false);
    return SpectrumFrame(
      bars: zeros,
      peaks: zeros,
      bassEnergy: 0.0,
      midEnergy: 0.0,
      trebleEnergy: 0.0,
      beatIntensity: 0.0,
      isBeat: false,
    );
  }

  final List<double> bars;
  final List<double> peaks;
  final double bassEnergy;
  final double midEnergy;
  final double trebleEnergy;

  /// Normalized `[0.0, 1.0]` onset intensity computed strictly from positive
  /// low-frequency spectral energy increases relative to the rolling baseline.
  final double beatIntensity;

  /// True on frames where low-frequency energy exceeds the adaptive onset
  /// threshold above the rolling average.
  final bool isBeat;

  bool get isSilent =>
      bars.every((v) => v <= 0.002) && peaks.every((v) => v <= 0.002);
}

/// Pure-Dart DSP processor that transforms raw normalized FFT band frames into
/// Monstercat-inspired smooth spectrum bars with:
/// - Noise-floor gating (silence settles cleanly to `0.0`).
/// - Spatial 3-point neighbor smoothing for cohesive wave motion.
/// - Asymmetric attack/decay interpolation (fast snap up, smooth gravity down).
/// - Peak-hold caps with hold frames and gravity falloff.
/// - Real low-frequency energy onset (beat) detection without random pulses.
class AudioSpectrumProcessor {
  AudioSpectrumProcessor({
    this.bandCount = 32,
    this.noiseFloor = 0.035,
    this.attackAlpha = 0.62,
    this.decayAlpha = 0.16,
    this.peakHoldTicks = 10,
    this.peakFallRate = 0.025,
    this.beatThresholdRatio = 1.32,
    this.minBeatEnergy = 0.18,
  }) : assert(bandCount > 0),
       _bars = List<double>.filled(bandCount, 0.0),
       _peaks = List<double>.filled(bandCount, 0.0),
       _peakHoldCounters = List<int>.filled(bandCount, 0);

  final int bandCount;
  final double noiseFloor;
  final double attackAlpha;
  final double decayAlpha;
  final int peakHoldTicks;
  final double peakFallRate;
  final double beatThresholdRatio;
  final double minBeatEnergy;

  final List<double> _bars;
  final List<double> _peaks;
  final List<int> _peakHoldCounters;

  double _rollingBassAvg = 0.0;
  double _prevBassEnergy = 0.0;
  double _beatIntensity = 0.0;

  /// Resamples and normalizes an arbitrary FFT list into [targetCount] values
  /// in `[0.0, 1.0]`, replacing `NaN`/`Infinity` with `0.0`.
  static List<double> resampleAndNormalize(
    List<double> raw,
    int targetCount, {
    double noiseFloor = 0.0,
  }) {
    if (targetCount <= 0) return const <double>[];
    if (raw.isEmpty) {
      return List<double>.filled(targetCount, 0.0, growable: false);
    }

    final denom = 1.0 - noiseFloor;
    return List<double>.generate(targetCount, (i) {
      final double sample;
      if (raw.length == targetCount) {
        sample = raw[i];
      } else if (raw.length == 1) {
        sample = raw[0];
      } else {
        final pos = (i / math.max(1, targetCount - 1)) * (raw.length - 1);
        final lo = pos.floor().clamp(0, raw.length - 1);
        final hi = pos.ceil().clamp(0, raw.length - 1);
        final frac = pos - lo;
        final a = _sanitize(raw[lo]);
        final b = _sanitize(raw[hi]);
        sample = a + (b - a) * frac;
      }

      final clamped = _sanitize(sample);
      if (clamped <= noiseFloor || denom <= 0.0) return 0.0;
      return ((clamped - noiseFloor) / denom).clamp(0.0, 1.0);
    }, growable: false);
  }

  static double _sanitize(double value) {
    if (value.isNaN || value.isInfinite) return 0.0;
    return value.clamp(0.0, 1.0);
  }

  /// Processes one incoming target FFT frame (or decays toward zero when
  /// [rawBands] is empty) and returns the next smoothed [SpectrumFrame].
  SpectrumFrame process(List<double> rawBands) {
    final resampled = resampleAndNormalize(
      rawBands,
      bandCount,
      noiseFloor: noiseFloor,
    );

    // 3-point spatial smoothing gives Monstercat's cohesive contour while
    // keeping bass/mid/treble peaks clearly distinct.
    final spatiallySmoothed = List<double>.generate(bandCount, (i) {
      final center = resampled[i];
      if (bandCount <= 2) return center;
      final left = i > 0 ? resampled[i - 1] : center;
      final right = i < bandCount - 1 ? resampled[i + 1] : center;
      return (left * 0.16 + center * 0.68 + right * 0.16).clamp(0.0, 1.0);
    }, growable: false);

    for (var i = 0; i < bandCount; i++) {
      final target = spatiallySmoothed[i];
      final current = _bars[i];
      final alpha = target >= current ? attackAlpha : decayAlpha;
      var next = current + (target - current) * alpha;
      if (next < 0.002 && target == 0.0) {
        next = 0.0;
      }
      _bars[i] = next.clamp(0.0, 1.0);

      // Peak-hold tracking with gravity decay.
      if (_bars[i] >= _peaks[i]) {
        _peaks[i] = _bars[i];
        _peakHoldCounters[i] = peakHoldTicks;
      } else if (_peakHoldCounters[i] > 0) {
        _peakHoldCounters[i]--;
      } else {
        _peaks[i] = math.max(_bars[i], _peaks[i] - peakFallRate);
        if (_peaks[i] < 0.002) {
          _peaks[i] = 0.0;
        }
      }
    }

    // Frequency region summaries:
    // Bass: lower ~25% of bands, Mid: ~25%..65%, Treble: upper ~35%.
    final bassEnd = math.max(1, (bandCount * 0.25).round());
    final midEnd = math.max(bassEnd + 1, (bandCount * 0.65).round());
    final bassEnergy = _meanRange(resampled, 0, bassEnd);
    final midEnergy = _meanRange(resampled, bassEnd, midEnd);
    final trebleEnergy = _meanRange(resampled, midEnd, bandCount);

    // Real low-frequency spectral-flux beat/onset detection (no random pulse).
    final flux = math.max(0.0, bassEnergy - _prevBassEnergy);
    final threshold = math.max(
      minBeatEnergy,
      _rollingBassAvg * beatThresholdRatio,
    );
    final isBeat = bassEnergy >= threshold && flux > 0.05;
    if (isBeat) {
      final strength = ((bassEnergy - _rollingBassAvg) / 0.45).clamp(0.25, 1.0);
      _beatIntensity = math.max(_beatIntensity, strength);
    } else {
      _beatIntensity = math.max(0.0, _beatIntensity * 0.80);
      if (_beatIntensity < 0.01) _beatIntensity = 0.0;
    }

    _rollingBassAvg = _rollingBassAvg == 0.0
        ? bassEnergy
        : (_rollingBassAvg * 0.88 + bassEnergy * 0.12);
    _prevBassEnergy = bassEnergy;

    return SpectrumFrame(
      bars: List<double>.unmodifiable(_bars),
      peaks: List<double>.unmodifiable(_peaks),
      bassEnergy: bassEnergy,
      midEnergy: midEnergy,
      trebleEnergy: trebleEnergy,
      beatIntensity: _beatIntensity,
      isBeat: isBeat,
    );
  }

  /// Steps decay smoothly toward zero (used on pause/silence so bars fall
  /// naturally to rest without abrupt snapping).
  SpectrumFrame stepDecay() => process(const <double>[]);

  /// Immediately clears all bars, peaks, and beat state to zero.
  SpectrumFrame reset() {
    for (var i = 0; i < bandCount; i++) {
      _bars[i] = 0.0;
      _peaks[i] = 0.0;
      _peakHoldCounters[i] = 0;
    }
    _rollingBassAvg = 0.0;
    _prevBassEnergy = 0.0;
    _beatIntensity = 0.0;
    return SpectrumFrame.zero(bandCount);
  }

  static double _meanRange(List<double> values, int start, int end) {
    final safeStart = start.clamp(0, values.length);
    final safeEnd = end.clamp(safeStart, values.length);
    if (safeEnd <= safeStart) return 0.0;
    var sum = 0.0;
    for (var i = safeStart; i < safeEnd; i++) {
      sum += values[i];
    }
    return (sum / (safeEnd - safeStart)).clamp(0.0, 1.0);
  }
}
