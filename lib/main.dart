import 'package:flutter/material.dart';

import 'app.dart';
import 'features/music_player/services/cadence_audio_handler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final audioHandler = await CadenceAudioHandler.init();
  runApp(CadenceApp(audioHandler: audioHandler));
}
