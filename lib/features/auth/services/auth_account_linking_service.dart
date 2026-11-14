import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';

/// Handles smart account linking, verified email/phone guards, and onboarding child profile creation.
class AuthAccountLinkingService {
  const AuthAccountLinkingService._();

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
      'id': newUid,
      'name': name,
      'role': 'parent',
      'avatarUrl': avatarUrl,
      'branchId': assignedBranchId,
      'branchIds': [assignedBranchId],
      'organizationId': organizationId,
      ...syncedUserData,
    };
  }

  static Future<void> saveOnboardingChildren({
    required String parentId,
    String? branchId,
    String? organizationId,
    List<Map<String, dynamic>>? children,
    String? childName,
    dynamic childAge,
  }) async {
    final existingChildrenSnap = await FirebaseFirestore.instance
        .collection('children')
        .where('parentId', isEqualTo: parentId)
        .get();
    final existingChildNames = existingChildrenSnap.docs
        .map((d) => (d.data()['name'] as String?)?.trim().toLowerCase())
        .whereType<String>()
        .toSet();

    if (children != null && children.isNotEmpty) {
      for (final c in children) {
        final cName = (c['name'] as String?)?.trim();
        if (cName == null || cName.isEmpty) continue;
        if (existingChildNames.contains(cName.toLowerCase())) {
          debugPrint(
            'Child "$cName" already exists for parent, skipping duplicate creation',
          );
          continue;
        }
        final cAge = c['age'] is int
            ? c['age'] as int
            : int.tryParse(c['age']?.toString() ?? '');
        final cGoal = (c['goal'] as String?)?.trim();
        final childRef = FirebaseFirestore.instance.collection('children').doc();
        String childNotes = '';
        if (cAge != null && cGoal != null && cGoal.isNotEmpty) {
          childNotes = 'Вік: $cAge • Ціль: $cGoal';
        } else if (cGoal != null && cGoal.isNotEmpty) {
          childNotes = 'Ціль: $cGoal';
        } else if (cAge != null) {
          childNotes = 'Вік: $cAge';
        }

        final childData = <String, dynamic>{
          'id': childRef.id,
          'parentId': parentId,
          'parentIds': [parentId],
          'name': cName,
          'colorHex': '0xFF40C4FF',
          'notes': childNotes,
          if (branchId != null && branchId.isNotEmpty) 'branchId': branchId,
          if (organizationId != null && organizationId.isNotEmpty)
            'organizationId': organizationId,
        };
        if (cAge != null) {
          childData['age'] = cAge;
        }
        if (cGoal != null && cGoal.isNotEmpty) {
          childData['goal'] = cGoal;
        }
        await childRef.set(childData);
        existingChildNames.add(cName.toLowerCase());
      }
    } else if (childName != null && childName.trim().isNotEmpty) {
      final cName = childName.trim();
      if (!existingChildNames.contains(cName.toLowerCase())) {
        final parsedAge = childAge is int
            ? childAge
            : int.tryParse(childAge?.toString() ?? '');
        final childRef = FirebaseFirestore.instance.collection('children').doc();
        final childData = <String, dynamic>{
          'id': childRef.id,
          'parentId': parentId,
          'parentIds': [parentId],
          'name': cName,
          'colorHex': '0xFF40C4FF',
          'notes': parsedAge != null ? 'Вік: $parsedAge' : '',
          if (branchId != null && branchId.isNotEmpty) 'branchId': branchId,
          if (organizationId != null && organizationId.isNotEmpty)
            'organizationId': organizationId,
        };
        if (parsedAge != null) {
          childData['age'] = parsedAge;
        }
        await childRef.set(childData);
      }
    }
  }
}
