import 'dart:async';
import 'package:collection/collection.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/admin/models/admin_task.dart';
import 'package:swimming_school_app/features/admin/models/activity_log.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/features/tenancy/utils/branch_timezone_helper.dart';

part 'admin_dashboard_controller.g.dart';

class BranchSummaryMetric {
  final String branchId;
  final String branchName;
  final String currencySymbol;
  final String flagEmoji;
  final int activeClientsCount;
  final int todayClassesCount;
  final int totalCoachesCount;
  final int ongoingClassesCount;
  final int unpaidSubscriptions;

  const BranchSummaryMetric({
    required this.branchId,
    required this.branchName,
    required this.currencySymbol,
    required this.flagEmoji,
    required this.activeClientsCount,
    required this.todayClassesCount,
    required this.totalCoachesCount,
    required this.ongoingClassesCount,
    required this.unpaidSubscriptions,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BranchSummaryMetric &&
        other.branchId == branchId &&
        other.branchName == branchName &&
        other.currencySymbol == currencySymbol &&
        other.flagEmoji == flagEmoji &&
        other.activeClientsCount == activeClientsCount &&
        other.todayClassesCount == todayClassesCount &&
        other.totalCoachesCount == totalCoachesCount &&
        other.ongoingClassesCount == ongoingClassesCount &&
        other.unpaidSubscriptions == unpaidSubscriptions;
  }

  @override
  int get hashCode => Object.hash(
        branchId,
        branchName,
        currencySymbol,
        flagEmoji,
        activeClientsCount,
        todayClassesCount,
        totalCoachesCount,
        ongoingClassesCount,
        unpaidSubscriptions,
      );
}

class AdminDashboardState {
  final List<GroupClass> todayClasses;
  final int activeUpcomingClassesCount;
  final int activeClientsCount;
  final int totalCoachesCount;
  final int todayClientsCount;
  final int todayCoachesCount;
  final int unpaidSubscriptions;
  final int newRequests;
  final int missedCalls;
  final GroupClass? nearestClass;
  final List<AdminTask> tasks;
  final List<ActivityLog> recentActions;

  // Live pool telemetry
  final int ongoingClassesCount;
  final int ongoingClientsCount;
  final int ongoingCoachesCount;
  final List<GroupClass> ongoingClasses;

  // Multi-Tenancy branch breakdown
  final Map<String, BranchSummaryMetric> branchMetrics;

  AdminDashboardState({
    this.todayClasses = const [],
    this.activeUpcomingClassesCount = 0,
    this.activeClientsCount = 0,
    this.totalCoachesCount = 0,
    this.todayClientsCount = 0,
    this.todayCoachesCount = 0,
    this.unpaidSubscriptions = 0,
    this.newRequests = 0,
    this.missedCalls = 0,
    this.nearestClass,
    this.tasks = const [],
    this.recentActions = const [],
    this.ongoingClassesCount = 0,
    this.ongoingClientsCount = 0,
    this.ongoingCoachesCount = 0,
    this.ongoingClasses = const [],
    this.branchMetrics = const {},
  });

  static const _listEq = ListEquality();
  static const _mapEq = MapEquality();

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AdminDashboardState &&
        other.activeUpcomingClassesCount == activeUpcomingClassesCount &&
        other.activeClientsCount == activeClientsCount &&
        other.totalCoachesCount == totalCoachesCount &&
        other.todayClientsCount == todayClientsCount &&
        other.todayCoachesCount == todayCoachesCount &&
        other.unpaidSubscriptions == unpaidSubscriptions &&
        other.newRequests == newRequests &&
        other.missedCalls == missedCalls &&
        other.ongoingClassesCount == ongoingClassesCount &&
        other.ongoingClientsCount == ongoingClientsCount &&
        other.ongoingCoachesCount == ongoingCoachesCount &&
        other.nearestClass == nearestClass &&
        _listEq.equals(other.todayClasses, todayClasses) &&
        _listEq.equals(other.ongoingClasses, ongoingClasses) &&
        _listEq.equals(other.tasks, tasks) &&
        _listEq.equals(other.recentActions, recentActions) &&
        _mapEq.equals(other.branchMetrics, branchMetrics);
  }

