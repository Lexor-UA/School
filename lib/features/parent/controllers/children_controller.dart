import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/schedule/services/schedule_domain_engine.dart';

part 'children_controller.g.dart';

@riverpod
class ChildrenController extends _$ChildrenController {
  @visibleForTesting
  static FirebaseFirestore? debugFirestoreOverride;

  bool get _hasFirestoreBackend =>
      debugFirestoreOverride != null || Firebase.apps.isNotEmpty;

  FirebaseFirestore get _db =>
      debugFirestoreOverride ?? FirebaseFirestore.instance;

  bool get _canUseAuthGateway {
    if (AuthGatewayClient.debugTransportOverride != null) return true;
    if (Firebase.apps.isEmpty) return false;
    final current = FirebaseAuth.instance.currentUser;
    return current != null && !current.isAnonymous;
  }

  Future<void> _refreshTokenAndSyncUserBestEffort(
    AppUser user,
    String canonicalParentId,
  ) async {
    if (Firebase.apps.isNotEmpty) {
      try {
        final fbUser = FirebaseAuth.instance.currentUser;
        if (fbUser != null && !fbUser.isAnonymous) {
          await fbUser.getIdToken(true).timeout(const Duration(seconds: 4));
          if (fbUser.uid == canonicalParentId && user.role == UserRole.parent) {
            final branch = user.branchId.isNotEmpty ? user.branchId : 'kyiv';
            final branchList = user.branchIds.isNotEmpty
                ? user.branchIds
                : [branch];
            await _db
                .collection('users')
                .doc(canonicalParentId)
                .set({
                  'id': canonicalParentId,
                  'name': user.name,
                  'branchId': branch,
                  'branchIds': branchList,
                  if (user.phone != null && user.phone!.isNotEmpty)
                    'phone': user.phone,
                  'updatedAt': FieldValue.serverTimestamp(),
                }, SetOptions(merge: true))
                .catchError((_) {});
          }
        }
      } catch (_) {}
    }
  }

  Future<T> _runWithPermissionRetry<T>(
    AppUser user,
    String canonicalParentId,
    Future<T> Function() operation,
  ) async {
    try {
      return await operation();
    } on FirebaseException catch (err) {
      if (err.code == 'permission-denied' || err.code == 'unauthenticated') {
        await _refreshTokenAndSyncUserBestEffort(user, canonicalParentId);
        return await operation();
      }
      rethrow;
    }
  }

  @override
  Stream<List<Child>> build() {
    final user = ref.watch(authControllerProvider);
    if (user == null || !_hasFirestoreBackend) return Stream.value([]);

    final familyController = ref.read(familyControllerProvider);
    final familyAsync = ref.watch(familyStreamProvider);
    final family = familyAsync.value ?? familyController.cachedFamily;
    final candidateSelfIds = familyController.resolveCandidateParentIds(user);
    final parentIds = <String>{
      ...candidateSelfIds,
      if (family != null) ...family.parentIds,
    }.where((id) => id.trim().isNotEmpty).toList();

    if (parentIds.isEmpty) return Stream.value([]);

    List<Child> mapSnap(QuerySnapshot<Map<String, dynamic>> snapshot) {
      return snapshot.docs
          .map((doc) => Child.fromJson({'id': doc.id, ...doc.data()}))
          .toList();
    }

    final db = _db;
    final primaryQuery = parentIds.length == 1
        ? db.collection('children').where('parentId', isEqualTo: parentIds.first)
        : db.collection('children').where('parentId', whereIn: parentIds);

    if (parentIds.length == 1) {
      return primaryQuery.snapshots().map(mapSnap);
    }

    final selfId = candidateSelfIds.isNotEmpty ? candidateSelfIds.first : user.id;
    late final StreamController<List<Child>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sub;
    bool fellBackToSelf = false;

    void attachSelfFallback() {
      sub?.cancel();
      sub = db
          .collection('children')
          .where('parentId', isEqualTo: selfId)
          .snapshots()
          .listen(
            (snap) {
              if (!controller.isClosed) controller.add(mapSnap(snap));
            },
            onError: (Object err, StackTrace st) {
              if (!controller.isClosed) controller.addError(err, st);
            },
          );
    }

    controller = StreamController<List<Child>>(
      onListen: () {
        sub = primaryQuery.snapshots().listen(
          (snap) {
            if (!controller.isClosed) controller.add(mapSnap(snap));
          },
          onError: (Object err, StackTrace st) {
            final isPerm =
                err is FirebaseException &&
                (err.code == 'permission-denied' ||
                    err.code == 'unauthenticated');
            if (isPerm && !fellBackToSelf && !controller.isClosed) {
              fellBackToSelf = true;
              attachSelfFallback();
              return;
            }
            if (!controller.isClosed) controller.addError(err, st);
          },
        );
      },
      onCancel: () async {
        await sub?.cancel();
      },
    );

    return controller.stream;
  }

