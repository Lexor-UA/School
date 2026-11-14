import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/schedule/services/schedule_domain_engine.dart';

part 'children_controller.g.dart';

@riverpod
class ChildrenController extends _$ChildrenController {
  @override
  Stream<List<Child>> build() {
    final user = ref.watch(authControllerProvider);
    if (user == null) return Stream.value([]);

    final familyAsync = ref.watch(familyStreamProvider);
    final family = familyAsync.value;
    final parentIds = <String>{
      user.id,
      if (family != null) ...family.parentIds,
    }.toList();

    final query = parentIds.length == 1
        ? FirebaseFirestore.instance
            .collection('children')
            .where('parentId', isEqualTo: parentIds.first)
        : FirebaseFirestore.instance
            .collection('children')
            .where('parentId', whereIn: parentIds);

    return query.snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => Child.fromJson({'id': doc.id, ...doc.data()}))
          .toList();
    });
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
      if (now.month < birthDate.month || (now.month == birthDate.month && now.day < birthDate.day)) {
        years--;
      }
      calculatedAge = years >= 0 ? years : 0;
    }

    if (calculatedAge != null && calculatedAge > 15) {
      throw ArgumentError('parent.child_age_over_15_err'.tr());
    }

    final family = await ref.read(familyControllerProvider).getCurrentFamily();
    final parentIds = (family != null && family.parentIds.isNotEmpty)
        ? family.parentIds
        : [user.id];

    final docRef = FirebaseFirestore.instance.collection('children').doc();
    final newChild = Child(
      id: docRef.id,
      parentId: user.id,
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

    await docRef.set(childData);
  }

  Future<void> deleteChild(String childId) async {
    final user = ref.read(authControllerProvider);
    if (user == null) return;

    final db = FirebaseFirestore.instance;
    final batch = db.batch();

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
            isCustomBooking: data['isCustomBooking'] == true ||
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

      for (final mutation in cleanupPlan.classMutations) {
        final ref = classRefsById[mutation.classId];
        if (ref == null) continue;
        if (mutation.deleteClass) {
          batch.delete(ref);
        } else {
          batch.update(ref, {
            'enrolledChildIds': mutation.updatedEnrolledChildIds,
            'attendedChildIds': mutation.updatedAttendedChildIds,
            'bookedSubscriptions': mutation.updatedBookedSubscriptions,
          });
        }
      }

      // Apply accumulated lesson refunds once per subscription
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

            batch.update(subRef, {
              'remainingClasses': newRemaining,
              if (notExpired && newRemaining > 0) 'isActive': true,
            });
          }
        } catch (subErr) {
          debugPrint('Notice: refunding subscription on child delete: $subErr');
        }
      }

      // 2. Delete child document
      batch.delete(db.collection('children').doc(childId));
      
      await batch.commit();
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
      if (now.month < birthDate.month || (now.month == birthDate.month && now.day < birthDate.day)) {
        years--;
      }
      calculatedAge = years >= 0 ? years : 0;
    }

    if (calculatedAge != null && calculatedAge > 15) {
      throw ArgumentError('parent.child_age_over_15_err'.tr());
    }

    final updates = <String, dynamic>{
      'name': name,
      'age': calculatedAge,
      'birthDate': birthDate?.toIso8601String(),
    };
    if (colorHex != null) {
      updates['colorHex'] = colorHex;
    }

    await FirebaseFirestore.instance.collection('children').doc(childId).update(updates);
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
    final db = FirebaseFirestore.instance;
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
    final rawPassword = (password != null && password.trim().isNotEmpty)
        ? password.trim()
        : '1';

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