  @override
  int get hashCode => Object.hash(
        activeUpcomingClassesCount,
        activeClientsCount,
        totalCoachesCount,
        todayClientsCount,
        todayCoachesCount,
        unpaidSubscriptions,
        newRequests,
        missedCalls,
        ongoingClassesCount,
        ongoingClientsCount,
        ongoingCoachesCount,
        nearestClass,
        _listEq.hash(todayClasses),
        _listEq.hash(ongoingClasses),
        _listEq.hash(tasks),
        _listEq.hash(recentActions),
        _mapEq.hash(branchMetrics),
      );
}



@riverpod
Stream<List<ActivityLog>> recentActions(Ref ref) {
  if (Firebase.apps.isEmpty) return Stream.value(const []);
  final tenancyState = ref.watch(tenancyControllerProvider);
  final activeBranchId = tenancyState.activeBranchId;
  final isAllLocations = tenancyState.isAllLocationsSelected;

  Query<Map<String, dynamic>> query = FirebaseFirestore.instance.collection('activity_logs');
  // Server-side filter for non-default branches so high Kyiv volume never evicts Vienna/3rd+ branch logs from .limit(100)
  if (!isAllLocations && activeBranchId != null && activeBranchId != 'kyiv') {
    query = query.where('branchId', isEqualTo: activeBranchId);
  }

  return query
      .orderBy('timestamp', descending: true)
      .limit(100)
      .snapshots()
      .map((snapshot) {
    final List<ActivityLog> list = [];
    for (final doc in snapshot.docs) {
      final data = Map<String, dynamic>.from(doc.data());
      final docBranchId = data['branchId'] as String?;
      if (!isAllLocations && activeBranchId != null) {
        final effectiveBranch = (docBranchId == null || docBranchId.isEmpty) ? 'kyiv' : docBranchId;
        if (effectiveBranch != activeBranchId) continue;
      }
      data['id'] = doc.id;
      // Convert Firestore Timestamp to IsoString for Freezed
      if (data['timestamp'] is Timestamp) {
         data['timestamp'] = (data['timestamp'] as Timestamp).toDate().toIso8601String();
      } else if (data['timestamp'] is! String) {
         data['timestamp'] = DateTime.now().toIso8601String();
      }
      list.add(ActivityLog.fromJson(data));
    }
    return list;
  });
}

@riverpod
Stream<List<AdminTask>> adminTasks(Ref ref) {
  if (Firebase.apps.isEmpty) return Stream.value(const []);
  final tenancyState = ref.watch(tenancyControllerProvider);
  final activeBranchId = tenancyState.activeBranchId;
  final isAllLocations = tenancyState.isAllLocationsSelected;

  Query<Map<String, dynamic>> query = FirebaseFirestore.instance.collection('admin_tasks');
  if (!isAllLocations && activeBranchId != null && activeBranchId != 'kyiv') {
    query = query.where('branchId', isEqualTo: activeBranchId);
  }

  return query
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((snapshot) {
    final List<AdminTask> list = [];
    for (final doc in snapshot.docs) {
      final data = Map<String, dynamic>.from(doc.data());
      final docBranchId = data['branchId'] as String?;
      if (!isAllLocations && activeBranchId != null) {
        final effectiveBranch = (docBranchId == null || docBranchId.isEmpty) ? 'kyiv' : docBranchId;
        if (effectiveBranch != activeBranchId) continue;
      }
      data['id'] = doc.id;
      if (data['createdAt'] is Timestamp) {
         data['createdAt'] = (data['createdAt'] as Timestamp).toDate().toIso8601String();
      }
      list.add(AdminTask.fromJson(data));
    }
    return list;
  });
}

@riverpod
Stream<int> unpaidSubscriptionsCount(Ref ref) async* {
  final subs = await ref.watch(allSubscriptionsProvider.future);
  yield countExhaustedSubscriptionOwners(subs);
}

