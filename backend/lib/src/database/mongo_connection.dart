import 'package:mongo_dart/mongo_dart.dart';

import '../config/app_config.dart';

/// Manages the MongoDB [Db] connection lifecycle for the Cadence AI backend.
class MongoConnection {
  MongoConnection({required this.connectionUri});

  factory MongoConnection.fromConfig(AppConfig config) {
    return MongoConnection(connectionUri: config.resolvedMongoUri);
  }

  final String connectionUri;
  Db? _db;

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

  /// Opens the MongoDB connection if not already connected.
  Future<void> connect() async {
    if (isConnected) return;
    final instance = await Db.create(connectionUri);
    await instance.open();
    _db = instance;
  }

  /// Closes the active MongoDB connection gracefully.
  Future<void> close() async {
    final current = _db;
    if (current != null && current.isConnected) {
      await current.close();
    }
    _db = null;
  }

  /// Returns a [DbCollection] handle for [collectionName].
  DbCollection collection(String collectionName) =>
      db.collection(collectionName);
}
