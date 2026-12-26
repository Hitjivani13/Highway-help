import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as image;

class RequestPhotoException implements Exception {
  const RequestPhotoException(this.message);

  final String message;
}

abstract interface class RequestPhotoUploader {
  Future<String> upload({
    required String requestId,
    required String customerId,
    required Uint8List bytes,
  });
}

Uint8List compressRequestPhoto(Uint8List bytes) {
  final decoded = image.decodeImage(bytes);
  if (decoded == null) {
    throw const RequestPhotoException('The selected photo could not be read.');
  }
  var resized = decoded.width > 1280
      ? image.copyResize(decoded, width: 1280)
      : decoded;
  for (final quality in [72, 60, 48, 36]) {
    final compressed = Uint8List.fromList(
      image.encodeJpg(resized, quality: quality),
    );
    if (compressed.length <= 1024 * 1024) return compressed;
    resized = image.copyResize(resized, width: (resized.width * 0.75).round());
  }
  throw const RequestPhotoException(
    'This photo is too large to upload. Choose a smaller photo.',
  );
}

class FirebaseRequestPhotoUploader implements RequestPhotoUploader {
  FirebaseRequestPhotoUploader({FirebaseAuth? auth, FirebaseStorage? storage})
    : _auth = auth ?? FirebaseAuth.instance,
      _storage = storage ?? FirebaseStorage.instance;

  final FirebaseAuth _auth;
  final FirebaseStorage _storage;

  @override
  Future<String> upload({
    required String requestId,
    required String customerId,
    required Uint8List bytes,
  }) async {
    if (_auth.currentUser?.uid != customerId) {
      throw const RequestPhotoException('Sign in to upload a request photo.');
    }

    final compressed = compressRequestPhoto(bytes);
    final storagePath = 'request-photos/$requestId/photo.jpg';
    try {
      await _storage
          .ref(storagePath)
          .putData(compressed, SettableMetadata(contentType: 'image/jpeg'))
          .timeout(const Duration(seconds: 20));
      return storagePath;
    } on FirebaseException catch (error) {
      throw RequestPhotoException(error.message ?? 'Photo upload failed.');
    } on PlatformException catch (error) {
      throw RequestPhotoException(error.message ?? 'Photo upload failed.');
    } on TimeoutException {
      throw const RequestPhotoException(
        'Photo upload timed out. Your help request is still sent.',
      );
    }
  }
}
