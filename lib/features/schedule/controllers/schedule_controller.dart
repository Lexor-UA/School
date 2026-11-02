import 'package:flutter/foundation.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/models/class_activity.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:collection/collection.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/schedule/models/class_conflict.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/schedule/services/recurring_schedule_generator.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_data_integrity_validator.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';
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
        data['timestamp'] = (data['timestamp'] as Timestamp).toDate().toIso8601String();
      }
      final act = ClassActivity.fromJson(data);
      if (isAllLocations || activeBranchId == null || act.branchId == activeBranchId) {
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
    // 1. Fast in-memory check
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

    // 2. Authoritative Firestore query for the date to avoid race conditions or uninitialized cache
    try {
      final dayStart = DateTime(startTime.year, startTime.month, startTime.day);
      final dayEnd = dayStart.add(const Duration(days: 1));
      final snapshot = await FirebaseFirestore.instance
          .collection('classes')
          .where('startTime', isGreaterThanOrEqualTo: dayStart.toIso8601String())
          .where('startTime', isLessThan: dayEnd.toIso8601String())
          .get();

      final List<GroupClass> remoteClasses = [];
      for (final doc in snapshot.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data() as Map);
          data['id'] = doc.id;
          if (data['startTime'] is Timestamp) {
            data['startTime'] = (data['startTime'] as Timestamp).toDate().toIso8601String();
          }
          if (data['endTime'] is Timestamp) {
            data['endTime'] = (data['endTime'] as Timestamp).toDate().toIso8601String();
          }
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
  final Set<String> _healedClassIds = {};

  static List<GroupClass> getImmediateSeedClasses([String branchId = 'kyiv']) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final class1Time = DateTime(today.year, today.month, today.day, 10, 0);
    final class2Time = DateTime(today.year, today.month, today.day, 16, 0);

    return [
      GroupClass(
        id: 'seed_olena_1_${today.millisecondsSinceEpoch}',
        title: 'Групове плавання: Дельфіни',
        category: 'Групове',
        startTime: class1Time,
        endTime: class1Time.add(const Duration(hours: 1)),
        coachId: 'default_coach',
        coachName: 'Олена Коваль',
        lane: 'Доріжка 2',
        branchId: branchId,
        maxCapacity: 8,
        enrolledChildIds: const ['demo_child_1', 'demo_child_2', 'demo_child_3'],
        attendedChildIds: const ['demo_child_1'],
      ),
      GroupClass(
        id: 'seed_olena_2_${today.millisecondsSinceEpoch}',
        title: 'Індивідуальне тренування: Техніка брасу',
        category: 'Індивідуальне',
        startTime: class2Time,
        endTime: class2Time.add(const Duration(hours: 1)),
        coachId: 'default_coach',
        coachName: 'Олена Коваль',
        lane: 'Доріжка 1',
        branchId: branchId,
        maxCapacity: 1,
        enrolledChildIds: const ['demo_child_1'],
        attendedChildIds: const [],
      ),
    ];
  }

  @override
  Stream<List<GroupClass>> build() async* {
    final tenancyState = ref.watch(tenancyControllerProvider);
    final activeBranchId = tenancyState.activeBranchId;
    final isAllLocations = tenancyState.isAllLocationsSelected;

    // 1. Instantly yield cached or seed classes on microtask 0 to completely eliminate loading delay
    if (cachedClasses != null && cachedClasses!.isNotEmpty) {
      final initialFiltered = isAllLocations || activeBranchId == null
          ? cachedClasses!
          : cachedClasses!.where((c) => c.branchId == activeBranchId).toList();
      yield initialFiltered;
    } else if (activeBranchId == null || activeBranchId == 'kyiv') {
      final seed = getImmediateSeedClasses('kyiv');
      yield seed;
    } else {
      yield const <GroupClass>[];
    }

    Query<Map<String, dynamic>> query = FirebaseFirestore.instance.collection('classes');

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
            data['startTime'] = (data['startTime'] as Timestamp).toDate().toUtc().toIso8601String();
          }
          if (data['endTime'] is Timestamp) {
            data['endTime'] = (data['endTime'] as Timestamp).toDate().toUtc().toIso8601String();
          }

          // Self-heal group classes created with maxCapacity <= 2 or wrong category
          final titleLower = (data['title'] as String? ?? '').toLowerCase();
          final isGroupTitle = titleLower.contains('групов') || titleLower.contains('аквааеробіка');
          final currentCap = (data['maxCapacity'] as num?)?.toInt() ?? 0;
          if (isGroupTitle && currentCap <= 2) {
            data['maxCapacity'] = 10;
            final correctCategory = titleLower.contains('аквааеробіка') ? 'Аквааеробіка' : 'Групове';
            data['category'] = correctCategory;
            if (!_healedClassIds.contains('${doc.id}_cap')) {
              _healedClassIds.add('${doc.id}_cap');
              doc.reference.update({
                'maxCapacity': 10,
                'category': correctCategory,
              }).catchError((e) {
                debugPrint('Failed to auto-heal group class ${doc.id}: $e');
              });
            }
          }

          // Self-heal classes created in adult 25m pool where title defaulted to 'Junior Pro'
          final rawPoolId = (data['poolId'] as String? ?? '').toLowerCase();
          final rawLane = (data['lane'] as String? ?? '').toLowerCase();
          final isAdultPoolOrLane = rawPoolId.contains('25m') ||
              rawPoolId.contains('sport') ||
              rawLane.contains('доріжка') ||
              rawLane.contains('lane');
          if (titleLower == 'junior pro' && isAdultPoolOrLane) {
            data['title'] = 'Плавання для дорослих';
            data['category'] = 'Плавання (Дорослі)';
            if (!_healedClassIds.contains('${doc.id}_adult')) {
              _healedClassIds.add('${doc.id}_adult');
              doc.reference.update({
                'title': 'Плавання для дорослих',
                'category': 'Плавання (Дорослі)',
              }).catchError((e) {
                debugPrint('Failed to auto-heal adult pool class ${doc.id}: $e');
              });
            }
          }

          final groupClass = GroupClass.fromJson(data);
          // In-memory filter for historical classes (eliminates composite index requirement in Firestore)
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
      final result = uniqueClasses.values.toList();
      result.sort((a, b) => a.startTime.compareTo(b.startTime));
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

    final family = ref.read(familyStreamProvider).value;
    final familyParentIds = (family != null && family.parentIds.isNotEmpty)
        ? family.parentIds
        : [user.id];
    final effectiveUserId = targetUserId ?? (familyParentIds.contains(childId) ? childId : user.id);
    final childrenAsync = ref.read(childrenControllerProvider);
    final children = childrenAsync.value ?? [];

    String getMemberName(String id) {
      if (id == user.id) return user.name;
      if (family != null && family.parentNames.containsKey(id) && family.parentNames[id]!.trim().isNotEmpty) {
        return family.parentNames[id]!;
      }
      final ch = children.where((c) => c.id == id).firstOrNull;
      if (ch != null) return ch.name;
      return id;
    }

    String ownerName = targetOwnerName ?? getMemberName(childId);
    final isAdult = childId == effectiveUserId || (targetUserId == null && familyParentIds.contains(childId));

    // Get the subscription for effective user / family
    final subscriptionController = ref.read(subscriptionControllerProvider.notifier);
    Subscription? subscription;

    // Check if target class is a split class
    final classDocPre = await FirebaseFirestore.instance.collection('classes').doc(classId).get();
    final groupClassPreTitle = (classDocPre.data()?['title'] as String? ?? '').toLowerCase();
    final bool isSplitPre = groupClassPreTitle.contains('спліт') || groupClassPreTitle.contains('split');

    DateTime? classStartTime;
    final classData = classDocPre.data();
    if (classData != null && classData['startTime'] != null) {
      if (classData['startTime'] is Timestamp) {
        classStartTime = (classData['startTime'] as Timestamp).toDate();
      } else if (classData['startTime'] is String) {
        classStartTime = DateTime.tryParse(classData['startTime'] as String);
      }
    }

    if (secondParticipantId != null || isSplitPre) {
      // Prioritize split subscription for the user / family
      final userSubs = subscriptionController.getSubscriptionsForUser(effectiveUserId);
      subscription = userSubs.firstWhereOrNull((s) => s.isActive && s.remainingClasses > 0 && s.isSplitSubscription);

      if (subscription == null && family != null) {
        for (final pId in family.parentIds) {
          if (pId != effectiveUserId) {
            final partnerSubs = subscriptionController.getSubscriptionsForUser(pId);
            subscription = partnerSubs.firstWhereOrNull((s) => s.isActive && s.remainingClasses > 0 && s.isSplitSubscription);
            if (subscription != null) break;
          }
        }
      }
    } else {
      subscription = subscriptionController.getSubscriptionForOwner(
        effectiveUserId,
        ownerName,
        isAdult: isAdult,
        isSplit: false,
        familyUserIds: familyParentIds,
      );
      if (subscription?.isSplitSubscription == true) {
        subscription = null;
      }
    }
    
    if (subscription == null || subscription.remainingClasses <= 0 || !subscription.isActive) {
      return BookingResult.noSubscription;
    }

    final effectiveSubscription = subscription;

    if (classStartTime != null && effectiveSubscription.expiryDate != null) {
      final endOfExpiryDay = DateTime(
        effectiveSubscription.expiryDate!.year,
        effectiveSubscription.expiryDate!.month,
        effectiveSubscription.expiryDate!.day,
        23, 59, 59,
      );
      if (classStartTime.isAfter(endOfExpiryDay)) {
        final expiryStr = DateFormat('dd.MM.yyyy').format(effectiveSubscription.expiryDate!);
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
      final classRef = FirebaseFirestore.instance.collection('classes').doc(classId);
      final subRef = FirebaseFirestore.instance.collection('subscriptions').doc(effectiveSubscription.id);
      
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

        // Multi-tenancy cross-branch integrity check (TZ Point 29)
        final bookingIntegrity = BranchDataIntegrityValidator.validateClientBooking(
          clientBranchId: user.branchId,
          classBranchId: groupClass.branchId,
          subscriptionBranchId: effectiveSubscription.branchId,
        );
        if (!bookingIntegrity.isValid) {
          result = BookingResult(
            isSuccess: false,
            message: bookingIntegrity.errorMessage ?? 'schedule.err_cross_branch_booking'.tr(),
            status: BookingStatus.error,
          );
          return;
        }

        // Strict category validation between class and subscription
        if (groupClass.isSplit && !effectiveSubscription.isSplitSubscription) {
          result = BookingResult(
            isSuccess: false,
            message: 'schedule.err_split_requires_split_sub'.tr(),
            status: BookingStatus.error,
          );
          return;
        }

        if (!groupClass.isSplit && effectiveSubscription.isSplitSubscription) {
          result = BookingResult(
            isSuccess: false,
            message: 'schedule.err_split_sub_only_for_split'.tr(),
            status: BookingStatus.error,
          );
          return;
        }

        // Determine all members to enroll
        final List<String> attendeesToAdd = [childId];
        if (groupClass.isSplit && groupClass.enrolledChildIds.isEmpty) {
          if (secondParticipantId != null && secondParticipantId != childId) {
            attendeesToAdd.add(secondParticipantId);
          } else if (autoEnrollFamilyForSplit) {
            if (childId != user.id) {
              attendeesToAdd.add(user.id);
            } else {
              // If parent booked: check available family members (partner, children)
              final partnerId = family?.getOtherParentId(user.id);
              if (children.isEmpty && partnerId != null) {
                attendeesToAdd.add(partnerId);
              } else if (children.length == 1 && partnerId == null) {
                attendeesToAdd.add(children.first.id);
              } else {
                // If there are multiple family options, DO NOT guess! Force selection.
                result = BookingResult(
                  isSuccess: false,
                  message: 'schedule.err_split_select_both'.tr(),
                  status: BookingStatus.error,
                );
                return;
              }
            }
          }
        }

        // Validate each attendee
        for (final attId in attendeesToAdd) {
          final isAttAdult = attId == effectiveUserId || familyParentIds.contains(attId);
          
          if (!groupClass.isSplit) {
            if (isAttAdult && groupClass.isChildOnly) {
              result = BookingResult(
                isSuccess: false,
                message: 'schedule.err_class_children_only'.tr(),
                status: BookingStatus.error,
              );
              return;
            }

            if (!isAttAdult && groupClass.isAdultOnly) {
              result = BookingResult(
                isSuccess: false,
                message: 'schedule.err_class_adults_only'.tr(),
                status: BookingStatus.error,
              );
              return;
            }

            if (!isAttAdult && effectiveSubscription.isAdultOnlySubscription) {
              result = BookingResult(
                isSuccess: false,
                message: 'schedule.err_adult_sub_for_child'.tr(),
                status: BookingStatus.error,
              );
              return;
            }

            if (isAttAdult && effectiveSubscription.isChildOnlySubscription) {
              result = BookingResult(
                isSuccess: false,
                message: 'schedule.err_child_sub_for_adult'.tr(),
                status: BookingStatus.error,
              );
              return;
            }
          }

          if (!isAttAdult) {
            final child = children.where((c) => c.id == attId).firstOrNull;
            final childAge = child?.ageAt(groupClass.startTime) ?? child?.currentAge;
            if (childAge != null && !groupClass.isAgeCompatible(childAge)) {
              final range = groupClass.ageRange;
              final childName = child?.name ?? '';
              final msg = childAge >= 16 && groupClass.isChildOnly
                  ? 'schedule.err_child_16_plus'.tr(namedArgs: {
                      'name': childName,
                      'age': childAge.toString(),
                    })
                  : (childAge <= 5
                      ? 'schedule.err_child_under_6_class'.tr(namedArgs: {
                          'name': childName,
                          'age': childAge.toString(),
                        })
                      : 'schedule.err_child_age_mismatch'.tr(namedArgs: {
                          'name': childName,
                          'age': childAge.toString(),
                          'min': (range?.$1 ?? 0).toString(),
                          'max': (range?.$2 ?? 0).toString(),
                        }));
              result = BookingResult(
                isSuccess: false,
                message: msg,
                status: BookingStatus.error,
              );
              return;
            }

            if (childAge != null && !effectiveSubscription.isAgeCompatible(childAge)) {
              final subRange = effectiveSubscription.ageRange;
              final subMsg = childAge <= 5
                  ? 'schedule.err_child_under_6_sub'.tr(namedArgs: {
                      'age': childAge.toString(),
                    })
                  : 'schedule.err_sub_age_mismatch'.tr(namedArgs: {
                      'min': (subRange?.$1 ?? 0).toString(),
                      'max': (subRange?.$2 ?? 0).toString(),
                      'age': childAge.toString(),
                    });
              result = BookingResult(
                isSuccess: false,
                message: subMsg,
                status: BookingStatus.error,
              );
              return;
            }
          }
        }
        
        final subData = Map<String, dynamic>.from(subDoc.data()! as Map);
        final remainingClasses = subData['remainingClasses'] as int? ?? 0;
        final isSubActive = subData['isActive'] as bool? ?? false;

        if (remainingClasses <= 0 || !isSubActive) {
          result = BookingResult.noSubscription;
          return;
        }

        DateTime? subExpiry = effectiveSubscription.expiryDate;
        if (subData['expiryDate'] is Timestamp) {
          subExpiry = (subData['expiryDate'] as Timestamp).toDate();
        } else if (subData['expiryDate'] is String) {
          subExpiry = DateTime.tryParse(subData['expiryDate'] as String);
        }

        if (subExpiry != null) {
          final endOfExpiryDay = DateTime(subExpiry.year, subExpiry.month, subExpiry.day, 23, 59, 59);
          if (groupClass.startTime.isAfter(endOfExpiryDay)) {
            final expiryStr = DateFormat('dd.MM.yyyy').format(subExpiry);
            final dateStr = DateFormat('dd.MM.yyyy').format(groupClass.startTime);
            result = BookingResult(
              isSuccess: false,
              message: 'schedule.err_sub_expires_before_class'.tr(namedArgs: {
                'expiry': expiryStr,
                'date': dateStr,
              }),
              status: BookingStatus.error,
            );
            return;
          }
        }

        if (groupClass.startTime.isBefore(DateTime.now())) {
          result = BookingResult.classPast;
          return;
        }

        for (final attId in attendeesToAdd) {
          if (groupClass.enrolledChildIds.contains(attId)) {
            result = BookingResult.alreadyBooked;
            return;
          }
        }

        if (groupClass.enrolledChildIds.length + attendeesToAdd.length > groupClass.maxCapacity) {
          result = BookingResult.classFull;
          return;
        }

        if (remainingClasses <= 0) {
          result = BookingResult.noSubscription;
          return;
        }

        // Time overlap check across other classes
        final conflictingClass = (state.value ?? const <GroupClass>[]).firstWhereOrNull((c) {
          if (c.id == classId) return false;
          final overlaps = c.startTime.isBefore(groupClass.endTime) && c.endTime.isAfter(groupClass.startTime);
          if (!overlaps) return false;
          return c.enrolledChildIds.any((id) => attendeesToAdd.contains(id));
        });

        if (conflictingClass != null) {
          result = BookingResult(
            isSuccess: false,
            message: 'schedule.err_student_time_overlap'.tr(),
            status: BookingStatus.error,
          );
          return;
        }

        List<String> newEnrolled = List.from(groupClass.enrolledChildIds)..addAll(attendeesToAdd);
        int newRemaining = remainingClasses - 1;
        
        final bookedMap = Map<String, dynamic>.from((data['bookedSubscriptions'] as Map?) ?? {});
        for (final attId in attendeesToAdd) {
          bookedMap[attId] = effectiveSubscription.id;
        }

        final Map<String, dynamic> classUpdates = {
          'enrolledChildIds': newEnrolled,
          'bookedSubscriptions': bookedMap,
        };

        transaction.update(classRef, classUpdates);
        transaction.update(subRef, {
          'remainingClasses': newRemaining,
          'isActive': newRemaining > 0
        });
        
        confirmedAttendees = List.from(attendeesToAdd);
        final enrolledNames = attendeesToAdd.map(getMemberName).join(' ${'common.and'.tr()} ');
        result = groupClass.isSplit && attendeesToAdd.length == 2
            ? BookingResult(
                isSuccess: true,
                message: 'schedule.booking_split_success'.tr(namedArgs: {
                  'names': enrolledNames,
                }),
                status: BookingStatus.success,
              )
            : BookingResult.success;
      }, timeout: const Duration(seconds: 10), maxAttempts: 2);
      
      if (result.isSuccess && bookedClass != null) {
        final enrolledNames = confirmedAttendees.isNotEmpty
            ? confirmedAttendees.map(getMemberName).join(' ${'common.and'.tr()} ')
            : ownerName;
        _logActivity(
          type: ClassActivityType.booking,
          classId: classId,
          classTitle: bookedClass!.title,
          coachId: bookedClass!.coachId,
          coachName: bookedClass!.coachName,
          attendeeId: childId,
          attendeeName: enrolledNames,
          parentName: user.name,
          parentPhone: user.phone,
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
          : 'schedule.err_booking_exception'.tr(namedArgs: {'error': e.toString()});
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
       if (family != null && family.parentNames.containsKey(childId) && family.parentNames[childId]!.trim().isNotEmpty) {
         ownerName = family.parentNames[childId]!;
       } else {
         final childrenAsync = ref.read(childrenControllerProvider);
         final children = childrenAsync.value ?? [];
         try {
           ownerName = children.firstWhere((c) => c.id == childId).name;
         } catch (e) {
           // ignore
         }
       }
    }

    final subscriptionController = ref.read(subscriptionControllerProvider.notifier);
    final subscription = subscriptionController.getAnySubscriptionForOwner(effectiveUserId, ownerName);
    
    try {
      final classRef = FirebaseFirestore.instance.collection('classes').doc(classId);
      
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
        
        if (user.role == UserRole.parent && !isAdminOverride) {
          final nowInBranch = BranchTimezoneHelper.toBranchLocalTime(DateTime.now(), groupClass.branchId);
          final diffMinutes = groupClass.branchStartTime.difference(nowInBranch).inMinutes;
          if (diffMinutes < 300) {
            return;
          }
        }

        if (groupClass.enrolledChildIds.contains(childId)) {
          final isSplitClass = groupClass.isSplit;
          // For Split training: cancel booking for BOTH participants
          final List<String> membersToRemove = isSplitClass
              ? List<String>.from(groupClass.enrolledChildIds)
              : [childId];
          removedMembers = membersToRemove;

          List<String> newEnrolled = List.from(groupClass.enrolledChildIds);
          for (final mId in membersToRemove) {
            newEnrolled.remove(mId);
          }

          final bookedSubMap = data['bookedSubscriptions'] as Map?;
          final Map<String, int> refundCountBySubId = {};

          for (final mId in membersToRemove) {
            final bookedSubId = bookedSubMap?[mId] as String?;
            final activeSubId = subscription?.id.trim();
            final subId = (bookedSubId != null && bookedSubId.trim().isNotEmpty)
                ? bookedSubId.trim()
                : (activeSubId != null && activeSubId.isNotEmpty ? activeSubId : null);

            if (subId != null && subId.isNotEmpty) {
              refundCountBySubId[subId] = isSplitClass
                  ? 1
                  : ((refundCountBySubId[subId] ?? 0) + 1);
            }
          }

          // 1. Fetch all subscriptions first (all transaction reads must execute before writes)
          final Map<String, DocumentSnapshot> subDocs = {};
          for (final subId in refundCountBySubId.keys) {
            final subRef = FirebaseFirestore.instance.collection('subscriptions').doc(subId);
            subDocs[subId] = await transaction.get(subRef);
          }

          // 2. Apply subscription refunds (writes)
          for (final entry in refundCountBySubId.entries) {
            final subDoc = subDocs[entry.key];
            final refundCount = entry.value;
            if (subDoc != null && subDoc.exists) {
              final subData = Map<String, dynamic>.from(subDoc.data()! as Map);
              final remainingClasses = subData['remainingClasses'] as int? ?? 0;
              final totalClasses = subData['totalClasses'] as int? ?? (remainingClasses + refundCount);
              if (remainingClasses < totalClasses) {
                int newRemaining = (remainingClasses + refundCount).clamp(0, totalClasses);
                transaction.update(subDoc.reference, {
                  'remainingClasses': newRemaining,
                  'isActive': true,
                });
              }
            }
          }
          
          final isCustomBooking = data['isCustomBooking'] == true || data['createdByRole'] == 'parent';
          if (newEnrolled.isEmpty && isCustomBooking) {
            transaction.delete(classRef);
          } else {
            final bookedMap = Map<String, dynamic>.from((data['bookedSubscriptions'] as Map?) ?? {});
            for (final mId in membersToRemove) {
              bookedMap.remove(mId);
            }
            final Map<String, dynamic> classUpdates = {
              'enrolledChildIds': newEnrolled,
              'bookedSubscriptions': bookedMap,
            };
            transaction.update(classRef, classUpdates);
          }
          
          success = true;
        }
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

    // Collision check (Lane, Coach, and Enrolled Members) - authoritative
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

    // Multi-tenancy coach assignment guard (TZ Point 30)
    if (coachId != 'unassigned' && coachId.isNotEmpty) {
      try {
        final coachDoc = await FirebaseFirestore.instance.collection('users').doc(coachId).get();
        if (coachDoc.exists) {
          final coachData = Map<String, dynamic>.from(coachDoc.data() as Map);
          coachData['id'] = coachDoc.id;
          final coachUser = AppUser.fromJson(coachData);
          final coachValidation = BranchDataIntegrityValidator.validateCoachAssignment(
            coach: coachUser,
            branchId: activeBranch.id,
          );
          if (!coachValidation.isValid) {
            lastConflict = ClassConflict(
              type: ClassConflictType.coachConflict,
              message: coachValidation.errorMessage ?? 'admin.err_coach_no_branch_access'.tr(),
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
      final isSplit = titleLower.contains('спліт') || titleLower.contains('split');
      final subscriptionController = ref.read(subscriptionControllerProvider.notifier);
      final userSubs = subscriptionController.getSubscriptionsForUser(user.id);
      final family = ref.read(familyStreamProvider).value;
      final familyParentIds = (family != null && family.parentIds.isNotEmpty) ? family.parentIds : [user.id];

      if (isSplit) {
        // Priority 1: dedicated active split subscription of user
        subscription = userSubs.where((s) => s.isActive && s.remainingClasses > 0).firstWhereOrNull(
          (s) => s.isSplitSubscription || (s.serviceName?.toLowerCase().contains('спліт') ?? false),
        );

        // Priority 2: dedicated active split subscription of partner
        if (subscription == null && family != null) {
          for (final pId in family.parentIds) {
            if (pId != user.id) {
              final partnerSubs = subscriptionController.getSubscriptionsForUser(pId);
              subscription = partnerSubs.where((s) => s.isActive && s.remainingClasses > 0).firstWhereOrNull(
                (s) => s.isSplitSubscription || (s.serviceName?.toLowerCase().contains('спліт') ?? false),
              );
              if (subscription != null) break;
            }
          }
        }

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
            23, 59, 59,
          );
          if (startTime.isAfter(endOfExpiryDay)) {
            final expiryStr = DateFormat('dd.MM.yyyy').format(subscription.expiryDate!);
            final dateStr = DateFormat('dd.MM.yyyy').format(startTime);
            lastConflict = ClassConflict(
              type: ClassConflictType.subscriptionExpired,
              message: 'schedule.err_split_sub_expires_before_class'.tr(namedArgs: {
                'expiry': expiryStr,
                'date': dateStr,
              }),
            );
            return false;
          }
        }
      } else {
        // Non-split: each participant in enrolledChildIds must have a subscription
        final isChildService = titleLower.contains('діт') || titleLower.contains('дитяч') || titleLower.contains('junior');
        final isAdultService = titleLower.contains('доросла') || titleLower.contains('дорослих') || titleLower.contains('adult') || titleLower.contains('аквааеробіка');

        for (final attId in enrolledChildIds) {
          final isAttAdult = attId == user.id || familyParentIds.contains(attId);
          String ownerName = user.name;
          if (!isAttAdult) {
            final childrenAsync = ref.read(childrenControllerProvider);
            final children = childrenAsync.value ?? [];
            try {
              ownerName = children.firstWhere((c) => c.id == attId).name;
            } catch (_) {}
          } else if (attId != user.id && family != null && family.parentNames.containsKey(attId)) {
            ownerName = family.parentNames[attId]!;
          }

          if (isAttAdult && isChildService) return false;
          if (!isAttAdult && isAdultService) return false;

          Subscription? sub = subscriptionController.getSubscriptionForOwner(attId, ownerName, isAdult: isAttAdult, isSplit: false, familyUserIds: familyParentIds);
          sub ??= subscriptionController.getSubscriptionForOwner(user.id, ownerName, isAdult: isAttAdult, isSplit: false, familyUserIds: familyParentIds);

          if (sub == null || sub.isSplitSubscription) {
            lastConflict = ClassConflict(
              type: ClassConflictType.participantConflict,
              message: 'schedule.err_missing_sub_for_owner'.tr(namedArgs: {'name': ownerName}),
            );
            return false;
          }

          final alreadyUsed = deductionCounts[sub.id] ?? 0;
          if (sub.remainingClasses - alreadyUsed <= 0) {
            lastConflict = ClassConflict(
              type: ClassConflictType.participantConflict,
              message: 'schedule.err_insufficient_classes_for_owner'.tr(namedArgs: {'name': ownerName}),
            );
            return false;
          }

          if (sub.expiryDate != null) {
            final endOfExpiryDay = DateTime(
              sub.expiryDate!.year,
              sub.expiryDate!.month,
              sub.expiryDate!.day,
              23, 59, 59,
            );
            if (startTime.isAfter(endOfExpiryDay)) {
              final expiryStr = DateFormat('dd.MM.yyyy').format(sub.expiryDate!);
              final dateStr = DateFormat('dd.MM.yyyy').format(startTime);
              lastConflict = ClassConflict(
                type: ClassConflictType.subscriptionExpired,
                message: 'schedule.err_sub_for_owner_expires_before_class'.tr(namedArgs: {
                  'name': ownerName,
                  'expiry': expiryStr,
                  'date': dateStr,
                }),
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
      final activeBranch = ref.read(effectiveBranchProvider);
      final branchConfig = BranchConfig.forBranch(activeBranch.id);
      final defaultLoc = branchConfig.locations.isNotEmpty ? branchConfig.locations.first : null;
      final effectiveLocationId = (locationId != null && locationId.isNotEmpty)
          ? locationId
          : (defaultLoc?.id ?? 'kyiv_main');
      final effectivePoolId = (poolId != null && poolId.isNotEmpty)
          ? poolId
          : (defaultLoc != null && defaultLoc.pools.isNotEmpty ? defaultLoc.pools.first.id : 'pool_25m');

      final newClassRef = FirebaseFirestore.instance.collection('classes').doc();
      final newClass = GroupClass(
        id: newClassRef.id,
        title: title,
        startTime: startTime,
        endTime: endTime,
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
          final subRef = FirebaseFirestore.instance.collection('subscriptions').doc(subId);
          final subDoc = await transaction.get(subRef);
          
          if (!subDoc.exists) throw Exception("Subscription missing");
          
          final subData = Map<String, dynamic>.from(subDoc.data()! as Map);
          final remainingClasses = subData['remainingClasses'] as int;
          
          if (remainingClasses <= 0) throw Exception("No classes left");

          DateTime? subExpiry = activeSub.expiryDate;
          if (subData['expiryDate'] is Timestamp) {
            subExpiry = (subData['expiryDate'] as Timestamp).toDate();
          } else if (subData['expiryDate'] is String) {
            subExpiry = DateTime.tryParse(subData['expiryDate'] as String);
          }
          if (subExpiry != null) {
            final endOfExpiryDay = DateTime(subExpiry.year, subExpiry.month, subExpiry.day, 23, 59, 59);
            if (startTime.isAfter(endOfExpiryDay)) {
              throw Exception("Subscription expired before class date");
            }
          }
          
          int newRemaining = remainingClasses - 1;
          
          final classMap = newClass.toJson();
          if (isCustomBooking || user.role == UserRole.parent) {
            classMap['isCustomBooking'] = true;
            classMap['createdByRole'] = user.role.name;
          }
          if (enrolledChildIds.isNotEmpty) {
            final bookedMap = <String, String>{};
            for (final eId in enrolledChildIds) {
              bookedMap[eId] = subId;
            }
            classMap['bookedSubscriptions'] = bookedMap;
          }

          transaction.set(newClassRef, classMap);
          transaction.update(subRef, {
            'remainingClasses': newRemaining,
            'isActive': newRemaining > 0
          });
        });
      } else if (memberSubscriptions.isNotEmpty) {
        await FirebaseFirestore.instance.runTransaction((transaction) async {
          final Map<String, int> currentRemainings = {};
          for (final subId in deductionCounts.keys) {
            final sRef = FirebaseFirestore.instance.collection('subscriptions').doc(subId);
            final sDoc = await transaction.get(sRef);
            if (!sDoc.exists) throw Exception("Subscription missing: $subId");
            final rem = (sDoc.data()!['remainingClasses'] as num).toInt();
            final needed = deductionCounts[subId]!;
            if (rem < needed) throw Exception("Not enough classes in subscription $subId");

            DateTime? subExpiry = memberSubscriptions.values.firstWhereOrNull((s) => s.id == subId)?.expiryDate;
            if (sDoc.data()!['expiryDate'] is Timestamp) {
              subExpiry = (sDoc.data()!['expiryDate'] as Timestamp).toDate();
            } else if (sDoc.data()!['expiryDate'] is String) {
              subExpiry = DateTime.tryParse(sDoc.data()!['expiryDate'] as String);
            }
            if (subExpiry != null) {
              final endOfExpiryDay = DateTime(subExpiry.year, subExpiry.month, subExpiry.day, 23, 59, 59);
              if (startTime.isAfter(endOfExpiryDay)) {
                throw Exception("Subscription expired before class date");
              }
            }

            currentRemainings[subId] = rem - needed;
          }

          final classMap = newClass.toJson();
          if (isCustomBooking || user.role == UserRole.parent) {
            classMap['isCustomBooking'] = true;
            classMap['createdByRole'] = user.role.name;
          }
          final bookedMap = <String, String>{};
          for (final entry in memberSubscriptions.entries) {
            bookedMap[entry.key] = entry.value.id;
          }
          classMap['bookedSubscriptions'] = bookedMap;

          transaction.set(newClassRef, classMap);
          for (final entry in currentRemainings.entries) {
            final sRef = FirebaseFirestore.instance.collection('subscriptions').doc(entry.key);
            transaction.update(sRef, {
              'remainingClasses': entry.value,
              'isActive': entry.value > 0,
            });
          }
        });
      } else {
        final classMap = newClass.toJson();
        if (isCustomBooking || user.role == UserRole.parent) {
          classMap['isCustomBooking'] = true;
          classMap['createdByRole'] = user.role.name;
        }
        await newClassRef.set(classMap);
      }
      
      // Optimistically update state so consecutive creations see the new class instantly
      final Map<String, GroupClass> dedup = {};
      for (final c in (state.value ?? const <GroupClass>[])) {
        dedup[c.id] = c;
      }
      dedup[newClass.id] = newClass;
      state = AsyncData<List<GroupClass>>(dedup.values.toList());

      return true;
    } catch (e) {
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

      // Validate location and pool hierarchy integrity (TZ Point 30)
      final locationPoolIntegrity = BranchDataIntegrityValidator.validateLocationAndPool(
        branchId: activeBranch.id,
        locationId: locationId,
        poolId: poolId,
      );
      if (!locationPoolIntegrity.isValid) {
        lastConflict = ClassConflict(
          type: ClassConflictType.laneConflict,
          message: locationPoolIntegrity.errorMessage ?? 'admin.err_invalid_location_or_pool'.tr(),
        );
        return const CreateRecurringClassesResult(createdCount: 0);
      }

      // Validate coach assignment integrity (TZ Point 30)
      if (coachId != 'unassigned' && coachId.isNotEmpty) {
        try {
          final coachDoc = await FirebaseFirestore.instance.collection('users').doc(coachId).get();
          if (coachDoc.exists) {
            final coachData = Map<String, dynamic>.from(coachDoc.data() as Map);
            coachData['id'] = coachDoc.id;
            final coachUser = AppUser.fromJson(coachData);
            final coachIntegrity = BranchDataIntegrityValidator.validateCoachAssignment(
              coach: coachUser,
              branchId: activeBranch.id,
            );
            if (!coachIntegrity.isValid) {
              lastConflict = ClassConflict(
                type: ClassConflictType.coachConflict,
                message: coachIntegrity.errorMessage ?? 'admin.err_coach_no_branch_access'.tr(),
              );
              return const CreateRecurringClassesResult(createdCount: 0);
            }
          }
        } catch (e) {
          debugPrint('Error validating coach in createRecurringClasses: $e');
        }
      }

      final totalDays = durationWeeks * 7;
      final baseDate = DateTime(startDate.year, startDate.month, startDate.day);
      final rangeEnd = baseDate.add(Duration(days: totalDays + 1));

      // Fetch all existing classes in the full recurring range from Firestore to be authoritative
      final snap = await FirebaseFirestore.instance
          .collection('classes')
          .where('startTime', isGreaterThanOrEqualTo: baseDate.toIso8601String())
          .where('startTime', isLessThan: rangeEnd.toIso8601String())
          .get();

      final Map<String, GroupClass> allKnownClasses = {};
      for (final c in (state.value ?? const <GroupClass>[])) {
        allKnownClasses[c.id] = c;
      }
      for (final doc in snap.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data() as Map);
          data['id'] = doc.id;
          if (data['startTime'] is Timestamp) {
            data['startTime'] = (data['startTime'] as Timestamp).toDate().toIso8601String();
          }
          if (data['endTime'] is Timestamp) {
            data['endTime'] = (data['endTime'] as Timestamp).toDate().toIso8601String();
          }
          allKnownClasses[doc.id] = GroupClass.fromJson(data);
        } catch (_) {}
      }

      final existingList = allKnownClasses.values.toList();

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
      );

      final genResult = RecurringScheduleGenerator.generate(
        options: options,
        existingClasses: existingList,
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
          (i + chunkSize > genResult.classesToCreate.length) ? genResult.classesToCreate.length : i + chunkSize,
        );
        final batch = firestore.batch();
        for (final item in chunk) {
          final docRef = firestore.collection('classes').doc();
          final groupClass = item.copyWith(id: docRef.id);
          batch.set(docRef, groupClass.toJson());
          createdClasses.add(groupClass);
        }
        await batch.commit();
      }

      // Optimistically update state so newly created recurring classes are immediately visible without duplicates
      final Map<String, GroupClass> dedup = {};
      for (final c in (state.value ?? const <GroupClass>[])) {
        dedup[c.id] = c;
      }
      for (final c in createdClasses) {
        dedup[c.id] = c;
      }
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
  /// A duplicate is defined as having the same (date, startTime, lane, coachId, title) where enrolledChildIds is empty.
  /// Keeps the version with enrolled students (or the first created), and removes redundant duplicates from Firestore.
  Future<int> cleanupDuplicateClasses() async {
    if (_isCleaningUpDuplicates) return 0;
    _isCleaningUpDuplicates = true;

    try {
      final firestore = FirebaseFirestore.instance;
      final snap = await firestore
          .collection('classes')
          .where('startTime', isGreaterThanOrEqualTo: DateTime.now().subtract(const Duration(days: 45)).toIso8601String())
          .get();

      final Map<String, List<GroupClass>> slotGroups = {};

      for (final doc in snap.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data() as Map);
          data['id'] = doc.id;
          if (data['startTime'] is Timestamp) {
            data['startTime'] = (data['startTime'] as Timestamp).toDate().toIso8601String();
          }
          if (data['endTime'] is Timestamp) {
            data['endTime'] = (data['endTime'] as Timestamp).toDate().toIso8601String();
          }
          final gc = GroupClass.fromJson(data);
          final key = '${gc.startTime.toIso8601String()}_${gc.endTime.toIso8601String()}_${gc.lane.trim().toLowerCase()}_${gc.coachId.trim()}_${gc.title.trim().toLowerCase()}';
          slotGroups.putIfAbsent(key, () => []).add(gc);
        } catch (_) {}
      }

      final List<String> idsToDelete = [];

      for (final entry in slotGroups.entries) {
        final group = entry.value;
        if (group.length <= 1) continue;

        // Sort: classes with enrolled students come first
        group.sort((a, b) => b.enrolledChildIds.length.compareTo(a.enrolledChildIds.length));

        // Keep group[0]. For i = 1..length-1, delete if enrolledChildIds is empty
        for (int i = 1; i < group.length; i++) {
          final candidate = group[i];
          if (candidate.enrolledChildIds.isEmpty) {
            idsToDelete.add(candidate.id);
          }
        }
      }

      // Also clean up any in-memory duplicates in state.value with duplicate IDs
      final current = state.value ?? [];
      final Map<String, GroupClass> uniqueState = {};
      final deletedSet = idsToDelete.toSet();
      for (final c in current) {
        if (!deletedSet.contains(c.id)) {
          uniqueState[c.id] = c;
        }
      }
      state = AsyncData(uniqueState.values.toList());

      if (idsToDelete.isEmpty) {
        return 0;
      }

      // Delete from Firestore in batches
      const chunkSize = 400;
      for (int i = 0; i < idsToDelete.length; i += chunkSize) {
        final chunk = idsToDelete.sublist(
          i,
          (i + chunkSize > idsToDelete.length) ? idsToDelete.length : i + chunkSize,
        );
        final batch = firestore.batch();
        for (final id in chunk) {
          batch.delete(firestore.collection('classes').doc(id));
        }
        await batch.commit();
      }

      debugPrint('Successfully cleaned up ${idsToDelete.length} duplicate classes.');
      return idsToDelete.length;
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

    // Multi-tenancy coach assignment guard (TZ Point 30)
    if (coachId != 'unassigned' && coachId.isNotEmpty) {
      try {
        final classDoc = await FirebaseFirestore.instance.collection('classes').doc(classId).get();
        final inMem = (state.value ?? []).firstWhereOrNull((c) => c.id == classId);
        final classBranchId = (classDoc.data()?['branchId'] as String?) ?? inMem?.branchId ?? activeBranch.id;
        final coachDoc = await FirebaseFirestore.instance.collection('users').doc(coachId).get();
        if (coachDoc.exists) {
          final coachData = Map<String, dynamic>.from(coachDoc.data() as Map);
          coachData['id'] = coachDoc.id;
          final coachUser = AppUser.fromJson(coachData);
          final coachValidation = BranchDataIntegrityValidator.validateCoachAssignment(
            coach: coachUser,
            branchId: classBranchId,
          );
          if (!coachValidation.isValid) {
            lastConflict = ClassConflict(
              type: ClassConflictType.coachConflict,
              message: coachValidation.errorMessage ?? 'admin.err_coach_no_branch_access'.tr(),
            );
            return false;
          }
        }
      } catch (e) {
        debugPrint('Error validating coach in updateClass: $e');
      }
    }

    try {
      final docRef = FirebaseFirestore.instance.collection('classes').doc(classId);
      final docSnap = await docRef.get();
      final existingData = docSnap.exists ? (docSnap.data() ?? {}) : <String, dynamic>{};

      final inMem = (state.value ?? []).firstWhereOrNull((c) => c.id == classId);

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
          existingData['enrolledChildIds'] ?? inMem?.enrolledChildIds ?? []);
      final currentAttended = List<String>.from(
          existingData['attendedChildIds'] ?? inMem?.attendedChildIds ?? []);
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
      final currentPoolId = poolId ??
          existingData['poolId'] as String? ??
          inMem?.poolId ??
          '';

      final classMap = {
        'id': classId,
        'title': title,
        'startTime': startTime.toIso8601String(),
        'endTime': endTime.toIso8601String(),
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
        startTime: startTime,
        endTime: endTime,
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

      // Optimistically update in-memory state & cachedClasses
      final currentList = state.value ?? <GroupClass>[];
      final Map<String, GroupClass> dedup = {};
      for (final c in currentList) {
        dedup[c.id] = c;
      }
      dedup[classId] = updatedClass;
      final newList = dedup.values.toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));
      state = AsyncData(newList);
      cachedClasses = newList;

      final timeStr = '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';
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

      // Send notifications to enrolled clients
      if (currentEnrolled.isNotEmpty) {
        _notifyEnrolledClientsAboutChange(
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
      final matchingClasses = currentList.where((c) {
        final isBranchMatch = branchId == null || branchId.isEmpty || c.branchId == branchId;
        final isTitleMatch = c.title.trim().toLowerCase() == originalTitle.trim().toLowerCase();
        final isCoachMatch = coachId.isEmpty || coachId == 'unassigned' || c.coachId == coachId;
        final isLaneMatch = lane.isEmpty || c.lane == lane;
        final cLocal = c.branchStartTime;
        final origLocal = originalStartTime != null
            ? BranchTimezoneHelper.toBranchLocalTime(originalStartTime, c.branchId)
            : null;
        final isTimeMatch = origLocal == null ||
            (cLocal.hour == origLocal.hour && cLocal.minute == origLocal.minute);
        final isDateMatch = origLocal == null ||
            !cLocal.isBefore(DateTime(origLocal.year, origLocal.month, origLocal.day));
        return isBranchMatch && isTitleMatch && isCoachMatch && isLaneMatch && isTimeMatch && isDateMatch;
      }).toList();

      if (matchingClasses.isEmpty) return 0;

      final targetBranchId = (branchId != null && branchId.isNotEmpty)
          ? branchId
          : matchingClasses.first.branchId;

      if (newCoachId != null && newCoachId.isNotEmpty && newCoachId != 'unassigned') {
        try {
          final coachDoc = await FirebaseFirestore.instance.collection('users').doc(newCoachId).get();
          if (coachDoc.exists && coachDoc.data() != null) {
            final coachData = Map<String, dynamic>.from(coachDoc.data() as Map);
            coachData['id'] = coachDoc.id;
            final coachUser = AppUser.fromJson(coachData);
            final coachValidation = BranchDataIntegrityValidator.validateCoachAssignment(
              coach: coachUser,
              branchId: targetBranchId,
            );
            if (!coachValidation.isValid) {
              debugPrint('Coach branch mismatch in updateClassSeries: ${coachValidation.errorMessage}');
              return 0;
            }
          }
        } catch (_) {}
      }

      final batch = FirebaseFirestore.instance.batch();
      for (final c in matchingClasses) {
        final docRef = FirebaseFirestore.instance.collection('classes').doc(c.id);
        final cLocal = c.branchStartTime;
        final newStartLocal = newStartTime != null
            ? BranchTimezoneHelper.toBranchLocalTime(newStartTime, c.branchId)
            : null;
        final newStart = newStartLocal != null
            ? BranchTimezoneHelper.toUtc(
                DateTime(cLocal.year, cLocal.month, cLocal.day, newStartLocal.hour, newStartLocal.minute),
                c.branchId,
              )
            : c.startTime;
        final duration = (newStartTime != null && newEndTime != null)
            ? newEndTime.difference(newStartTime)
            : c.endTime.difference(c.startTime);
        final newEnd = newStart.add(duration);

        final updates = <String, dynamic>{
          'title': newTitle,
          'category': newCategory,
          'maxCapacity': newMaxCapacity,
          'startTime': newStart.toIso8601String(),
          'endTime': newEnd.toIso8601String(),
        };
        if (newCoachId != null && newCoachName != null) {
          updates['coachId'] = newCoachId;
          updates['coachName'] = newCoachName;
        }
        if (newLane != null) {
          updates['lane'] = newLane;
        }
        if (locationId != null) {
          updates['locationId'] = locationId;
        }
        if (poolId != null) {
          updates['poolId'] = poolId;
        }
        batch.update(docRef, updates);
      }
      await batch.commit();

      // Update in-memory cache
      final updatedList = currentList.map((c) {
        final isMatch = matchingClasses.any((m) => m.id == c.id);
        if (!isMatch) return c;
        final cLocal = c.branchStartTime;
        final newStartLocal = newStartTime != null
            ? BranchTimezoneHelper.toBranchLocalTime(newStartTime, c.branchId)
            : null;
        final newStart = newStartLocal != null
            ? BranchTimezoneHelper.toUtc(
                DateTime(cLocal.year, cLocal.month, cLocal.day, newStartLocal.hour, newStartLocal.minute),
                c.branchId,
              )
            : c.startTime;
        final duration = (newStartTime != null && newEndTime != null)
            ? newEndTime.difference(newStartTime)
            : c.endTime.difference(c.startTime);
        final newEnd = newStart.add(duration);

        return c.copyWith(
          title: newTitle,
          category: newCategory,
          maxCapacity: newMaxCapacity,
          startTime: newStart,
          endTime: newEnd,
          coachId: (newCoachId != null && newCoachName != null) ? newCoachId : c.coachId,
          coachName: (newCoachId != null && newCoachName != null) ? newCoachName : c.coachName,
          lane: newLane ?? c.lane,
          locationId: locationId ?? c.locationId,
          poolId: poolId ?? c.poolId,
        );
      }).toList();
      state = AsyncData(updatedList);
      cachedClasses = updatedList;

      return matchingClasses.length;
    } catch (e) {
      debugPrint('Error in updateClassSeries: $e');
      return 0;
    }
  }

  Future<void> _notifyEnrolledClientsAboutChange({
    required String classId,
    required String title,
    required DateTime startTime,
    required String coachId,
    required String coachName,
    required List<String> enrolledChildIds,
  }) async {
    try {
      final Set<String> targetRecipientUserIds = {};
      for (final attId in enrolledChildIds) {
        try {
          final childDoc = await FirebaseFirestore.instance.collection('children').doc(attId).get();
          if (childDoc.exists) {
            final parentId = childDoc.data()?['parentId'] as String?;
            if (parentId != null && parentId.isNotEmpty) {
              targetRecipientUserIds.add(parentId);
            }
          } else {
            targetRecipientUserIds.add(attId);
          }
        } catch (_) {
          targetRecipientUserIds.add(attId);
        }
      }

      final timeStr = '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';
      final dateStr = '${startTime.day.toString().padLeft(2, '0')}.${startTime.month.toString().padLeft(2, '0')}';
      final coachStr = (coachId != 'unassigned' && coachName.isNotEmpty && !coachName.toLowerCase().contains('не призначен'))
          ? coachName
          : 'schedule.coach_tbd'.tr();

      final notifTitle = 'schedule.notif_reschedule_title'.tr(namedArgs: {'title': title});
      final notifMessage = 'schedule.notif_reschedule_body'.tr(namedArgs: {
        'title': title,
        'date': dateStr,
        'time': timeStr,
        'coach': coachStr,
      });

      for (final recipientId in targetRecipientUserIds) {
        try {
          await FirebaseFirestore.instance.collection('notifications').add({
            'userId': recipientId,
            'title': notifTitle,
            'message': notifMessage,
            'timestamp': FieldValue.serverTimestamp(),
            'icon': 'calendarClock',
            'iconColor': 0xFF00E5FF,
            'isRead': false,
            'status': 'unread',
            'actionType': 'calendar',
            'classId': classId,
          });
        } catch (e) {
          debugPrint('Failed to send reschedule notification to $recipientId: $e');
        }
      }
    } catch (e) {
      debugPrint('Error in _notifyEnrolledClientsAboutChange: $e');
    }
  }

  Future<bool> deleteClass(String classId) async {
    try {
      final doc = await FirebaseFirestore.instance.collection('classes').doc(classId).get();
      String title = 'schedule.class_default'.tr();
      String coachId = '';
      String coachName = '';
      String classBranchId = ref.read(effectiveBranchProvider).id;
      List<String> enrolledChildIds = [];
      List<String> attendedChildIds = [];
      DateTime? classStartTime;
      Map<String, dynamic>? bookedSubMap;

      if (doc.exists) {
        final data = doc.data()!;
        title = data['title'] as String? ?? title;
        coachId = data['coachId'] as String? ?? coachId;
        coachName = data['coachName'] as String? ?? coachName;
        classBranchId = (data['branchId'] as String?)?.trim().isNotEmpty == true
            ? (data['branchId'] as String).trim()
            : classBranchId;
        enrolledChildIds = List<String>.from(data['enrolledChildIds'] ?? []);
        attendedChildIds = List<String>.from(data['attendedChildIds'] ?? []);
        if (data['startTime'] is Timestamp) {
          classStartTime = (data['startTime'] as Timestamp).toDate();
        } else if (data['startTime'] is String) {
          classStartTime = DateTime.tryParse(data['startTime'] as String);
        }
        if (data['bookedSubscriptions'] is Map) {
          bookedSubMap = Map<String, dynamic>.from(data['bookedSubscriptions'] as Map);
        }
      }

      // Pre-resolve subscriptions to refund (only for future classes and non-attended participants)
      final Map<String, int> refundCountBySubId = {};
      final bool isFutureClass = classStartTime == null || classStartTime.isAfter(DateTime.now());
      final bool isSplitClass = title.toLowerCase().contains('спліт') || title.toLowerCase().contains('split');
      
      if (isFutureClass && enrolledChildIds.isNotEmpty) {
        for (final childId in enrolledChildIds) {
          if (attendedChildIds.contains(childId)) continue;
          try {
            final bookedSubId = bookedSubMap?[childId] as String?;
            if (bookedSubId != null && bookedSubId.trim().isNotEmpty) {
              final cleanSubId = bookedSubId.trim();
              refundCountBySubId[cleanSubId] = isSplitClass
                  ? 1
                  : ((refundCountBySubId[cleanSubId] ?? 0) + 1);
              continue;
            }

            // Fallback lookup if not tracked in bookedSubscriptions
            String? parentId;
            String? ownerName;

            final childDoc = await FirebaseFirestore.instance.collection('children').doc(childId).get();
            if (childDoc.exists) {
              final cData = childDoc.data()!;
              parentId = cData['parentId'] as String?;
              ownerName = cData['name'] as String?;
            } else {
              // Direct user
              final userDoc = await FirebaseFirestore.instance.collection('users').doc(childId).get();
              if (userDoc.exists) {
                parentId = childId;
                ownerName = userDoc.data()?['name'] as String?;
              }
            }

            if (parentId != null) {
              final subsSnap = await FirebaseFirestore.instance
                  .collection('subscriptions')
                  .where('userId', isEqualTo: parentId)
                  .get();

              DocumentSnapshot? targetSub;
              if (subsSnap.docs.isNotEmpty) {
                if (ownerName != null) {
                  for (final sDoc in subsSnap.docs) {
                    if (sDoc.data()['ownerName'] == ownerName) {
                      targetSub = sDoc;
                      break;
                    }
                  }
                }
                targetSub ??= subsSnap.docs.firstWhere(
                  (sDoc) {
                    final sName = (sDoc.data()['serviceName'] as String? ?? '').toLowerCase();
                    return sName.contains('спліт') || sName.contains('сім');
                  },
                  orElse: () => subsSnap.docs.first,
                );

                refundCountBySubId[targetSub.id] = isSplitClass
                    ? 1
                    : ((refundCountBySubId[targetSub.id] ?? 0) + 1);
              }
            }
          } catch (refundErr) {
            debugPrint('Error resolving attendee $childId for refund: $refundErr');
          }
        }
      }

      // Perform atomic refund and deletion
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final classRef = FirebaseFirestore.instance.collection('classes').doc(classId);
        
        // Fetch all subscriptions in transaction
        final Map<String, DocumentSnapshot> subDocs = {};
        for (final subId in refundCountBySubId.keys) {
          final subRef = FirebaseFirestore.instance.collection('subscriptions').doc(subId);
          subDocs[subId] = await transaction.get(subRef);
        }
        
        // Apply refunds
        for (final entry in refundCountBySubId.entries) {
          final subDoc = subDocs[entry.key];
          final refundCount = entry.value;
          if (subDoc != null && subDoc.exists) {
            final subData = subDoc.data() as Map<String, dynamic>;
            final curRemaining = (subData['remainingClasses'] as int? ?? 0);
            final totalClasses = (subData['totalClasses'] as int? ?? curRemaining + refundCount);
            if (curRemaining < totalClasses) {
              transaction.update(subDoc.reference, {
                'remainingClasses': (curRemaining + refundCount).clamp(0, totalClasses),
                'isActive': true,
              });
            }
          }
        }
        
        transaction.delete(classRef);
      });

      // Optimistically remove from in-memory state & cachedClasses
      final current = state.value ?? [];
      final updated = current.where((c) => c.id != classId).toList();
      state = AsyncData(updated);
      cachedClasses = updated;

      _logActivity(
        type: ClassActivityType.classCancelled,
        classId: classId,
        classTitle: title,
        coachId: coachId,
        coachName: coachName,
        branchId: classBranchId,
        message: enrolledChildIds.isNotEmpty
            ? 'schedule.log_class_cancelled_with_refund'.tr(namedArgs: {
                'title': title,
                'count': enrolledChildIds.length.toString(),
              })
            : 'schedule.log_class_cancelled_by_admin'.tr(namedArgs: {
                'title': title,
              }),
      );
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Optimistically removes participants from scheduled classes in memory and state.
  /// When [onlyClassId] is provided, removes participants only from that specific class.
  void removeParticipantsFromClasses(List<String> participantIds, {String? onlyClassId}) {
    if (participantIds.isEmpty) return;
    final currentList = state.value ?? cachedClasses ?? [];
    final updated = currentList.map((c) {
      if (onlyClassId != null && c.id != onlyClassId) return c;
      final hasEnrolled = c.enrolledChildIds.any((id) => participantIds.contains(id));
      final hasAttended = c.attendedChildIds.any((id) => participantIds.contains(id));
      if (hasEnrolled || hasAttended) {
        final newEnrolled = c.enrolledChildIds.where((id) => !participantIds.contains(id)).toList();
        final newAttended = c.attendedChildIds.where((id) => !participantIds.contains(id)).toList();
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
      final docRef = FirebaseFirestore.instance.collection('class_activities').doc();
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

