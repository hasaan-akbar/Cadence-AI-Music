import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;

import '../../../core/errors/error_handler.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/utils/logger.dart';
import '../../music_player/providers/player_provider.dart';
import '../models/audio_settings_model.dart';

/// Safe health snapshot returned by `GET /api/v1/health` without exposing any
/// secrets, credentials, or internal connection strings.
class BackendHealthSnapshot {
  const BackendHealthSnapshot({
    required this.isReachable,
    required this.status,
    required this.checkedAt,
    this.latencyMs,
    this.databaseHealthy,
    this.errorMessage,
  });

  final bool isReachable;
  final String status; // 'ok' | 'degraded' | 'unreachable'
  final DateTime checkedAt;
  final int? latencyMs;
  final bool? databaseHealthy;
  final String? errorMessage;
}

/// Runs real backend health probes (`GET /api/v1/health`) and formats
/// privacy-safe playback diagnostic reports combining live audio engine state,
/// active preferences, and redacted [AppLogger] entries (SRS Screen 16, §11.3,
/// §12.2).
class PlaybackDiagnosticsService {
  PlaybackDiagnosticsService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Probes `GET /api/v1/health` and measures real round-trip latency.
  Future<BackendHealthSnapshot> checkBackendHealth() async {
    final stopwatch = Stopwatch()..start();
    try {
      final response = await _apiClient.get(ApiEndpoints.backendHealth);
      stopwatch.stop();
      final data = response['data'] is Map
          ? Map<String, dynamic>.from(response['data'] as Map)
          : response;
      final status = (data['status'] as String?)?.trim().toLowerCase() ?? 'ok';
      final dbMap = data['database'] is Map
          ? Map<String, dynamic>.from(data['database'] as Map)
          : null;
      final dbHealthy = dbMap?['healthy'] as bool?;

      final snapshot = BackendHealthSnapshot(
        isReachable: true,
        status: status,
        checkedAt: DateTime.now().toUtc(),
        latencyMs: stopwatch.elapsedMilliseconds,
        databaseHealthy: dbHealthy,
      );
      AppLogger.info(
        'Backend health probe: status=$status, latency=${snapshot.latencyMs}ms, dbHealthy=${dbHealthy ?? 'unknown'}',
        tag: 'Diagnostics',
      );
      return snapshot;
    } on NetworkException catch (e) {
      stopwatch.stop();
      final failure = ErrorHandler.handle(e, tag: 'Diagnostics');
      return BackendHealthSnapshot(
        isReachable: false,
        status: 'unreachable',
        checkedAt: DateTime.now().toUtc(),
        latencyMs: stopwatch.elapsedMilliseconds,
        errorMessage: failure.message,
      );
    } catch (e, st) {
      stopwatch.stop();
      ErrorHandler.handle(e, stackTrace: st, tag: 'Diagnostics');
      return BackendHealthSnapshot(
        isReachable: false,
        status: 'unreachable',
        checkedAt: DateTime.now().toUtc(),
        latencyMs: stopwatch.elapsedMilliseconds,
        errorMessage: 'Unable to reach Cadence backend service.',
      );
    }
  }

  /// Generates a privacy-safe diagnostic summary suitable for clipboard export
  /// or user bug reporting. Strictly excludes tokens, emails, and private URLs.
  String buildSanitizedReport({
    required PlayerProvider? player,
    required AudioSettingsModel settings,
    required BackendHealthSnapshot? health,
  }) {
    final platform = kIsWeb ? 'web' : defaultTargetPlatform.name;
    final playbackState = player?.state;
    final track = playbackState?.currentTrack;
    final eqCaps = player?.equalizerCapabilities;

    final bufferAheadSec = playbackState == null
        ? 0.0
        : ((playbackState.bufferedPosition.inMilliseconds -
                      playbackState.position.inMilliseconds)
                  .clamp(0, 3600000) /
              1000.0);

    final lastFailure = ErrorHandler.lastFailure;
    final lines = <String>[
      '=== Cadence AI Playback Diagnostics (Sanitized) ===',
      'Timestamp (UTC): ${DateTime.now().toUtc().toIso8601String()}',
      'Platform: $platform',
      'Playback Status: ${playbackState?.status.name ?? 'idle'}',
      if (playbackState?.errorMessage != null)
        'Playback Error: ${AppLogger.redactSensitive(playbackState!.errorMessage!)}',
      if (lastFailure != null)
        'Latest App Failure: [${lastFailure.displayCode}] ${AppLogger.redactSensitive(lastFailure.message)}'
            '${lastFailure.requestId != null ? ' (requestId=${lastFailure.requestId})' : ''}',
      'Active Track ID: ${track?.id ?? 'none'}',
      'Buffer Ahead: ${bufferAheadSec.toStringAsFixed(1)}s',
      'Audio Engine Available: ${player?.isAudioEngineAvailable ?? false}',
      'Audio Session Configured: ${player?.isAudioSessionConfigured ?? false}',
      'Hardware EQ Engine: ${eqCaps?.engineLabel ?? 'unavailable'}',
      'Streaming Quality (Cellular): ${settings.streamingTier.apiValue}',
      'Streaming Quality (Wi-Fi): ${settings.wifiStreamingTier.apiValue}',
      'Volume Normalization: ${settings.normalizeVolume}',
      'Gapless Playback: ${settings.gaplessPlayback}',
      'Crossfade: ${settings.crossfadeSeconds}s',
      'Buffer Profile: ${settings.resolvedBufferProfile.apiValue}',
      'Equalizer Enabled: ${settings.equalizerEnabled} (Preset: ${settings.resolvedEqualizerPreset.apiValue})',
      if (health != null)
        'Backend Health: ${health.status} (latency=${health.latencyMs ?? 0}ms, dbHealthy=${health.databaseHealthy ?? 'unknown'})',
      '',
      '--- Recent Redacted Diagnostic Events ---',
      AppLogger.exportSanitizedLog(),
    ];

    return AppLogger.redactSensitive(lines.join('\n'));
  }
}
