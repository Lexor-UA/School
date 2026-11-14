import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:swimming_school_app/core/config/app_environment.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/coach/models/qr_check_in_result.dart';
import 'package:swimming_school_app/features/owner/services/owner_payroll_calculator.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/services/schedule_domain_engine.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';

void main() {
  final fixedNow = DateTime(2026, 11, 15, 10, 0);
  final futureStart = DateTime(2026, 11, 16, 14, 0);

  GroupClass makeClass({
    String id = 'class_1',
    String title = 'Групове плавання (6-10 років)',
    String category = 'Групове',
    DateTime? startTime,
    DateTime? endTime,
    int maxCapacity = 8,
    List<String> enrolledChildIds = const [],
    List<String> attendedChildIds = const [],
    String branchId = 'kyiv',
    String coachId = 'coach_1',
    String coachName = 'Олена Коваль',
  }) {
    final start = startTime ?? futureStart;
    return GroupClass(
      id: id,
      title: title,
      category: category,
      startTime: start,
      endTime: endTime ?? start.add(const Duration(hours: 1)),
      coachId: coachId,
      coachName: coachName,
      maxCapacity: maxCapacity,
      enrolledChildIds: enrolledChildIds,
      attendedChildIds: attendedChildIds,
      branchId: branchId,
      timezone: branchId == 'vienna' ? 'Europe/Vienna' : 'Europe/Kyiv',
    );
  }

  Subscription makeSubscription({
    String id = 'sub_1',
    String userId = 'parent_1',
    int totalClasses = 8,
    int remainingClasses = 5,
    bool isActive = true,
    String serviceName = 'Дитяче групове плавання (6-10 років)',
    DateTime? expiryDate,
    String branchId = 'kyiv',
  }) {
    return Subscription(
      id: id,
      userId: userId,
      totalClasses: totalClasses,
      remainingClasses: remainingClasses,
      isActive: isActive,
      serviceName: serviceName,
      expiryDate: expiryDate ?? DateTime(2026, 12, 31),
      branchId: branchId,
    );
  }

  group('Stage 4.2 — ScheduleDomainEngine.evaluateBooking', () {
    test('standard valid booking deducts 1 pass and updates enrolled & booked maps', () {
      final cls = makeClass(enrolledChildIds: const ['other_child']);
      final sub = makeSubscription(remainingClasses: 4);
      final child = const Child(
        id: 'child_1',
        name: 'Марко',
        age: 8,
        parentId: 'parent_1',
        branchId: 'kyiv',
      );

      final eval = ScheduleDomainEngine.evaluateBooking(
        groupClass: cls,
        subscription: sub,
        liveRemainingClasses: 4,
        liveIsSubActive: true,
        liveSubExpiry: sub.expiryDate,
        clientBranchId: 'kyiv',
        effectiveUserId: 'parent_1',
        requestingUserId: 'parent_1',
        childId: 'child_1',
        children: [child],
        now: fixedNow,
      );

      expect(eval.result.isSuccess, isTrue);
      expect(eval.result.status, BookingStatus.success);
      expect(eval.passesDeducted, 1);
      expect(eval.updatedRemainingClasses, 3);
      expect(eval.updatedIsSubActive, isTrue);
      expect(eval.updatedEnrolledChildIds, ['other_child', 'child_1']);
      expect(eval.updatedBookedSubscriptions['child_1'], 'sub_1');
    });

    test('blocks booking when class is at maxCapacity (overbooking guard)', () {
      final cls = makeClass(
        maxCapacity: 2,
        enrolledChildIds: const ['c1', 'c2'],
      );
      final sub = makeSubscription(remainingClasses: 4);
      final child = const Child(
        id: 'c3',
        name: 'Софія',
        age: 8,
        parentId: 'parent_1',
        branchId: 'kyiv',
      );

      final eval = ScheduleDomainEngine.evaluateBooking(
        groupClass: cls,
        subscription: sub,
        liveRemainingClasses: 4,
        liveIsSubActive: true,
        liveSubExpiry: sub.expiryDate,
        clientBranchId: 'kyiv',
        effectiveUserId: 'parent_1',
        requestingUserId: 'parent_1',
        childId: 'c3',
        children: [child],
        now: fixedNow,
      );

      expect(eval.result.isSuccess, isFalse);
      expect(eval.result.status, BookingStatus.classFull);
      expect(eval.passesDeducted, 0);
    });

    test('Split 2-participant booking deducts only 1 pass total; 2nd partner joining deducts 0 extra', () {
      final splitClass = makeClass(
        title: 'Спліт тренування',
        category: 'Спліт',
        maxCapacity: 2,
      );
      final splitSub = makeSubscription(
        id: 'sub_split',
        remainingClasses: 3,
        serviceName: 'Спліт-абонемент (2 учасники)',
      );

      // Simultaneous 2-participant Split booking
      final bothEval = ScheduleDomainEngine.evaluateBooking(
        groupClass: splitClass,
        subscription: splitSub,
        liveRemainingClasses: 3,
        liveIsSubActive: true,
        liveSubExpiry: splitSub.expiryDate,
        clientBranchId: 'kyiv',
        effectiveUserId: 'parent_1',
        requestingUserId: 'parent_1',
        childId: 'child_1',
        secondParticipantId: 'parent_1',
        now: fixedNow,
      );

      expect(bothEval.result.isSuccess, isTrue);
      expect(bothEval.passesDeducted, 1);
      expect(bothEval.updatedRemainingClasses, 2);
      expect(bothEval.updatedEnrolledChildIds, ['child_1', 'parent_1']);
      expect(bothEval.updatedBookedSubscriptions['child_1'], 'sub_split');
      expect(bothEval.updatedBookedSubscriptions['parent_1'], 'sub_split');

      // Sequential 2nd partner joining when 1st partner already booked with same sub_split
      final halfFilledSplit = splitClass.copyWith(enrolledChildIds: const ['child_1']);
      final secondPartnerEval = ScheduleDomainEngine.evaluateBooking(
        groupClass: halfFilledSplit,
        subscription: splitSub,
        liveRemainingClasses: 0, // Even if remaining is 0 after 1st partner used last pass!
        liveIsSubActive: false,
        liveSubExpiry: splitSub.expiryDate,
        clientBranchId: 'kyiv',
        effectiveUserId: 'parent_1',
        requestingUserId: 'parent_1',
        childId: 'parent_1',
        existingBookedSubscriptions: const {'child_1': 'sub_split'},
        now: fixedNow,
      );

      expect(secondPartnerEval.result.isSuccess, isTrue);
      expect(secondPartnerEval.passesDeducted, 0);
      expect(secondPartnerEval.updatedRemainingClasses, 0);
      expect(secondPartnerEval.updatedEnrolledChildIds, ['child_1', 'parent_1']);
    });

    test('blocks cross-branch booking, expired subscription, and duplicate booking', () {
      final child = const Child(
        id: 'child_1',
        name: 'Марко',
        age: 8,
        parentId: 'parent_1',
        branchId: 'kyiv',
      );

      // Cross-branch (Kyiv client -> Vienna class)
      final viennaClass = makeClass(branchId: 'vienna');
      final kyivSub = makeSubscription(branchId: 'kyiv');
      final crossBranchEval = ScheduleDomainEngine.evaluateBooking(
        groupClass: viennaClass,
        subscription: kyivSub,
        liveRemainingClasses: 5,
        liveIsSubActive: true,
        liveSubExpiry: kyivSub.expiryDate,
        clientBranchId: 'kyiv',
        effectiveUserId: 'parent_1',
        requestingUserId: 'parent_1',
        childId: 'child_1',
        children: [child],
        now: fixedNow,
      );
      expect(crossBranchEval.result.isSuccess, isFalse);
      expect(crossBranchEval.result.status, BookingStatus.error);

      // Subscription expires before class date
      final kyivClass = makeClass(startTime: DateTime(2026, 11, 25, 14, 0));
      final expiringSub = makeSubscription(expiryDate: DateTime(2026, 11, 20));
      final expiredEval = ScheduleDomainEngine.evaluateBooking(
        groupClass: kyivClass,
        subscription: expiringSub,
        liveRemainingClasses: 5,
        liveIsSubActive: true,
        liveSubExpiry: expiringSub.expiryDate,
        clientBranchId: 'kyiv',
        effectiveUserId: 'parent_1',
        requestingUserId: 'parent_1',
        childId: 'child_1',
        children: [child],
        now: fixedNow,
      );
      expect(expiredEval.result.isSuccess, isFalse);

      // Duplicate booking
      final alreadyBookedClass = makeClass(enrolledChildIds: const ['child_1']);
      final dupEval = ScheduleDomainEngine.evaluateBooking(
        groupClass: alreadyBookedClass,
        subscription: kyivSub,
        liveRemainingClasses: 5,
        liveIsSubActive: true,
        liveSubExpiry: kyivSub.expiryDate,
        clientBranchId: 'kyiv',
        effectiveUserId: 'parent_1',
        requestingUserId: 'parent_1',
        childId: 'child_1',
        children: [child],
        now: fixedNow,
      );
      expect(dupEval.result.isSuccess, isFalse);
      expect(dupEval.result.status, BookingStatus.alreadyBooked);
    });
  });

  group('Stage 4.2 — ScheduleDomainEngine.evaluateCancellation', () {
    test('on-time parent cancellation (>= 300m) refunds +1 pass; late (< 300m) blocks or penalizes; admin overrides', () {
      final classStart = DateTime.utc(2026, 11, 16, 14, 0); // 16:00 Kyiv (UTC+2)
      final cls = makeClass(
        startTime: classStart,
        enrolledChildIds: const ['child_1'],
      );

      // 1) On-time cancellation (8 hours before) -> +1 refund
      final onTimeEval = ScheduleDomainEngine.evaluateCancellation(
        groupClass: cls,
        childId: 'child_1',
        actorRole: UserRole.parent,
        existingBookedSubscriptions: const {'child_1': 'sub_1'},
        now: classStart.subtract(const Duration(hours: 8)),
      );
      expect(onTimeEval.allowed, isTrue);
      expect(onTimeEval.isPenaltyNoRefund, isFalse);
      expect(onTimeEval.refundCountBySubId, {'sub_1': 1});
      expect(onTimeEval.updatedEnrolledChildIds, isEmpty);

      // 2) Late parent cancellation (2 hours before, strict) -> blocked
      final lateStrictEval = ScheduleDomainEngine.evaluateCancellation(
        groupClass: cls,
        childId: 'child_1',
        actorRole: UserRole.parent,
        existingBookedSubscriptions: const {'child_1': 'sub_1'},
        now: classStart.subtract(const Duration(hours: 2)),
      );
      expect(lateStrictEval.allowed, isFalse);
      expect(lateStrictEval.isLateCutoffBlocked, isTrue);

      // 3) Late parent cancellation with penalty confirmation -> allowed, 0 refund
      final latePenaltyEval = ScheduleDomainEngine.evaluateCancellation(
        groupClass: cls,
        childId: 'child_1',
        actorRole: UserRole.parent,
        allowLateCancelWithoutRefund: true,
        existingBookedSubscriptions: const {'child_1': 'sub_1'},
        now: classStart.subtract(const Duration(hours: 2)),
      );
      expect(latePenaltyEval.allowed, isTrue);
      expect(latePenaltyEval.isPenaltyNoRefund, isTrue);
      expect(latePenaltyEval.refundCountBySubId, isEmpty);

      // 4) Admin override within 2 hours -> allowed WITH +1 refund
      final adminEval = ScheduleDomainEngine.evaluateCancellation(
        groupClass: cls,
        childId: 'child_1',
        actorRole: UserRole.admin,
        isAdminOverride: true,
        existingBookedSubscriptions: const {'child_1': 'sub_1'},
        now: classStart.subtract(const Duration(hours: 2)),
      );
      expect(adminEval.allowed, isTrue);
      expect(adminEval.isPenaltyNoRefund, isFalse);
      expect(adminEval.refundCountBySubId, {'sub_1': 1});
    });

    test('Split cancellation refunds 0 on partial cancel and +1 (never +2) when full pair cancels', () {
      final classStart = DateTime.utc(2026, 11, 16, 14, 0);
      final splitCls = makeClass(
        title: 'Спліт тренування',
        category: 'Спліт',
        maxCapacity: 2,
        startTime: classStart,
        enrolledChildIds: const ['child_1', 'parent_1'],
      );
      const bookedMap = {'child_1': 'sub_split', 'parent_1': 'sub_split'};

      // Partial cancel (1 partner stays) -> 0 refund
      final partialEval = ScheduleDomainEngine.evaluateCancellation(
        groupClass: splitCls,
        childId: 'child_1',
        actorRole: UserRole.parent,
        cancelEntireSplitPair: false,
        existingBookedSubscriptions: bookedMap,
        now: classStart.subtract(const Duration(hours: 10)),
      );
      expect(partialEval.allowed, isTrue);
      expect(partialEval.updatedEnrolledChildIds, ['parent_1']);
      expect(partialEval.refundCountBySubId, isEmpty);

      // Full pair cancel -> +1 refund (never +2!)
      final fullSplitEval = ScheduleDomainEngine.evaluateCancellation(
        groupClass: splitCls,
        childId: 'child_1',
        actorRole: UserRole.parent,
        cancelEntireSplitPair: true,
        existingBookedSubscriptions: bookedMap,
        now: classStart.subtract(const Duration(hours: 10)),
      );
      expect(fullSplitEval.allowed, isTrue);
      expect(fullSplitEval.updatedEnrolledChildIds, isEmpty);
      expect(fullSplitEval.refundCountBySubId, {'sub_split': 1});
    });
  });

  group('Stage 4.2 — ScheduleDomainEngine.evaluateQrCheckIn & ChildDeletionCleanup', () {
    test('QR check-in handles pre-booked (0 deduct), duplicate scan, walk-in (-1), and Split partner walk-in (0 extra)', () {
      final cls = makeClass(maxCapacity: 4);
      final sub = makeSubscription(id: 'sub_1', remainingClasses: 5);

      // 1) Pre-booked check-in -> 0 extra deduction
      final preBookedEval = ScheduleDomainEngine.evaluateQrCheckIn(
        targetClass: cls,
        subscription: sub,
        liveRemainingClasses: 5,
        liveIsSubActive: true,
        initialAttendeeId: 'child_1',
        initialStudentName: 'Марко',
        liveEnrolledChildIds: const ['child_1'],
        liveAttendedChildIds: const [],
        liveBookedSubscriptions: const {'child_1': 'sub_1'},
      );
      expect(preBookedEval.result.status, QrCheckInStatus.success);
      expect(preBookedEval.passesDeducted, 0);
      expect(preBookedEval.shouldUpdateSubscription, isFalse);
      expect(preBookedEval.updatedAttendedChildIds, ['child_1']);

      // 2) Duplicate scan -> alreadyAttended
      final dupScanEval = ScheduleDomainEngine.evaluateQrCheckIn(
        targetClass: cls,
        subscription: sub,
        liveRemainingClasses: 5,
        liveIsSubActive: true,
        initialAttendeeId: 'child_1',
        initialStudentName: 'Марко',
        liveEnrolledChildIds: const ['child_1'],
        liveAttendedChildIds: const ['child_1'],
        liveBookedSubscriptions: const {'child_1': 'sub_1'},
      );
      expect(dupScanEval.result.status, QrCheckInStatus.alreadyAttended);
      expect(dupScanEval.passesDeducted, 0);

      // 3) Walk-in -> -1 deduction
      final walkInEval = ScheduleDomainEngine.evaluateQrCheckIn(
        targetClass: cls,
        subscription: sub,
        liveRemainingClasses: 5,
        liveIsSubActive: true,
        initialAttendeeId: 'child_2',
        initialStudentName: 'Анна',
        liveEnrolledChildIds: const [],
        liveAttendedChildIds: const [],
        liveBookedSubscriptions: const {},
      );
      expect(walkInEval.result.status, QrCheckInStatus.success);
      expect(walkInEval.passesDeducted, 1);
      expect(walkInEval.updatedRemainingClasses, 4);
      expect(walkInEval.shouldUpdateSubscription, isTrue);

      // 4) Split 2nd partner walk-in -> 0 extra deduction
      final splitSub = makeSubscription(
        id: 'sub_split',
        remainingClasses: 2,
        serviceName: 'Спліт пакет',
      );
      final splitPartnerEval = ScheduleDomainEngine.evaluateQrCheckIn(
        targetClass: makeClass(title: 'Спліт', category: 'Спліт', maxCapacity: 2),
        subscription: splitSub,
        liveRemainingClasses: 2,
        liveIsSubActive: true,
        initialAttendeeId: 'parent_1',
        initialStudentName: 'Олег',
        liveEnrolledChildIds: const ['child_1'],
        liveAttendedChildIds: const ['child_1'],
        liveBookedSubscriptions: const {'child_1': 'sub_split'},
      );
      expect(splitPartnerEval.result.status, QrCheckInStatus.success);
      expect(splitPartnerEval.passesDeducted, 0);
      expect(splitPartnerEval.shouldUpdateSubscription, isFalse);
    });

    test('Child deletion cleanup preserves past/attended history and refunds only future un-attended classes', () {
      final plan = ScheduleDomainEngine.evaluateChildDeletionCleanup(
        childId: 'child_1',
        now: fixedNow,
        classes: [
          // Past attended -> MUST be preserved
          ClassCleanupInput(
            classId: 'past_attended',
            title: 'Групове',
            startTime: fixedNow.subtract(const Duration(days: 3)),
            enrolledChildIds: const ['child_1'],
            attendedChildIds: const ['child_1'],
            bookedSubscriptions: const {'child_1': 'sub_1'},
          ),
          // Future already attended -> MUST be preserved
          ClassCleanupInput(
            classId: 'future_attended',
            title: 'Групове',
            startTime: fixedNow.add(const Duration(hours: 2)),
            enrolledChildIds: const ['child_1'],
            attendedChildIds: const ['child_1'],
            bookedSubscriptions: const {'child_1': 'sub_1'},
          ),
          // Future un-attended standard class -> unenroll + 1 refund
          ClassCleanupInput(
            classId: 'future_standard',
            title: 'Групове',
            startTime: fixedNow.add(const Duration(days: 2)),
            enrolledChildIds: const ['child_1', 'child_2'],
            attendedChildIds: const [],
            bookedSubscriptions: const {'child_1': 'sub_1', 'child_2': 'sub_2'},
          ),
          // Future Split class where partner remains -> unenroll child_1, 0 refund
          ClassCleanupInput(
            classId: 'future_split_partner_stays',
            title: 'Спліт тренування',
            startTime: fixedNow.add(const Duration(days: 4)),
            enrolledChildIds: const ['child_1', 'parent_1'],
            attendedChildIds: const [],
            bookedSubscriptions: const {
              'child_1': 'sub_split',
              'parent_1': 'sub_split',
            },
          ),
        ],
      );

      expect(
        plan.preservedHistoricalClassIds,
        containsAll(['past_attended', 'future_attended']),
      );
      expect(plan.classMutations.map((m) => m.classId), [
        'future_standard',
        'future_split_partner_stays',
      ]);
      expect(plan.refundsBySubId, {'sub_1': 1});
    });
  });

  group('Stage 4.2 — OwnerPayrollCalculator', () {
    test('calculates multi-branch payroll (Kyiv UAH, Vienna EUR, Warsaw PLN), deduplicates aliasOf, and tracks payouts', () {
      final targetMonth = DateTime(2026, 11, 1);
      final classes = [
        // Kyiv coach: 1 Group (attended), 1 Individual (attended), 1 Split (attended), 1 Group (0 attended -> ignored)
        GroupClass(
          id: 'k_g1',
          title: 'Група Дельфіни',
          category: 'Групове',
          startTime: DateTime.utc(2026, 11, 10, 10, 0),
          endTime: DateTime.utc(2026, 11, 10, 11, 0),
          coachId: 'coach_kyiv',
          coachName: 'Олена Коваль',
          maxCapacity: 8,
          enrolledChildIds: const ['c1'],
          attendedChildIds: const ['c1'],
          branchId: 'kyiv',
        ),
        GroupClass(
          id: 'k_i1',
          title: 'Індивідуальне',
          category: 'Індивідуальне',
          startTime: DateTime.utc(2026, 11, 11, 10, 0),
          endTime: DateTime.utc(2026, 11, 11, 11, 0),
          coachId: 'coach_kyiv',
          coachName: 'Олена Коваль',
          maxCapacity: 1,
          enrolledChildIds: const ['c1'],
          attendedChildIds: const ['c1'],
          branchId: 'kyiv',
        ),
        GroupClass(
          id: 'k_s1',
          title: 'Спліт тренування',
          category: 'Спліт',
          startTime: DateTime.utc(2026, 11, 12, 10, 0),
          endTime: DateTime.utc(2026, 11, 12, 11, 0),
          coachId: 'coach_kyiv',
          coachName: 'Олена Коваль',
          maxCapacity: 2,
          enrolledChildIds: const ['c1', 'c2'],
          attendedChildIds: const ['c1', 'c2'],
          branchId: 'kyiv',
        ),
        GroupClass(
          id: 'k_empty',
          title: 'Група Пуста',
          category: 'Групове',
          startTime: DateTime.utc(2026, 11, 13, 10, 0),
          endTime: DateTime.utc(2026, 11, 13, 11, 0),
          coachId: 'coach_kyiv',
          coachName: 'Олена Коваль',
          maxCapacity: 8,
          enrolledChildIds: const ['c1'],
          attendedChildIds: const [],
          branchId: 'kyiv',
        ),
        // Vienna coach: 2 Group attended
        GroupClass(
          id: 'v_g1',
          title: 'Vienna Kids',
          category: 'Групове',
          startTime: DateTime.utc(2026, 11, 14, 10, 0),
          endTime: DateTime.utc(2026, 11, 14, 11, 0),
          coachId: 'coach_vienna',
          coachName: 'Lukas Huber',
          maxCapacity: 8,
          enrolledChildIds: const ['vc1'],
          attendedChildIds: const ['vc1'],
          branchId: 'vienna',
          timezone: 'Europe/Vienna',
        ),
      ];

      final staffDocs = [
        const StaffRawDoc(
          id: 'coach_kyiv',
          data: {
            'name': 'Олена Коваль',
            'role': 'coach',
            'branchId': 'kyiv',
            'rateGroup': 400,
            'rateIndividual': 500,
            'rateSplit': 650,
          },
        ),
        const StaffRawDoc(
          id: 'coach_kyiv_alias',
          data: {
            'name': 'Олена Коваль',
            'role': 'coach',
            'aliasOf': 'coach_kyiv',
          },
        ),
        const StaffRawDoc(
          id: 'coach_vienna',
          data: {
            'name': 'Lukas Huber',
            'role': 'coach',
            'branchId': 'vienna',
            'rateGroup': 30,
          },
        ),
        const StaffRawDoc(
          id: 'admin_warsaw',
          data: {
            'name': 'Anna Kowalska',
            'role': 'admin',
            'branchId': 'warsaw',
            'currency': 'zł',
            'adminSalary': 6000,
          },
        ),
      ];

      final payouts = [
        const PayoutRecordRawDoc(
          id: 'pay_1',
          data: {
            'staffId': 'coach_vienna',
            'periodKey': '2026-11',
          },
        ),
      ];

      final summary = OwnerPayrollCalculator.calculateMonthlyPayroll(
        staffDocs: staffDocs,
        allClasses: classes,
        payoutHistoryDocs: payouts,
        targetMonth: targetMonth,
        isAllLocations: true,
      );

      // 3 real staff members (alias skipped)
      expect(summary.staffPayouts.length, 3);
      // Kyiv coach: 400 + 500 + 650 = 1550 ₴
      expect(summary.totalsByCurrency['₴'], 1550);
      // Vienna coach: 30 € (paid!)
      expect(summary.totalsByCurrency['€'], 30);
      expect(summary.remainingFundEur, 0);
      expect(summary.remainingByCurrency['€'] ?? 0, 0);
      // Warsaw admin: 6000 zł (unpaid)
      expect(summary.totalsByCurrency['zł'], 6000);
      expect(summary.remainingByCurrency['zł'], 6000);
      expect(summary.unpaidCount, 2);
      expect(summary.paidStaffPayoutDocIds['id:coach_vienna'], 'pay_1');

      // Austrian Jänner & ISO periodKey matching
      expect(
        OwnerPayrollCalculator.matchesPeriod('Jänner 2026', DateTime(2026, 1, 15)),
        isTrue,
      );
      expect(
        OwnerPayrollCalculator.matchesPeriod('Листопад 2026', DateTime(2026, 11, 1)),
        isTrue,
      );
      expect(OwnerPayrollCalculator.formatMoney(1550, '₴'), '1 550 ₴');
      expect(OwnerPayrollCalculator.formatMoney(30, '€'), '€ 30');
    });
  });

  group('Stage 4.3 & 4.4 — Environment Separation, Release Hardening & Monolith Guard', () {
    test('AppEnvironment.parse and AppEnvironmentConfig.resolveFirebaseOptions isolate environments safely', () {
      expect(AppEnvironment.parse('dev'), AppEnvironment.dev);
      expect(AppEnvironment.parse('staging'), AppEnvironment.staging);
      expect(AppEnvironment.parse('prod'), AppEnvironment.prod);
      expect(AppEnvironment.parse('unknown_fallback'), AppEnvironment.prod);

      const base = FirebaseOptions(
        apiKey: 'prod-key',
        appId: 'prod-app',
        messagingSenderId: '111',
        projectId: 'city-swim',
        authDomain: 'city-swim.firebaseapp.com',
        storageBucket: 'city-swim.firebasestorage.app',
      );

      final stagingOpts = AppEnvironmentConfig.resolveFirebaseOptions(
        environmentOverride: AppEnvironment.staging,
        baseOptionsOverride: base,
        projectIdOverride: 'city-swim-staging',
        apiKeyOverride: 'staging-key',
      );

      expect(stagingOpts.projectId, 'city-swim-staging');
      expect(stagingOpts.apiKey, 'staging-key');
      expect(stagingOpts.storageBucket, 'city-swim-staging.firebasestorage.app');
      expect(stagingOpts.authDomain, 'city-swim-staging.firebaseapp.com');
    });

    test('Production release files (.firebaserc, Android release signing/R8, iOS localized permissions, Codemagic CI)', () {
      final firebaserc = jsonDecode(File('.firebaserc').readAsStringSync()) as Map<String, dynamic>;
      final projects = firebaserc['projects'] as Map<String, dynamic>;
      expect(projects['default'], 'city-swim');
      expect(projects.containsKey('staging'), isTrue);
      expect(projects.containsKey('dev'), isTrue);

      final gradleContent = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradleContent, contains('key.properties'));
      expect(gradleContent, contains('isMinifyEnabled = true'));
      expect(gradleContent, contains('isShrinkResources = true'));
      expect(File('android/key.properties.example').existsSync(), isTrue);
      expect(File('codemagic.yaml').existsSync(), isTrue);
      final codemagicYaml = File('codemagic.yaml').readAsStringSync();
      expect(
        RegExp(r':\s*(""\s*$|' "''" r'\s*$)', multiLine: true).hasMatch(codemagicYaml),
        isFalse,
        reason: 'Codemagic YAML schema forbids empty string values in environment.vars',
      );

      for (final lang in ['uk', 'en', 'de', 'ru']) {
        final plistStrings = File('ios/Runner/$lang.lproj/InfoPlist.strings');
        expect(plistStrings.existsSync(), isTrue, reason: 'Missing InfoPlist.strings for $lang');
        expect(plistStrings.readAsStringSync(), contains('NSCameraUsageDescription'));
      }
    });

    test('Architecture Monolith Guard: every .dart file in lib/ has <= 2000 raw lines', () {
      final libDir = Directory('lib');
      final violations = <String>[];

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          final lineCount = entity.readAsLinesSync().length;
          if (lineCount > 2000) {
            violations.add('${entity.path} ($lineCount lines)');
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason: 'Monolith files (> 2000 lines) detected: ${violations.join(', ')}',
      );
    });
  });
}
