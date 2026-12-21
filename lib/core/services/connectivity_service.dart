import 'dart:async';
import 'dart:io';

/// Monitors network reachability for online/offline mode switching and
/// event-driven playback reconnection recovery without continuous polling.
class ConnectivityService {
  ConnectivityService({
    Future<bool> Function(String host)? lookupOverride,
  }) : _lookupOverride = lookupOverride;

  final Future<bool> Function(String host)? _lookupOverride;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();
  bool _isOnline = true;
  bool _isDisposed = false;

  /// Latest known connectivity status.
  bool get isOnline => _isOnline;

  /// Broadcast stream emitting whenever connectivity transitions or is
  /// explicitly reported via [reportConnectivity] / [checkAndNotify].
  Stream<bool> get onConnectivityChanged => _controller.stream;

  Future<bool> hasNetworkConnection({
    String lookupHost = 'cadence-ai-music.onrender.com',
  }) async {
    final override = _lookupOverride;
    if (override != null) {
      return override(lookupHost);
    }
    try {
      final result = await InternetAddress.lookup(lookupHost)
          .timeout(const Duration(seconds: 4));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  /// Explicitly reports a connectivity transition (e.g., from OS events,
  /// foreground resume checks, or deterministic unit tests).
  void reportConnectivity(bool online) {
    if (_isDisposed) return;
    final changed = _isOnline != online;
    _isOnline = online;
    if (changed && !_controller.isClosed) {
      _controller.add(online);
    }
  }

  /// Performs a one-shot reachability check and notifies listeners if online
  /// status changed.
  Future<bool> checkAndNotify({
    String lookupHost = 'cadence-ai-music.onrender.com',
  }) async {
    final online = await hasNetworkConnection(lookupHost: lookupHost);
    reportConnectivity(online);
    return online;
  }

  Future<void> dispose() async {
    _isDisposed = true;
    await _controller.close();
  }
}
