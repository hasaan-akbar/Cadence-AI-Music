import '../../../shared/exceptions/api_exception.dart';

/// Validated query parameters for `GET /api/v1/discovery/radar`.
class DiscoveryRadarQueryDto {
  const DiscoveryRadarQueryDto({
    this.mode = DiscoveryRadarMode.radarFeed,
    this.cluster,
    this.minBpm,
    this.maxBpm,
    this.limit = 16,
  });

  final DiscoveryRadarMode mode;
  final String? cluster;
  final int? minBpm;
  final int? maxBpm;
  final int limit;

  static const int minAllowedBpm = 30;
  static const int maxAllowedBpm = 240;

  factory DiscoveryRadarQueryDto.fromQueryParameters(
    Map<String, String> params,
  ) {
    final mode = DiscoveryRadarMode.parse(params['mode']);

    final rawCluster = params['cluster']?.trim();
    final cluster =
        (rawCluster == null ||
            rawCluster.isEmpty ||
            rawCluster.toLowerCase() == 'all')
        ? null
        : rawCluster;
    if (cluster != null && cluster.length > 60) {
      throw const BadRequestException(
        'cluster filter must be 60 characters or fewer.',
        code: 'invalid_cluster',
      );
    }

    int? minBpm;
    final rawMinBpm = params['minBpm']?.trim();
    if (rawMinBpm != null && rawMinBpm.isNotEmpty) {
      minBpm = int.tryParse(rawMinBpm);
      if (minBpm == null || minBpm < minAllowedBpm || minBpm > maxAllowedBpm) {
        throw const BadRequestException(
          'minBpm must be an integer between 30 and 240.',
          code: 'invalid_bpm_range',
        );
      }
    }

    int? maxBpm;
    final rawMaxBpm = params['maxBpm']?.trim();
    if (rawMaxBpm != null && rawMaxBpm.isNotEmpty) {
      maxBpm = int.tryParse(rawMaxBpm);
      if (maxBpm == null || maxBpm < minAllowedBpm || maxBpm > maxAllowedBpm) {
        throw const BadRequestException(
          'maxBpm must be an integer between 30 and 240.',
          code: 'invalid_bpm_range',
        );
      }
    }

    if (minBpm != null && maxBpm != null && minBpm > maxBpm) {
      throw const BadRequestException(
        'minBpm must be less than or equal to maxBpm.',
        code: 'invalid_bpm_range',
      );
    }

    var limit = 16;
    final rawLimit = params['limit']?.trim();
    if (rawLimit != null && rawLimit.isNotEmpty) {
      final parsed = int.tryParse(rawLimit);
      if (parsed == null || parsed < 1 || parsed > 40) {
        throw const BadRequestException(
          'limit must be an integer between 1 and 40.',
          code: 'invalid_limit',
        );
      }
      limit = parsed;
    }

    return DiscoveryRadarQueryDto(
      mode: mode,
      cluster: cluster,
      minBpm: minBpm,
      maxBpm: maxBpm,
      limit: limit,
    );
  }
}

/// Supported modes for the Sonic Discovery Radar switcher (SRS Screen 42).
enum DiscoveryRadarMode {
  radarFeed('radar_feed', 'Radar Feed'),
  acousticMap('acoustic_map', 'Acoustic Map'),
  emergingSyntheses('emerging_syntheses', 'Emerging Syntheses'),
  globalFrequencies('global_frequencies', 'Global Frequencies');

  const DiscoveryRadarMode(this.id, this.label);

  final String id;
  final String label;

  static DiscoveryRadarMode parse(String? raw) {
    final normalized = raw?.trim().toLowerCase().replaceAll('-', '_');
    if (normalized == null || normalized.isEmpty) {
      return DiscoveryRadarMode.radarFeed;
    }
    for (final mode in values) {
      if (mode.id == normalized || mode.label.toLowerCase() == normalized) {
        return mode;
      }
    }
    throw BadRequestException(
      'Unsupported radar mode "$raw".',
      code: 'invalid_radar_mode',
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{'id': id, 'label': label};
}
