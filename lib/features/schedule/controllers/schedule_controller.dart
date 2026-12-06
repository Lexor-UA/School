import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:collection/collection.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/schedule/models/class_activity.dart';
import 'package:swimming_school_app/features/schedule/models/class_conflict.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/services/recurring_schedule_generator.dart';
import 'package:swimming_school_app/features/schedule/services/schedule_domain_engine.dart';
import 'package:swimming_school_app/features/schedule/services/schedule_series_and_cleanup_service.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_data_integrity_validator.dart';
import 'package:swimming_school_app/features/tenancy/utils/branch_timezone_helper.dart';

part 'schedule_controller.g.dart';

final classActivitiesStreamProvider = StreamProvider<List<ClassActivity>>((ref) {
  final tenancyState = ref.watch(tenancyControllerProvider);
  final activeBranchId = tenancyState.activeBranchId;
  final isAllLocations = tenancyState.isAllLocationsSelected;

  return FirebaseFirestore.instance
      .collection('class_activities')
      .orderBy('timestamp', descending: true)
      .limit(80)
      .snapshots()
      .map((snapshot) {
    final list = <ClassActivity>[];
    for (final doc in snapshot.docs) {
      final data = Map<String, dynamic>.from(doc.data() as Map);
      data['id'] = doc.id;
      if (data['timestamp'] is Timestamp) {
        data['timestamp'] =
            (data['timestamp'] as Timestamp).toDate().toIso8601String();
      }
      final act = ClassActivity.fromJson(data);
      if (isAllLocations ||
          activeBranchId == null ||
          act.branchId == activeBranchId) {
        list.add(act);
      }
    }
    return list;
  });
});

enum BookingStatus {
  success,
  classFull,
  noSubscription,
  incompatibleFormat,
  alreadyBooked,
  classPast,
  error,
}

class BookingResult {
  final bool isSuccess;
  final String message;
  final BookingStatus status;

  const BookingResult({
    required this.isSuccess,
    required this.message,
    required this.status,
  });

  static BookingResult get success => BookingResult(
        isSuccess: true,
        message: 'schedule.booking_success'.tr(),
        status: BookingStatus.success,
      );

  static BookingResult get classFull => BookingResult(
        isSuccess: false,
        message: 'schedule.booking_class_full'.tr(),
        status: BookingStatus.classFull,
      );

  static BookingResult get noSubscription => BookingResult(
        isSuccess: false,
        message: 'schedule.booking_no_subscription'.tr(),
        status: BookingStatus.noSubscription,
      );

  static BookingResult get incompatibleFormat => BookingResult(
        isSuccess: false,
        message: 'schedule.err_incompatible_sub_format'.tr(),
        status: BookingStatus.incompatibleFormat,
      );

  static BookingResult get alreadyBooked => BookingResult(
        isSuccess: false,
        message: 'schedule.booking_already_booked'.tr(),
        status: BookingStatus.alreadyBooked,
      );

  static BookingResult get classPast => BookingResult(
        isSuccess: false,
        message: 'schedule.booking_class_past'.tr(),
        status: BookingStatus.classPast,
      );

  static BookingResult get error => BookingResult(
        isSuccess: false,
        message: 'schedule.booking_error'.tr(),
        status: BookingStatus.error,
      );
}

@Riverpod(keepAlive: true)
class ScheduleController extends _$ScheduleController {
  ClassConflict? lastConflict;
  bool _isCreatingRecurringGroup = false;
  bool _isCleaningUpDuplicates = false;

  ClassConflict? _evaluateConflictAgainst({
    required List<GroupClass> classes,
    required DateTime startTime,
    required DateTime endTime,
    required String lane,
    required String coachId,
    String? excludeClassId,
    List<String> enrolledChildIds = const [],
    String? branchId,
    String? locationId,
    String? poolId,
  }) {
    final effectiveBranchId = branchId ?? ref.read(effectiveBranchProvider).id;
    return RecurringScheduleGenerator.evaluateConflict(
      classes: classes,
      startTimeUtc: startTime,
      endTimeUtc: endTime,
      branchId: effectiveBranchId,
      locationId: locationId,
      poolId: poolId,
      lane: lane,
      coachId: coachId,
      excludeClassId: excludeClassId,
      enrolledChildIds: enrolledChildIds,
    );
  }

  ClassConflict? checkClassConflict({
    required DateTime startTime,
    required DateTime endTime,
    required String lane,
    required String coachId,
    String? excludeClassId,
    List<String> enrolledChildIds = const [],
    List<GroupClass>? additionalClasses,
    String? branchId,
    String? locationId,
    String? poolId,
  }) {
    final combined = <GroupClass>[
      ...(state.value ?? const <GroupClass>[]),
      ...(additionalClasses ?? const <GroupClass>[]),
    ];
    return _evaluateConflictAgainst(
      classes: combined,
      startTime: startTime,
      endTime: endTime,
      lane: lane,
      coachId: coachId,
      excludeClassId: excludeClassId,
      enrolledChildIds: enrolledChildIds,
      branchId: branchId,
      locationId: locationId,
      poolId: poolId,
    );
  }

  Future<ClassConflict?> checkAuthoritativeConflict({
    required DateTime startTime,
    required DateTime endTime,
    required String lane,
    required String coachId,
    String? excludeClassId,
    List<String> enrolledChildIds = const [],
    List<GroupClass>? additionalClasses,
    String? branchId,
    String? locationId,
    String? poolId,
  }) async {
    final localConflict = checkClassConflict(
      startTime: startTime,
      endTime: endTime,
      lane: lane,
      coachId: coachId,
      excludeClassId: excludeClassId,
      enrolledChildIds: enrolledChildIds,
      additionalClasses: additionalClasses,
      branchId: branchId,
      locationId: locationId,
      poolId: poolId,
    );
    if (localConflict != null) return localConflict;

    try {
      final effectiveBranchId =
          branchId ?? ref.read(effectiveBranchProvider).id;
      final localStart = BranchTimezoneHelper.toBranchLocalTime(
        startTime,
        effectiveBranchId,
      );
      final dayStartUtc = BranchTimezoneHelper.toUtc(
        DateTime(localStart.year, localStart.month, localStart.day),
        effectiveBranchId,
      ).subtract(const Duration(hours: 6));
      final dayEndUtc = dayStartUtc.add(const Duration(hours: 36));

      Query<Map<String, dynamic>> query =
          FirebaseFirestore.instance.collection('classes');
      if (effectiveBranchId.isNotEmpty) {
        query = query.where('branchId', isEqualTo: effectiveBranchId);
      }
      final snapshot = await query
          .where(
            'startTime',
            isGreaterThanOrEqualTo: dayStartUtc.toIso8601String(),
          )
          .where('startTime', isLessThan: dayEndUtc.toIso8601String())
          .get();

      final List<GroupClass> remoteClasses = [];
      for (final doc in snapshot.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] = doc.id;
          remoteClasses.add(GroupClass.fromJson(data));
        } catch (_) {}
      }

