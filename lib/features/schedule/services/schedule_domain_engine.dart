import 'package:collection/collection.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/coach/models/qr_check_in_result.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_data_integrity_validator.dart';
import 'package:swimming_school_app/features/tenancy/utils/branch_timezone_helper.dart';

class BookingEvaluation {
  final BookingResult result;
  final List<String> attendeesAdded;
  final List<String> updatedEnrolledChildIds;
  final Map<String, String> updatedBookedSubscriptions;
  final int updatedRemainingClasses;
  final bool updatedIsSubActive;
  final int passesDeducted;

  const BookingEvaluation({
    required this.result,
    this.attendeesAdded = const [],
    this.updatedEnrolledChildIds = const [],
    this.updatedBookedSubscriptions = const {},
    this.updatedRemainingClasses = 0,
    this.updatedIsSubActive = false,
    this.passesDeducted = 0,
  });

  factory BookingEvaluation.failure(BookingResult failureResult) {
    return BookingEvaluation(result: failureResult);
  }
}

class CancellationEvaluation {
  final bool allowed;
  final bool isLateCutoffBlocked;
  final bool isPenaltyNoRefund;
  final bool deleteCustomClass;
  final List<String> removedMemberIds;
  final List<String> updatedEnrolledChildIds;
  final Map<String, String> updatedBookedSubscriptions;
  final Map<String, int> refundCountBySubId;

  const CancellationEvaluation({
    required this.allowed,
    this.isLateCutoffBlocked = false,
    this.isPenaltyNoRefund = false,
    this.deleteCustomClass = false,
    this.removedMemberIds = const [],
    this.updatedEnrolledChildIds = const [],
    this.updatedBookedSubscriptions = const {},
    this.refundCountBySubId = const {},
  });
}

class QrCheckInEvaluation {
  final QrCheckInResult result;
  final bool shouldUpdateClass;
  final bool shouldUpdateSubscription;
  final String resolvedAttendeeId;
  final String resolvedStudentName;
  final List<String> updatedEnrolledChildIds;
  final List<String> updatedAttendedChildIds;
  final Map<String, String> updatedBookedSubscriptions;
  final int updatedRemainingClasses;
  final bool updatedIsSubActive;
  final int passesDeducted;

  const QrCheckInEvaluation({
    required this.result,
    this.shouldUpdateClass = false,
    this.shouldUpdateSubscription = false,
    this.resolvedAttendeeId = '',
    this.resolvedStudentName = '',
    this.updatedEnrolledChildIds = const [],
    this.updatedAttendedChildIds = const [],
    this.updatedBookedSubscriptions = const {},
    this.updatedRemainingClasses = 0,
    this.updatedIsSubActive = false,
    this.passesDeducted = 0,
  });
}

class ClassCleanupInput {
  final String classId;
  final String title;
  final DateTime? startTime;
  final List<String> enrolledChildIds;
  final List<String> attendedChildIds;
  final Map<String, String> bookedSubscriptions;
  final bool isCustomBooking;

  const ClassCleanupInput({
    required this.classId,
    required this.title,
    required this.startTime,
    required this.enrolledChildIds,
    required this.attendedChildIds,
    this.bookedSubscriptions = const {},
    this.isCustomBooking = false,
  });
}

class ClassCleanupMutation {
  final String classId;
  final bool deleteClass;
  final List<String> updatedEnrolledChildIds;
  final List<String> updatedAttendedChildIds;
  final Map<String, String> updatedBookedSubscriptions;

  const ClassCleanupMutation({
    required this.classId,
    required this.deleteClass,
    required this.updatedEnrolledChildIds,
    required this.updatedAttendedChildIds,
    required this.updatedBookedSubscriptions,
  });
}

class ChildDeletionCleanupPlan {
  final List<ClassCleanupMutation> classMutations;
  final List<String> preservedHistoricalClassIds;
  final Map<String, int> refundsBySubId;

  const ChildDeletionCleanupPlan({
    required this.classMutations,
    required this.preservedHistoricalClassIds,
    required this.refundsBySubId,
  });
}

/// Pure, deterministic domain engine for class booking, cancellation,
/// QR turnstile check-in, child deletion cleanup, and duplicate slot detection.
class ScheduleDomainEngine {
  const ScheduleDomainEngine._();

  static const int defaultParentCancelCutoffMinutes = 300;

