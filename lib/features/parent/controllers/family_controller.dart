import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/parent/models/family.dart';

final familyStreamProvider = StreamProvider<Family?>((ref) {
  final user = ref.watch(authControllerProvider);
  if (user == null) return Stream.value(null);

  return FirebaseFirestore.instance
      .collection('families')
      .where('parentIds', arrayContains: user.id)
      .snapshots()
      .map((snap) {
    if (snap.docs.isEmpty) return null;
    final doc = snap.docs.first;
    try {
      final family = Family.fromJson({'id': doc.id, ...doc.data()});
      // Check if any parent names need backfilling
      final hasMissingNames = family.parentIds.any(
        (id) => !family.parentNames.containsKey(id) || family.parentNames[id]!.trim().isEmpty,
      );
      if (hasMissingNames) {
        Future.microtask(() => ref.read(familyControllerProvider).syncFamilyParentNames(family));
      }
      return family;
    } catch (e) {
      debugPrint('Error parsing family document: $e');
      return null;
    }
  });
});

final familyControllerProvider = Provider<FamilyController>((ref) {
  return FamilyController(ref);
});

class FamilyController {
  final Ref _ref;
  FamilyController(this._ref);

  String _generateInviteCode() {
    final random = Random();
    final number = 100000 + random.nextInt(900000);
    return 'FAM-$number';
  }

  Future<void> syncFamilyParentNames(Family family) async {
    bool needsUpdate = false;
    final updatedNames = Map<String, String>.from(family.parentNames);
    final updatedPhones = Map<String, String>.from(family.parentPhones);

    for (final id in family.parentIds) {
      if (!updatedNames.containsKey(id) || updatedNames[id]!.trim().isEmpty) {
        try {
          final uDoc = await FirebaseFirestore.instance.collection('users').doc(id).get();
          if (uDoc.exists && uDoc.data() != null) {
            final n = uDoc.data()!['name'] as String? ?? '';
            final p = uDoc.data()!['phone'] as String? ?? '';
            if (n.trim().isNotEmpty) {
              updatedNames[id] = n.trim();
              needsUpdate = true;
            }
            if (p.trim().isNotEmpty && (!updatedPhones.containsKey(id) || updatedPhones[id]!.isEmpty)) {
              updatedPhones[id] = p.trim();
              needsUpdate = true;
            }
          }
        } catch (e) {
          debugPrint('Error fetching user info for family sync ($id): $e');
        }
      }
    }

    if (needsUpdate) {
      try {
        await FirebaseFirestore.instance.collection('families').doc(family.id).update({
          'parentNames': updatedNames,
          'parentPhones': updatedPhones,
        });
      } catch (e) {
        debugPrint('Error syncing family parent names: $e');
      }
    }
  }

  Future<Family?> getCurrentFamily() async {
    final user = _ref.read(authControllerProvider);
    if (user == null) return null;

    try {
      final snap = await FirebaseFirestore.instance
          .collection('families')
          .where('parentIds', arrayContains: user.id)
          .limit(1)
          .get();

      if (snap.docs.isEmpty) return null;
      final doc = snap.docs.first;
      final family = Family.fromJson({'id': doc.id, ...doc.data()});
      await syncFamilyParentNames(family);
      return family;
    } catch (e) {
      debugPrint('Error getting current family: $e');
      return null;
    }
  }

  Future<Family> getOrCreateFamily() async {
    final user = _ref.read(authControllerProvider);
    if (user == null) {
      throw Exception('family.user_not_authorized_err'.tr());
    }

    final existing = await getCurrentFamily();
    if (existing != null) return existing;

    final docRef = FirebaseFirestore.instance.collection('families').doc();
    final inviteCode = _generateInviteCode();

    final userName = user.name.trim().isNotEmpty ? user.name.trim() : 'parent.client_fallback'.tr();
    final parentNames = {user.id: userName};
    final parentPhones = <String, String>{};
    if (user.phone != null && user.phone!.trim().isNotEmpty) {
      parentPhones[user.id] = user.phone!.trim();
    }

    final newFamily = Family(
      id: docRef.id,
      primaryParentId: user.id,
      parentIds: [user.id],
      parentNames: parentNames,
      parentPhones: parentPhones,
      inviteCode: inviteCode,
      createdAt: DateTime.now(),
    );

    await docRef.set(newFamily.toJson());
    await FirebaseFirestore.instance
        .collection('users')
        .doc(user.id)
        .set({'familyId': docRef.id}, SetOptions(merge: true))
        .catchError((_) {});
    return newFamily;
  }

