import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../../core/utils/logger.dart';
import '../../../shared/enums/music_language.dart';
import '../../local_music/services/local_music_platform_channel.dart';

/// Persisted user lyrics display-language preferences (Stage 10.2).
///
/// Keeps track-level display-language overrides separate from source language
/// and persists them across app restarts in app-private local storage without
/// introducing any third-party storage dependency.
class LyricsLanguagePreferencesSnapshot {
  const LyricsLanguagePreferencesSnapshot({
    this.defaultDisplayLanguage,
    this.trackDisplayLanguageOverrides = const <String, String>{},
  });

  final String? defaultDisplayLanguage;
  final Map<String, String> trackDisplayLanguageOverrides;

  String? overrideForTrack(String trackId) {
    final key = trackId.trim();
    if (key.isEmpty) return null;
    return trackDisplayLanguageOverrides[key];
  }

  LyricsLanguagePreferencesSnapshot copyWith({
    String? defaultDisplayLanguage,
    bool clearDefaultDisplayLanguage = false,
    Map<String, String>? trackDisplayLanguageOverrides,
  }) {
    return LyricsLanguagePreferencesSnapshot(
      defaultDisplayLanguage: clearDefaultDisplayLanguage
          ? null
          : (defaultDisplayLanguage ?? this.defaultDisplayLanguage),
      trackDisplayLanguageOverrides:
          trackDisplayLanguageOverrides ?? this.trackDisplayLanguageOverrides,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'schemaVersion': 1,
    if (defaultDisplayLanguage != null &&
        defaultDisplayLanguage!.trim().isNotEmpty)
      'defaultDisplayLanguage': defaultDisplayLanguage!.trim(),
    'trackDisplayLanguageOverrides': trackDisplayLanguageOverrides,
  };

  factory LyricsLanguagePreferencesSnapshot.fromMap(Map<String, dynamic> map) {
    final rawDefault = map['defaultDisplayLanguage'] as String?;
    final validDefault = MusicLanguage.tryFromCode(rawDefault)?.code;
    final rawOverrides = map['trackDisplayLanguageOverrides'];
    final overrides = <String, String>{};
    if (rawOverrides is Map) {
      for (final entry in rawOverrides.entries) {
        final trackId = entry.key.toString().trim();
        final lang = MusicLanguage.tryFromCode(entry.value?.toString())?.code;
        if (trackId.isNotEmpty && lang != null) {
          overrides[trackId] = lang;
        }
      }
    }
    return LyricsLanguagePreferencesSnapshot(
      defaultDisplayLanguage: validDefault,
      trackDisplayLanguageOverrides: Map<String, String>.unmodifiable(overrides),
    );
  }
}

/// On-device persistence service for user lyrics display-language preferences.
class LyricsLanguagePreferencesService {
  LyricsLanguagePreferencesService({
    LocalMusicPlatformGateway? gateway,
    String? explicitStorageFilePath,
  }) : _gateway = gateway,
       _explicitStorageFilePath = explicitStorageFilePath;

  static const String _fileName = 'cadence_lyrics_language_prefs.json';

  final LocalMusicPlatformGateway? _gateway;
  final String? _explicitStorageFilePath;
  String? _cachedFilePath;
  Future<void> _writeChain = Future<void>.value();

  bool get _isHeadlessTestWithoutExplicitPath =>
      _explicitStorageFilePath == null &&
      Platform.environment.containsKey('FLUTTER_TEST');

  Future<LyricsLanguagePreferencesSnapshot> load() async {
    if (_isHeadlessTestWithoutExplicitPath || kIsWeb) {
      return const LyricsLanguagePreferencesSnapshot();
    }
    final file = await _resolveStorageFile();
    if (file == null) return const LyricsLanguagePreferencesSnapshot();
    try {
      if (!await file.exists()) {
        return const LyricsLanguagePreferencesSnapshot();
      }
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) {
        return const LyricsLanguagePreferencesSnapshot();
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const LyricsLanguagePreferencesSnapshot();
      }
      return LyricsLanguagePreferencesSnapshot.fromMap(decoded);
    } catch (e) {
      AppLogger.warning(
        'Failed to load lyrics language preferences: ${e.runtimeType}',
        tag: 'LyricsLanguagePrefs',
      );
      return const LyricsLanguagePreferencesSnapshot();
    }
  }

  Future<void> save(LyricsLanguagePreferencesSnapshot snapshot) {
    if (_isHeadlessTestWithoutExplicitPath || kIsWeb) {
      return Future<void>.value();
    }
    _writeChain = _writeChain.then((_) async {
      final file = await _resolveStorageFile();
      if (file == null) return;
      try {
        await file.parent.create(recursive: true);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(jsonEncode(snapshot.toMap()), flush: true);
        if (await file.exists()) {
          await file.delete();
        }
        await tmp.rename(file.path);
      } catch (e) {
        AppLogger.warning(
          'Failed to save lyrics language preferences: ${e.runtimeType}',
          tag: 'LyricsLanguagePrefs',
        );
      }
    });
    return _writeChain;
  }

  Future<File?> _resolveStorageFile() async {
    if (_cachedFilePath != null) return File(_cachedFilePath!);
    final explicit = _explicitStorageFilePath?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      _cachedFilePath = explicit;
      return File(explicit);
    }
    try {
      final gw = _gateway ?? LocalMusicPlatformChannel();
      final dir = await gw.getStorageDirectory();
      if (dir != null && dir.trim().isNotEmpty) {
        _cachedFilePath = '${dir.trim()}${Platform.pathSeparator}$_fileName';
        return File(_cachedFilePath!);
      }
    } catch (_) {
      // Fall back to system temp directory on desktop/unsupported targets.
    }
    _cachedFilePath =
        '${Directory.systemTemp.path}${Platform.pathSeparator}$_fileName';
    return File(_cachedFilePath!);
  }
}
