import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';

/// Handles smart account linking, verified email/phone guards, and onboarding child profile creation.
class AuthAccountLinkingService {
  const AuthAccountLinkingService._();

  @visibleForTesting
  static FirebaseFirestore? debugFirestoreOverride;

  /// Returns `true` ONLY when email ownership is cryptographically verified by Firebase Auth
  /// (`emailVerified == true` or trusted OAuth provider `google.com` / `apple.com`),
  /// preventing unverified Email/Password sign-ups from hijacking an existing parent account.
  static bool canAutoMergeByEmail(
    Map<String, dynamic> candidateData, {
    required bool emailVerified,
    Iterable<String> providerIds = const <String>[],
  }) {
    if (candidateData['mergedInto'] != null) return false;
    final role = (candidateData['role'] as String?)?.trim().toLowerCase();
    if (role != null && role.isNotEmpty && role != 'parent') {
      return false;
    }
    final trustedProvider = providerIds.any(
      (p) => p == 'google.com' || p == 'apple.com',
    );
    return emailVerified || trustedProvider;
  }

  static bool canAutoMergeByUnverifiedPhone(
    Map<String, dynamic> candidateData, {
    String? currentUserEmail,
  }) {
    if (candidateData['mergedInto'] != null) return false;
    final role = (candidateData['role'] as String?)?.trim().toLowerCase();
    if (role != null && role.isNotEmpty && role != 'parent') {
      return false;
    }
    final existingEmail =
        (candidateData['email'] as String?)?.trim().toLowerCase() ?? '';
    final cleanCurrentEmail = currentUserEmail?.trim().toLowerCase() ?? '';
    final isTechnicalClientPlaceholder =
        existingEmail.startsWith('client.') &&
            existingEmail.endsWith('@cityswim.app');
    if (existingEmail.isNotEmpty &&
        !isTechnicalClientPlaceholder &&
        existingEmail != cleanCurrentEmail) {
      return false;
    }
    if (candidateData['onboardingCompleted'] == true) {
      return existingEmail.isNotEmpty &&
          !isTechnicalClientPlaceholder &&
          existingEmail == cleanCurrentEmail;
    }
    return true;
  }

