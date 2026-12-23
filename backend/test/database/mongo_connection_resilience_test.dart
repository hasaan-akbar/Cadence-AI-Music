import 'dart:async';

import 'package:cadence_ai_backend/backend.dart';
import 'package:mongo_dart/mongo_dart.dart';
import 'package:test/test.dart';

class _FakeDbCollection implements DbCollection {
  _FakeDbCollection(this.collectionName);

  @override
  final String collectionName;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDb implements Db {
  _FakeDb({this._connected = true});

  bool _connected;
  int collectionCalls = 0;

  void simulateDisconnect() {
    _connected = false;
  }

  @override
  bool get isConnected => _connected;

  @override
  DbCollection collection(String collectionName) {
    collectionCalls++;
    return _FakeDbCollection(collectionName);
  }

  @override
  Future<void> close() async {
    _connected = false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('TD-06: MongoConnection.getCollection() Degraded-Startup & Reconnect Resilience', () {
    test('succeeds on initial connection and reuses active connection without reconnecting', () async {
      var connectAttempts = 0;
      final fakeDb = _FakeDb(connected: true);

      final connection = MongoConnection(
        connectionUri: 'mongodb+srv://secretUser:secretPass@cluster.example.net/cadence_music',
        dbConnector: (_) async {
          connectAttempts++;
          return fakeDb;
        },
      );

      await connection.connect();
      expect(connection.isConnected, isTrue);
      expect(connectAttempts, 1);

      final col1 = await connection.getCollection(DatabaseCollections.userLyrics);
      final col2 = await connection.getCollection(DatabaseCollections.users);
      expect(col1.collectionName, DatabaseCollections.userLyrics);
      expect(col2.collectionName, DatabaseCollections.users);
      expect(connectAttempts, 1); // Already connected -> zero redundant reconnects
    });

    test('recovers automatically when initially disconnected (degraded startup)', () async {
      var connectAttempts = 0;
      final fakeDb = _FakeDb(connected: true);

      final connection = MongoConnection(
        connectionUri: 'mongodb://127.0.0.1:27017/cadence_music',
        dbConnector: (_) async {
          connectAttempts++;
          return fakeDb;
        },
      );

      expect(connection.isConnected, isFalse);
      final col = await connection.getCollection(DatabaseCollections.userLyrics);
      expect(connection.isConnected, isTrue);
      expect(col.collectionName, DatabaseCollections.userLyrics);
      expect(connectAttempts, 1);
    });

    test('recovers after a temporary connection outage once cooldown elapses', () async {
      var shouldFail = true;
      var connectAttempts = 0;
      _FakeDb? currentDb;

      final connection = MongoConnection(
        connectionUri: 'mongodb+srv://secretUser:secretPass@cluster.example.net/cadence_music',
        defaultRetryCooldown: Duration.zero,
        dbConnector: (_) async {
          connectAttempts++;
          if (shouldFail) {
            throw StateError('Simulated Atlas outage');
          }
          currentDb = _FakeDb(connected: true);
          return currentDb!;
        },
      );

      // 1. Outage returns controlled 503 ServiceUnavailableException without leaking URI
      await expectLater(
        () => connection.getCollection(DatabaseCollections.userLyrics),
        throwsA(
          isA<ServiceUnavailableException>()
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e.code, 'code', 'database_unavailable')
              .having(
                (e) => e.message,
                'no credentials leaked',
                isNot(contains('secretPass')),
              ),
        ),
      );
      expect(connectAttempts, 1);

      // 2. Atlas recovers -> next getCollection() reconnects seamlessly
      shouldFail = false;
      final col = await connection.getCollection(DatabaseCollections.userLyrics);
      expect(col.collectionName, DatabaseCollections.userLyrics);
      expect(connection.isConnected, isTrue);
      expect(connectAttempts, 2);

      // 3. Subsequent disconnect triggers another clean reconnect
      currentDb!.simulateDisconnect();
      expect(connection.isConnected, isFalse);
      final colAfterDrop = await connection.getCollection(DatabaseCollections.tracks);
      expect(colAfterDrop.collectionName, DatabaseCollections.tracks);
      expect(connection.isConnected, isTrue);
      expect(connectAttempts, 3);
    });

    test('coalesces concurrent getCollection calls into a single-flight reconnect', () async {
      var connectAttempts = 0;
      final completer = Completer<Db>();

      final connection = MongoConnection(
        connectionUri: 'mongodb://127.0.0.1:27017/cadence_music',
        dbConnector: (_) {
          connectAttempts++;
          return completer.future;
        },
      );

      final futures = <Future<DbCollection>>[
        connection.getCollection(DatabaseCollections.userLyrics),
        connection.getCollection(DatabaseCollections.users),
        connection.getCollection(DatabaseCollections.playlists),
      ];

      await Future<void>.delayed(Duration.zero);
      expect(connectAttempts, 1); // Single-flight! No duplicate connect attempts

      completer.complete(_FakeDb(connected: true));
      final results = await Future.wait(futures);
      expect(results.map((c) => c.collectionName), <String>[
        DatabaseCollections.userLyrics,
        DatabaseCollections.users,
        DatabaseCollections.playlists,
      ]);
      expect(connectAttempts, 1);
    });

    test('respects retryCooldown to avoid hammering unavailable MongoDB', () async {
      var connectAttempts = 0;
      final connection = MongoConnection(
        connectionUri: 'mongodb://127.0.0.1:27017/cadence_music',
        defaultRetryCooldown: const Duration(seconds: 30),
        dbConnector: (_) async {
          connectAttempts++;
          throw StateError('Atlas unreachable');
        },
      );

      await expectLater(
        () => connection.getCollection(DatabaseCollections.userLyrics),
        throwsA(isA<ServiceUnavailableException>()),
      );
      await expectLater(
        () => connection.getCollection(DatabaseCollections.userLyrics),
        throwsA(isA<ServiceUnavailableException>()),
      );
      // Second call within cooldown short-circuits cleanly
      expect(connectAttempts, 1);
    });
  });
}
