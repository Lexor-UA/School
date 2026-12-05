import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/config/app_environment.dart';
import 'package:swimming_school_app/features/tenancy/utils/branch_timezone_helper.dart';

/// Ensures non-sensitive Owner metadata exists in `/users/mock_owner` when called by an authenticated Owner.
/// Never writes plaintext or hashed passwords to `/users` (credentials live in server-only `/user_secrets`).
Future<void> ensureOwnerInFirestore() async {
  try {
    if (Firebase.apps.isEmpty) return;
    final firestore = FirebaseFirestore.instance;
    final docRef = firestore.collection('users').doc('mock_owner');
    final docSnap = await docRef.get();
    if (!docSnap.exists) {
      if (AppEnvironmentConfig.current.isProduction) return;
      await docRef.set({
        'id': 'mock_owner',
        'name': 'Owner',
        'role': 'owner',
        'loginId': 'owner',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } else {
      final data = docSnap.data() ?? {};
      final updates = <String, dynamic>{};
      if (data['role'] != 'owner') updates['role'] = 'owner';
      if ((data['loginId'] as String?)?.trim().isEmpty != false) {
        updates['loginId'] = 'owner';
      }
      if (updates.isNotEmpty) {
        await docRef.set(updates, SetOptions(merge: true));
      }
    }
  } catch (e) {
    debugPrint('Error in ensureOwnerInFirestore: $e');
  }
}

/// Ensures non-sensitive Admin profile metadata exists in `/users` (only seeds missing profiles outside `prod`).
Future<void> ensureAdminInFirestore() async {
  try {
    if (Firebase.apps.isEmpty) return;
    if (AppEnvironmentConfig.current.isProduction) return;
    final firestore = FirebaseFirestore.instance;

    final docRef = firestore.collection('users').doc('admin');
    final docSnap = await docRef.get();
    if (!docSnap.exists) {
      await docRef.set({
        'id': 'admin',
        'name': 'Адміністратор Київ',
        'role': 'admin',
        'loginId': 'admin_kyiv',
        'phone': '+380 (99) 000-00-01',
        'branchId': 'kyiv',
        'branchIds': ['kyiv'],
        'currency': '₴',
        'adminSalary': 20000,
        'salaryType': 'monthly',
        'rateGroup': 400,
        'rateIndividual': 450,
        'rateSplit': 600,
        'avatarUrl':
            'https://ui-avatars.com/api/?name=Admin+Kyiv&background=8b5cf6&color=ffffff',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    final viennaRef = firestore.collection('users').doc('admin_vienna');
    final viennaSnap = await viennaRef.get();
    if (!viennaSnap.exists) {
      await viennaRef.set({
        'id': 'admin_vienna',
        'name': 'Адміністратор Відень',
        'role': 'admin',
        'loginId': 'admin_vienna',
        'phone': '+4367763148001',
        'branchId': 'vienna',
        'branchIds': ['vienna'],
        'currency': '€',
        'adminSalary': 1900,
        'salaryType': 'monthly',
        'rateGroup': 25,
        'rateIndividual': 35,
        'rateSplit': 45,
        'avatarUrl':
            'https://ui-avatars.com/api/?name=Admin+Vienna&background=8b5cf6&color=ffffff',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } else if (viennaSnap.data()?['phone'] == '+43 1 234 5678') {
      await viennaRef.update({'phone': '+4367763148001'});
    }
  } catch (e) {
    debugPrint('Error in ensureAdminInFirestore: $e');
  }
}

/// Seeds demo Coach profiles ONLY in non-production (`dev` / `staging`) environments.
Future<void> ensureDefaultCoachInFirestore({bool force = false}) async {
  if (AppEnvironmentConfig.current.isProduction) return;
  try {
    if (Firebase.apps.isEmpty) return;
    final existingKyivCoaches = await FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'coach')
        .where('branchId', isEqualTo: 'kyiv')
        .limit(1)
        .get();

    final docRef =
        FirebaseFirestore.instance.collection('users').doc('default_coach');
    final docSnap = await docRef.get();
    if (!docSnap.exists && (force || existingKyivCoaches.docs.isEmpty)) {
      await docRef.set({
        'id': 'default_coach',
        'name': 'Олена Коваль',
        'role': 'coach',
        'loginId': 'coach',
        'phone': '+380 (99) 000-00-02',
        'branchId': 'kyiv',
        'branchIds': ['kyiv'],
        'organizationId': 'cityswim',
        'rateGroup': 400,
        'rateIndividual': 450,
        'rateSplit': 600,
        'avatarUrl':
            'https://ui-avatars.com/api/?name=Olena+Koval&background=0284c7&color=ffffff',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    await ensureDefaultClassesForCoachInFirestore();
  } catch (e) {
    debugPrint('Error in ensureDefaultCoachInFirestore: $e');
  }
}

/// Seeds demo classes ONLY in non-production (`dev` / `staging`) environments.
Future<void> ensureDefaultClassesForCoachInFirestore() async {
  if (AppEnvironmentConfig.current.isProduction) return;
  try {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final prefs = await SharedPreferences.getInstance();
    final seedKey =
        'demo_coach_classes_seeded_${today.year}_${today.month}_${today.day}';
    if (prefs.getBool(seedKey) == true) {
      return;
    }

    final firestore = FirebaseFirestore.instance;
    final existingTodaySnap = await firestore
        .collection('classes')
        .where('coachId', isEqualTo: 'default_coach')
        .limit(10)
        .get();

    bool hasTodayClass = false;
    for (final doc in existingTodaySnap.docs) {
      final data = doc.data();
      DateTime? startTime;
      if (data['startTime'] is Timestamp) {
        startTime = (data['startTime'] as Timestamp).toDate();
      } else if (data['startTime'] is String) {
        startTime = DateTime.tryParse(data['startTime']);
      }
      if (startTime != null &&
          startTime.year == today.year &&
          startTime.month == today.month &&
          startTime.day == today.day) {
        hasTodayClass = true;
        break;
      }
    }
    if (hasTodayClass) {
      await prefs.setBool(seedKey, true);
      return;
    }

    final class1Time = DateTime(today.year, today.month, today.day, 10, 0);
    final class1StartUtc = BranchTimezoneHelper.toUtc(class1Time, 'kyiv');
    final class1EndUtc = BranchTimezoneHelper.toUtc(
      class1Time.add(const Duration(hours: 1)),
      'kyiv',
    );
    final class1Id = 'class_olena_${class1Time.millisecondsSinceEpoch}';
    await firestore.collection('classes').doc(class1Id).set({
      'id': class1Id,
      'title': 'Групове плавання: Дельфіни',
      'category': 'Групове',
      'startTime': class1StartUtc.toIso8601String(),
      'endTime': class1EndUtc.toIso8601String(),
      'coachId': 'default_coach',
      'coachName': 'Олена Коваль',
      'lane': 'Доріжка 2',
      'maxCapacity': 8,
      'enrolledChildIds': <String>[],
      'attendedChildIds': <String>[],
      'branchId': 'kyiv',
      'organizationId': 'cityswim',
      'timezone': 'Europe/Kyiv',
      'locationId': 'kyiv_main',
      'poolId': 'pool_25m',
    }, SetOptions(merge: true));

    await prefs.setBool(seedKey, true);
  } catch (e) {
    debugPrint('Error in ensureDefaultClassesForCoachInFirestore: $e');
  }
}
