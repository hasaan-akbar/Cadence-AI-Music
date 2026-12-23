import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mongo_dart/mongo_dart.dart';

import '../config/app_config.dart';
import '../shared/exceptions/api_exception.dart';

/// Manages the MongoDB [Db] connection lifecycle for the Cadence AI backend.
///
/// Includes a standards-compliant DNS-over-HTTPS SRV/TXT fallback for
/// `mongodb+srv://` URIs when `mongo_dart`'s built-in `basic_utils` lookup
/// (`https://dns.google.com/resolve`) fails TLS handshakes on some networks.
class MongoConnection {
  MongoConnection({
    required this.connectionUri,
    this._dbConnector,
    this._defaultRetryCooldown = const Duration(seconds: 5),
  });

  factory MongoConnection.fromConfig(AppConfig config) {
    return MongoConnection(connectionUri: config.resolvedMongoUri);
  }

  final String connectionUri;
  final Future<Db> Function(String uri)? _dbConnector;
  final Duration _defaultRetryCooldown;
  Db? _db;
  Future<void>? _connecting;
  DateTime? _lastReconnectFailureAt;

  bool get isConnected => _db?.isConnected ?? false;

  Db get db {
    final current = _db;
    if (current == null || !current.isConnected) {
      throw StateError(
        'MongoConnection is not open. Call connect() before accessing db.',
      );
    }
    return current;
  }

  /// Ensures the MongoDB connection is open, attempting a single-flight
  /// reconnect when disconnected (subject to [retryCooldown] after a failure).
  ///
  /// Returns `true` if connected, or `false` if MongoDB remains unreachable.
  Future<bool> ensureConnected({
    Duration retryCooldown = const Duration(seconds: 5),
  }) async {
    if (isConnected) return true;
    final lastFail = _lastReconnectFailureAt;
    if (lastFail != null &&
        DateTime.now().toUtc().difference(lastFail) < retryCooldown) {
      return false;
    }
    try {
      await connect();
      _lastReconnectFailureAt = null;
      return isConnected;
    } catch (_) {
      _lastReconnectFailureAt = DateTime.now().toUtc();
      return false;
    }
  }

  /// Opens the MongoDB connection if not already connected.
  Future<void> connect() async {
    if (isConnected) return;
    if (_connecting != null) {
      return _connecting!;
    }
    final future = _connectInternal();
    _connecting = future;
    try {
      await future;
    } finally {
      if (identical(_connecting, future)) {
        _connecting = null;
      }
    }
  }

  Future<void> _connectInternal() async {
    final customConnector = _dbConnector;
    if (customConnector != null) {
      final instance = await customConnector(connectionUri);
      _db = instance;
      return;
    }
    final Db instance;
    if (connectionUri.startsWith('mongodb+srv://')) {
      instance = await _createSrvDb(connectionUri);
    } else {
      instance = await Db.create(connectionUri);
    }
    await instance.open();
    _db = instance;
  }

  Future<Db> _createSrvDb(String srvUriString) async {
    try {
      return await Db.create(srvUriString);
    } on Object catch (primaryError) {
      // `mongo_dart` 0.10.x resolves `mongodb+srv://` via `basic_utils`
      // targeting `https://dns.google.com/resolve`, which can terminate during
      // TLS handshake on certain networks. Fall back to modern DoH resolvers
      // (`dns.google`, `cloudflare-dns.com`) using dart:io HttpClient.
      final seedUris = await _resolveSrvSeedlistFallback(
        Uri.parse(srvUriString),
      );
      if (seedUris.isEmpty) {
        Error.throwWithStackTrace(primaryError, StackTrace.current);
      }
      return Db.pool(seedUris);
    }
  }

