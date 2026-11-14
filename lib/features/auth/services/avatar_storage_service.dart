import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

/// Encapsulates Firebase Storage upload, cleanup, and Firestore synchronization for user avatars.
class AvatarStorageService {
  const AvatarStorageService._();

  static bool isFirebaseStorageAvatarUrl(String? url) {
    if (url == null || url.trim().isEmpty) return false;
    final trimmed = url.trim();
    return trimmed.startsWith('https://firebasestorage.googleapis.com/') ||
        trimmed.startsWith('gs://') ||
        trimmed.contains('.firebasestorage.app/');
  }

  static Future<String> uploadAvatarWithFallback({
    required String userId,
    required Uint8List bytes,
  }) async {
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final storageRef = FirebaseStorage.instance
          .ref()
          .child('avatars/$userId/avatar_$timestamp.jpg');
      await storageRef.putData(
        bytes,
        SettableMetadata(
          contentType: 'image/jpeg',
          cacheControl: 'public,max-age=86400',
        ),
      );
      return await storageRef.getDownloadURL();
    } catch (storageError) {
      debugPrint(
        'Firebase Storage upload unavailable ($storageError), using inline fallback.',
      );
      return 'data:image/jpeg;base64,${base64Encode(bytes)}';
    }
  }

  static Future<void> syncAvatarUrlToFirestore({
    required String userId,
    required String avatarUrl,
    required bool isCoach,
  }) async {
    await FirebaseFirestore.instance.collection('users').doc(userId).set({
      'avatarUrl': avatarUrl,
    }, SetOptions(merge: true));

    if (isCoach) {
      try {
        await FirebaseFirestore.instance.collection('coaches').doc(userId).set({
          'avatarUrl': avatarUrl,
        }, SetOptions(merge: true));
      } catch (_) {}
    }
  }

  static void deletePreviousStorageAvatarBestEffort(
    String? previousAvatarUrl, {
    String? newAvatarUrl,
  }) {
    if (isFirebaseStorageAvatarUrl(previousAvatarUrl) &&
        previousAvatarUrl != newAvatarUrl) {
      unawaited(
        FirebaseStorage.instance
            .refFromURL(previousAvatarUrl!)
            .delete()
            .catchError((_) {}),
      );
    }
  }
}

