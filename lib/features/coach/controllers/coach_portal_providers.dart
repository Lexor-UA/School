import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/coach/presentation/coach_dashboard.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';

/// Реалтайм-документ профілю поточного тренера (ставки, налаштування).
/// Безпечно повертає порожню мапу у середовищах без ініціалізованого Firebase.
final coachScopedUserDocStreamProvider =
    StreamProvider<Map<String, dynamic>>((ref) {
  final user = ref.watch(authControllerProvider);
  if (user == null || user.id.isEmpty || Firebase.apps.isEmpty) {
    return Stream.value(const <String, dynamic>{});
  }
  try {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.id)
        .snapshots()
        .map((snap) => snap.data() ?? const <String, dynamic>{});
  } catch (_) {
    return Stream.value(const <String, dynamic>{});
  }
});

/// Розширений потік занять тренера для історичних періодів:
/// `1` — минулий місяць (обмежений за датою), `2` — увесь час.
/// Для `0` («Цей місяць») НЕ відкриває жодного додаткового стріму,
/// а перевикористовує вже активний `scheduleControllerProvider`.
final coachHistoricalClassesStreamProvider =
    StreamProvider.family<List<GroupClass>, int>((ref, period) {
  final user = ref.watch(authControllerProvider);
  if (period <= 0 || user == null || Firebase.apps.isEmpty) {
    return Stream.value(const <GroupClass>[]);
  }
  try {
    final coachBranch = user.branchId.trim();
    final isSingleBranchCoach =
        user.branchIds.length <= 1 && coachBranch.isNotEmpty;

    Query<Map<String, dynamic>> query =
        FirebaseFirestore.instance.collection('classes');
    if (isSingleBranchCoach) {
      query = query.where('branchId', isEqualTo: coachBranch);
    }
    if (period == 1) {
      final now = DateTime.now();
      final prevStartUtc = DateTime(now.year, now.month - 1, 1)
          .subtract(const Duration(days: 2))
          .toUtc()
          .toIso8601String();
      query = query.where('startTime', isGreaterThanOrEqualTo: prevStartUtc);
    }

    return query.snapshots().map((snap) {
      final result = <GroupClass>[];
      for (final d in snap.docs) {
        try {
          final data = Map<String, dynamic>.from(d.data());
          data['id'] = d.id;
          if (data['startTime'] is Timestamp) {
            data['startTime'] = (data['startTime'] as Timestamp)
                .toDate()
                .toUtc()
                .toIso8601String();
          }
          if (data['endTime'] is Timestamp) {
            data['endTime'] = (data['endTime'] as Timestamp)
                .toDate()
                .toUtc()
                .toIso8601String();
          }
          final gc = GroupClass.fromJson(data);
          final matchesBranch = coachBranch.isEmpty ||
              gc.branchId.isEmpty ||
              gc.branchId == coachBranch ||
              user.branchIds.contains(gc.branchId);
          if (matchesBranch && isClassForCoach(gc, user)) {
            result.add(gc);
          }
        } catch (_) {}
      }
      return result;
    });
  } catch (_) {
    return Stream.value(const <GroupClass>[]);
  }
});

/// Єдиний мемоізований провайдер занять тренера для `CoachProfileTab`.
final coachProfileClassesProvider =
    Provider.family<List<GroupClass>, int>((ref, selectedPeriod) {
  final user = ref.watch(authControllerProvider);
  if (user == null) return const <GroupClass>[];

  if (selectedPeriod == 0) {
    final scheduleAsync = ref.watch(scheduleControllerProvider);
    final allClasses =
        scheduleAsync.value ?? ScheduleController.cachedClasses ?? const <GroupClass>[];
    final coachBranch = user.branchId.trim();
    return allClasses.where((gc) {
      final matchesBranch = coachBranch.isEmpty ||
          gc.branchId.isEmpty ||
          gc.branchId == coachBranch ||
          user.branchIds.contains(gc.branchId);
      return matchesBranch && isClassForCoach(gc, user);
    }).toList();
  }

  final histAsync = ref.watch(coachHistoricalClassesStreamProvider(selectedPeriod));
  if (histAsync.hasValue) {
    return histAsync.value!;
  }
  // Миттєвий фолбек із кешу розкладу поки довантажується архів
  final fallback = ref.watch(scheduleControllerProvider).value ??
      ScheduleController.cachedClasses ??
      const <GroupClass>[];
  final coachBranch = user.branchId.trim();
  return fallback.where((gc) {
    final matchesBranch = coachBranch.isEmpty ||
        gc.branchId.isEmpty ||
        gc.branchId == coachBranch ||
        user.branchIds.contains(gc.branchId);
    return matchesBranch && isClassForCoach(gc, user);
  }).toList();
});

/// Попередньо розпарсений запис плавця (дитина або дорослий клієнт) для `CoachSwimmersTab`.
class CoachSwimmerEntry {
  final String id;
  final String name;
  final String nameLower;
  final bool isAdult;
  final Child? child;
  final int? age;
  final String branchId;

  const CoachSwimmerEntry({
    required this.id,
    required this.name,
    required this.nameLower,
    required this.isAdult,
    this.child,
    this.age,
    required this.branchId,
  });
}

class CoachSwimmerDirectoryData {
  final bool isLoading;
  final List<CoachSwimmerEntry> allSwimmers;
  final Map<String, CoachSwimmerEntry> byId;

  const CoachSwimmerDirectoryData({
    required this.isLoading,
    required this.allSwimmers,
    required this.byId,
  });

  static const empty = CoachSwimmerDirectoryData(
    isLoading: false,
    allSwimmers: <CoachSwimmerEntry>[],
    byId: <String, CoachSwimmerEntry>{},
  );
}

