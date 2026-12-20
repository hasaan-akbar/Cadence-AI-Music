import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../../../core/utils/logger.dart';
import '../models/user_model.dart';

/// Tracks whether the device represents a fresh install, a previously signed-in
/// user who explicitly logged out, or an active persisted session.
enum AuthLifecycleState {
  newUser('new_user'),
  authenticated('authenticated'),
  loggedOut('logged_out');

  const AuthLifecycleState(this.code);
  final String code;

  static AuthLifecycleState fromCode(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'authenticated' => AuthLifecycleState.authenticated,
      'logged_out' => AuthLifecycleState.loggedOut,
      _ => AuthLifecycleState.newUser,
    };
  }
}

/// Encrypted session bundle persisted on-device when the user signs in or
/// registers with persistence enabled (`rememberMe: true`).
class PersistedAuthSession {
  const PersistedAuthSession({
    required this.accessToken,
    required this.refreshToken,
    this.sessionId = '',
    this.expiresAt,
    this.user,
  });

  final String accessToken;
  final String refreshToken;
  final String sessionId;
  final DateTime? expiresAt;
  final UserModel? user;

  bool get hasTokens => accessToken.isNotEmpty || refreshToken.isNotEmpty;

  bool isExpiredAt(DateTime now) =>
      expiresAt != null && !expiresAt!.isAfter(now.toUtc());

  PersistedAuthSession copyWith({
    String? accessToken,
    String? refreshToken,
    String? sessionId,
    DateTime? expiresAt,
    UserModel? user,
  }) {
    return PersistedAuthSession(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      sessionId: sessionId ?? this.sessionId,
      expiresAt: expiresAt ?? this.expiresAt,
      user: user ?? this.user,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'sessionId': sessionId,
    'expiresAt': expiresAt?.toUtc().toIso8601String(),
    'user': user?.toMap(),
  };

  factory PersistedAuthSession.fromMap(Map<String, dynamic> map) {
    final rawUser = map['user'];
    final rawExpires = map['expiresAt'];
    return PersistedAuthSession(
      accessToken: (map['accessToken'] as String? ?? '').trim(),
      refreshToken: (map['refreshToken'] as String? ?? '').trim(),
      sessionId: (map['sessionId'] as String? ?? '').trim(),
      expiresAt: rawExpires is String
          ? DateTime.tryParse(rawExpires)?.toUtc()
          : null,
      user: rawUser is Map<dynamic, dynamic>
          ? UserModel.fromMap(Map<String, dynamic>.from(rawUser))
          : null,
    );
  }
}

/// Low-level encrypted key-value storage contract (backed by Android Keystore
/// AES-256-GCM in production and in-memory maps in unit tests).
abstract class SecureStorageGateway {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Production [SecureStorageGateway] invoking `SecureStorageChannelHandler`
/// over `MethodChannel('com.cadence_ai/secure_storage')`.
class MethodChannelSecureStorageGateway implements SecureStorageGateway {
  MethodChannelSecureStorageGateway({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName);

  static const String _channelName = 'com.cadence_ai/secure_storage';

  final MethodChannel _channel;
  final Map<String, String> _fallbackMemory = <String, String>{};
  bool _channelUnavailable = false;

  bool get _shouldUseNativeChannel {
    if (_channelUnavailable || kIsWeb) return false;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    return Platform.isAndroid;
  }

  @override
  Future<String?> read(String key) async {
    if (!_shouldUseNativeChannel) return _fallbackMemory[key];
    try {
      return await _channel.invokeMethod<String>('read', <String, Object>{
        'key': key,
      });
    } on MissingPluginException {
      _channelUnavailable = true;
      return _fallbackMemory[key];
    } on PlatformException catch (e) {
      AppLogger.warning(
        'Secure storage read failed for key=$key: ${e.code}',
        tag: 'SecureAuthStorage',
      );
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    if (!_shouldUseNativeChannel) {
      _fallbackMemory[key] = value;
      return;
    }
    try {
      await _channel.invokeMethod<bool>('write', <String, Object>{
        'key': key,
        'value': value,
      });
    } on MissingPluginException {
      _channelUnavailable = true;
      _fallbackMemory[key] = value;
    } on PlatformException catch (e) {
      AppLogger.warning(
        'Secure storage write failed for key=$key: ${e.code}',
        tag: 'SecureAuthStorage',
      );
    }
  }

  @override
  Future<void> delete(String key) async {
    _fallbackMemory.remove(key);
    if (!_shouldUseNativeChannel) return;
    try {
      await _channel.invokeMethod<bool>('delete', <String, Object>{
        'key': key,
      });
    } on MissingPluginException {
      _channelUnavailable = true;
    } on PlatformException catch (e) {
      AppLogger.warning(
        'Secure storage delete failed for key=$key: ${e.code}',
        tag: 'SecureAuthStorage',
      );
    }
  }
}

/// High-level encrypted persistence service for Cadence AI auth sessions and
/// onboarding/logout lifecycle state.
class SecureAuthStorageService {
  SecureAuthStorageService({SecureStorageGateway? gateway})
    : _gateway = gateway ?? MethodChannelSecureStorageGateway();

  static const String _sessionKey = 'cadence_auth_session_v1';
  static const String _lifecycleKey = 'cadence_auth_lifecycle_v1';

  final SecureStorageGateway _gateway;

  /// Reads the encrypted persisted session from device storage, or `null` when
  /// absent or corrupted.
  Future<PersistedAuthSession?> readSession() async {
    final raw = await _gateway.read(_sessionKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<dynamic, dynamic>) {
        await _gateway.delete(_sessionKey);
        return null;
      }
      final session = PersistedAuthSession.fromMap(
        Map<String, dynamic>.from(decoded),
      );
      if (!session.hasTokens) {
        await _gateway.delete(_sessionKey);
        return null;
      }
      return session;
    } catch (_) {
      await _gateway.delete(_sessionKey);
      return null;
    }
  }

  /// Encrypts and persists [session] on device and marks lifecycle state as
  /// [AuthLifecycleState.authenticated].
  Future<void> saveSession(PersistedAuthSession session) async {
    await _gateway.write(_sessionKey, jsonEncode(session.toMap()));
    await _gateway.write(_lifecycleKey, AuthLifecycleState.authenticated.code);
  }

  /// Updates the cached [UserModel] inside an existing persisted session (e.g.
  /// after onboarding completion or profile edit) without touching tokens.
  Future<void> updateCachedUser(UserModel user) async {
    final existing = await readSession();
    if (existing == null) return;
    await saveSession(existing.copyWith(user: user));
  }

  /// Securely removes all stored session tokens. When [markLoggedOut] is true,
  /// remembers that this user explicitly signed out so the next launch opens
  /// Sign In directly instead of the first-time Welcome flow.
  Future<void> clearSession({bool markLoggedOut = false}) async {
    await _gateway.delete(_sessionKey);
    if (markLoggedOut) {
      await _gateway.write(_lifecycleKey, AuthLifecycleState.loggedOut.code);
    }
  }

  /// Reads whether this installation is a new user, previously authenticated,
  /// or explicitly logged out.
  Future<AuthLifecycleState> readLifecycleState() async {
    final raw = await _gateway.read(_lifecycleKey);
    return AuthLifecycleState.fromCode(raw);
  }
}
