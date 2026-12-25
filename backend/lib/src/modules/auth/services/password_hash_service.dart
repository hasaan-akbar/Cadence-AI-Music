import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../../../config/security_config.dart';

/// Hashes and verifies passwords using RFC 9106 Argon2id with random salts
/// encoded in standard PHC string format.
///
/// Offloads CPU- and memory-intensive Argon2id derivation to worker isolates
/// behind a bounded concurrency semaphore so the main Dart Shelf HTTP event
/// loop remains responsive without risking parallel memory exhaustion.
class PasswordHashService {
  PasswordHashService(
    this._securityConfig, {
    Random? random,
    int maxConcurrentIsolates = 2,
  }) : _random = random ?? Random.secure(),
       _maxConcurrentIsolates =
           maxConcurrentIsolates < 1 ? 1 : maxConcurrentIsolates;

  final SecurityConfig _securityConfig;
  final Random _random;
  final int _maxConcurrentIsolates;

  int _activeIsolates = 0;
  final Queue<Completer<void>> _waitQueue = Queue<Completer<void>>();

  static const int _saltLengthBytes = 16;

  Future<T> _runBounded<T>(Future<T> Function() action) async {
    if (_activeIsolates >= _maxConcurrentIsolates) {
      final gate = Completer<void>();
      _waitQueue.addLast(gate);
      await gate.future;
    }
    _activeIsolates++;
    try {
      return await action();
    } finally {
      _activeIsolates--;
      if (_waitQueue.isNotEmpty) {
        _waitQueue.removeFirst().complete();
      }
    }
  }

  /// Generates an Argon2id PHC hash string for [password].
  Future<String> hashPassword(String password) async {
    final salt = List<int>.generate(
      _saltLengthBytes,
      (_) => _random.nextInt(256),
      growable: false,
    );
    final memory = _securityConfig.argon2MemoryKiB;
    final iterations = _securityConfig.argon2Iterations;
    final parallelism = _securityConfig.argon2Parallelism;
    final hashLength = _securityConfig.argon2HashLength;
    final passwordBytes = utf8.encode(password);

    final hashBytes = await _runBounded(
      () => _runDeriveInIsolate(
        passwordBytes: passwordBytes,
        salt: salt,
        memory: memory,
        iterations: iterations,
        parallelism: parallelism,
        hashLength: hashLength,
      ),
    );

    final saltB64 = base64Encode(salt);
    final hashB64 = base64Encode(hashBytes);
    return '\$argon2id\$v=19\$m=$memory,'
        't=$iterations,'
        'p=$parallelism\$$saltB64\$$hashB64';
  }

  /// Verifies [password] against a PHC-encoded Argon2id [encodedHash] using
  /// constant-time byte comparison.
  Future<bool> verifyPassword({
    required String password,
    required String encodedHash,
  }) async {
    final parts = encodedHash.split('\$');
    // Expected: ['', 'argon2id', 'v=19', 'm=...,t=...,p=...', saltB64, hashB64]
    if (parts.length != 6 || parts[1] != 'argon2id') {
      return false;
    }

    final params = <String, int>{};
    for (final entry in parts[3].split(',')) {
      final kv = entry.split('=');
      if (kv.length != 2) return false;
      final parsed = int.tryParse(kv[1]);
      if (parsed == null || parsed <= 0) return false;
      params[kv[0]] = parsed;
    }

    final memory = params['m'];
    final iterations = params['t'];
    final parallelism = params['p'];
    if (memory == null || iterations == null || parallelism == null) {
      return false;
    }

    final List<int> salt;
    final List<int> expectedHash;
    try {
      salt = base64Decode(parts[4]);
      expectedHash = base64Decode(parts[5]);
    } on FormatException {
      return false;
    }

    if (salt.isEmpty || expectedHash.isEmpty) {
      return false;
    }

    final passwordBytes = utf8.encode(password);
    final hashLength = expectedHash.length;
    final actualHash = await _runBounded(
      () => _runDeriveInIsolate(
        passwordBytes: passwordBytes,
        salt: salt,
        memory: memory,
        iterations: iterations,
        parallelism: parallelism,
        hashLength: hashLength,
      ),
    );
    return _constantTimeEquals(actualHash, expectedHash);
  }

  static Future<List<int>> _runDeriveInIsolate({
    required List<int> passwordBytes,
    required List<int> salt,
    required int memory,
    required int iterations,
    required int parallelism,
    required int hashLength,
  }) {
    return Isolate.run<List<int>>(
      () => _deriveArgon2idBytes(
        passwordBytes: passwordBytes,
        salt: salt,
        memory: memory,
        iterations: iterations,
        parallelism: parallelism,
        hashLength: hashLength,
      ),
    );
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

Future<List<int>> _deriveArgon2idBytes({
  required List<int> passwordBytes,
  required List<int> salt,
  required int memory,
  required int iterations,
  required int parallelism,
  required int hashLength,
}) async {
  final algorithm = Argon2id(
    memory: memory,
    iterations: iterations,
    parallelism: parallelism,
    hashLength: hashLength,
  );
  final derivedKey = await algorithm.deriveKey(
    secretKey: SecretKey(passwordBytes),
    nonce: salt,
  );
  return derivedKey.extractBytes();
}