String _resolveCoachBranchScopeKey(AppUser? coach) {
  if (coach == null) return '__anon__';
  final coachBranch = coach.branchId.trim().toLowerCase();
  final branches = <String>{
    if (coachBranch.isNotEmpty) coachBranch,
    for (final b in coach.branchIds)
      if (b.trim().isNotEmpty) b.trim().toLowerCase(),
  }.toList()
    ..sort();
  return branches.isEmpty ? 'kyiv' : branches.join(',');
}

final _coachScopedChildrenStreamProvider =
    StreamProvider.family<List<CoachSwimmerEntry>, String>((ref, scopeKey) {
  if (Firebase.apps.isEmpty || scopeKey == '__anon__') {
    return Stream.value(const <CoachSwimmerEntry>[]);
  }
  try {
    final branches = scopeKey.split(',').where((s) => s.isNotEmpty).toList();
    final singleNonKyiv =
        branches.length == 1 && branches.first != 'kyiv' ? branches.first : null;

    Query<Map<String, dynamic>> query =
        FirebaseFirestore.instance.collection('children');
    if (singleNonKyiv != null) {
      query = query.where('branchId', isEqualTo: singleNonKyiv);
    }

    return query.snapshots().map((snap) {
      final branchSet = branches.toSet();
      final result = <CoachSwimmerEntry>[];
      for (final d in snap.docs) {
        try {
          final raw = d.data();
          final bId = ((raw['branchId'] as String?) ?? 'kyiv').trim().toLowerCase();
          if (branchSet.isNotEmpty && !branchSet.contains(bId)) continue;
          final data = Map<String, dynamic>.from(raw);
          data['id'] = d.id;
          final child = Child.fromJson(data);
          result.add(
            CoachSwimmerEntry(
              id: d.id,
              name: child.name,
              nameLower: child.name.toLowerCase(),
              isAdult: false,
              child: child,
              age: child.currentAge ?? child.age,
              branchId: bId,
            ),
          );
        } catch (_) {}
      }
      return result;
    });
  } catch (_) {
    return Stream.value(const <CoachSwimmerEntry>[]);
  }
});

final _coachScopedAdultClientsStreamProvider =
    StreamProvider.family<List<CoachSwimmerEntry>, String>((ref, scopeKey) {
  if (Firebase.apps.isEmpty || scopeKey == '__anon__') {
    return Stream.value(const <CoachSwimmerEntry>[]);
  }
  try {
    final branches = scopeKey.split(',').where((s) => s.isNotEmpty).toList();
    final singleNonKyiv =
        branches.length == 1 && branches.first != 'kyiv' ? branches.first : null;

    Query<Map<String, dynamic>> query = FirebaseFirestore.instance
        .collection('users')
        .where('role', whereIn: ['parent', 'client']);
    if (singleNonKyiv != null) {
      query = query.where('branchId', isEqualTo: singleNonKyiv);
    }

    return query.snapshots().map((snap) {
      final branchSet = branches.toSet();
      final now = DateTime.now();
      final result = <CoachSwimmerEntry>[];
      for (final d in snap.docs) {
        try {
          final raw = d.data();
          final bId = ((raw['branchId'] as String?) ?? 'kyiv').trim().toLowerCase();
          if (branchSet.isNotEmpty && !branchSet.contains(bId)) continue;
          final name = (raw['name'] as String? ?? '').trim();
          if (name.isEmpty) continue;

          int? age;
          final rawBirth = raw['birthDate'];
          if (rawBirth != null) {
            try {
              final DateTime birth = rawBirth is Timestamp
                  ? rawBirth.toDate()
                  : DateTime.parse(rawBirth.toString());
              int a = now.year - birth.year;
              if (now.month < birth.month ||
                  (now.month == birth.month && now.day < birth.day)) {
                a--;
              }
              age = a;
            } catch (_) {}
          }
          age ??= int.tryParse(raw['age']?.toString() ?? '');

          result.add(
            CoachSwimmerEntry(
              id: d.id,
              name: name,
              nameLower: name.toLowerCase(),
              isAdult: true,
              age: age,
              branchId: raw['branchId']?.toString() ?? '',
            ),
          );
        } catch (_) {}
      }
      return result;
    });
  } catch (_) {
    return Stream.value(const <CoachSwimmerEntry>[]);
  }
});

/// Мемоізований каталог усіх дітей та дорослих плавців філії тренера.
/// Парсинг `Child.fromJson`, віку та сортування виконуються лише 1 раз на snapshot Firestore.
final coachSwimmerDirectoryProvider = Provider<CoachSwimmerDirectoryData>((ref) {
  final coach = ref.watch(authControllerProvider);
  final scopeKey = _resolveCoachBranchScopeKey(coach);
  if (scopeKey == '__anon__' || Firebase.apps.isEmpty) {
    return CoachSwimmerDirectoryData.empty;
  }

  final childrenAsync = ref.watch(_coachScopedChildrenStreamProvider(scopeKey));
  final adultsAsync = ref.watch(_coachScopedAdultClientsStreamProvider(scopeKey));

  final isLoading =
      (childrenAsync.isLoading && !childrenAsync.hasValue) ||
      (adultsAsync.isLoading && !adultsAsync.hasValue);

  final children = childrenAsync.value ?? const <CoachSwimmerEntry>[];
  final adults = adultsAsync.value ?? const <CoachSwimmerEntry>[];

  final merged = <CoachSwimmerEntry>[...children, ...adults]
    ..sort((a, b) => a.name.compareTo(b.name));

  final byId = <String, CoachSwimmerEntry>{
    for (final entry in merged) entry.id: entry,
  };

  return CoachSwimmerDirectoryData(
    isLoading: isLoading,
    allSwimmers: merged,
    byId: byId,
  );
});
