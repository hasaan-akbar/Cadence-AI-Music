import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../../../config/security_config.dart';

/// Hashes and verifies passwords using RFC 9106 Argon2id with random salts
/// encoded in standard PHC string format.
class PasswordHashService {
  PasswordHashService(this._securityConfig, {Random? random})
    : _random = random ?? Random.secure();

  final SecurityConfig _securityConfig;
  final Random _random;

  static const int _saltLengthBytes = 16;

  /// Generates an Argon2id PHC hash string for [password].
  Future<String> hashPassword(String password) async {
    final salt = List<int>.generate(
      _saltLengthBytes,
      (_) => _random.nextInt(256),
      growable: false,
    );
    final algorithm = Argon2id(
      memory: _securityConfig.argon2MemoryKiB,
      iterations: _securityConfig.argon2Iterations,
      parallelism: _securityConfig.argon2Parallelism,
      hashLength: _securityConfig.argon2HashLength,
    );

    final secretKey = await algorithm.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    final hashBytes = await secretKey.extractBytes();

    final saltB64 = base64Encode(salt);
    final hashB64 = base64Encode(hashBytes);
    return '\$argon2id\$v=19\$m=${_securityConfig.argon2MemoryKiB},'
        't=${_securityConfig.argon2Iterations},'
        'p=${_securityConfig.argon2Parallelism}\$$saltB64\$$hashB64';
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

    final algorithm = Argon2id(
      memory: memory,
      iterations: iterations,
      parallelism: parallelism,
      hashLength: expectedHash.length,
    );
    final derivedKey = await algorithm.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    final actualHash = await derivedKey.extractBytes();
    return _constantTimeEquals(actualHash, expectedHash);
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