  Future<void> addChild(
    String name, {
    int? age,
    DateTime? birthDate,
    String? colorHex,
  }) async {
    final user = ref.read(authControllerProvider);
    if (user == null) return;

    int? calculatedAge = age;
    if (birthDate != null) {
      final now = DateTime.now();
      int years = now.year - birthDate.year;
      if (now.month < birthDate.month ||
          (now.month == birthDate.month && now.day < birthDate.day)) {
        years--;
      }
      calculatedAge = years >= 0 ? years : 0;
    }

    if (calculatedAge != null && calculatedAge > 15) {
      throw ArgumentError('parent.child_age_over_15_err'.tr());
    }

    final familyController = ref.read(familyControllerProvider);
    final canonicalParentId = familyController.resolveCanonicalParentId(user);
    final effectiveParentId = canonicalParentId.isNotEmpty
        ? canonicalParentId
        : user.id;

    if (_canUseAuthGateway) {
      final saved = await AuthGatewayClient.saveChild(
        isUpdate: false,
        name: name,
        age: calculatedAge,
        birthDate: birthDate,
        colorHex: colorHex ?? '0xFF40C4FF',
        branchId: user.branchId,
        organizationId: user.organizationId,
      );
      if (saved != null) {
        return;
      }
    }

    final family = await familyController.getCurrentFamily();
    final parentIds = (family != null && family.parentIds.isNotEmpty)
        ? <String>{...family.parentIds, effectiveParentId}.take(2).toList()
        : [effectiveParentId];

    final docRef = _db.collection('children').doc();
    final newChild = Child(
      id: docRef.id,
      parentId: effectiveParentId,
      name: name,
      age: calculatedAge,
      birthDate: birthDate,
      colorHex: colorHex ?? '0xFF40C4FF',
      organizationId: user.organizationId,
      branchId: user.branchId,
    );

    final childData = newChild.toJson();
    childData['parentIds'] = parentIds;
    if (family != null) {
      childData['familyId'] = family.id;
    }

    await _runWithPermissionRetry(
      user,
      effectiveParentId,
      () => docRef.set(childData),
    );
  }