  static String _trSafe(
    String key, {
    Map<String, String>? namedArgs,
    required String fallback,
  }) {
    try {
      final translated = key.tr(namedArgs: namedArgs);
      if (translated.isEmpty || translated == key || translated.contains('{')) {
        return fallback;
      }
      return translated;
    } catch (_) {
      return fallback;
    }
  }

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
        enrolledChildIds: const [
          'demo_child_1',
          'demo_child_2',
          'demo_child_3',
        ],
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

  static List<String> findDuplicateClassIdsToCleanup(List<GroupClass> classes) {
    final Map<String, List<GroupClass>> slotGroups = {};
    for (final gc in classes) {
      final key =
          '${gc.branchId.trim().toLowerCase()}_${gc.poolId.trim().toLowerCase()}_${gc.startTime.toIso8601String()}_${gc.endTime.toIso8601String()}_${gc.lane.trim().toLowerCase()}_${gc.coachId.trim()}_${gc.title.trim().toLowerCase()}';
      slotGroups.putIfAbsent(key, () => []).add(gc);
    }

    final List<String> idsToDelete = [];
    for (final group in slotGroups.values) {
      if (group.length <= 1) continue;
      group.sort(
        (a, b) => b.enrolledChildIds.length.compareTo(a.enrolledChildIds.length),
      );
      for (int i = 1; i < group.length; i++) {
        if (group[i].enrolledChildIds.isEmpty) {
          idsToDelete.add(group[i].id);
        }
      }
    }
    return idsToDelete;
  }