int countExhaustedSubscriptionOwners(Iterable<Subscription> subs) {
  final activeOwnerKeys = <String>{};
  final exhaustedOwnerKeys = <String>{};
  for (final s in subs) {
    if (s.pendingApproval) continue;
    final ownerKey = '${s.userId}::${(s.ownerName ?? '').trim().toLowerCase()}';
    if (s.isActive && s.remainingClasses > 0) {
      activeOwnerKeys.add(ownerKey);
    } else if (s.remainingClasses <= 0) {
      exhaustedOwnerKeys.add(ownerKey);
    }
  }
  return exhaustedOwnerKeys.difference(activeOwnerKeys).length;
}

@riverpod
Stream<List<Subscription>> allSubscriptions(Ref ref) {
  if (Firebase.apps.isEmpty) return Stream.value(const []);
  final tenancyState = ref.watch(tenancyControllerProvider);
  final activeBranchId = tenancyState.activeBranchId;
  final isAllLocations = tenancyState.isAllLocationsSelected;

  Query<Map<String, dynamic>> query = FirebaseFirestore.instance.collection('subscriptions');

  if (!isAllLocations && activeBranchId != null) {
    query = query.where('branchId', isEqualTo: activeBranchId);
  }

  return query.snapshots().map((snapshot) {
    final List<Subscription> list = [];
    for (final doc in snapshot.docs) {
      if (doc.id == 'demo_sub_1') {
        continue;
      }
      try {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        // Convert expiryDate
        if (data['expiryDate'] is Timestamp) {
           data['expiryDate'] = (data['expiryDate'] as Timestamp).toDate().toIso8601String();
        }
        final sub = Subscription.fromJson(data);
        if (isAllLocations || sub.branchId == activeBranchId) {
          list.add(sub);
        }
      } catch (_) {}
    }
    return list;
  });
}

final adminAllCoachDocsProvider =
    StreamProvider<List<QueryDocumentSnapshot<Map<String, dynamic>>>>((ref) {
  if (Firebase.apps.isEmpty) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('users')
      .where('role', isEqualTo: 'coach')
      .snapshots()
      .map((snapshot) => snapshot.docs);
});

@riverpod
Stream<List<AppUser>> coaches(Ref ref) async* {
  final tenancyState = ref.watch(tenancyControllerProvider);
  final activeBranchId = tenancyState.activeBranchId;
  final isAllLocations = tenancyState.isAllLocationsSelected;
  final docs = await ref.watch(adminAllCoachDocsProvider.future);

  final List<AppUser> list = [];
  for (final doc in docs) {
    try {
      final raw = doc.data();
      if (raw['role'] != 'coach') continue;
      final data = Map<String, dynamic>.from(raw);
      data['id'] = doc.id;
      final coach = AppUser.fromJson(data);
      if (isAllLocations ||
          coach.branchId == activeBranchId ||
          coach.branchIds.contains(activeBranchId)) {
        list.add(coach);
      }
    } catch (_) {}
  }
  yield list;
}

final adminAllClassesProvider = StreamProvider.autoDispose<List<GroupClass>>((ref) {
  if (Firebase.apps.isEmpty) return Stream.value(const []);
  final tenancyState = ref.watch(tenancyControllerProvider);
  final activeBranchId = tenancyState.activeBranchId;
  final isAllLocations = tenancyState.isAllLocationsSelected;

  final now = DateTime.now();
  final startOfDayUtcIso = DateTime(now.year, now.month, now.day)
      .toUtc()
      .subtract(const Duration(hours: 12))
      .toIso8601String();

  Query<Map<String, dynamic>> query = FirebaseFirestore.instance.collection('classes');
  if (!isAllLocations && activeBranchId != null && activeBranchId.isNotEmpty) {
    query = query.where('branchId', isEqualTo: activeBranchId);
  }

  return query
      .where('startTime', isGreaterThanOrEqualTo: startOfDayUtcIso)
      .snapshots()
      .map((snapshot) {
    final List<GroupClass> list = [];
    for (final doc in snapshot.docs) {
      try {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        final groupClass = GroupClass.fromJson(data);
        if (isAllLocations || groupClass.branchId == activeBranchId) {
          list.add(groupClass);
        }
      } catch (_) {}
    }
    return list;
  });
});