  static Future<List<String>> _resolveSrvSeedlistFallback(Uri srvUri) async {
    if (srvUri.host.isEmpty || srvUri.host.contains(',')) {
      return const <String>[];
    }

    final srvRecords = await _queryDohRecords(
      '_mongodb._tcp.${srvUri.host}',
      'SRV',
    );
    if (srvRecords.isEmpty) {
      return const <String>[];
    }

    final txtRecords = await _queryDohRecords(srvUri.host, 'TXT');
    final txtParamsString = txtRecords.isEmpty
        ? ''
        : txtRecords.first.replaceAll('"', '').trim();

    final txtParams = txtParamsString.isEmpty
        ? const <String, String>{}
        : Uri.parse('mongodb://placeholder.local/?$txtParamsString')
              .queryParameters;

    final mergedParams = <String, String>{
      ...txtParams,
      ...srvUri.queryParameters,
    };
    if (!mergedParams.containsKey('tls') && !mergedParams.containsKey('ssl')) {
      mergedParams['tls'] = 'true';
    }

    final userPrefix = srvUri.userInfo.isEmpty ? '' : '${srvUri.userInfo}@';
    final path = srvUri.path.isEmpty ? '/' : srvUri.path;
    final query = Uri(queryParameters: mergedParams).query;
    final suffix = query.isEmpty ? path : '$path?$query';

    final expectedDomain = _parentDomain(srvUri.host);
    final seedUris = <String>[];

    for (final data in srvRecords) {
      final parts = data.trim().split(RegExp(r'\s+'));
      if (parts.length < 4) continue;
      final port = int.tryParse(parts[parts.length - 2]);
      var targetHost = parts.last;
      if (targetHost.endsWith('.')) {
        targetHost = targetHost.substring(0, targetHost.length - 1);
      }
      if (port == null || targetHost.isEmpty) continue;
      if (expectedDomain.isNotEmpty &&
          !targetHost.toLowerCase().endsWith('.$expectedDomain')) {
        throw MongoDartError(
          'SRV target "$targetHost" does not match parent domain '
          '"$expectedDomain".',
        );
      }
      seedUris.add('mongodb://$userPrefix$targetHost:$port$suffix');
    }

    return seedUris;
  }

  static String _parentDomain(String host) {
    final labels = host.toLowerCase().split('.');
    if (labels.length < 3) return '';
    return labels.sublist(1).join('.');
  }

  static Future<List<String>> _queryDohRecords(
    String name,
    String recordType,
  ) async {
    const endpoints = <String>[
      'https://dns.google/resolve',
      'https://cloudflare-dns.com/dns-query',
    ];

    for (final endpoint in endpoints) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 6);
      try {
        final uri = Uri.parse(endpoint).replace(
          queryParameters: <String, String>{'name': name, 'type': recordType},
        );
        final request = await client.getUrl(uri);
        request.headers.set(HttpHeaders.acceptHeader, 'application/dns-json');
        final response = await request.close().timeout(
          const Duration(seconds: 6),
        );
        if (response.statusCode != HttpStatus.ok) {
          continue;
        }
        final body = await response.transform(utf8.decoder).join();
        final decoded = jsonDecode(body);
        if (decoded is! Map<String, dynamic>) continue;
        final answers = decoded['Answer'];
        if (answers is! List) continue;

        final results = <String>[];
        for (final entry in answers) {
          if (entry is Map && entry['data'] is String) {
            final value = (entry['data'] as String).trim();
            if (value.isNotEmpty) {
              results.add(value);
            }
          }
        }
        if (results.isNotEmpty) {
          return results;
        }
      } catch (_) {
        // Try next DoH provider.
      } finally {
        client.close(force: true);
      }
    }

    return const <String>[];
  }

  /// Closes the active MongoDB connection gracefully.
  Future<void> close() async {
    final current = _db;
    if (current != null && current.isConnected) {
      await current.close();
    }
    _db = null;
  }

  /// Ensures the MongoDB connection is active (performing a single-flight
  /// reconnect via [ensureConnected] if disconnected) and returns a fresh
  /// [DbCollection] handle for [collectionName].
  ///
  /// Throws a controlled [ServiceUnavailableException] without leaking
  /// connection URIs or credentials if MongoDB remains unreachable.
  Future<DbCollection> getCollection(
    String collectionName, {
    Duration? retryCooldown,
  }) async {
    final connected = await ensureConnected(
      retryCooldown: retryCooldown ?? _defaultRetryCooldown,
    );
    if (!connected || !isConnected) {
      throw const ServiceUnavailableException(
        'Database service is temporarily unavailable.',
        'database_unavailable',
      );
    }
    return db.collection(collectionName);
  }

  /// Returns a [DbCollection] handle for [collectionName].
  ///
  /// Prefer [getCollection] for degraded-startup and reconnect resilience.
  DbCollection collection(String collectionName) =>
      db.collection(collectionName);
}
