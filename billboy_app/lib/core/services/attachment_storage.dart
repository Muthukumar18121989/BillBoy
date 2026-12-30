import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:path/path.dart' as path;
import 'package:uuid/uuid.dart';

/// Stores bill photos at `bills/{userId}/{billId}/`, which storage.rules
/// limits to their owner.
class AttachmentStorage {
  final FirebaseStorage _storage;

  AttachmentStorage(this._storage) {
    // The default is 10 minutes, during which the user sees only a spinner.
    _storage.setMaxUploadRetryTime(const Duration(seconds: 30));
    _storage.setMaxOperationRetryTime(const Duration(seconds: 15));
  }

  /// Uploads a photo and returns its download URL.
  Future<String> upload({
    required String filePath,
    required String userId,
    required String billId,
  }) async {
    final extension = path.extension(filePath).toLowerCase();
    final ref = _storage.ref(
      'bills/$userId/$billId/${const Uuid().v4()}$extension',
    );
    await ref.putFile(
      File(filePath),
      // storage.rules accepts images only, and Android does not detect the type.
      SettableMetadata(contentType: _contentType(extension)),
    );
    return ref.getDownloadURL();
  }

  /// Deletes [urls]. A file that is already gone is not an error.
  Future<void> deleteAll(Iterable<String> urls) async {
    for (final url in urls) {
      try {
        await _storage.refFromURL(url).delete();
      } on FirebaseException catch (e) {
        if (e.code != 'object-not-found') rethrow;
      }
    }
  }

  static String _contentType(String extension) => switch (extension) {
        '.png' => 'image/png',
        '.webp' => 'image/webp',
        '.gif' => 'image/gif',
        '.heic' => 'image/heic',
        _ => 'image/jpeg',
      };
}