final adminAllUsersDocsProvider = StreamProvider<List<QueryDocumentSnapshot<Map<String, dynamic>>>>((ref) {
  if (Firebase.apps.isEmpty) return Stream.value(const []);
  final tenancyState = ref.watch(tenancyControllerProvider);
  final activeBranchId = tenancyState.activeBranchId;
  final isAllLocations = tenancyState.isAllLocationsSelected;

  Query<Map<String, dynamic>> query = FirebaseFirestore.instance.collection('users');
  if (!isAllLocations && activeBranchId != null && activeBranchId.isNotEmpty && activeBranchId != 'kyiv') {
    query = query.where('branchId', isEqualTo: activeBranchId);
  }
  return query.snapshots().map((snapshot) => snapshot.docs);
});

final adminParentsProvider = StreamProvider.autoDispose<List<AppUser>>((ref) async* {
  final tenancyState = ref.watch(tenancyControllerProvider);
  final activeBranchId = tenancyState.activeBranchId;
  final isAllLocations = tenancyState.isAllLocationsSelected;
  final docs = await ref.watch(adminAllUsersDocsProvider.future);

  final List<AppUser> list = [];
  for (final doc in docs) {
    try {
      final raw = doc.data();
      if (raw['role'] != 'parent') continue;
      final data = Map<String, dynamic>.from(raw);
      data['id'] = doc.id;
      final parent = AppUser.fromJson(data);
      if (isAllLocations || parent.branchId == activeBranchId) {
        list.add(parent);
      }
    } catch (_) {}
  }
  yield list;
});

final adminAllChildrenProvider = StreamProvider<List<Map<String, dynamic>>>((ref) {
  if (Firebase.apps.isEmpty) return Stream.value(const []);
  final tenancyState = ref.watch(tenancyControllerProvider);
  final activeBranchId = tenancyState.activeBranchId;
  final isAllLocations = tenancyState.isAllLocationsSelected;

  Query<Map<String, dynamic>> query = FirebaseFirestore.instance.collection('children');
  if (!isAllLocations && activeBranchId != null && activeBranchId.isNotEmpty && activeBranchId != 'kyiv') {
    query = query.where('branchId', isEqualTo: activeBranchId);
  }

  return query.snapshots().map((snapshot) {
    return snapshot.docs.map((doc) {
      final data = Map<String, dynamic>.from(doc.data());
      data['id'] = doc.id;
      return data;
    }).toList();
  });
});

final liveClockProvider = StreamProvider.autoDispose<DateTime>((ref) {
  return Stream.periodic(const Duration(seconds: 60), (_) => DateTime.now());
});

class AdminStudentAvatarInfo {
  final String initials;
  final String? avatarUrl;

  const AdminStudentAvatarInfo({
    required this.initials,
    this.avatarUrl,
  });
}

String _computeStudentInitials(String rawName) {
  final cleanName = rawName.trim();
  if (cleanName.isEmpty || cleanName.toLowerCase() == 'user') {
    return 'У';
  }
  final parts = cleanName.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.length >= 2) {
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }
  return cleanName.length >= 2
      ? cleanName.substring(0, 2).toUpperCase()
      : cleanName.toUpperCase();
}

final adminStudentAvatarLookupProvider =
    Provider<Map<String, AdminStudentAvatarInfo>>((ref) {
  final children = ref.watch(adminAllChildrenProvider).value ?? const <Map<String, dynamic>>[];
  final userDocs = ref.watch(adminAllUsersDocsProvider).value ??
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];

  final map = <String, AdminStudentAvatarInfo>{};
  for (final u in userDocs) {
    final d = u.data();
    final name = (d['name'] as String?) ?? (d['displayName'] as String?) ?? '';
    map[u.id] = AdminStudentAvatarInfo(
      initials: _computeStudentInitials(name),
      avatarUrl: d['avatarUrl'] as String?,
    );
  }
  for (final c in children) {
    final id = c['id'] as String?;
    if (id == null || id.isEmpty) continue;
    final name = (c['name'] as String?) ?? '';
    map[id] = AdminStudentAvatarInfo(
      initials: _computeStudentInitials(name),
      avatarUrl: c['avatarUrl'] as String?,
    );
  }
  return map;
});

class AdminIndexedClientEntry {
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final String id;
  final String searchBlob;
  final bool hasActiveSub;
  final String branchId;
  final bool hasDiscounts;
  final int? age;