  Future<String?> joinFamily(String rawCode) async {
    final user = _ref.read(authControllerProvider);
    if (user == null) return 'family.auth_required_err'.tr();

    var cleanCode = rawCode.trim().toUpperCase().replaceAll(' ', '');
    if (cleanCode.isEmpty) return 'family.enter_family_code_err'.tr();
    if (!cleanCode.startsWith('FAM-')) {
      if (cleanCode.startsWith('FAM')) {
        cleanCode = 'FAM-${cleanCode.substring(3).replaceAll('-', '')}';
      } else {
        cleanCode = 'FAM-$cleanCode';
      }
    }

    try {
      final db = FirebaseFirestore.instance;
      final snap = await db
          .collection('families')
          .where('inviteCode', isEqualTo: cleanCode)
          .limit(1)
          .get();

      if (snap.docs.isEmpty) {
        return 'family.code_not_found_err'.tr();
      }

      final doc = snap.docs.first;
      final family = Family.fromJson({'id': doc.id, ...doc.data()});

      if (family.parentIds.contains(user.id)) {
        return 'family.already_in_this_family_err'.tr();
      }

      if (family.parentIds.length >= 2) {
        return 'family.already_2_parents_err'.tr();
      }

      final batch = db.batch();

      // Check if current user is already in another family
      final myExistingFamily = await getCurrentFamily();
      if (myExistingFamily != null && myExistingFamily.id != family.id) {
        if (myExistingFamily.parentIds.length > 1) {
          return 'family.already_in_another_family_err'.tr();
        } else {
          // It was a solitary family, safely remove it
          batch.delete(db.collection('families').doc(myExistingFamily.id));
        }
      }

      final updatedParentIds = [...family.parentIds, user.id];
      final updatedParentNames = Map<String, String>.from(family.parentNames);
      final updatedParentPhones = Map<String, String>.from(family.parentPhones);

      final myName = user.name.trim().isNotEmpty ? user.name.trim() : 'parent.partner'.tr();
      updatedParentNames[user.id] = myName;
      if (user.phone != null && user.phone!.trim().isNotEmpty) {
        updatedParentPhones[user.id] = user.phone!.trim();
      }

      // Ensure all parents have verified names and phones from Firestore
      for (final pId in updatedParentIds) {
        if (!updatedParentNames.containsKey(pId) || updatedParentNames[pId]!.trim().isEmpty) {
          try {
            final uDoc = await db.collection('users').doc(pId).get();
            if (uDoc.exists && uDoc.data() != null) {
              final n = uDoc.data()!['name'] as String? ?? '';
              final p = uDoc.data()!['phone'] as String? ?? '';
              if (n.trim().isNotEmpty) updatedParentNames[pId] = n.trim();
              if (p.trim().isNotEmpty && (!updatedParentPhones.containsKey(pId) || updatedParentPhones[pId]!.isEmpty)) {
                updatedParentPhones[pId] = p.trim();
              }
            }
          } catch (e) {
            debugPrint('Error retrieving parent info during join: $e');
          }
        }
      }

      batch.update(db.collection('families').doc(family.id), {
        'parentIds': updatedParentIds,
        'parentNames': updatedParentNames,
        'parentPhones': updatedParentPhones,
      });
      batch.set(
        db.collection('users').doc(user.id),
        {'familyId': family.id},
        SetOptions(merge: true),
      );

      // Synchronize existing children of both parents
      final childrenSnap = await db
          .collection('children')
          .where('parentId', whereIn: updatedParentIds)
          .get();

      for (final childDoc in childrenSnap.docs) {
        try {
          batch.update(childDoc.reference, {
            'parentIds': updatedParentIds,
            'familyId': family.id,
          });
        } catch (e) {
          debugPrint('Error updating child ${childDoc.id} with parentIds: $e');
        }
      }

      await batch.commit();

      return null; // Success
    } catch (e) {
      debugPrint('Error joining family: $e');
      return 'family.join_error'.tr(args: [e.toString()]);
    }
  }