  static BookingEvaluation evaluateBooking({
    required GroupClass groupClass,
    required Subscription subscription,
    required int liveRemainingClasses,
    required bool liveIsSubActive,
    required DateTime? liveSubExpiry,
    required String clientBranchId,
    required String effectiveUserId,
    required String requestingUserId,
    required String childId,
    String? secondParticipantId,
    bool autoEnrollFamilyForSplit = true,
    List<String> familyParentIds = const [],
    String? partnerId,
    List<Child> children = const [],
    Map<String, String> existingBookedSubscriptions = const {},
    List<GroupClass> allKnownClasses = const [],
    String Function(String memberId)? resolveMemberName,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final nameResolver = resolveMemberName ?? ((id) => id);

    // 1. Multi-tenancy cross-branch integrity check (TZ Point 29)
    final bookingIntegrity = BranchDataIntegrityValidator.validateClientBooking(
      clientBranchId: clientBranchId,
      classBranchId: groupClass.branchId,
      subscriptionBranchId: subscription.branchId,
    );
    if (!bookingIntegrity.isValid) {
      return BookingEvaluation.failure(
        BookingResult(
          isSuccess: false,
          message: bookingIntegrity.errorMessage ??
              _trSafe(
                'schedule.err_cross_branch_booking',
                fallback: 'Міжфіліальний запис заборонено.',
              ),
          status: BookingStatus.error,
        ),
      );
    }

    // 1.5. Reject pending IBAN / unconfirmed subscriptions immediately
    if (subscription.pendingApproval) {
      return BookingEvaluation.failure(
        BookingResult(
          isSuccess: false,
          message: _trSafe(
            'schedule.err_sub_pending_approval',
            fallback: 'Абонемент очікує підтвердження оплати адміністратором.',
          ),
          status: BookingStatus.noSubscription,
        ),
      );
    }

    // 2. Strict format validation between class and subscription (Split vs Individual vs Group)
    if (groupClass.isSplit && !subscription.isSplitSubscription) {
      return BookingEvaluation.failure(
        BookingResult(
          isSuccess: false,
          message: _trSafe(
            'schedule.err_split_requires_split_sub',
            fallback: 'Для спліт-тренування потрібен спліт-абонемент.',
          ),
          status: BookingStatus.incompatibleFormat,
        ),
      );
    }

    if (!groupClass.isSplit && subscription.isSplitSubscription) {
      return BookingEvaluation.failure(
        BookingResult(
          isSuccess: false,
          message: _trSafe(
            'schedule.err_split_sub_only_for_split',
            fallback: 'Спліт-абонемент діє лише для спліт-тренувань.',
          ),
          status: BookingStatus.incompatibleFormat,
        ),
      );
    }

    if (groupClass.isIndividual && !subscription.isIndividualSubscription) {
      return BookingEvaluation.failure(
        BookingResult(
          isSuccess: false,
          message: _trSafe(
            'schedule.err_group_sub_for_individual_class',
            fallback: 'Груповим абонементом неможливо записатися на індивідуальне тренування.',
          ),
          status: BookingStatus.incompatibleFormat,
        ),
      );
    }

    if (groupClass.isGroup && subscription.isIndividualSubscription) {
      return BookingEvaluation.failure(
        BookingResult(
          isSuccess: false,
          message: _trSafe(
            'schedule.err_individual_sub_for_group_class',
            fallback: 'Індивідуальний абонемент діє лише для персональних тренувань.',
          ),
          status: BookingStatus.incompatibleFormat,
        ),
      );
    }

    // 3. Determine all members to enroll
    final List<String> attendeesToAdd = [childId];
    if (groupClass.isSplit && groupClass.enrolledChildIds.isEmpty) {
      if (secondParticipantId != null && secondParticipantId != childId) {
        attendeesToAdd.add(secondParticipantId);
      } else if (autoEnrollFamilyForSplit) {
        if (childId != requestingUserId) {
          attendeesToAdd.add(requestingUserId);
        } else {
          if (children.isEmpty && partnerId != null) {
            attendeesToAdd.add(partnerId);
          } else if (children.length == 1 && partnerId == null) {
            attendeesToAdd.add(children.first.id);
          } else {
            return BookingEvaluation.failure(
              BookingResult(
                isSuccess: false,
                message: _trSafe(
                  'schedule.err_split_select_both',
                  fallback: 'Оберіть обох учасників спліт-тренування.',
                ),
                status: BookingStatus.error,
              ),
            );
          }
        }
      }
    }

    // 4. Audience and age validation per attendee
    for (final attId in attendeesToAdd) {
      final isAttAdult =
          attId == effectiveUserId || familyParentIds.contains(attId);

      if (!groupClass.isSplit) {
        if (isAttAdult && groupClass.isChildOnly) {
          return BookingEvaluation.failure(
            BookingResult(
              isSuccess: false,
              message: _trSafe(
                'schedule.err_class_children_only',
                fallback: 'Це заняття призначене лише для дітей.',
              ),
              status: BookingStatus.error,
            ),
          );
        }
        if (!isAttAdult && groupClass.isAdultOnly) {
          return BookingEvaluation.failure(
            BookingResult(
              isSuccess: false,
              message: _trSafe(
                'schedule.err_class_adults_only',
                fallback: 'Це заняття призначене лише для дорослих.',
              ),
              status: BookingStatus.error,
            ),
          );
        }
        if (!isAttAdult && subscription.isAdultOnlySubscription) {
          return BookingEvaluation.failure(
            BookingResult(
              isSuccess: false,
              message: _trSafe(
                'schedule.err_adult_sub_for_child',
                fallback: 'Дорослий абонемент не можна використати для дитини.',
              ),
              status: BookingStatus.error,
            ),
          );
        }
        if (isAttAdult && subscription.isChildOnlySubscription) {
          return BookingEvaluation.failure(
            BookingResult(
              isSuccess: false,
              message: _trSafe(
                'schedule.err_child_sub_for_adult',
                fallback: 'Дитячий абонемент не можна використати для дорослого.',
              ),
              status: BookingStatus.error,
            ),
          );
        }
      }

      if (!isAttAdult) {
        final child = children.where((c) => c.id == attId).firstOrNull;
        final childAge =
            child?.ageAt(groupClass.startTime) ?? child?.currentAge;
        if (childAge != null && !groupClass.isAgeCompatible(childAge)) {
          final range = groupClass.ageRange;
          final childName = child?.name ?? '';
          final msg = childAge >= 16 && groupClass.isChildOnly
              ? _trSafe(
                  'schedule.err_child_16_plus',
                  namedArgs: {'name': childName, 'age': childAge.toString()},
                  fallback: '$childName ($childAge р.) старше дитячої групи.',
                )
              : (childAge <= 5
                  ? _trSafe(
                      'schedule.err_child_under_6_class',
                      namedArgs: {
                        'name': childName,
                        'age': childAge.toString(),
                      },
                      fallback: '$childName ($childAge р.) молодше мінімального віку.',
                    )
                  : _trSafe(
                      'schedule.err_child_age_mismatch',
                      namedArgs: {
                        'name': childName,
                        'age': childAge.toString(),
                        'min': (range?.$1 ?? 0).toString(),
                        'max': (range?.$2 ?? 0).toString(),
                      },
                      fallback: 'Вік $childName ($childAge р.) не підходить для групи.',
                    ));
          return BookingEvaluation.failure(
            BookingResult(
              isSuccess: false,
              message: msg,
              status: BookingStatus.error,
            ),
          );
        }

        if (childAge != null && !subscription.isAgeCompatible(childAge)) {
          final subRange = subscription.ageRange;
          final subMsg = childAge <= 5
              ? _trSafe(
                  'schedule.err_child_under_6_sub',
                  namedArgs: {'age': childAge.toString()},
                  fallback: 'Вік ($childAge р.) не відповідає абонементу.',
                )
              : _trSafe(
                  'schedule.err_sub_age_mismatch',
                  namedArgs: {
                    'min': (subRange?.$1 ?? 0).toString(),
                    'max': (subRange?.$2 ?? 0).toString(),
                    'age': childAge.toString(),
                  },
                  fallback: 'Вік ($childAge р.) не відповідає абонементу.',
                );
          return BookingEvaluation.failure(
            BookingResult(
              isSuccess: false,
              message: subMsg,
              status: BookingStatus.error,
            ),
          );
        }
      }
    }

    // 5. Split second-partner detection (if 1st partner already booked with same Split pass, 0 extra pass deducted)
    final existingCountOnSameSplitSub = groupClass.isSplit
        ? existingBookedSubscriptions.entries
            .where(
              (e) =>
                  groupClass.enrolledChildIds.contains(e.key) &&
                  e.value == subscription.id,
            )
            .length
        : 0;
    final isJoiningExistingSplitPair = groupClass.isSplit &&
        existingCountOnSameSplitSub == 1 &&
        attendeesToAdd.length == 1;

    if (!isJoiningExistingSplitPair &&
        (liveRemainingClasses <= 0 || !liveIsSubActive)) {
      return BookingEvaluation.failure(
        BookingResult(
          isSuccess: false,
          message: _trSafe(
            'schedule.booking_no_subscription',
            fallback: 'Немає активного абонемента.',
          ),
          status: BookingStatus.noSubscription,
        ),
      );
    }

    // 6. Expiry vs class start date check
    if (liveSubExpiry != null) {
      final endOfExpiryDay = DateTime(
        liveSubExpiry.year,
        liveSubExpiry.month,
        liveSubExpiry.day,
        23,
        59,
        59,
      );
      if (groupClass.startTime.isAfter(endOfExpiryDay)) {
        final expiryStr = DateFormat('dd.MM.yyyy').format(liveSubExpiry);
        final dateStr = DateFormat('dd.MM.yyyy').format(groupClass.startTime);
        return BookingEvaluation.failure(
          BookingResult(
            isSuccess: false,
            message: _trSafe(
              'schedule.err_sub_expires_before_class',
              namedArgs: {'expiry': expiryStr, 'date': dateStr},
              fallback:
                  'Термін дії абонемента ($expiryStr) закінчується до дати заняття ($dateStr).',
            ),
            status: BookingStatus.error,
          ),
        );
      }
    }

    // 7. Past class check
    if (groupClass.startTime.isBefore(currentTime)) {
      return BookingEvaluation.failure(
        BookingResult(
          isSuccess: false,
          message: _trSafe(
            'schedule.booking_class_past',
            fallback: 'Заняття вже розпочалося або завершилося.',
          ),
          status: BookingStatus.classPast,
        ),
      );
    }

    // 8. Duplicate booking check
    for (final attId in attendeesToAdd) {
      if (groupClass.enrolledChildIds.contains(attId)) {
        return BookingEvaluation.failure(
          BookingResult(
            isSuccess: false,
            message: _trSafe(
              'schedule.booking_already_booked',
              fallback: 'Учасник вже записаний на це заняття.',
            ),
            status: BookingStatus.alreadyBooked,
          ),
        );
      }
    }

    // 9. Capacity limit check (protects against race-condition overbooking)
    if (groupClass.enrolledChildIds.length + attendeesToAdd.length >
        groupClass.maxCapacity) {
      return BookingEvaluation.failure(
        BookingResult(
          isSuccess: false,
          message: _trSafe(
            'schedule.booking_class_full',
            fallback: 'Група вже повністю заповнена.',
          ),
          status: BookingStatus.classFull,
        ),
      );
    }

    // 10. Student time-overlap check across other classes
    final conflictingClass = allKnownClasses.firstWhereOrNull((c) {
      if (c.id == groupClass.id) return false;
      final overlaps = c.startTime.isBefore(groupClass.endTime) &&
          c.endTime.isAfter(groupClass.startTime);
      if (!overlaps) return false;
      return c.enrolledChildIds.any((id) => attendeesToAdd.contains(id));
    });
    if (conflictingClass != null) {
      return BookingEvaluation.failure(
        BookingResult(
          isSuccess: false,
          message: _trSafe(
            'schedule.err_student_time_overlap',
            fallback: 'Учасник вже має інше тренування в цей самий час.',
          ),
          status: BookingStatus.error,
        ),
      );
    }

    final updatedEnrolled = List<String>.from(groupClass.enrolledChildIds)
      ..addAll(attendeesToAdd);
    final passesDeducted = isJoiningExistingSplitPair ? 0 : 1;
    final newRemaining = liveRemainingClasses - passesDeducted;

    final updatedBookedMap = Map<String, String>.from(
      existingBookedSubscriptions,
    );
    for (final attId in attendeesToAdd) {
      updatedBookedMap[attId] = subscription.id;
    }

    final andWord = _trSafe('common.and', fallback: 'та');
    final enrolledNames = attendeesToAdd.map(nameResolver).join(' $andWord ');
    final successResult = groupClass.isSplit && attendeesToAdd.length == 2
        ? BookingResult(
            isSuccess: true,
            message: _trSafe(
              'schedule.booking_split_success',
              namedArgs: {'names': enrolledNames},
              fallback: 'Спліт-запис підтверджено: $enrolledNames',
            ),
            status: BookingStatus.success,
          )
        : BookingResult(
            isSuccess: true,
            message: _trSafe(
              'schedule.booking_success',
              fallback: 'Запис успішно створено!',
            ),
            status: BookingStatus.success,
          );

    return BookingEvaluation(
      result: successResult,
      attendeesAdded: attendeesToAdd,
      updatedEnrolledChildIds: updatedEnrolled,
      updatedBookedSubscriptions: updatedBookedMap,
      updatedRemainingClasses: newRemaining,
      updatedIsSubActive: newRemaining > 0,
      passesDeducted: passesDeducted,
    );
  }

  static CancellationEvaluation evaluateCancellation({
    required GroupClass groupClass,
    required String childId,
    required UserRole actorRole,
    bool isAdminOverride = false,
    bool cancelEntireSplitPair = true,
    bool allowLateCancelWithoutRefund = false,
    int cutoffMinutes = defaultParentCancelCutoffMinutes,
    Map<String, String> existingBookedSubscriptions = const {},
    String? fallbackSubscriptionId,
    bool isCustomBooking = false,
    DateTime? now,
  }) {
    if (!groupClass.enrolledChildIds.contains(childId)) {
      return const CancellationEvaluation(allowed: false);
    }

    final currentTime = now ?? DateTime.now();
    final nowInBranch = BranchTimezoneHelper.toBranchLocalTime(
      currentTime,
      groupClass.branchId,
    );
    final diffMinutes =
        groupClass.branchStartTime.difference(nowInBranch).inMinutes;

    final isParentSubjectToCutoff =
        actorRole == UserRole.parent && !isAdminOverride;
    final isLateCancellation =
        isParentSubjectToCutoff && diffMinutes < cutoffMinutes;

    if (isLateCancellation && !allowLateCancelWithoutRefund) {
      return const CancellationEvaluation(
        allowed: false,
        isLateCutoffBlocked: true,
      );
    }

    final isSplitClass = groupClass.isSplit;
    final List<String> membersToRemove = isSplitClass && cancelEntireSplitPair
        ? List<String>.from(groupClass.enrolledChildIds)
        : <String>[childId];

    final updatedEnrolled = List<String>.from(groupClass.enrolledChildIds)
      ..removeWhere((id) => membersToRemove.contains(id));

    final updatedBookedMap = Map<String, String>.from(
      existingBookedSubscriptions,
    );
    final Map<String, int> refundCountBySubId = {};

    if (!isLateCancellation) {
      final Set<String> candidateSplitSubs = {};
      for (final mId in membersToRemove) {
        final bookedSubId = existingBookedSubscriptions[mId];
        final subId = (bookedSubId != null && bookedSubId.trim().isNotEmpty)
            ? bookedSubId.trim()
            : ((fallbackSubscriptionId != null &&
                    fallbackSubscriptionId.trim().isNotEmpty)
                ? fallbackSubscriptionId.trim()
                : null);

        if (subId != null && subId.isNotEmpty) {
          if (isSplitClass) {
            candidateSplitSubs.add(subId);
          } else {
            refundCountBySubId[subId] = (refundCountBySubId[subId] ?? 0) + 1;
          }
        }
      }

      if (isSplitClass) {
        for (final subId in candidateSplitSubs) {
          final stillHasPartnerOnSameSub = updatedEnrolled.any(
            (remId) => existingBookedSubscriptions[remId] == subId,
          );
          if (!stillHasPartnerOnSameSub) {
            refundCountBySubId[subId] = 1;
          }
        }
      }
    }

    for (final mId in membersToRemove) {
      updatedBookedMap.remove(mId);
    }

    final shouldDeleteCustomClass = updatedEnrolled.isEmpty && isCustomBooking;

    return CancellationEvaluation(
      allowed: true,
      isPenaltyNoRefund: isLateCancellation,
      deleteCustomClass: shouldDeleteCustomClass,
      removedMemberIds: membersToRemove,
      updatedEnrolledChildIds: updatedEnrolled,
      updatedBookedSubscriptions: updatedBookedMap,
      refundCountBySubId: refundCountBySubId,
    );
  }

  static QrCheckInEvaluation evaluateQrCheckIn({
    required GroupClass targetClass,
    required Subscription subscription,
    required int liveRemainingClasses,
    required bool liveIsSubActive,
    required String initialAttendeeId,
    required String initialStudentName,
    required List<String> liveEnrolledChildIds,
    required List<String> liveAttendedChildIds,
    required Map<String, String> liveBookedSubscriptions,
    Map<String, String> familyChildrenById = const {},
    int? maxCapacityOverride,
    bool livePendingApproval = false,
  }) {
    String attendeeId = initialAttendeeId;
    String studentName = initialStudentName;

    if (subscription.pendingApproval || livePendingApproval) {
      return QrCheckInEvaluation(
        resolvedAttendeeId: attendeeId,
        resolvedStudentName: studentName,
        updatedEnrolledChildIds: List<String>.from(liveEnrolledChildIds),
        updatedAttendedChildIds: List<String>.from(liveAttendedChildIds),
        updatedBookedSubscriptions: Map<String, String>.from(
          liveBookedSubscriptions,
        ),
        updatedRemainingClasses: liveRemainingClasses,
        updatedIsSubActive: false,
        result: QrCheckInResult(
          status: QrCheckInStatus.expiredOrEmpty,
          studentName: studentName,
          classTitle: targetClass.title,
          subServiceName: subscription.serviceName,
          remainingClasses: liveRemainingClasses,
          message: _trSafe(
            'qr_checkin.pending_approval',
            fallback: 'Абонемент очікує підтвердження оплати адміністратором.',
          ),
        ),
      );
    }

    final candidateEnrolledIds = liveEnrolledChildIds.where((id) {
      return liveBookedSubscriptions[id] == subscription.id ||
          familyChildrenById.containsKey(id) ||
          id == attendeeId ||
          id == subscription.userId;
    }).toList();

    final unAttendedPreBooked = candidateEnrolledIds
        .where((id) => !liveAttendedChildIds.contains(id))
        .toList();
    final bool isOpenSplitSecondSlot =
        subscription.isSplitSubscription &&
        targetClass.isSplit &&
        liveBookedSubscriptions.values.where((v) => v == subscription.id).length == 1 &&
        candidateEnrolledIds.length < 2;

    if (unAttendedPreBooked.isNotEmpty) {
      final unAttendedId = unAttendedPreBooked.first;
      attendeeId = unAttendedId;
      if (familyChildrenById.containsKey(unAttendedId)) {
        studentName = familyChildrenById[unAttendedId]!;
      }
    } else if (candidateEnrolledIds.isNotEmpty && !isOpenSplitSecondSlot) {
      // Pre-booked participant(s) for this subscription/family in this class are ALREADY attended.
      // Never fall through to an unbooked sibling and deduct an extra walk-in pass on re-scan!
      final alreadyMarkedId = candidateEnrolledIds.contains(attendeeId)
          ? attendeeId
          : candidateEnrolledIds.first;
      attendeeId = alreadyMarkedId;
      if (familyChildrenById.containsKey(alreadyMarkedId)) {
        studentName = familyChildrenById[alreadyMarkedId]!;
      }
    } else if (familyChildrenById.length > 1 &&
        familyChildrenById.keys.any((id) => !liveAttendedChildIds.contains(id))) {
      final nextChildId = familyChildrenById.keys.firstWhere(
        (id) => !liveAttendedChildIds.contains(id),
      );
      attendeeId = nextChildId;
      studentName = familyChildrenById[nextChildId]!;
    } else if (!subscription.isSplitSubscription &&
        attendeeId == subscription.userId &&
        familyChildrenById.isNotEmpty) {
      final unAttendedChild = familyChildrenById.keys.firstWhere(
        (id) => !liveAttendedChildIds.contains(id),
        orElse: () => familyChildrenById.keys.first,
      );
      attendeeId = unAttendedChild;
      studentName = familyChildrenById[unAttendedChild]!;
    }

    if (liveAttendedChildIds.contains(attendeeId)) {
      return QrCheckInEvaluation(
        resolvedAttendeeId: attendeeId,
        resolvedStudentName: studentName,
        updatedEnrolledChildIds: List<String>.from(liveEnrolledChildIds),
        updatedAttendedChildIds: List<String>.from(liveAttendedChildIds),
        updatedBookedSubscriptions: Map<String, String>.from(
          liveBookedSubscriptions,
        ),
        updatedRemainingClasses: liveRemainingClasses,
        updatedIsSubActive: liveIsSubActive,
        result: QrCheckInResult(
          status: QrCheckInStatus.alreadyAttended,
          studentName: studentName,
          classTitle: targetClass.title,
          subServiceName: subscription.serviceName,
          remainingClasses: liveRemainingClasses,
          message: _trSafe(
            'qr_checkin.already_attended',
            namedArgs: {'name': studentName},
            fallback:
                '$studentName вже відмічений(-а) на цьому занятті. Повторне списання заблоковано.',
          ),
        ),
      );
    }

    final bool isPreBooked = liveEnrolledChildIds.contains(attendeeId);

    if (isPreBooked) {
      final updatedAttended = List<String>.from(liveAttendedChildIds)
        ..add(attendeeId);
      return QrCheckInEvaluation(
        shouldUpdateClass: true,
        shouldUpdateSubscription: false,
        resolvedAttendeeId: attendeeId,
        resolvedStudentName: studentName,
        updatedEnrolledChildIds: List<String>.from(liveEnrolledChildIds),
        updatedAttendedChildIds: updatedAttended,
        updatedBookedSubscriptions: Map<String, String>.from(
          liveBookedSubscriptions,
        ),
        updatedRemainingClasses: liveRemainingClasses,
        updatedIsSubActive: liveIsSubActive,
        passesDeducted: 0,
        result: QrCheckInResult(
          status: QrCheckInStatus.success,
          studentName: studentName,
          classTitle: targetClass.title,
          subServiceName: subscription.serviceName,
          remainingClasses: liveRemainingClasses,
          message: _trSafe(
            'qr_checkin.prebooked_success',
            namedArgs: {
              'name': studentName,
              'remaining': liveRemainingClasses.toString(),
            },
            fallback:
                'Присутність для $studentName підтверджено (за попереднім записом). Залишок: $liveRemainingClasses',
          ),
        ),
      );
    }

    // Walk-in / Drop-in
    final maxCap = maxCapacityOverride ?? targetClass.maxCapacity;
    if (liveEnrolledChildIds.length >= maxCap) {
      return QrCheckInEvaluation(
        resolvedAttendeeId: attendeeId,
        resolvedStudentName: studentName,
        updatedRemainingClasses: liveRemainingClasses,
        updatedIsSubActive: liveIsSubActive,
        result: QrCheckInResult(
          status: QrCheckInStatus.wrongService,
          studentName: studentName,
          classTitle: targetClass.title,
          subServiceName: subscription.serviceName,
          remainingClasses: liveRemainingClasses,
          message: _trSafe(
            'qr_checkin.class_full',
            namedArgs: {'max': maxCap.toString()},
            fallback:
                'Група заповнена ($maxCap/$maxCap). Вільних місць для додаткового запису немає.',
          ),
        ),
      );
    }

    final existingBookingsOnThisSub = liveBookedSubscriptions.values
        .where((v) => v == subscription.id)
        .length;
    final isSecondPartnerOfSplitSession =
        subscription.isSplitSubscription && existingBookingsOnThisSub == 1;

    if (!isSecondPartnerOfSplitSession &&
        (liveRemainingClasses <= 0 || !liveIsSubActive)) {
      return QrCheckInEvaluation(
        resolvedAttendeeId: attendeeId,
        resolvedStudentName: studentName,
        updatedRemainingClasses: liveRemainingClasses,
        updatedIsSubActive: liveIsSubActive,
        result: QrCheckInResult(
          status: QrCheckInStatus.expiredOrEmpty,
          studentName: studentName,
          classTitle: targetClass.title,
          subServiceName: subscription.serviceName,
          remainingClasses: liveRemainingClasses,
          message: _trSafe(
            'qr_checkin.empty_passes_remaining',
            namedArgs: {'remaining': liveRemainingClasses.toString()},
            fallback:
                'На абонементі вичерпано всі заняття (залишок: $liveRemainingClasses).',
          ),
        ),
      );
    }

    final passesDeducted = isSecondPartnerOfSplitSession ? 0 : 1;
    final newRemaining = liveRemainingClasses - passesDeducted;
    final newIsActive = newRemaining > 0;

    final updatedEnrolled = List<String>.from(liveEnrolledChildIds)
      ..add(attendeeId);
    final updatedAttended = List<String>.from(liveAttendedChildIds)
      ..add(attendeeId);
    final updatedBookedMap = Map<String, String>.from(liveBookedSubscriptions)
      ..[attendeeId] = subscription.id;

    return QrCheckInEvaluation(
      shouldUpdateClass: true,
      shouldUpdateSubscription: !isSecondPartnerOfSplitSession,
      resolvedAttendeeId: attendeeId,
      resolvedStudentName: studentName,
      updatedEnrolledChildIds: updatedEnrolled,
      updatedAttendedChildIds: updatedAttended,
      updatedBookedSubscriptions: updatedBookedMap,
      updatedRemainingClasses: newRemaining,
      updatedIsSubActive: newIsActive,
      passesDeducted: passesDeducted,
      result: QrCheckInResult(
        status: QrCheckInStatus.success,
        studentName: studentName,
        classTitle: targetClass.title,
        subServiceName: subscription.serviceName,
        remainingClasses: newRemaining,
        message: _trSafe(
          'qr_checkin.dropin_success',
          namedArgs: {
            'name': studentName,
            'remaining': newRemaining.toString(),
          },
          fallback:
              'Заняття успішно списано для $studentName (Drop-in). Залишок: $newRemaining',
        ),
      ),
    );
  }

  /// Evaluates safe cleanup when deleting a child profile:
  /// - Preserves past or already-attended classes 100% intact (protecting coach payroll & history).
  /// - Unenrolls child ONLY from future un-attended classes and computes exact refunds (Split-aware).
  static ChildDeletionCleanupPlan evaluateChildDeletionCleanup({
    required String childId,
    required List<ClassCleanupInput> classes,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final List<ClassCleanupMutation> mutations = [];
    final List<String> preservedIds = [];
    final Map<String, int> refundsBySubId = {};

    for (final cls in classes) {
      final isEnrolled = cls.enrolledChildIds.contains(childId);
      final isAttended = cls.attendedChildIds.contains(childId);
      if (!isEnrolled && !isAttended) continue;

      final isFutureClass =
          cls.startTime == null || cls.startTime!.isAfter(currentTime);

      // Historical or already attended classes must NEVER be stripped of attendance
      if (!isFutureClass || isAttended) {
        preservedIds.add(cls.classId);
        continue;
      }

      final updatedEnrolled = List<String>.from(cls.enrolledChildIds)
        ..remove(childId);
      final updatedAttended = List<String>.from(cls.attendedChildIds);
      final updatedBooked = Map<String, String>.from(cls.bookedSubscriptions);
      final bookedSubId = updatedBooked.remove(childId)?.trim();

      if (bookedSubId != null && bookedSubId.isNotEmpty) {
        final titleLower = cls.title.toLowerCase();
        final isSplitClass =
            titleLower.contains('спліт') || titleLower.contains('split');
        if (isSplitClass) {
          final partnerStillBookedOnSameSub = updatedEnrolled.any(
            (otherId) => updatedBooked[otherId]?.trim() == bookedSubId,
          );
          if (!partnerStillBookedOnSameSub) {
            refundsBySubId[bookedSubId] =
                (refundsBySubId[bookedSubId] ?? 0) + 1;
          }
        } else {
          refundsBySubId[bookedSubId] = (refundsBySubId[bookedSubId] ?? 0) + 1;
        }
      }

      mutations.add(
        ClassCleanupMutation(
          classId: cls.classId,
          deleteClass: updatedEnrolled.isEmpty && cls.isCustomBooking,
          updatedEnrolledChildIds: updatedEnrolled,
          updatedAttendedChildIds: updatedAttended,
          updatedBookedSubscriptions: updatedBooked,
        ),
      );
    }

    return ChildDeletionCleanupPlan(
      classMutations: mutations,
      preservedHistoricalClassIds: preservedIds,
      refundsBySubId: refundsBySubId,
    );
  }
}
