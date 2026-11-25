import 'package:cloud_firestore/cloud_firestore.dart';

/// Provides a clean wrapper around Cloud Firestore operations.
class FirestoreService {
  const FirestoreService({this.firestore});

  final FirebaseFirestore? firestore;

  FirebaseFirestore get instance => firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> collection(String path) {
    return instance.collection(path);
  }

  DocumentReference<Map<String, dynamic>> doc(String path) {
    return instance.doc(path);
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> getDocument(
    String collectionPath,
    String documentId,
  ) {
    return collection(collectionPath).doc(documentId).get();
  }

  Future<void> setDocument(
    String collectionPath,
    String documentId,
    Map<String, dynamic> data, {
    bool merge = true,
  }) {
    return collection(collectionPath)
        .doc(documentId)
        .set(data, SetOptions(merge: merge));
  }

  Future<void> deleteDocument(String collectionPath, String documentId) {
    return collection(collectionPath).doc(documentId).delete();
  }
}
