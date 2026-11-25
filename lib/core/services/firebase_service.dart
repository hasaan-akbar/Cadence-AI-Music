import 'package:firebase_core/firebase_core.dart';

import '../../firebase_options.dart';

/// Manages Firebase initialization and core app instance access.
class FirebaseService {
  const FirebaseService();

  /// Initializes the default Firebase app using the generated platform options.
  static Future<FirebaseApp> initialize() async {
    if (Firebase.apps.isNotEmpty) {
      return Firebase.app();
    }
    return Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  FirebaseApp get app => Firebase.app();
}
