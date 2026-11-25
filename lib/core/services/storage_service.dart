import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';

/// Provides access to Firebase Cloud Storage for audio and image assets.
class StorageService {
  const StorageService({this.storage});

  final FirebaseStorage? storage;

  FirebaseStorage get instance => storage ?? FirebaseStorage.instance;

  Reference ref(String path) => instance.ref(path);

  Future<String> getDownloadUrl(String path) {
    return ref(path).getDownloadURL();
  }

  UploadTask uploadBytes(
    String path,
    Uint8List data, {
    SettableMetadata? metadata,
  }) {
    return ref(path).putData(data, metadata);
  }

  Future<void> deleteFile(String path) {
    return ref(path).delete();
  }
}