      final combined = <GroupClass>[
        ...remoteClasses,
        ...(additionalClasses ?? const <GroupClass>[]),
      ];
      return _evaluateConflictAgainst(
        classes: combined,
        startTime: startTime,
        endTime: endTime,
        lane: lane,
        coachId: coachId,
        excludeClassId: excludeClassId,
        enrolledChildIds: enrolledChildIds,
        branchId: branchId,
        locationId: locationId,
        poolId: poolId,
      );
    } catch (e) {
      debugPrint('Error in checkAuthoritativeConflict: $e');
      return null;
    }
  }

  static List<GroupClass>? cachedClasses;

  static List<GroupClass> getImmediateSeedClasses([String branchId = 'kyiv']) =>
      ScheduleDomainEngine.getImmediateSeedClasses(branchId);

  @override
  Stream<List<GroupClass>> build() async* {
    final tenancyState = ref.watch(tenancyControllerProvider);
    final activeBranchId = tenancyState.activeBranchId;
    final isAllLocations = tenancyState.isAllLocationsSelected;

    if (cachedClasses != null && cachedClasses!.isNotEmpty) {
      final initialFiltered = isAllLocations || activeBranchId == null
          ? cachedClasses!
          : cachedClasses!.where((c) => c.branchId == activeBranchId).toList();
      yield initialFiltered;
    } else if (activeBranchId == null || activeBranchId == 'kyiv') {
      yield getImmediateSeedClasses('kyiv');
    } else {
      yield const <GroupClass>[];
    }

    Query<Map<String, dynamic>> query =
        FirebaseFirestore.instance.collection('classes');

    if (!isAllLocations && activeBranchId != null) {
      query = query.where('branchId', isEqualTo: activeBranchId);
    }

    final cutoffDate = DateTime.now().subtract(const Duration(days: 45));

    await for (final snapshot in query.snapshots()) {
      final Map<String, GroupClass> uniqueClasses = {};
      for (final doc in snapshot.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] = doc.id;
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

          final titleLower = (data['title'] as String? ?? '').toLowerCase();
          final isGroupTitle = titleLower.contains('групов') ||
              titleLower.contains('аквааеробіка');
          final currentCap = (data['maxCapacity'] as num?)?.toInt() ?? 0;
          if (isGroupTitle && currentCap <= 2) {
            data['maxCapacity'] = 10;
            data['category'] = titleLower.contains('аквааеробіка')
                ? 'Аквааеробіка'
                : 'Групове';
          }

          final rawPoolId = (data['poolId'] as String? ?? '').toLowerCase();
          final rawLane = (data['lane'] as String? ?? '').toLowerCase();
          final isAdultPoolOrLane = rawPoolId.contains('25m') ||
              rawPoolId.contains('sport') ||
              rawLane.contains('доріжка') ||
              rawLane.contains('lane');
          if (titleLower == 'junior pro' && isAdultPoolOrLane) {
            data['title'] = 'Плавання для дорослих';
            data['category'] = 'Плавання (Дорослі)';
          }

          final groupClass = GroupClass.fromJson(data);
          if (groupClass.startTime.isBefore(cutoffDate)) {
            continue;
          }
          if (isAllLocations || groupClass.branchId == activeBranchId) {
            uniqueClasses[doc.id] = groupClass;
          }
        } catch (e) {
          debugPrint('Warning: Failed to parse class document ${doc.id}: $e');
        }
      }
      final result = uniqueClasses.values.toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));
      cachedClasses = result;
      yield result;
    }
  }

  Future<BookingResult> bookClass(
    String classId,
    String childId, {
    String? secondParticipantId,
    String? targetUserId,
    String? targetOwnerName,
    bool autoEnrollFamilyForSplit = true,
  }) async {
    final user = ref.read(authControllerProvider);
    if (user == null) return BookingResult.error;

    final bool isStaffBookingForClient =
        targetUserId != null &&
        targetUserId != user.id &&
        user.role != UserRole.parent;

    var family = isStaffBookingForClient
        ? null
        : ref.read(familyStreamProvider).value;
    var familyParentIds = (family != null && family.parentIds.isNotEmpty)
        ? List<String>.from(family.parentIds)
        : <String>[isStaffBookingForClient ? targetUserId : user.id];
    final effectiveUserId =
        targetUserId ?? (familyParentIds.contains(childId) ? childId : user.id);
    var children = isStaffBookingForClient
        ? <Child>[]
        : (ref.read(childrenControllerProvider).value ?? <Child>[]);

    String resolvedClientBranchId = user.branchId;
    String resolvedClientName = user.name;
    String? resolvedClientPhone = user.phone;
    final Map<String, String> staffResolvedNames = {};

    if (isStaffBookingForClient && Firebase.apps.isNotEmpty) {
      try {
        final db = FirebaseFirestore.instance;
        final targetSnap =
            await db.collection('users').doc(effectiveUserId).get();
        final targetData = targetSnap.data();
        if (targetData != null) {
          final b = (targetData['branchId'] as String?)?.trim();
          if (b != null && b.isNotEmpty) resolvedClientBranchId = b;
          final n = (targetData['name'] as String?)?.trim();
          if (n != null && n.isNotEmpty) {
            resolvedClientName = n;
            staffResolvedNames[effectiveUserId] = n;
          }
          resolvedClientPhone = (targetData['phone'] as String?)?.trim();
        }
        final famSnap = await db
            .collection('families')
            .where('parentIds', arrayContains: effectiveUserId)
            .limit(1)
            .get();
        if (famSnap.docs.isNotEmpty) {
          final fData = famSnap.docs.first.data();
          final pIds = (fData['parentIds'] as List?)
                  ?.map((e) => e.toString().trim())
                  .where((e) => e.isNotEmpty)
                  .toList() ??
              const <String>[];
          if (pIds.isNotEmpty) {
            familyParentIds = pIds;
          }
          final pNames = fData['parentNames'];
          if (pNames is Map) {
            pNames.forEach((k, v) {
              if (k != null && v != null && v.toString().trim().isNotEmpty) {
                staffResolvedNames[k.toString()] = v.toString().trim();
              }
            });
          }
        }
        final childSnap = await db
            .collection('children')
            .where('parentId', whereIn: familyParentIds.take(10).toList())
            .get();
        children = childSnap.docs
            .map((d) => Child.fromJson({'id': d.id, ...d.data()}))
            .toList();
      } catch (e) {
        debugPrint('Error resolving target client context in bookClass: $e');
      }
    }

    String getMemberName(String id) {
      if (!isStaffBookingForClient && id == user.id) return user.name;
      if (staffResolvedNames.containsKey(id)) return staffResolvedNames[id]!;
      if (family != null &&
          family.parentNames.containsKey(id) &&
          family.parentNames[id]!.trim().isNotEmpty) {
        return family.parentNames[id]!;
      }
      final ch = children.where((c) => c.id == id).firstOrNull;
      if (ch != null) return ch.name;
      if (targetOwnerName != null && id == childId) return targetOwnerName;
      return id;
    }

    final ownerName = targetOwnerName ?? getMemberName(childId);
    final isAdult = childId == effectiveUserId || familyParentIds.contains(childId);

    final subscriptionController =
        ref.read(subscriptionControllerProvider.notifier);
    Subscription? subscription;

    final classDocPre =
        await FirebaseFirestore.instance.collection('classes').doc(classId).get();
    final classData = classDocPre.data();
    final groupClassPreTitle =
        (classData?['title'] as String? ?? '').toLowerCase();
    final groupClassPreCategory =
        (classData?['category'] as String? ?? '').toLowerCase();
    final int groupClassPreCap = (classData?['maxCapacity'] as num?)?.toInt() ?? 8;
    final bool isSplitPre =
        groupClassPreTitle.contains('спліт') || groupClassPreTitle.contains('split');
    final bool isIndividualPre = !isSplitPre &&
        (groupClassPreTitle.contains('індивідуал') ||
            groupClassPreTitle.contains('индивидуал') ||
            groupClassPreTitle.contains('individual') ||
            groupClassPreTitle.contains('einzelunterricht') ||
            groupClassPreTitle.contains('персон') ||
            groupClassPreCategory.contains('індивідуал') ||
            groupClassPreCategory.contains('индивидуал') ||
            groupClassPreCategory.contains('individual') ||
            groupClassPreCategory.contains('einzelunterricht') ||
            groupClassPreCap <= 1);

    DateTime? classStartTime;
    if (classData != null && classData['startTime'] != null) {
      if (classData['startTime'] is Timestamp) {
        classStartTime = (classData['startTime'] as Timestamp).toDate();
      } else if (classData['startTime'] is String) {
        classStartTime = DateTime.tryParse(classData['startTime'] as String);
      }
    }

    if (secondParticipantId != null || isSplitPre) {
      final userSubs = subscriptionController.getSubscriptionsForUser(
        effectiveUserId,
        familyUserIds: familyParentIds,
      );
      subscription = userSubs.firstWhereOrNull(
        (s) =>
            s.isActive &&
            !s.pendingApproval &&
            s.remainingClasses > 0 &&
            s.isSplitSubscription,
      );
      // Fallback to any active non-pending subscription so evaluateBooking can return incompatibleFormat
      subscription ??= userSubs.firstWhereOrNull(
        (s) => s.isActive && !s.pendingApproval && s.remainingClasses > 0,
      );
    } else {
      subscription = subscriptionController.getSubscriptionForOwner(
        effectiveUserId,
        ownerName,
        isAdult: isAdult,
        isSplit: false,
        isIndividual: isIndividualPre,
        familyUserIds: familyParentIds,
      );
      // If user has an active pass of a different format (e.g. Group pass when booking Individual),
      // let evaluateBooking return a clear BookingStatus.incompatibleFormat message
      subscription ??= subscriptionController.getSubscriptionForOwner(
        effectiveUserId,
        ownerName,
        isAdult: isAdult,
        isSplit: false,
        familyUserIds: familyParentIds,
      );
      subscription ??= subscriptionController
          .getSubscriptionsForUser(effectiveUserId, familyUserIds: familyParentIds)
          .firstWhereOrNull(
            (s) => s.isActive && !s.pendingApproval && s.remainingClasses > 0 && s.isSplitSubscription,
          );
    }

    if (subscription == null ||
        subscription.pendingApproval ||
        subscription.remainingClasses <= 0 ||
        !subscription.isActive) {
      final hasPendingSub = subscriptionController
          .getSubscriptionsForUser(effectiveUserId, familyUserIds: familyParentIds)
          .any((s) => s.pendingApproval);
      if (hasPendingSub) {
        return BookingResult(
          isSuccess: false,
          message: 'schedule.err_sub_pending_approval'.tr(),
          status: BookingStatus.noSubscription,
        );
      }
      return BookingResult.noSubscription;
    }

    final effectiveSubscription = subscription;

    if (classStartTime != null && effectiveSubscription.expiryDate != null) {
      final endOfExpiryDay = DateTime(
        effectiveSubscription.expiryDate!.year,
        effectiveSubscription.expiryDate!.month,
        effectiveSubscription.expiryDate!.day,
        23,
        59,
        59,
      );
      if (classStartTime.isAfter(endOfExpiryDay)) {
        final expiryStr =
            DateFormat('dd.MM.yyyy').format(effectiveSubscription.expiryDate!);
        final dateStr = DateFormat('dd.MM.yyyy').format(classStartTime);
        return BookingResult(
          isSuccess: false,
          message: 'schedule.err_sub_expires_before_class'.tr(namedArgs: {
            'expiry': expiryStr,
            'date': dateStr,
          }),
          status: BookingStatus.error,
        );
      }
    }

    try {
      final classRef =
          FirebaseFirestore.instance.collection('classes').doc(classId);
      final subRef = FirebaseFirestore.instance
          .collection('subscriptions')
          .doc(effectiveSubscription.id);

      BookingResult result = BookingResult.error;
      GroupClass? bookedClass;
      List<String> confirmedAttendees = [];

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final classDoc = await transaction.get(classRef);
        final subDoc = await transaction.get(subRef);

        if (!classDoc.exists || !subDoc.exists) {
          result = BookingResult(
            isSuccess: false,
            message: !classDoc.exists
                ? 'schedule.err_class_not_found'.tr()
                : 'schedule.err_sub_not_found'.tr(),
            status: BookingStatus.error,
          );
          return;
        }

        final data = Map<String, dynamic>.from(classDoc.data()! as Map);
        data['id'] = classDoc.id;
        final groupClass = GroupClass.fromJson(data);
        bookedClass = groupClass;

        final subData = Map<String, dynamic>.from(subDoc.data()! as Map);
        final remainingClasses = subData['remainingClasses'] as int? ?? 0;
        final isSubActive = subData['isActive'] as bool? ?? false;
        final isPendingApproval = subData['pendingApproval'] as bool? ??
            effectiveSubscription.pendingApproval;

        DateTime? subExpiry = effectiveSubscription.expiryDate;
        if (subData['expiryDate'] is Timestamp) {
          subExpiry = (subData['expiryDate'] as Timestamp).toDate();
        } else if (subData['expiryDate'] is String) {
          subExpiry = DateTime.tryParse(subData['expiryDate'] as String);
        }

        final rawBookedMap = (data['bookedSubscriptions'] as Map?) ?? {};
        final existingBookedSubs = <String, String>{
          for (final entry in rawBookedMap.entries)
            entry.key.toString(): entry.value.toString(),
        };

        final evaluation = ScheduleDomainEngine.evaluateBooking(
          groupClass: groupClass,
          subscription: effectiveSubscription.copyWith(
            pendingApproval: isPendingApproval,
          ),
          liveRemainingClasses: remainingClasses,
          liveIsSubActive: isSubActive && !isPendingApproval,
          liveSubExpiry: subExpiry,
          clientBranchId: isStaffBookingForClient
              ? (resolvedClientBranchId.isNotEmpty
                    ? resolvedClientBranchId
                    : groupClass.branchId)
              : user.branchId,
          effectiveUserId: effectiveUserId,
          requestingUserId: isStaffBookingForClient ? effectiveUserId : user.id,
          childId: childId,
          secondParticipantId: secondParticipantId,
          autoEnrollFamilyForSplit: isStaffBookingForClient
              ? false
              : autoEnrollFamilyForSplit,
          familyParentIds: familyParentIds,
          partnerId: isStaffBookingForClient
              ? familyParentIds.where((id) => id != effectiveUserId).firstOrNull
              : family?.getOtherParentId(user.id),
          children: children,
          existingBookedSubscriptions: existingBookedSubs,
          allKnownClasses: state.value ?? const <GroupClass>[],
          resolveMemberName: getMemberName,
        );

        result = evaluation.result;
        if (!evaluation.result.isSuccess) {
          return;
        }

        transaction.update(classRef, {
          'enrolledChildIds': evaluation.updatedEnrolledChildIds,
          'bookedSubscriptions': evaluation.updatedBookedSubscriptions,
        });
        if (evaluation.passesDeducted > 0) {
          transaction.update(subRef, {
            'remainingClasses': evaluation.updatedRemainingClasses,
            'isActive': evaluation.updatedIsSubActive,
          });
        }
        confirmedAttendees = List<String>.from(evaluation.attendeesAdded);
      }, timeout: const Duration(seconds: 10), maxAttempts: 2);

      if (result.isSuccess && bookedClass != null) {
        final enrolledNames = confirmedAttendees.isNotEmpty
            ? confirmedAttendees
                .map(getMemberName)
                .join(' ${'common.and'.tr()} ')
            : ownerName;
        _logActivity(
          type: ClassActivityType.booking,
          classId: classId,
          classTitle: bookedClass!.title,
          coachId: bookedClass!.coachId,
          coachName: bookedClass!.coachName,
          attendeeId: childId,
          attendeeName: enrolledNames,
          parentName: isStaffBookingForClient ? resolvedClientName : user.name,
          parentPhone: isStaffBookingForClient ? resolvedClientPhone : user.phone,
          branchId: bookedClass!.branchId,
          message: 'schedule.log_new_booking'.tr(namedArgs: {
            'names': enrolledNames,
            'title': bookedClass!.title,
          }),
        );
      }

      return result;
    } catch (e, stack) {
      debugPrint('Error booking class: $e\n$stack');
      final errStr = e.toString();
      final userMsg = errStr.contains('permission-denied')
          ? 'schedule.err_db_permission'.tr()
          : 'schedule.err_booking_exception'.tr(
              namedArgs: {'error': e.toString()},
            );
      return BookingResult(
        isSuccess: false,
        message: userMsg,
        status: BookingStatus.error,
      );
    }
  }

  Future<bool> cancelClass(
    String classId,
    String childId, {
    String? targetUserId,
    String? targetOwnerName,
    bool isAdminOverride = false,
  }) async {
    final user = ref.read(authControllerProvider);
    if (user == null) return false;

    final family = ref.read(familyStreamProvider).value;
    final effectiveUserId = targetUserId ?? user.id;
    String ownerName = targetOwnerName ?? user.name;
    if (targetOwnerName == null && childId != effectiveUserId) {
      if (family != null &&
          family.parentNames.containsKey(childId) &&
          family.parentNames[childId]!.trim().isNotEmpty) {
        ownerName = family.parentNames[childId]!;
      } else {
        final children = ref.read(childrenControllerProvider).value ?? [];
        final ch = children.firstWhereOrNull((c) => c.id == childId);
        if (ch != null) {
          ownerName = ch.name;
        }
      }
    }

    final subscriptionController =
        ref.read(subscriptionControllerProvider.notifier);
    final subscription = subscriptionController.getAnySubscriptionForOwner(
      effectiveUserId,
      ownerName,
    );

    try {
      final classRef =
          FirebaseFirestore.instance.collection('classes').doc(classId);

      bool success = false;
      GroupClass? cancelledClass;
      List<String> removedMembers = [];

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final classDoc = await transaction.get(classRef);
        if (!classDoc.exists) return;

        final data = Map<String, dynamic>.from(classDoc.data()! as Map);
        data['id'] = classDoc.id;
        final groupClass = GroupClass.fromJson(data);
        cancelledClass = groupClass;

        final rawBookedMap = (data['bookedSubscriptions'] as Map?) ?? {};
        final existingBookedSubs = <String, String>{
          for (final entry in rawBookedMap.entries)
            entry.key.toString(): entry.value.toString(),
        };
        final isCustomBooking =
            data['isCustomBooking'] == true || data['createdByRole'] == 'parent';

        final evaluation = ScheduleDomainEngine.evaluateCancellation(
          groupClass: groupClass,
          childId: childId,
          actorRole: user.role,
          isAdminOverride: isAdminOverride,
          existingBookedSubscriptions: existingBookedSubs,
          fallbackSubscriptionId: subscription?.id,
          isCustomBooking: isCustomBooking,
        );

        if (!evaluation.allowed) {
          return;
        }

        removedMembers = evaluation.removedMemberIds;

        // 1. Fetch all subscriptions to refund first (reads before writes)
        final Map<String, DocumentSnapshot> subDocs = {};
        for (final subId in evaluation.refundCountBySubId.keys) {
          final subRef =
              FirebaseFirestore.instance.collection('subscriptions').doc(subId);
          subDocs[subId] = await transaction.get(subRef);
        }

        // 2. Apply subscription refunds
        final nowUtc = DateTime.now();
        for (final entry in evaluation.refundCountBySubId.entries) {
          final subDoc = subDocs[entry.key];
          final refundCount = entry.value;
          if (subDoc != null && subDoc.exists) {
            final subData = Map<String, dynamic>.from(subDoc.data()! as Map);
            final remainingClasses = subData['remainingClasses'] as int? ?? 0;
            final totalClasses = subData['totalClasses'] as int? ??
                (remainingClasses + refundCount);
            if (remainingClasses < totalClasses) {
              final newRemaining =
                  (remainingClasses + refundCount).clamp(0, totalClasses);
              DateTime? subExpiry;
              final rawExp = subData['expiryDate'];
              if (rawExp is Timestamp) {
                subExpiry = rawExp.toDate();
              } else if (rawExp is String) {
                subExpiry = DateTime.tryParse(rawExp);
              }
              final notExpired = subExpiry == null || subExpiry.isAfter(nowUtc);
              transaction.update(subDoc.reference, {
                'remainingClasses': newRemaining,
                if (notExpired && newRemaining > 0) 'isActive': true,
              });
            }
          }
        }

        // 3. Delete custom empty class or update enrolled list
        if (evaluation.deleteCustomClass) {
          transaction.delete(classRef);
        } else {
          transaction.update(classRef, {
            'enrolledChildIds': evaluation.updatedEnrolledChildIds,
            'bookedSubscriptions': evaluation.updatedBookedSubscriptions,
          });
        }

        success = true;
      }, timeout: const Duration(seconds: 10), maxAttempts: 2);

      if (success && cancelledClass != null) {
        removeParticipantsFromClasses(removedMembers, onlyClassId: classId);
        _logActivity(
          type: ClassActivityType.cancellation,
          classId: classId,
          classTitle: cancelledClass!.title,
          coachId: cancelledClass!.coachId,
          coachName: cancelledClass!.coachName,
          attendeeId: childId,
          attendeeName: ownerName,
          parentName: childId != user.id ? user.name : null,
          parentPhone: user.phone,
          branchId: cancelledClass!.branchId,
          message: cancelledClass!.isSplit
              ? 'schedule.log_cancel_split'.tr(namedArgs: {
                  'title': cancelledClass!.title,
                })
              : 'schedule.log_cancel_single'.tr(namedArgs: {
                  'name': ownerName,
                  'title': cancelledClass!.title,
                }),
        );
      }

      return success;
    } catch (e, stack) {
      debugPrint('Error in cancelClass: $e\n$stack');
      return false;
    }
  }

  Future<bool> createClass({
    required String title,
    required DateTime startTime,
    required DateTime endTime,
    required String coachId,
    required String coachName,
    required int maxCapacity,
    required String category,
    required String lane,
    String? locationId,
    String? poolId,
    List<String> enrolledChildIds = const [],
    bool isCustomBooking = false,
  }) async {
    final user = ref.read(authControllerProvider);
    if (user == null) return false;

    final conflict = await checkAuthoritativeConflict(
      startTime: startTime,
      endTime: endTime,
      lane: lane,
      coachId: coachId,
      enrolledChildIds: enrolledChildIds,
      locationId: locationId,
      poolId: poolId,
    );
    if (conflict != null) {
      lastConflict = conflict;
      debugPrint('Conflict in createClass: ${conflict.message}');
      return false;
    }
    lastConflict = null;

    final activeBranch = ref.read(effectiveBranchProvider);

    if (coachId != 'unassigned' && coachId.isNotEmpty) {
      try {
        final coachDoc = await FirebaseFirestore.instance
            .collection('coaches')
            .doc(coachId)
            .get();
        if (coachDoc.exists) {
          final coachData = Map<String, dynamic>.from(coachDoc.data() as Map);
          coachData['id'] = coachDoc.id;
          final coachUser = AppUser.fromJson(coachData);
          final coachValidation =
              BranchDataIntegrityValidator.validateCoachAssignment(
            coach: coachUser,
            branchId: activeBranch.id,
          );
          if (!coachValidation.isValid) {
            lastConflict = ClassConflict(
              type: ClassConflictType.coachConflict,
              message: coachValidation.errorMessage ??
                  'admin.err_coach_no_branch_access'.tr(),
            );
            return false;
          }
        }
      } catch (e) {
        debugPrint('Error validating coach in createClass: $e');
      }
    }

    Subscription? subscription;
    final Map<String, Subscription> memberSubscriptions = {};
    final Map<String, int> deductionCounts = {};

    if (enrolledChildIds.isNotEmpty) {
      final titleLower = title.toLowerCase();
      final categoryLower = category.toLowerCase();
      final isSplit =
          titleLower.contains('спліт') || titleLower.contains('split');
      final isIndividualClass = !isSplit &&
          (titleLower.contains('індивідуал') ||
              titleLower.contains('индивидуал') ||
              titleLower.contains('individual') ||
              titleLower.contains('einzelunterricht') ||
              titleLower.contains('персон') ||
              categoryLower.contains('індивідуал') ||
              categoryLower.contains('индивидуал') ||
              categoryLower.contains('individual') ||
              categoryLower.contains('einzelunterricht') ||
              maxCapacity <= 1);
      final subscriptionController =
          ref.read(subscriptionControllerProvider.notifier);
      final family = ref.read(familyStreamProvider).value;
      final familyParentIds =
          (family != null && family.parentIds.isNotEmpty)
              ? family.parentIds
              : [user.id];
      final userSubs = subscriptionController.getSubscriptionsForUser(
        user.id,
        familyUserIds: familyParentIds,
      );

      if (isSplit) {
        subscription = userSubs
            .where((s) => s.isActive && !s.pendingApproval && s.remainingClasses > 0)
            .firstWhereOrNull(
              (s) =>
                  s.isSplitSubscription ||
                  (s.serviceName?.toLowerCase().contains('спліт') ?? false),
            );

        if (subscription == null || subscription.remainingClasses <= 0) {
          lastConflict = ClassConflict(
            type: ClassConflictType.participantConflict,
            message: 'schedule.err_no_active_split_sub'.tr(),
          );
          return false;
        }

        if (subscription.expiryDate != null) {
          final endOfExpiryDay = DateTime(
            subscription.expiryDate!.year,
            subscription.expiryDate!.month,
            subscription.expiryDate!.day,
            23,
            59,
            59,
          );
          if (startTime.isAfter(endOfExpiryDay)) {
            final expiryStr =
                DateFormat('dd.MM.yyyy').format(subscription.expiryDate!);
            final dateStr = DateFormat('dd.MM.yyyy').format(startTime);
            lastConflict = ClassConflict(
              type: ClassConflictType.subscriptionExpired,
              message: 'schedule.err_split_sub_expires_before_class'.tr(
                namedArgs: {'expiry': expiryStr, 'date': dateStr},
              ),
            );
            return false;
          }
        }
      } else {
        final isChildService = titleLower.contains('діт') ||
            titleLower.contains('дитяч') ||
            titleLower.contains('junior');
        final isAdultService = titleLower.contains('доросла') ||
            titleLower.contains('дорослих') ||
            titleLower.contains('adult') ||
            titleLower.contains('аквааеробіка');

        for (final attId in enrolledChildIds) {
          final isAttAdult =
              attId == user.id || familyParentIds.contains(attId);
          String ownerName = user.name;
          if (!isAttAdult) {
            final children = ref.read(childrenControllerProvider).value ?? [];
            final ch = children.firstWhereOrNull((c) => c.id == attId);
            if (ch != null) ownerName = ch.name;
          } else if (attId != user.id &&
              family != null &&
              family.parentNames.containsKey(attId)) {
            ownerName = family.parentNames[attId]!;
          }

          if (isAttAdult && isChildService) return false;
          if (!isAttAdult && isAdultService) return false;

          Subscription? sub = subscriptionController.getSubscriptionForOwner(
            attId,
            ownerName,
            isAdult: isAttAdult,
            isSplit: false,
            isIndividual: isIndividualClass,
            familyUserIds: familyParentIds,
          );
          sub ??= subscriptionController.getSubscriptionForOwner(
            user.id,
            ownerName,
            isAdult: isAttAdult,
            isSplit: false,
            isIndividual: isIndividualClass,
            familyUserIds: familyParentIds,
          );

          if (sub == null ||
              sub.pendingApproval ||
              sub.isSplitSubscription ||
              sub.isIndividualSubscription != isIndividualClass) {
            final wrongFormatSub = subscriptionController.getSubscriptionForOwner(
                  attId,
                  ownerName,
                  isAdult: isAttAdult,
                  isSplit: false,
                  familyUserIds: familyParentIds,
                ) ??
                subscriptionController.getSubscriptionForOwner(
                  user.id,
                  ownerName,
                  isAdult: isAttAdult,
                  isSplit: false,
                  familyUserIds: familyParentIds,
                );
            lastConflict = ClassConflict(
              type: ClassConflictType.participantConflict,
              message: wrongFormatSub != null
                  ? (isIndividualClass
                      ? 'schedule.err_group_sub_for_individual_class'.tr()
                      : 'schedule.err_individual_sub_for_group_class'.tr())
                  : 'schedule.err_missing_sub_for_owner'.tr(
                      namedArgs: {'name': ownerName},
                    ),
            );
            return false;
          }

          final alreadyUsed = deductionCounts[sub.id] ?? 0;
          if (sub.remainingClasses - alreadyUsed <= 0) {
            lastConflict = ClassConflict(
              type: ClassConflictType.participantConflict,
              message: 'schedule.err_insufficient_classes_for_owner'.tr(
                namedArgs: {'name': ownerName},
              ),
            );
            return false;
          }

          if (sub.expiryDate != null) {
            final endOfExpiryDay = DateTime(
              sub.expiryDate!.year,
              sub.expiryDate!.month,
              sub.expiryDate!.day,
              23,
              59,
              59,
            );
            if (startTime.isAfter(endOfExpiryDay)) {
              final expiryStr = DateFormat('dd.MM.yyyy').format(sub.expiryDate!);
              final dateStr = DateFormat('dd.MM.yyyy').format(startTime);
              lastConflict = ClassConflict(
                type: ClassConflictType.subscriptionExpired,
                message: 'schedule.err_sub_for_owner_expires_before_class'.tr(
                  namedArgs: {
                    'name': ownerName,
                    'expiry': expiryStr,
                    'date': dateStr,
                  },
                ),
              );
              return false;
            }
          }

          memberSubscriptions[attId] = sub;
          deductionCounts[sub.id] = alreadyUsed + 1;
        }
      }
    }

    try {
      final branchConfig = BranchConfig.forBranch(activeBranch.id);
      final defaultLoc = branchConfig.locations.isNotEmpty
          ? branchConfig.locations.first
          : null;
      final effectiveLocationId = (locationId != null && locationId.isNotEmpty)
          ? locationId
          : (defaultLoc?.id ?? 'kyiv_main');
      final effectivePoolId = (poolId != null && poolId.isNotEmpty)
          ? poolId
          : (defaultLoc != null && defaultLoc.pools.isNotEmpty
              ? defaultLoc.pools.first.id
              : 'pool_25m');

      final startUtc = GroupClassDateCodec.parseUtc(
        startTime,
        branchOrTimezone: activeBranch.timezone,
      );
      final endUtc = GroupClassDateCodec.parseUtc(
        endTime,
        branchOrTimezone: activeBranch.timezone,
      );

      final newClassRef = FirebaseFirestore.instance.collection('classes').doc();
      final newClass = GroupClass(
        id: newClassRef.id,
        title: title,
        startTime: startUtc,
        endTime: endUtc,
        coachId: coachId,
        coachName: coachName,
        maxCapacity: maxCapacity,
        enrolledChildIds: enrolledChildIds,
        category: category,
        lane: lane,
        organizationId: activeBranch.organizationId,
        branchId: activeBranch.id,
        timezone: activeBranch.timezone,
        locationId: effectiveLocationId,
        poolId: effectivePoolId,
      );

      if (subscription != null) {
        final activeSub = subscription;
        final String subId = activeSub.id;
        await FirebaseFirestore.instance.runTransaction((transaction) async {
          final subRef =
              FirebaseFirestore.instance.collection('subscriptions').doc(subId);
          final subDoc = await transaction.get(subRef);
          if (!subDoc.exists) throw Exception('Subscription missing');

          final subData = Map<String, dynamic>.from(subDoc.data()! as Map);
          if (subData['pendingApproval'] == true || subData['isActive'] == false) {
            throw Exception('Subscription pending approval or inactive');
          }
          final remainingClasses = subData['remainingClasses'] as int;
          if (remainingClasses <= 0) throw Exception('No classes left');

          DateTime? subExpiry = activeSub.expiryDate;
          if (subData['expiryDate'] is Timestamp) {
            subExpiry = (subData['expiryDate'] as Timestamp).toDate();
          } else if (subData['expiryDate'] is String) {
            subExpiry = DateTime.tryParse(subData['expiryDate'] as String);
          }
          if (subExpiry != null) {
            final endOfExpiryDay = DateTime(
              subExpiry.year,
              subExpiry.month,
              subExpiry.day,
              23,
              59,
              59,
            );
            if (startTime.isAfter(endOfExpiryDay)) {
              throw Exception('Subscription expired before class date');
            }
          }

          final newRemaining = remainingClasses - 1;
          final classMap = GroupClassDateCodec.toFirestoreMap(newClass);
          if (isCustomBooking || user.role == UserRole.parent) {
            classMap['isCustomBooking'] = true;
            classMap['createdByRole'] = user.role.name;
            classMap['createdByUserId'] = user.id;
          }
          if (enrolledChildIds.isNotEmpty) {
            classMap['bookedSubscriptions'] = {
              for (final eId in enrolledChildIds) eId: subId,
            };
          }

          transaction.set(newClassRef, classMap);
          transaction.update(subRef, {
            'remainingClasses': newRemaining,
            'isActive': newRemaining > 0,
          });
        });
      } else if (memberSubscriptions.isNotEmpty) {
        await FirebaseFirestore.instance.runTransaction((transaction) async {
          final Map<String, int> currentRemainings = {};
          for (final subId in deductionCounts.keys) {
            final sRef = FirebaseFirestore.instance
                .collection('subscriptions')
                .doc(subId);
            final sDoc = await transaction.get(sRef);
            if (!sDoc.exists) throw Exception('Subscription missing: $subId');
            final sData = sDoc.data()!;
            if (sData['pendingApproval'] == true || sData['isActive'] == false) {
              throw Exception('Subscription pending approval or inactive: $subId');
            }
            final rem = (sData['remainingClasses'] as num).toInt();
            final needed = deductionCounts[subId]!;
            if (rem < needed) {
              throw Exception('Not enough classes in subscription $subId');
            }

            DateTime? subExpiry = memberSubscriptions.values
                .firstWhereOrNull((s) => s.id == subId)
                ?.expiryDate;
            if (sDoc.data()!['expiryDate'] is Timestamp) {
              subExpiry = (sDoc.data()!['expiryDate'] as Timestamp).toDate();
            } else if (sDoc.data()!['expiryDate'] is String) {
              subExpiry =
                  DateTime.tryParse(sDoc.data()!['expiryDate'] as String);
            }
            if (subExpiry != null) {
              final endOfExpiryDay = DateTime(
                subExpiry.year,
                subExpiry.month,
                subExpiry.day,
                23,
                59,
                59,
              );
              if (startTime.isAfter(endOfExpiryDay)) {
                throw Exception('Subscription expired before class date');
              }
            }

            currentRemainings[subId] = rem - needed;
          }

          final classMap = GroupClassDateCodec.toFirestoreMap(newClass);
          if (isCustomBooking || user.role == UserRole.parent) {
            classMap['isCustomBooking'] = true;
            classMap['createdByRole'] = user.role.name;
            classMap['createdByUserId'] = user.id;
          }
          classMap['bookedSubscriptions'] = {
            for (final entry in memberSubscriptions.entries)
              entry.key: entry.value.id,
          };

          transaction.set(newClassRef, classMap);
          for (final entry in currentRemainings.entries) {
            final sRef = FirebaseFirestore.instance
                .collection('subscriptions')
                .doc(entry.key);
            transaction.update(sRef, {
              'remainingClasses': entry.value,
              'isActive': entry.value > 0,
            });
          }
        });
      } else {
        final classMap = GroupClassDateCodec.toFirestoreMap(newClass);
        if (isCustomBooking || user.role == UserRole.parent) {
          classMap['isCustomBooking'] = true;
          classMap['createdByRole'] = user.role.name;
        }
        await newClassRef.set(classMap);
      }

      final Map<String, GroupClass> dedup = {
        for (final c in (state.value ?? const <GroupClass>[])) c.id: c,
        newClass.id: newClass,
      };
      state = AsyncData<List<GroupClass>>(dedup.values.toList());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<CreateRecurringClassesResult> createRecurringClasses({
    required String title,
    required DateTime startDate,
    required int hour,
    required int minute,
    int durationMinutes = 60,
    required Set<int> weekdays,
    required int durationWeeks,
    required String coachId,
    required String coachName,
    required int maxCapacity,
    required String category,
    required String lane,
    String? locationId,
    String? poolId,
    List<String> enrolledChildIds = const [],
  }) async {
    final user = ref.read(authControllerProvider);
    if (user == null) {
      return const CreateRecurringClassesResult(createdCount: 0);
    }
    if (_isCreatingRecurringGroup) {
      debugPrint('createRecurringClasses: Rejected concurrent call.');
      return const CreateRecurringClassesResult(createdCount: 0);
    }
    _isCreatingRecurringGroup = true;

    try {
      final activeBranch = ref.read(effectiveBranchProvider);

      final locationPoolIntegrity =
          BranchDataIntegrityValidator.validateLocationAndPool(
        branchId: activeBranch.id,
        locationId: locationId,
        poolId: poolId,
      );
      if (!locationPoolIntegrity.isValid) {
        lastConflict = ClassConflict(
          type: ClassConflictType.laneConflict,
          message: locationPoolIntegrity.errorMessage ??
              'admin.err_invalid_location_or_pool'.tr(),
        );
        return const CreateRecurringClassesResult(createdCount: 0);
      }

      if (coachId != 'unassigned' && coachId.isNotEmpty) {
        try {
          final coachDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(coachId)
              .get();
          if (coachDoc.exists) {
            final coachData = Map<String, dynamic>.from(coachDoc.data() as Map);
            coachData['id'] = coachDoc.id;
            final coachUser = AppUser.fromJson(coachData);
            final coachIntegrity =
                BranchDataIntegrityValidator.validateCoachAssignment(
              coach: coachUser,
              branchId: activeBranch.id,
            );
            if (!coachIntegrity.isValid) {
              lastConflict = ClassConflict(
                type: ClassConflictType.coachConflict,
                message: coachIntegrity.errorMessage ??
                    'admin.err_coach_no_branch_access'.tr(),
              );
              return const CreateRecurringClassesResult(createdCount: 0);
            }
          }
        } catch (e) {
          debugPrint('Error validating coach in createRecurringClasses: $e');
        }
      }

      final totalDays = durationWeeks * 7;
      final baseDateUtc = BranchTimezoneHelper.toUtc(
        DateTime(startDate.year, startDate.month, startDate.day),
        activeBranch.id,
      ).subtract(const Duration(hours: 6));
      final rangeEndUtc = baseDateUtc.add(Duration(days: totalDays + 2));

      final snap = await FirebaseFirestore.instance
          .collection('classes')
          .where('branchId', isEqualTo: activeBranch.id)
          .where(
            'startTime',
            isGreaterThanOrEqualTo: baseDateUtc.toIso8601String(),
          )
          .where('startTime', isLessThan: rangeEndUtc.toIso8601String())
          .get();

      final Map<String, GroupClass> allKnownClasses = {
        for (final c in (state.value ?? const <GroupClass>[])) c.id: c,
      };
      for (final doc in snap.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data() as Map);
          data['id'] = doc.id;
          if (data['startTime'] is Timestamp) {
            data['startTime'] =
                (data['startTime'] as Timestamp).toDate().toIso8601String();
          }
          if (data['endTime'] is Timestamp) {
            data['endTime'] =
                (data['endTime'] as Timestamp).toDate().toIso8601String();
          }
          allKnownClasses[doc.id] = GroupClass.fromJson(data);
        } catch (_) {}
      }

      Map<String, DateTime?>? participantExpiries;
      Set<String> pendingParticipantIds = const {};
      Map<String, int>? participantRemainings;

      if (enrolledChildIds.isNotEmpty) {
        participantExpiries = {};
        final Set<String> pendingIds = {};
        participantRemainings = {};

        final allSubs = ref.read(subscriptionControllerProvider);
        final children = ref.read(childrenControllerProvider).value ?? [];
        final titleLower = title.toLowerCase();
        final catLower = category.toLowerCase();
        final isSplitSeries =
            titleLower.contains('спліт') || titleLower.contains('split');
        final isIndividualSeries = !isSplitSeries &&
            (titleLower.contains('індивідуал') ||
                titleLower.contains('индивидуал') ||
                titleLower.contains('individual') ||
                titleLower.contains('einzelunterricht') ||
                titleLower.contains('персон') ||
                catLower.contains('індивідуал') ||
                catLower.contains('individual') ||
                maxCapacity <= 1);

        for (final attId in enrolledChildIds) {
          final child = children.firstWhereOrNull((c) => c.id == attId);
          final ownerUserId = child?.parentId.isNotEmpty == true ? child!.parentId : attId;
          final ownerName = child?.name.trim().toLowerCase() ?? '';

          final candidateSubs = allSubs.where((s) {
            if (s.branchId != activeBranch.id) return false;
            final sameUser = s.userId == ownerUserId || s.userId == user.id;
            if (!sameUser) return false;
            if (ownerName.isNotEmpty &&
                s.ownerName != null &&
                s.ownerName!.trim().isNotEmpty &&
                s.ownerName!.trim().toLowerCase() != ownerName &&
                s.ownerName != 'Всі') {
              return false;
            }
            if (isSplitSeries != s.isSplitSubscription) return false;
            if (!isSplitSeries && isIndividualSeries != s.isIndividualSubscription) {
              return false;
            }
            return true;
          }).toList();

          final activeSub = candidateSubs.firstWhereOrNull(
            (s) => s.isActive && !s.pendingApproval && s.remainingClasses > 0,
          );
          if (activeSub != null) {
            participantExpiries[attId] = activeSub.expiryDate;
            participantRemainings[attId] = activeSub.remainingClasses;
          } else {
            pendingIds.add(attId);
          }
        }
        pendingParticipantIds = pendingIds;
      }

      final options = RecurringScheduleOptions(
        title: title,
        branchId: activeBranch.id,
        organizationId: activeBranch.organizationId,
        locationId: locationId ?? '',
        poolId: poolId ?? '',
        lane: lane,
        category: category,
        coachId: coachId,
        coachName: coachName,
        maxCapacity: maxCapacity,
        startDate: startDate,
        hour: hour,
        minute: minute,
        durationMinutes: durationMinutes,
        weekdays: weekdays,
        durationWeeks: durationWeeks,
        enrolledChildIds: enrolledChildIds,
        participantSubscriptionExpiries: participantExpiries,
        pendingApprovalParticipantIds: pendingParticipantIds,
        participantRemainingPasses: participantRemainings,
      );

      final genResult = RecurringScheduleGenerator.generate(
        options: options,
        existingClasses: allKnownClasses.values.toList(),
      );

      if (genResult.classesToCreate.isEmpty) {
        return CreateRecurringClassesResult(
          createdCount: 0,
          skippedDates: genResult.skippedDates,
          conflicts: genResult.conflicts,
        );
      }

      final firestore = FirebaseFirestore.instance;
      const chunkSize = 400;
      final List<GroupClass> createdClasses = [];

      for (int i = 0; i < genResult.classesToCreate.length; i += chunkSize) {
        final chunk = genResult.classesToCreate.sublist(
          i,
          (i + chunkSize > genResult.classesToCreate.length)
              ? genResult.classesToCreate.length
              : i + chunkSize,
        );
        final batch = firestore.batch();
        for (final item in chunk) {
          final docRef = firestore.collection('classes').doc();
          final groupClass = item.copyWith(id: docRef.id);
          batch.set(docRef, GroupClassDateCodec.toFirestoreMap(groupClass));
          createdClasses.add(groupClass);
        }
        await batch.commit();
      }

      final Map<String, GroupClass> dedup = {
        for (final c in (state.value ?? const <GroupClass>[])) c.id: c,
        for (final c in createdClasses) c.id: c,
      };
      state = AsyncData(dedup.values.toList());

      return CreateRecurringClassesResult(
        createdCount: createdClasses.length,
        skippedDates: genResult.skippedDates,
        conflicts: genResult.conflicts,
      );
    } catch (e) {
      debugPrint('Error creating recurring classes: $e');
      return const CreateRecurringClassesResult(createdCount: 0);
    } finally {
      _isCreatingRecurringGroup = false;
    }
  }

  /// Scans active classes and deletes identical ghost/duplicate classes created in the same slot.
  Future<int> cleanupDuplicateClasses() async {
    if (_isCleaningUpDuplicates) return 0;
    _isCleaningUpDuplicates = true;

    try {
      final currentUser = ref.read(authControllerProvider);
      Set<String>? allowedBranches;
      if (currentUser != null && !currentUser.isOwnerOrSuperAdmin) {
        allowedBranches = <String>{
          if (currentUser.branchId.trim().isNotEmpty) currentUser.branchId.trim(),
          ...currentUser.branchIds.map((b) => b.trim()).where((b) => b.isNotEmpty),
        };
      }
      final res = await ScheduleSeriesAndCleanupService
          .cleanupDuplicateClassesInFirestore(
            allowedBranchIds: allowedBranches,
          );
      final deletedSet = res.deletedIds.toSet();
      final current = state.value ?? [];
      final Map<String, GroupClass> uniqueState = {
        for (final c in current)
          if (!deletedSet.contains(c.id)) c.id: c,
      };
      state = AsyncData(uniqueState.values.toList());
      return res.count;
    } catch (e) {
      debugPrint('Error cleaning up duplicate classes: $e');
      return 0;
    } finally {
      _isCleaningUpDuplicates = false;
    }
  }

  Future<bool> updateClass({
    required String classId,
    required String title,
    required DateTime startTime,
    required DateTime endTime,
    required String coachId,
    required String coachName,
    required int maxCapacity,
    required String category,
    required String lane,
    String? locationId,
    String? poolId,
  }) async {
    final conflict = await checkAuthoritativeConflict(
      startTime: startTime,
      endTime: endTime,
      lane: lane,
      coachId: coachId,
      excludeClassId: classId,
      locationId: locationId,
      poolId: poolId,
    );
    if (conflict != null) {
      lastConflict = conflict;
      debugPrint('Conflict in updateClass: ${conflict.message}');
      return false;
    }
    lastConflict = null;

    final activeBranch = ref.read(effectiveBranchProvider);

    if (coachId != 'unassigned' && coachId.isNotEmpty) {
      try {
        final classDoc = await FirebaseFirestore.instance
            .collection('classes')
            .doc(classId)
            .get();
        final inMem =
            (state.value ?? []).firstWhereOrNull((c) => c.id == classId);
        final classBranchId = (classDoc.data()?['branchId'] as String?) ??
            inMem?.branchId ??
            activeBranch.id;
        final coachDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(coachId)
            .get();
        if (coachDoc.exists) {
          final coachData = Map<String, dynamic>.from(coachDoc.data() as Map);
          coachData['id'] = coachDoc.id;
          final coachUser = AppUser.fromJson(coachData);
          final coachValidation =
              BranchDataIntegrityValidator.validateCoachAssignment(
            coach: coachUser,
            branchId: classBranchId,
          );
          if (!coachValidation.isValid) {
            lastConflict = ClassConflict(
              type: ClassConflictType.coachConflict,
              message: coachValidation.errorMessage ??
                  'admin.err_coach_no_branch_access'.tr(),
            );
            return false;
          }
        }
      } catch (e) {
        debugPrint('Error validating coach in updateClass: $e');
      }
    }

    try {
      final docRef =
          FirebaseFirestore.instance.collection('classes').doc(classId);
      final docSnap = await docRef.get();
      final existingData =
          docSnap.exists ? (docSnap.data() ?? {}) : <String, dynamic>{};

      final inMem =
          (state.value ?? []).firstWhereOrNull((c) => c.id == classId);

      final currentBranchId = existingData['branchId'] as String? ??
          inMem?.branchId ??
          activeBranch.id;
      final currentOrgId = existingData['organizationId'] as String? ??
          inMem?.organizationId ??
          activeBranch.organizationId;
      final currentTimezone = existingData['timezone'] as String? ??
          inMem?.timezone ??
          activeBranch.timezone;
      final currentEnrolled = List<String>.from(
        existingData['enrolledChildIds'] ?? inMem?.enrolledChildIds ?? [],
      );
      if (maxCapacity < currentEnrolled.length) {
        lastConflict = ClassConflict(
          type: ClassConflictType.participantConflict,
          message: 'schedule.err_capacity_below_enrolled'.tr(
            namedArgs: {
              'max': '$maxCapacity',
              'enrolled': '${currentEnrolled.length}',
            },
          ),
        );
        return false;
      }
      final currentAttended = List<String>.from(
        existingData['attendedChildIds'] ?? inMem?.attendedChildIds ?? [],
      );
      final currentBookedSubs = existingData['bookedSubscriptions'] is Map
          ? Map<String, String>.from(
              (existingData['bookedSubscriptions'] as Map).map(
                (k, v) => MapEntry(k.toString(), v.toString()),
              ),
            )
          : const <String, String>{};
      final currentLocationId = locationId ??
          existingData['locationId'] as String? ??
          inMem?.locationId ??
          '';
      final currentPoolId =
          poolId ?? existingData['poolId'] as String? ?? inMem?.poolId ?? '';

      final startUtc = GroupClassDateCodec.parseUtc(
        startTime,
        branchOrTimezone:
            currentTimezone.isNotEmpty ? currentTimezone : currentBranchId,
      );
      final endUtc = GroupClassDateCodec.parseUtc(
        endTime,
        branchOrTimezone:
            currentTimezone.isNotEmpty ? currentTimezone : currentBranchId,
      );

      final classMap = {
        'id': classId,
        'title': title,
        'startTime': startUtc.toIso8601String(),
        'endTime': endUtc.toIso8601String(),
        'coachId': coachId,
        'coachName': coachName,
        'maxCapacity': maxCapacity,
        'category': category,
        'lane': lane,
        'branchId': currentBranchId,
        'organizationId': currentOrgId,
        'timezone': currentTimezone,
        'enrolledChildIds': currentEnrolled,
        'attendedChildIds': currentAttended,
        'bookedSubscriptions': currentBookedSubs,
        'locationId': currentLocationId,
        'poolId': currentPoolId,
      };

      await docRef.set(classMap, SetOptions(merge: true));

      final updatedClass = GroupClass(
        id: classId,
        title: title,
        startTime: startUtc,
        endTime: endUtc,
        coachId: coachId,
        coachName: coachName,
        maxCapacity: maxCapacity,
        category: category,
        lane: lane,
        branchId: currentBranchId,
        organizationId: currentOrgId,
        timezone: currentTimezone,
        enrolledChildIds: currentEnrolled,
        attendedChildIds: currentAttended,
        locationId: currentLocationId,
        poolId: currentPoolId,
      );

      final Map<String, GroupClass> dedup = {
        for (final c in (state.value ?? <GroupClass>[])) c.id: c,
        classId: updatedClass,
      };
      final newList = dedup.values.toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));
      state = AsyncData(newList);
      cachedClasses = newList;

      final timeStr =
          '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';
      final slotStr = lane.isNotEmpty ? '$timeStr, $lane' : timeStr;
      _logActivity(
        type: ClassActivityType.rescheduled,
        classId: classId,
        classTitle: title,
        coachId: coachId,
        coachName: coachName,
        branchId: currentBranchId,
        message: 'schedule.log_rescheduled'.tr(namedArgs: {
          'title': title,
          'slot': slotStr,
        }),
      );

      if (currentEnrolled.isNotEmpty) {
        ScheduleSeriesAndCleanupService.notifyEnrolledClientsAboutChange(
          classId: classId,
          title: title,
          startTime: startTime,
          coachId: coachId,
          coachName: coachName,
          enrolledChildIds: currentEnrolled,
        );
      }

      return true;
    } catch (e) {
      debugPrint('Error in updateClass: $e');
      return false;
    }
  }

  /// Batch update all classes belonging to the same recurring series
  Future<int> updateClassSeries({
    required String originalTitle,
    DateTime? originalStartTime,
    String? branchId,
    required String coachId,
    required String lane,
    required String newTitle,
    required String newCategory,
    required int newMaxCapacity,
    String? newCoachId,
    String? newCoachName,
    String? newLane,
    DateTime? newStartTime,
    DateTime? newEndTime,
    String? locationId,
    String? poolId,
  }) async {
    try {
      final currentList = state.value ?? <GroupClass>[];
      final updatedList =
          await ScheduleSeriesAndCleanupService.updateClassSeriesInFirestore(
        currentList: currentList,
        originalTitle: originalTitle,
        originalStartTime: originalStartTime,
        branchId: branchId,
        coachId: coachId,
        lane: lane,
        newTitle: newTitle,
        newCategory: newCategory,
        newMaxCapacity: newMaxCapacity,
        newCoachId: newCoachId,
        newCoachName: newCoachName,
        newLane: newLane,
        newStartTime: newStartTime,
        newEndTime: newEndTime,
        locationId: locationId,
        poolId: poolId,
      );
      if (updatedList == null) return 0;

      int changedCount = 0;
      for (int i = 0; i < currentList.length; i++) {
        if (!identical(currentList[i], updatedList[i])) {
          changedCount++;
        }
      }
      state = AsyncData(updatedList);
      cachedClasses = updatedList;
      return changedCount;
    } catch (e) {
      debugPrint('Error in updateClassSeries: $e');
      return 0;
    }
  }

  Future<bool> deleteClass(String classId) async {
    try {
      final info = await ScheduleSeriesAndCleanupService.deleteClassWithRefunds(
        classId: classId,
        defaultBranchId: ref.read(effectiveBranchProvider).id,
      );

      final current = state.value ?? [];
      final updated = current.where((c) => c.id != classId).toList();
      state = AsyncData(updated);
      cachedClasses = updated;

      _logActivity(
        type: ClassActivityType.classCancelled,
        classId: classId,
        classTitle: info.title,
        coachId: info.coachId,
        coachName: info.coachName,
        branchId: info.classBranchId,
        message: info.enrolledCount > 0
            ? 'schedule.log_class_cancelled_with_refund'.tr(namedArgs: {
                'title': info.title,
                'count': info.enrolledCount.toString(),
              })
            : 'schedule.log_class_cancelled_by_admin'.tr(namedArgs: {
                'title': info.title,
              }),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Optimistically removes participants from scheduled classes in memory and state.
  void removeParticipantsFromClasses(
    List<String> participantIds, {
    String? onlyClassId,
  }) {
    if (participantIds.isEmpty) return;
    final currentList = state.value ?? cachedClasses ?? [];
    final updated = currentList.map((c) {
      if (onlyClassId != null && c.id != onlyClassId) return c;
      final hasEnrolled =
          c.enrolledChildIds.any((id) => participantIds.contains(id));
      final hasAttended =
          c.attendedChildIds.any((id) => participantIds.contains(id));
      if (hasEnrolled || hasAttended) {
        final newEnrolled = c.enrolledChildIds
            .where((id) => !participantIds.contains(id))
            .toList();
        final newAttended = c.attendedChildIds
            .where((id) => !participantIds.contains(id))
            .toList();
        return c.copyWith(
          enrolledChildIds: newEnrolled,
          attendedChildIds: newAttended,
        );
      }
      return c;
    }).toList();
    cachedClasses = updated;
    state = AsyncData(updated);
  }

  Future<void> _logActivity({
    required ClassActivityType type,
    required String classId,
    required String classTitle,
    required String coachId,
    required String coachName,
    String? attendeeId,
    String? attendeeName,
    String? parentName,
    String? parentPhone,
    String? branchId,
    required String message,
  }) async {
    try {
      final effectiveBranch = (branchId != null && branchId.trim().isNotEmpty)
          ? branchId.trim()
          : ref.read(effectiveBranchProvider).id;
      final docRef =
          FirebaseFirestore.instance.collection('class_activities').doc();
      final act = ClassActivity(
        id: docRef.id,
        type: type,
        classId: classId,
        classTitle: classTitle,
        coachId: coachId,
        coachName: coachName,
        attendeeId: attendeeId,
        attendeeName: attendeeName,
        parentName: parentName,
        parentPhone: parentPhone,
        timestamp: DateTime.now(),
        message: message,
        branchId: effectiveBranch,
      );
      await docRef.set(act.toJson());
    } catch (e) {
      debugPrint('Error logging class activity: $e');
    }
  }
}