  Future<void> leaveOrUnlinkFamily({String? targetParentId}) async {
    final user = _ref.read(authControllerProvider);
    if (user == null) return;

    final family = await getCurrentFamily();
    if (family == null) return;

    final idToRemove = targetParentId ?? user.id;

    final updatedParentIds = family.parentIds.where((id) => id != idToRemove).toList();
    final updatedParentNames = Map<String, String>.from(family.parentNames)..remove(idToRemove);
    final updatedParentPhones = Map<String, String>.from(family.parentPhones)..remove(idToRemove);

    final db = FirebaseFirestore.instance;
    final batch = db.batch();

    if (updatedParentIds.isEmpty) {
      batch.delete(db.collection('families').doc(family.id));
    } else {
      batch.update(db.collection('families').doc(family.id), {
        'parentIds': updatedParentIds,
        'parentNames': updatedParentNames,
        'parentPhones': updatedParentPhones,
      });
    }
    if (idToRemove == user.id) {
      batch.set(
        db.collection('users').doc(user.id),
        {'familyId': FieldValue.delete()},
        SetOptions(merge: true),
      );
    }

    // Remove the leaving parent from the family's children
    final childrenSnap = await db
        .collection('children')
        .where('familyId', isEqualTo: family.id)
        .get();

    for (final childDoc in childrenSnap.docs) {
      final childData = childDoc.data();
      final childParentIds = List<String>.from(childData['parentIds'] ?? []);
      childParentIds.remove(idToRemove);
      final isOwnedByLeavingParent = childData['parentId'] == idToRemove;
      final childUpdates = <String, dynamic>{
        'parentIds': isOwnedByLeavingParent ? [idToRemove] : childParentIds,
      };
      if (updatedParentIds.isEmpty || isOwnedByLeavingParent) {
        childUpdates['familyId'] = FieldValue.delete();
      }
      batch.update(childDoc.reference, childUpdates);
    }

    await batch.commit();
  }

  Future<({String? error, String? targetUserName})> invitePartnerByPhone(String rawPhone) async {
    final user = _ref.read(authControllerProvider);
    if (user == null) return (error: 'family.auth_required_err'.tr(), targetUserName: null);

    final cleanDigits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (cleanDigits.length < 9) {
      return (error: 'family.invalid_phone_err'.tr(), targetUserName: null);
    }

    try {
      // 1. Ensure current user has a family code to invite to
      final myFamily = await getOrCreateFamily();
      if (myFamily.isPaired) {
        return (error: 'family.already_linked_err'.tr(), targetUserName: null);
      }

      // 2. Invite partner via Zero-Trust server lookup (no client-side `/users` dump)
      return await AuthGatewayClient.inviteFamilyPartner(
        rawPhone: rawPhone,
        inviteCode: myFamily.inviteCode,
        senderName: user.name,
        title: 'family.invite_notif_title'.tr(),
        message: 'family.invite_notif_msg'.tr(args: [user.name]),
      );
    } catch (e) {
      debugPrint('Error inviting partner by phone: $e');
      return (error: 'family.send_invite_error'.tr(args: [e.toString()]), targetUserName: null);
    }
  }

  Future<String?> respondToInvite(String notificationId, String inviteCode, bool accept) async {
    try {
      if (accept) {
        final error = await joinFamily(inviteCode);
        if (error != null) return error;

        await FirebaseFirestore.instance.collection('notifications').doc(notificationId).update({
          'status': 'accepted',
        });
        return null;
      } else {
        await FirebaseFirestore.instance.collection('notifications').doc(notificationId).update({
          'status': 'declined',
        });
        return null;
      }
    } catch (e) {
      debugPrint('Error responding to invite: $e');
      return 'family.respond_invite_error'.tr(args: [e.toString()]);
    }
  }