  const AdminIndexedClientEntry({
    required this.doc,
    required this.id,
    required this.searchBlob,
    required this.hasActiveSub,
    required this.branchId,
    required this.hasDiscounts,
    this.age,
  });
}

class AdminIndexedClientsData {
  final List<AdminIndexedClientEntry> allClients;
  final Map<String, List<Map<String, dynamic>>> childrenByParent;
  final Map<String, List<Subscription>> subsByUserId;
  final int totalCount;
  final int withSubCount;
  final int withoutSubCount;
  final bool isLoading;
  final bool hasError;
  final Object? error;

  const AdminIndexedClientsData({
    required this.allClients,
    required this.childrenByParent,
    required this.subsByUserId,
    required this.totalCount,
    required this.withSubCount,
    required this.withoutSubCount,
    required this.isLoading,
    required this.hasError,
    this.error,
  });
}

final adminIndexedClientsProvider = Provider<AdminIndexedClientsData>((ref) {
  final tenancyState = ref.watch(tenancyControllerProvider);
  final activeBranchId = tenancyState.activeBranchId;
  final isAllLocations = tenancyState.isAllLocationsSelected;

  final usersAsync = ref.watch(adminAllUsersDocsProvider);
  final allChildren = ref.watch(adminAllChildrenProvider).value ?? const <Map<String, dynamic>>[];
  final allSubscriptions = ref.watch(allSubscriptionsProvider).value ?? const <Subscription>[];

  if (usersAsync.hasError && !usersAsync.hasValue) {
    return AdminIndexedClientsData(
      allClients: const [],
      childrenByParent: const {},
      subsByUserId: const {},
      totalCount: 0,
      withSubCount: 0,
      withoutSubCount: 0,
      isLoading: false,
      hasError: true,
      error: usersAsync.error,
    );
  }

  final Map<String, List<Map<String, dynamic>>> childrenByParent = {};
  for (final child in allChildren) {
    final pId = child['parentId'] as String?;
    if (pId != null) {
      (childrenByParent[pId] ??= []).add(child);
    }
  }

  final now = DateTime.now();
  final Map<String, List<Subscription>> subsByUserId = {};
  final Set<String> activeUserIds = {};
  for (final s in allSubscriptions) {
    (subsByUserId[s.userId] ??= []).add(s);
    if (s.isActive &&
        s.remainingClasses > 0 &&
        (s.expiryDate == null || s.expiryDate!.isAfter(now))) {
      activeUserIds.add(s.userId);
    }
  }

  final rawDocs = usersAsync.value ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  final List<AdminIndexedClientEntry> entries = [];
  int withSubCount = 0;

  for (final c in rawDocs) {
    final d = c.data();
    final role = (d['role'] as String?)?.toLowerCase();
    final isStaffAlias = d['aliasOf'] != null && d['aliasOf'] != c.id && d['aliasOf'] != d['id'];
    if (role == 'coach' ||
        role == 'admin' ||
        role == 'owner' ||
        role == 'superadmin' ||
        role == 'staff_auth' ||
        isStaffAlias) {
      continue;
    }

    final bId = d['branchId'] as String? ?? 'kyiv';
    if (!isAllLocations && activeBranchId != null) {
      final bIds = (d['branchIds'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [bId];
      if (bId != activeBranchId && !bIds.contains(activeBranchId)) {
        continue;
      }
    }

    final nameLower = (d['name'] ?? d['displayName'] ?? '').toString().toLowerCase();
    final loginLower = (d['loginId'] ?? '').toString().toLowerCase();
    final phoneLower = (d['phone'] ?? '').toString().toLowerCase();
    final hasActiveSub = activeUserIds.contains(c.id);
    if (hasActiveSub) withSubCount++;

    final age = d['age'] is int ? d['age'] as int : int.tryParse(d['age']?.toString() ?? '');
    final hasDiscounts = (d['subscriptionDiscounts'] as List<dynamic>? ?? const []).isNotEmpty;

    entries.add(
      AdminIndexedClientEntry(
        doc: c,
        id: c.id,
        searchBlob: '$nameLower $loginLower $phoneLower',
        hasActiveSub: hasActiveSub,
        branchId: bId,
        hasDiscounts: hasDiscounts,
        age: age,
      ),
    );
  }

  final totalCount = entries.length;
  final withoutSubCount = (totalCount - withSubCount).clamp(0, totalCount);

  return AdminIndexedClientsData(
    allClients: entries,
    childrenByParent: childrenByParent,
    subsByUserId: subsByUserId,
    totalCount: totalCount,
    withSubCount: withSubCount,
    withoutSubCount: withoutSubCount,
    isLoading: usersAsync.isLoading && !usersAsync.hasValue,
    hasError: false,
  );
});

@riverpod
AdminDashboardState adminDashboard(Ref ref) {
  // Re-evaluate current timestamp every 60s so ongoing classes automatically trigger
  ref.watch(liveClockProvider);

  // Pre-warm users, coaches & children streams so Admin sub-screens open with 0ms delay
  ref.watch(adminAllUsersDocsProvider);
  ref.watch(adminAllCoachDocsProvider);
  ref.watch(adminAllChildrenProvider);

  final tenancyState = ref.watch(tenancyControllerProvider);
  final recentActionsList = ref.watch(recentActionsProvider).value ?? [];
  final tasksList = ref.watch(adminTasksProvider).value ?? [];
  final coachesList = ref.watch(coachesProvider).value ?? [];
  final allSubs = ref.watch(allSubscriptionsProvider).value ?? [];
  final allClassesList = ref.watch(adminAllClassesProvider).value ?? [];
  final parentsList = ref.watch(adminParentsProvider).value ?? [];

  final now = DateTime.now();
  final nowUtc = now.toUtc();

  DateTime nowForClass(GroupClass c) {
    if (!c.startTime.isUtc) return now;
    return BranchTimezoneHelper.toBranchLocalTime(
      nowUtc,
      c.timezone.isNotEmpty ? c.timezone : c.branchId,
    );
  }

  // Derived today classes from allClassesList using branch local time
  final todayClassesList = allClassesList.where((c) {
    final bStart = c.branchStartTime;
    final bNow = nowForClass(c);
    return bStart.year == bNow.year &&
           bStart.month == bNow.month &&
           bStart.day == bNow.day;
  }).toList()..sort((a, b) => a.branchStartTime.compareTo(b.branchStartTime));

  // 1. Активні та майбутні заняття (ті, що ще не закінчились)
  final activeUpcomingClasses = allClassesList.where((c) => c.branchEndTime.isAfter(nowForClass(c))).toList();
  activeUpcomingClasses.sort((a, b) => a.branchStartTime.compareTo(b.branchStartTime));

  // 2. Найближче заняття (серед майбутніх або поточних)
  final GroupClass? nearest = activeUpcomingClasses.isNotEmpty ? activeUpcomingClasses.first : null;

  // 3. Активні клієнти (унікальні користувачі з дійсним абонементом > 0 занять)
  final Set<String> activeClientIds = {};
  for (final sub in allSubs) {
    if (sub.isActive && sub.remainingClasses > 0) {
      activeClientIds.add(sub.userId);
    }
  }

  // 4. Загальна кількість тренерів
  final int totalCoaches = coachesList.length;

  // Calculate unique clients and coaches for today (backward compat)
  final Set<String> uniqueClientsToday = {};
  final Set<String> uniqueCoachesToday = {};
  for (final c in todayClassesList) {
    uniqueCoachesToday.add(c.coachId);
    uniqueClientsToday.addAll(c.enrolledChildIds);
  }

  final Set<String> activeOwnerKeys = {};
  for (final sub in allSubs) {
    final bool isSubActiveOrPending = (sub.isActive &&
            sub.remainingClasses > 0 &&
            (sub.expiryDate == null || !now.isAfter(sub.expiryDate!))) ||
        sub.pendingApproval;
    if (isSubActiveOrPending) {
      activeOwnerKeys.add('${sub.userId}_${(sub.ownerName ?? '').trim().toLowerCase()}');
    }
  }

  // Fetch inactive subscriptions for auto-tasks (only if owner has no active replacement subscription)
  final inactiveSubs = allSubs.where((s) {
    final key = '${s.userId}_${(s.ownerName ?? '').trim().toLowerCase()}';
    if (activeOwnerKeys.contains(key)) return false;
    return !s.isActive || s.remainingClasses == 0;
  }).toList();
  
  final List<AdminTask> autoTasks = inactiveSubs.map((sub) {
    final ownerName = (sub.ownerName != null && sub.ownerName!.trim().isNotEmpty)
        ? sub.ownerName!.trim()
        : 'common.unknown'.tr();
    return AdminTask(
      id: 'auto_${sub.id}',
      title: 'admin.remind_payment_task_title'.tr(),
      subtitle: 'admin.remind_payment_task_subtitle'.tr(namedArgs: {'name': ownerName}),
      priority: TaskPriority.urgent,
      createdAt: sub.expiryDate ?? DateTime(now.year, now.month, now.day),
      isAutoGenerated: true,
    );
  }).toList();

  // Combine auto tasks with manual tasks (auto tasks first)
  final List<AdminTask> combinedTasks = [...autoTasks, ...tasksList];

  // 1. Активні заняття, які ПРЯМО ЗАРАЗ проводяться у басейні (live in pool)
  final ongoingClasses = allClassesList.where((c) {
    final bNow = nowForClass(c);
    return (bNow.isAfter(c.branchStartTime) || bNow.isAtSameMomentAs(c.branchStartTime)) &&
           (bNow.isBefore(c.branchEndTime) || bNow.isAtSameMomentAs(c.branchEndTime));
  }).toList();

  // 2. Клієнти (діти/учні), які займаються прямо зараз
  final Set<String> ongoingClientIds = {};
  for (final c in ongoingClasses) {
    ongoingClientIds.addAll(c.enrolledChildIds);
  }

  // 3. Тренери, які працюють прямо зараз (проводять поточні заняття)
  final Set<String> ongoingCoachIds = {};
  for (final c in ongoingClasses) {
    if (c.coachId.isNotEmpty &&
        c.coachId != 'unassigned' &&
        !c.coachName.toLowerCase().contains('не призначен')) {
      ongoingCoachIds.add(c.coachId);
    }
  }

  // Calculate unpaid items synchronized with PaymentSheet (inactive/expired subs + parents without subs)
  final Set<String> uniqueUnpaidKeys = {};
  final Set<String> usersWithAnySub = {};
  for (final sub in allSubs) {
    usersWithAnySub.add(sub.userId);
    final ownerKey = '${sub.userId}_${(sub.ownerName ?? '').trim().toLowerCase()}';
    if (activeOwnerKeys.contains(ownerKey)) continue;
    final bool isInactive = !sub.isActive ||
        sub.remainingClasses <= 0 ||
        (sub.expiryDate != null && now.isAfter(sub.expiryDate!));
    if (isInactive) {
      uniqueUnpaidKeys.add(ownerKey);
    }
  }
  for (final parent in parentsList) {
    if (!usersWithAnySub.contains(parent.id)) {
      uniqueUnpaidKeys.add('${parent.id}_${parent.name.trim().toLowerCase()}');
    }
  }
  final int unpaidCount = uniqueUnpaidKeys.length;

  // Calculate per-branch metrics for Owner / Multi-tenancy view across all available branches
  final Map<String, BranchSummaryMetric> branchBreakdown = {};
  final branchesToSummarize = tenancyState.availableBranches.isNotEmpty
      ? tenancyState.availableBranches
      : Branch.defaultBranches;
  for (final branch in branchesToSummarize) {
    final bClasses = allClassesList.where((c) => c.branchId == branch.id).toList();
    final bToday = todayClassesList.where((c) => c.branchId == branch.id).toList();
    final bCoaches = coachesList.where((u) => u.branchId == branch.id || u.branchIds.contains(branch.id)).toList();
    final bSubs = allSubs.where((s) => s.branchId == branch.id).toList();
    final bOngoing = bClasses.where((c) {
      final bNow = nowForClass(c);
      return (bNow.isAfter(c.branchStartTime) || bNow.isAtSameMomentAs(c.branchStartTime)) &&
             (bNow.isBefore(c.branchEndTime) || bNow.isAtSameMomentAs(c.branchEndTime));
    }).toList();

    final Set<String> bActiveClientIds = {};
    for (final sub in bSubs) {
      if (sub.isActive && sub.remainingClasses > 0) {
        bActiveClientIds.add(sub.userId);
      }
    }

    final Set<String> bUnpaid = {};
    final Set<String> bUsersWithAnySub = {};
    for (final sub in bSubs) {
      bUsersWithAnySub.add(sub.userId);
      final ownerKey = '${sub.userId}_${(sub.ownerName ?? '').trim().toLowerCase()}';
      if (activeOwnerKeys.contains(ownerKey)) continue;
      final bool isInactive = !sub.isActive ||
          sub.remainingClasses <= 0 ||
          (sub.expiryDate != null && now.isAfter(sub.expiryDate!));
      if (isInactive) {
        bUnpaid.add(ownerKey);
      }
    }
    for (final parent in parentsList) {
      final pBranch = parent.branchId.trim().isEmpty
          ? 'kyiv'
          : parent.branchId.trim().toLowerCase();
      if (pBranch == branch.id.toLowerCase() && !bUsersWithAnySub.contains(parent.id)) {
        bUnpaid.add('${parent.id}_${parent.name.trim().toLowerCase()}');
      }
    }

    branchBreakdown[branch.id] = BranchSummaryMetric(
      branchId: branch.id,
      branchName: branch.name,
      currencySymbol: branch.currencySymbol,
      flagEmoji: branch.flagEmoji,
      activeClientsCount: bActiveClientIds.length,
      todayClassesCount: bToday.length,
      totalCoachesCount: bCoaches.length,
      ongoingClassesCount: bOngoing.length,
      unpaidSubscriptions: bUnpaid.length,
    );
  }

  return AdminDashboardState(
    todayClasses: todayClassesList,
    activeUpcomingClassesCount: activeUpcomingClasses.length,
    activeClientsCount: activeClientIds.length,
    totalCoachesCount: totalCoaches,
    todayClientsCount: uniqueClientsToday.length,
    todayCoachesCount: uniqueCoachesToday.length,
    unpaidSubscriptions: unpaidCount,
    newRequests: 0,
    missedCalls: 0,
    nearestClass: nearest,
    tasks: combinedTasks,
    recentActions: recentActionsList,
    ongoingClassesCount: ongoingClasses.length,
    ongoingClientsCount: ongoingClientIds.length,
    ongoingCoachesCount: ongoingCoachIds.length,
    ongoingClasses: ongoingClasses,
    branchMetrics: branchBreakdown,
  );
}

// Helper to add actions
Future<void> logAdminAction(String action, String adminId, {String? branchId}) async {
  String resolvedBranchId = (branchId ?? '').trim().toLowerCase();
  if (resolvedBranchId.isEmpty && adminId.trim().isNotEmpty) {
    try {
      final adminDoc = await FirebaseFirestore.instance.collection('users').doc(adminId).get();
      final adminData = adminDoc.data();
      final role = (adminData?['role'] as String? ?? '').trim();
      if (role == 'owner' || role == 'superAdmin') {
        final prefs = await SharedPreferences.getInstance();
        final selected = (prefs.getString('selected_branch_id') ?? '').trim().toLowerCase();
        if (selected.isNotEmpty && selected != 'all') {
          resolvedBranchId = selected;
        }
      }
      if (resolvedBranchId.isEmpty) {
        resolvedBranchId = ((adminData?['branchId'] as String?) ?? '').trim().toLowerCase();
      }
    } catch (_) {}
  }
  if (resolvedBranchId.isEmpty) {
    try {
      final prefs = await SharedPreferences.getInstance();
      final selected = (prefs.getString('selected_branch_id') ?? '').trim().toLowerCase();
      if (selected.isNotEmpty && selected != 'all') {
        resolvedBranchId = selected;
      }
    } catch (_) {}
  }
  if (resolvedBranchId.isEmpty) {
    resolvedBranchId = 'kyiv';
  }
  await FirebaseFirestore.instance.collection('activity_logs').add({
    'action': action,
    'timestamp': FieldValue.serverTimestamp(),
    'adminId': adminId,
    'branchId': resolvedBranchId,
  });
}