  Future<void> deleteChild(String childId) async {
    final user = ref.read(authControllerProvider);
    if (user == null) return;

    if (_canUseAuthGateway) {
      final handledOnServer = await AuthGatewayClient.deleteChild(
        childId: childId,
      );
      if (handledOnServer) {
        return;
      }
    }

    final familyController = ref.read(familyControllerProvider);
    final canonicalParentId = familyController.resolveCanonicalParentId(user);
    final effectiveParentId = canonicalParentId.isNotEmpty
        ? canonicalParentId
        : user.id;

    final db = _db;

    try {
      // 1. Clean up child ONLY from future un-attended classes (preserving past/attended history for coach payroll)
      final classesSnap = await db
          .collection('classes')
          .where('enrolledChildIds', arrayContains: childId)
          .get();

      final Map<String, DocumentReference<Map<String, dynamic>>> classRefsById =
          {};
      final List<ClassCleanupInput> cleanupInputs = [];

      for (final doc in classesSnap.docs) {
        final data = doc.data();
        classRefsById[doc.id] = doc.reference;
        DateTime? startTime;
        if (data['startTime'] is Timestamp) {
          startTime = (data['startTime'] as Timestamp).toDate();
        } else if (data['startTime'] is String) {
          startTime = DateTime.tryParse(data['startTime'] as String);
        }
        final bookedSubs = <String, String>{};
        if (data['bookedSubscriptions'] is Map) {
          for (final e in (data['bookedSubscriptions'] as Map).entries) {
            bookedSubs[e.key.toString()] = e.value.toString();
          }
        }
        cleanupInputs.add(
          ClassCleanupInput(
            classId: doc.id,
            title: (data['title'] as String?) ?? '',
            startTime: startTime,
            enrolledChildIds: List<String>.from(data['enrolledChildIds'] ?? []),
            attendedChildIds: List<String>.from(data['attendedChildIds'] ?? []),
            bookedSubscriptions: bookedSubs,
            isCustomBooking:
                data['isCustomBooking'] == true ||
                data['createdByRole'] == 'parent',
          ),
        );
      }

      final now = DateTime.now();
      final cleanupPlan = ScheduleDomainEngine.evaluateChildDeletionCleanup(
        childId: childId,
        classes: cleanupInputs,
        now: now,
      );

      await _runWithPermissionRetry(user, effectiveParentId, () async {
        final batch = db.batch();
        for (final mutation in cleanupPlan.classMutations) {
          final classRef = classRefsById[mutation.classId];
          if (classRef == null) continue;
          if (mutation.deleteClass) {
            batch.delete(classRef);
          } else {
            // Only update fields allowed for non-staff clients by Zero-Trust `/classes` rules
            batch.update(classRef, {
              'enrolledChildIds': mutation.updatedEnrolledChildIds,
              'bookedSubscriptions': mutation.updatedBookedSubscriptions,
            });
          }
        }
        batch.delete(db.collection('children').doc(childId));
        await batch.commit();
      });

      // Best-effort client-side refund fallback when `authGateway.deleteChild` is not deployed yet
      for (final entry in cleanupPlan.refundsBySubId.entries) {
        try {
          final subRef = db.collection('subscriptions').doc(entry.key);
          final subDoc = await subRef.get();
          if (subDoc.exists && subDoc.data() != null) {
            final subData = subDoc.data()!;
            final cur = subData['remainingClasses'] as int? ?? 0;
            final total = subData['totalClasses'] as int? ?? 0;
            final newRemaining = total > 0
                ? (cur + entry.value).clamp(0, total)
                : (cur + entry.value);

            DateTime? subExpiry;
            final rawExp = subData['expiryDate'];
            if (rawExp is Timestamp) {
              subExpiry = rawExp.toDate();
            } else if (rawExp is String) {
              subExpiry = DateTime.tryParse(rawExp);
            }
            final notExpired = subExpiry == null || subExpiry.isAfter(now);

            await subRef.update({
              'remainingClasses': newRemaining,
              if (notExpired && newRemaining > 0) 'isActive': true,
            });
          }
        } catch (subErr) {
          debugPrint('Notice: refunding subscription on child delete: $subErr');
        }
      }
    } catch (e) {
      debugPrint('Error deleting child $childId: $e');
      rethrow;
    }
  }