  Future<String?> adminLinkParents(String parentAId, String parentBId) async {
    if (parentAId == parentBId) return 'family.cannot_link_same_account_err'.tr();

    try {
      final db = FirebaseFirestore.instance;
      // 1. Fetch both users
      final userADoc = await db.collection('users').doc(parentAId).get();
      final userBDoc = await db.collection('users').doc(parentBId).get();
      if (!userADoc.exists || !userBDoc.exists) return 'family.client_not_found_err'.tr();

      final userA = userADoc.data()!;
      final userB = userBDoc.data()!;
      final nameA = userA['name'] as String? ?? 'Parent A';
      final nameB = userB['name'] as String? ?? 'Parent B';
      final phoneA = userA['phone'] as String? ?? '';
      final phoneB = userB['phone'] as String? ?? '';

      // 2. Remove solitary families if any
      final existingFamiliesSnap = await db
          .collection('families')
          .where('parentIds', arrayContainsAny: [parentAId, parentBId])
          .get();

      String? targetFamilyId;
      final batch = db.batch();

      for (final doc in existingFamiliesSnap.docs) {
        final data = doc.data();
        final pIds = List<String>.from(data['parentIds'] ?? []);
        if (pIds.length > 1 && (!pIds.contains(parentAId) || !pIds.contains(parentBId))) {
          // If already paired with someone else, error
          if ((pIds.contains(parentAId) && !pIds.contains(parentBId)) ||
              (pIds.contains(parentBId) && !pIds.contains(parentAId))) {
            return 'family.one_client_already_in_family_err'.tr();
          }
        }
        if (targetFamilyId == null) {
          targetFamilyId = doc.id;
        } else {
          batch.delete(doc.reference);
        }
      }

      final docRef = targetFamilyId != null
          ? db.collection('families').doc(targetFamilyId)
          : db.collection('families').doc();

      final code = targetFamilyId != null && existingFamiliesSnap.docs.isNotEmpty
          ? (existingFamiliesSnap.docs.first.data()['inviteCode'] as String? ?? _generateInviteCode())
          : _generateInviteCode();

      final parentIds = [parentAId, parentBId];
      final parentNames = {parentAId: nameA, parentBId: nameB};
      final parentPhones = <String, String>{};
      if (phoneA.isNotEmpty) parentPhones[parentAId] = phoneA;
      if (phoneB.isNotEmpty) parentPhones[parentBId] = phoneB;

      final family = Family(
        id: docRef.id,
        primaryParentId: parentAId,
        parentIds: parentIds,
        parentNames: parentNames,
        parentPhones: parentPhones,
        inviteCode: code,
        createdAt: DateTime.now(),
      );

      batch.set(docRef, family.toJson());
      batch.set(
        db.collection('users').doc(parentAId),
        {'familyId': docRef.id},
        SetOptions(merge: true),
      );
      batch.set(
        db.collection('users').doc(parentBId),
        {'familyId': docRef.id},
        SetOptions(merge: true),
      );

      // 3. Update all children of both parents
      final childrenSnap = await db
          .collection('children')
          .where('parentId', whereIn: parentIds)
          .get();

      for (final cDoc in childrenSnap.docs) {
        batch.update(cDoc.reference, {
          'parentIds': parentIds,
          'familyId': docRef.id,
        });
      }

      await batch.commit();

      return null;
    } catch (e) {
      debugPrint('Error linking parents: $e');
      return 'family.link_error'.tr(args: [e.toString()]);
    }
  }

  Future<void> adminUnlinkFamily(String familyId) async {
    try {
      final db = FirebaseFirestore.instance;
      final familySnap = await db.collection('families').doc(familyId).get();
      final familyParentIds = familySnap.exists
          ? List<String>.from(familySnap.data()?['parentIds'] ?? const [])
          : const <String>[];

      final batch = db.batch();

      for (final pId in familyParentIds) {
        if (pId.trim().isNotEmpty) {
          batch.set(
            db.collection('users').doc(pId),
            {'familyId': FieldValue.delete()},
            SetOptions(merge: true),
          );
        }
      }

      final childrenSnap = await db
          .collection('children')
          .where('familyId', isEqualTo: familyId)
          .get();

      for (final cDoc in childrenSnap.docs) {
        final childData = cDoc.data();
        final originalParentId = childData['parentId'] as String?;
        batch.update(cDoc.reference, {
          if (originalParentId != null && originalParentId.isNotEmpty)
            'parentIds': [originalParentId],
          'familyId': FieldValue.delete(),
        });
      }

      batch.delete(db.collection('families').doc(familyId));
      await batch.commit();
    } catch (e) {
      debugPrint('Error unlinking family: $e');
    }
  }

  /// Automatically purges families whose parents no longer exist in the `users` collection.
  Future<int> cleanupOrphanedFamilies() async {
    try {
      final db = FirebaseFirestore.instance;
      final familiesSnap = await db.collection('families').get();
      int cleanedCount = 0;
      for (final doc in familiesSnap.docs) {
        final data = doc.data();
        final parentIds = List<String>.from(data['parentIds'] ?? []);

        bool hasActiveParent = false;
        for (final pId in parentIds) {
          final uDoc = await db.collection('users').doc(pId).get();
          if (uDoc.exists) {
            hasActiveParent = true;
            break;
          }
        }

        if (!hasActiveParent) {
          final batch = db.batch();
          // No living parents exist in `users` collection!
          batch.delete(doc.reference);
          cleanedCount++;

          // Clean up any remaining children for this orphaned family
          final childrenSnap = await db
              .collection('children')
              .where('familyId', isEqualTo: doc.id)
              .get();
          for (final cDoc in childrenSnap.docs) {
            batch.delete(cDoc.reference);
          }
          await batch.commit();
        }
      }
      if (cleanedCount > 0) {
        debugPrint('[FamilyController] Cleaned up $cleanedCount orphaned families');
      }
      return cleanedCount;
    } catch (e) {
      debugPrint('Error cleaning up orphaned families: $e');
      return 0;
    }
  }
}