  static String cleanPhoneDigits(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 9) {
      return digits.substring(digits.length - 9);
    }
    return digits;
  }

  static String normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('380') && digits.length >= 12) {
      return '+$digits';
    } else if (digits.startsWith('0') && digits.length == 10) {
      return '+38$digits';
    } else if (digits.length == 9) {
      return '+380$digits';
    }
    return phone.trim();
  }

  /// Synchronizes and links an authenticated OAuth / Email+Password parent account via `authGateway`,
  /// ensuring cross-user migrations and Custom Claims minting run exclusively on the server.
  static Future<Map<String, dynamic>> findOrMergeExistingClient({
    required String newUid,
    required String? email,
    required String? phone,
    required String name,
    required String avatarUrl,
    required String assignedBranchId,
    required String organizationId,
  }) async {
    final syncedUserData = await AuthGatewayClient.syncAuthenticatedSession(
      email: email,
      phone: phone,
      name: name,
      avatarUrl: avatarUrl,
      branchId: assignedBranchId,
      organizationId: organizationId,
    );

    final isCompleted = syncedUserData['onboardingCompleted'] == true ||
        ((syncedUserData['phone'] as String?)?.trim().isNotEmpty == true);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('needsOnboarding', !isCompleted);

    return {
      'name': name,
      'role': 'parent',
      'avatarUrl': avatarUrl,
      'branchId': assignedBranchId,
      'branchIds': [assignedBranchId],
      'organizationId': organizationId,
      ...syncedUserData,
      'id': newUid,
    };
  }

  static Future<void> saveOnboardingChildren({
    required String parentId,
    String? branchId,
    String? organizationId,
    bool isAdultOnly = false,
    List<Map<String, dynamic>>? children,
    String? childName,
    dynamic childAge,
  }) async {
    if (isAdultOnly) {
      return;
    }

    final normalizedEntries = <Map<String, dynamic>>[];
    final seenLowerNames = <String>{};

    if (children != null && children.isNotEmpty) {
      for (final c in children) {
        final cName = (c['name'] as String?)?.trim();
        if (cName == null || cName.isEmpty) continue;
        if (!seenLowerNames.add(cName.toLowerCase())) continue;
        final rawAge = c['age'] is int
            ? c['age'] as int
            : int.tryParse(c['age']?.toString() ?? '');
        final clampedAge = rawAge?.clamp(0, 15);
        final cGoal = (c['goal'] as String?)?.trim();
        String childNotes = (c['notes'] as String?)?.trim() ?? '';
        if (childNotes.isEmpty) {
          if (clampedAge != null && cGoal != null && cGoal.isNotEmpty) {
            childNotes = 'Вік: $clampedAge • Ціль: $cGoal';
          } else if (cGoal != null && cGoal.isNotEmpty) {
            childNotes = 'Ціль: $cGoal';
          } else if (clampedAge != null) {
            childNotes = 'Вік: $clampedAge';
          }
        }
        normalizedEntries.add({
          'name': cName,
          'age': ?clampedAge,
          if (cGoal != null && cGoal.isNotEmpty) 'goal': cGoal,
          'notes': childNotes,
        });
      }
    } else if (childName != null && childName.trim().isNotEmpty) {
      final cName = childName.trim();
      final rawAge = childAge is int
          ? childAge
          : int.tryParse(childAge?.toString() ?? '');
      final clampedAge = rawAge?.clamp(0, 15);
      normalizedEntries.add({
        'name': cName,
        'age': ?clampedAge,
        'notes': clampedAge != null ? 'Вік: $clampedAge' : '',
      });
    }

    if (normalizedEntries.isEmpty) {
      return;
    }

    final canUseGateway = AuthGatewayClient.debugTransportOverride != null ||
        (Firebase.apps.isNotEmpty &&
            FirebaseAuth.instance.currentUser != null &&
            !FirebaseAuth.instance.currentUser!.isAnonymous);

    if (canUseGateway) {
      bool gatewaySupported = true;
      for (final entry in normalizedEntries) {
        try {
          final saved = await AuthGatewayClient.saveChild(
            isUpdate: false,
            name: entry['name'] as String,
            age: entry['age'] as int?,
            notes: entry['notes'] as String? ?? '',
            goal: entry['goal'] as String?,
            colorHex: '0xFF40C4FF',
            branchId: branchId,
            organizationId: organizationId,
          );
          if (saved == null) {
            gatewaySupported = false;
            break;
          }
        } catch (err) {
          if (err.toString().contains('Unknown action')) {
            gatewaySupported = false;
            break;
          }
          rethrow;
        }
      }
      if (gatewaySupported) {
        return;
      }
    }

    final db = debugFirestoreOverride ?? FirebaseFirestore.instance;
    final existingChildNames = <String>{};
    try {
      final existingChildrenSnap = await db
          .collection('children')
          .where('parentId', isEqualTo: parentId)
          .get();
      existingChildNames.addAll(
        existingChildrenSnap.docs
            .map((d) => (d.data()['name'] as String?)?.trim().toLowerCase())
            .whereType<String>(),
      );
    } on FirebaseException catch (err) {
      if (err.code == 'permission-denied' || err.code == 'unauthenticated') {
        if (Firebase.apps.isNotEmpty) {
          await FirebaseAuth.instance.currentUser
              ?.getIdToken(true)
              .catchError((_) => null);
        }
      } else {
        rethrow;
      }
    }

    for (final entry in normalizedEntries) {
      final cName = entry['name'] as String;
      if (existingChildNames.contains(cName.toLowerCase())) {
        debugPrint(
          'Child "$cName" already exists for parent, skipping duplicate creation',
        );
        continue;
      }
      final childRef = db.collection('children').doc();
      final childData = <String, dynamic>{
        'id': childRef.id,
        'parentId': parentId,
        'parentIds': [parentId],
        'name': cName,
        'colorHex': '0xFF40C4FF',
        'notes': entry['notes'] as String? ?? '',
        if (branchId != null && branchId.isNotEmpty) 'branchId': branchId,
        if (organizationId != null && organizationId.isNotEmpty)
          'organizationId': organizationId,
        if (entry['age'] != null) 'age': entry['age'],
        if (entry['goal'] != null) 'goal': entry['goal'],
      };
      try {
        await childRef.set(childData);
      } on FirebaseException catch (err) {
        if (err.code == 'permission-denied' || err.code == 'unauthenticated') {
          if (Firebase.apps.isNotEmpty) {
            await FirebaseAuth.instance.currentUser
                ?.getIdToken(true)
                .catchError((_) => null);
          }
          await childRef.set(childData);
        } else {
          rethrow;
        }
      }
      existingChildNames.add(cName.toLowerCase());
    }
  }
}