  Future<void> updateChild(
    String childId,
    String name, {
    int? age,
    DateTime? birthDate,
    String? colorHex,
  }) async {
    final user = ref.read(authControllerProvider);
    if (user == null) return;

    int? calculatedAge = age;
    if (birthDate != null) {
      final now = DateTime.now();
      int years = now.year - birthDate.year;
      if (now.month < birthDate.month ||
          (now.month == birthDate.month && now.day < birthDate.day)) {
        years--;
      }
      calculatedAge = years >= 0 ? years : 0;
    }

    if (calculatedAge != null && calculatedAge > 15) {
      throw ArgumentError('parent.child_age_over_15_err'.tr());
    }

    if (_canUseAuthGateway) {
      final saved = await AuthGatewayClient.saveChild(
        childId: childId,
        isUpdate: true,
        name: name,
        age: calculatedAge,
        birthDate: birthDate,
        colorHex: colorHex,
        branchId: user.branchId,
        organizationId: user.organizationId,
      );
      if (saved != null) {
        return;
      }
    }

    final familyController = ref.read(familyControllerProvider);
    final canonicalParentId = familyController.resolveCanonicalParentId(user);
    final effectiveParentId = canonicalParentId.isNotEmpty
        ? canonicalParentId
        : user.id;

    final updates = <String, dynamic>{
      'name': name,
      'age': calculatedAge,
      'birthDate': birthDate?.toIso8601String(),
    };
    if (colorHex != null) {
      updates['colorHex'] = colorHex;
    }

    await _runWithPermissionRetry(
      user,
      effectiveParentId,
      () => _db.collection('children').doc(childId).update(updates),
    );
  }

  String _normalizePhone(String phone, {String? branchId}) {
    final trimmed = phone.trim();
    String digits = trimmed.replaceAll(RegExp(r'\D'), '');
    if (trimmed.startsWith('+')) {
      return '+$digits';
    }
    if (branchId == 'vienna' || digits.startsWith('43')) {
      if (digits.startsWith('43') && digits.length >= 10) {
        return '+$digits';
      } else if (digits.startsWith('0') && digits.length >= 9) {
        return '+43${digits.substring(1)}';
      }
    }
    if (digits.startsWith('380') && digits.length >= 12) {
      return '+$digits';
    } else if (digits.startsWith('0') && digits.length == 10) {
      return '+38$digits';
    } else if (digits.length == 9) {
      return '+380$digits';
    }
    return trimmed;
  }

  /// Випуск дитини (16+ років) у дорослий акаунт
  /// Автоматично конвертує залишок дитячих абонементів цієї дитини у дорослий абонемент
  Future<String> graduateChildToAdult({
    required String childId,
    required String teenPhone,
    String? password,
    bool transferRemainingSubscriptions = true,
  }) async {
    final db = _db;
    // 1. Отримання даних дитини
    final childDoc = await db.collection('children').doc(childId).get();
    if (!childDoc.exists || childDoc.data() == null) {
      throw Exception('graduate.child_not_found_err'.tr());
    }

    final childData = Map<String, dynamic>.from(childDoc.data()!);
    childData['id'] = childDoc.id;
    final child = Child.fromJson(childData);

    if (!child.isAdultAge && (child.currentAge ?? 0) < 16) {
      throw Exception('graduate.age_under_16_err'.tr());
    }

    // 2. Валідація та нормалізація номеру телефону підлітка
    final cleanPhone = _normalizePhone(teenPhone, branchId: child.branchId);
    final rawDigits = cleanPhone.replaceAll(RegExp(r'\D'), '');
    if (rawDigits.length < 9) {
      throw Exception('graduate.invalid_phone_err'.tr());
    }
    final String? rawPassword =
        (password != null && password.trim().isNotEmpty)
            ? password.trim()
            : null;

    // 3. Серверна атомарна транзакція випуску через Zero-Trust authGateway
    final targetUserId = await AuthGatewayClient.graduateChildToAdult(
      childId: child.id,
      cleanPhone: cleanPhone,
      password: rawPassword,
      transferRemainingSubscriptions: transferRemainingSubscriptions,
    );

    // 4. Створення вітальних сповіщень
    final currentUser = ref.read(authControllerProvider);
    if (currentUser != null) {
      await db.collection('notifications').add({
        'userId': currentUser.id,
        'senderId': currentUser.id,
        'title': 'graduate.parent_notif_title'.tr(),
        'message': 'graduate.parent_notif_msg'.tr(args: [child.name, cleanPhone]),
        'timestamp': FieldValue.serverTimestamp(),
        'icon': 'graduationCap',
        'iconColor': 0xFF10B981,
        'status': 'read',
      }).catchError((_) => db.collection('notifications').doc());
    }

    return targetUserId;
  }
}
