import 'dart:async';
import 'dart:io';

/// Monitors network reachability for online/offline mode switching.
class ConnectivityService {
  const ConnectivityService();

  Future<bool> hasNetworkConnection({
    String lookupHost = 'firebase.google.com',
  }) async {
    try {
      final result = await InternetAddress.lookup(lookupHost);
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } on SocketException {
      return false;
    }
  }
}
