import 'package:flutter/material.dart';

import 'app.dart';
import 'core/services/firebase_service.dart';

export 'app.dart';

/// Backward-compatible alias for widget tests referencing the default template.
typedef MyApp = CadenceApp;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseService.initialize();
  runApp(const CadenceApp());
}
