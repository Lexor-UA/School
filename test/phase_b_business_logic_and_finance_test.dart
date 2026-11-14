import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/coach/controllers/coach_rating_controller.dart';
import 'package:swimming_school_app/features/coach/models/qr_check_in_result.dart';
import 'package:swimming_school_app/features/owner/controllers/owner_analytics_controller.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/payment/models/payment_transaction.dart';
import 'package:swimming_school_app/features/payment/services/branch_payment_service.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/class_conflict.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/services/recurring_schedule_generator.dart';
import 'package:swimming_school_app/features/schedule/services/schedule_domain_engine.dart';
import 'package:swimming_school_app/features/schedule/services/schedule_series_and_cleanup_service.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_discount.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';

class _FakeOwnerAuthController extends AuthController {
  final AppUser? _user;
  _FakeOwnerAuthController(this._user);

  @override
  AppUser? build() => _user;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase B.1: Format Compatibility Matrix & Multilingual Catalog Resolution', () {
    final futureStart = DateTime.now().toUtc().add(const Duration(days: 2));
    final futureEnd = futureStart.add(const Duration(hours: 1));

    test('Vienna German package names resolve format flags accurately (Einzelunterricht vs Einzeltraining)', () {
      final viennaIndivSub = const Subscription(
        id: 'sub_vie_indiv',
        userId: 'u_vie',
        serviceName: 'Einzelunterricht',
        totalClasses: 1,
        remainingClasses: 1,
        isActive: true,
        branchId: 'vienna',
        currency: 'EUR',
        currencySymbol: '€',
      );
      expect(viennaIndivSub.isIndividualSubscription, isTrue);
      expect(viennaIndivSub.isSplitSubscription, isFalse);

      final viennaSingleGroupChildSub = const Subscription(
        id: 'sub_vie_group_1',
        userId: 'u_vie',
        serviceName: 'Einzeltraining Kinder 6–8 J.',
        totalClasses: 1,
        remainingClasses: 1,
        isActive: true,
        branchId: 'vienna',
        currency: 'EUR',
        currencySymbol: '€',
      );
      expect(viennaSingleGroupChildSub.isIndividualSubscription, isFalse);
      expect(viennaSingleGroupChildSub.isChildOnlySubscription, isTrue);
      expect(viennaSingleGroupChildSub.isAdultOnlySubscription, isFalse);
    });

    test('ScheduleDomainEngine.evaluateBooking strictly blocks Individual <-> Group cross-booking', () {
      final groupClass = GroupClass(
        id: 'cls_group_1',
        title: 'Групове плавання (Дорослі)',
        category: 'Групове (Дорослі)',
        startTime: futureStart,
        endTime: futureEnd,
        coachId: 'coach_1',
        coachName: 'Тренер',
        maxCapacity: 8,
        branchId: 'kyiv',
      );

      final indivClass = GroupClass(
        id: 'cls_indiv_1',
        title: 'Індивідуальне тренування',
        category: 'Індивідуальне',
        startTime: futureStart,
        endTime: futureEnd,
        coachId: 'coach_1',
        coachName: 'Тренер',
        maxCapacity: 1,
        branchId: 'kyiv',
      );

      const groupSub = Subscription(
        id: 'sub_grp',
        userId: 'adult_1',
        ownerName: 'Олег',
        serviceName: '8 занять на місяць (Дорослі)',
        totalClasses: 8,
        remainingClasses: 8,
        isActive: true,
        branchId: 'kyiv',
      );

      const indivSub = Subscription(
        id: 'sub_ind',
        userId: 'adult_1',
        ownerName: 'Олег',
        serviceName: 'Індивідуальне тренування',
        totalClasses: 4,
        remainingClasses: 4,
        isActive: true,
        branchId: 'kyiv',
      );

      // Group subscription on Individual class -> incompatibleFormat
      final evalGroupOnIndiv = ScheduleDomainEngine.evaluateBooking(
        groupClass: indivClass,
        subscription: groupSub,
        liveRemainingClasses: 8,
        liveIsSubActive: true,
        liveSubExpiry: futureStart.add(const Duration(days: 20)),
        clientBranchId: 'kyiv',
        effectiveUserId: 'adult_1',
        requestingUserId: 'adult_1',
        childId: 'adult_1',
      );
      expect(evalGroupOnIndiv.result.isSuccess, isFalse);
      expect(evalGroupOnIndiv.result.status, equals(BookingStatus.incompatibleFormat));

      // Individual subscription on Group class -> incompatibleFormat
      final evalIndivOnGroup = ScheduleDomainEngine.evaluateBooking(
        groupClass: groupClass,
        subscription: indivSub,
        liveRemainingClasses: 4,
        liveIsSubActive: true,
        liveSubExpiry: futureStart.add(const Duration(days: 20)),
        clientBranchId: 'kyiv',
        effectiveUserId: 'adult_1',
        requestingUserId: 'adult_1',
        childId: 'adult_1',
      );
      expect(evalIndivOnGroup.result.isSuccess, isFalse);
      expect(evalIndivOnGroup.result.status, equals(BookingStatus.incompatibleFormat));

      // Matching Individual subscription on Individual class -> success
      final evalIndivValid = ScheduleDomainEngine.evaluateBooking(
        groupClass: indivClass,
        subscription: indivSub,
        liveRemainingClasses: 4,
        liveIsSubActive: true,
        liveSubExpiry: futureStart.add(const Duration(days: 20)),
        clientBranchId: 'kyiv',
        effectiveUserId: 'adult_1',
        requestingUserId: 'adult_1',
        childId: 'adult_1',
      );
      expect(evalIndivValid.result.isSuccess, isTrue);
      expect(evalIndivValid.passesDeducted, equals(1));
    });
  });

  group('Phase B.2: Pending IBAN Protection, QR Lock & 100% Discount Support', () {
    final futureStart = DateTime.now().toUtc().add(const Duration(days: 1));
    final futureEnd = futureStart.add(const Duration(hours: 1));

    test('Pending IBAN subscription is blocked in both evaluateBooking and evaluateQrCheckIn', () {
      final targetClass = GroupClass(
        id: 'cls_child_1',
        title: 'Група Дельфін 6-8 р.',
        category: 'Діти 6-8 років',
        startTime: futureStart,
        endTime: futureEnd,
        coachId: 'c1',
        coachName: 'Олена',
        maxCapacity: 8,
        branchId: 'kyiv',
      );

      const pendingSub = Subscription(
        id: 'sub_iban_pending',
        userId: 'parent_1',
        ownerName: 'Марко',
        serviceName: '8 занять на місяць',
        totalClasses: 8,
        remainingClasses: 8,
        isActive: false,
        pendingApproval: true,
        branchId: 'kyiv',
      );

      final child = const Child(
        id: 'child_1',
        parentId: 'parent_1',
        name: 'Марко',
        age: 7,
        branchId: 'kyiv',
      );

      final bookingEval = ScheduleDomainEngine.evaluateBooking(
        groupClass: targetClass,
        subscription: pendingSub,
        liveRemainingClasses: 8,
        liveIsSubActive: true, // Even if liveIsSubActive were mistakenly true, pendingApproval blocks it!
        liveSubExpiry: futureStart.add(const Duration(days: 30)),
        clientBranchId: 'kyiv',
        effectiveUserId: 'parent_1',
        requestingUserId: 'parent_1',
        childId: 'child_1',
        children: [child],
      );
      expect(bookingEval.result.isSuccess, isFalse);
      expect(bookingEval.result.status, equals(BookingStatus.noSubscription));

      final qrEval = ScheduleDomainEngine.evaluateQrCheckIn(
        targetClass: targetClass,
        subscription: pendingSub.copyWith(pendingApproval: false, isActive: true),
        liveRemainingClasses: 8,
        liveIsSubActive: true,
        livePendingApproval: true,
        initialAttendeeId: 'child_1',
        initialStudentName: 'Марко',
        liveEnrolledChildIds: const ['child_1'],
        liveAttendedChildIds: const [],
        liveBookedSubscriptions: const {'child_1': 'sub_iban_pending'},
      );
      expect(qrEval.result.status, equals(QrCheckInStatus.expiredOrEmpty));
      expect(qrEval.shouldUpdateSubscription, isFalse);
      expect(qrEval.shouldUpdateClass, isFalse);
    });

    test('BranchPaymentService.submitBankTransferPayment enforces branch isolation and produces pending receipt', () async {
      final service = BranchPaymentService();
      final viennaPkg = SubscriptionPackageCatalog.forBranch('vienna').first;
      final kyivPkg = SubscriptionPackageCatalog.forBranch('kyiv').first;

      expect(
        () => service.submitBankTransferPayment(
          branchId: 'kyiv',
          clientId: 'u1',
          clientName: 'Іван',
          package: viennaPkg,
        ),
        throwsArgumentError,
      );

      final receipt = await service.submitBankTransferPayment(
        branchId: 'kyiv',
        clientId: 'u1',
        clientName: 'Іван',
        childName: 'Тарас',
        package: kyivPkg,
      );
      expect(receipt.paymentMethod, equals('bank_transfer'));
      expect(receipt.transactionId, startsWith('TX-KYIV-BANK-'));

      // Dual-key PaymentTransaction serialization check
      final tx = PaymentTransaction(
        id: 'pay_test_dual',
        branchId: 'kyiv',
        clientId: 'u1',
        clientName: 'Іван',
        packageId: kyivPkg.id,
        packageName: kyivPkg.name,
        amount: kyivPkg.price.toDouble(),
        currency: 'UAH',
        currencySymbol: '₴',
        paymentGateway: 'BankTransfer',
        status: PaymentStatus.pending,
        transactionId: receipt.transactionId,
        receiptNumber: receipt.receiptNumber,
        paymentMethod: 'bank_transfer',
        createdAt: DateTime(2026, 11, 12, 10, 30),
      );
      final map = tx.toMap();
      expect(map.containsKey('createdAt'), isTrue);
      expect(map.containsKey('created_at'), isTrue);
      expect(map.containsKey('timestamp'), isTrue);
      expect(map['paymentMethod'], equals('bank_transfer'));
      final parsedFromTimestampOnly = PaymentTransaction.fromMap({
        'id': 'pay_legacy_ts',
        'branchId': 'kyiv',
        'clientId': 'u1',
        'clientName': 'Іван',
        'packageId': kyivPkg.id,
        'packageName': kyivPkg.name,
        'amount': 3000,
        'currency': 'UAH',
        'currencySymbol': '₴',
        'status': 'pending',
        'timestamp': {'_seconds': 1731400000},
      });
      expect(parsedFromTimestampOnly.status, equals(PaymentStatus.pending));
      expect(parsedFromTimestampOnly.createdAt.year, equals(2024));
    });

    test('SubscriptionDiscount parses diverse createdAt formats and supports 100% / 0 fixedPrice discounts', () {
      final fromEpochSec = SubscriptionDiscount.fromJson({
        'id': 'd1',
        'serviceName': 'all',
        'targetMember': 'all',
        'discountType': 'percent',
        'originalPrice': 3000,
        'discountedPrice': 0,
        'discountPercent': 100,
        'createdAt': 1730000000,
      });
      expect(fromEpochSec.createdAt.year, greaterThanOrEqualTo(2024));
      expect(fromEpochSec.calculatePrice(3000), equals(0));

      final fromMapTs = SubscriptionDiscount.fromJson({
        'id': 'd2',
        'serviceName': 'Einzelunterricht',
        'targetMember': 'Anna',
        'discountType': 'fixedPrice',
        'originalPrice': 55,
        'discountedPrice': 0,
        'discountPercent': 100,
        'createdAt': {'_seconds': 1730000000, '_nanoseconds': 0},
      });
      expect(fromMapTs.calculatePrice(55), equals(0));

      // Localized Vienna package match
      final viennaIndivUkName = SubscriptionPackageCatalog.matchByServiceName(
        'Einzelunterricht',
        branchId: 'vienna',
      )!.getLocalizedName('uk');
      expect(fromMapTs.matches(service: viennaIndivUkName, owner: 'Anna'), isTrue);
    });
  });

  group('Phase B.3: Recurring Schedule & Series Slot Integrity Guards', () {
    test('RecurringScheduleGenerator blocks overbooking, pendingApproval, expiry cutoff, and exhausted passes', () {
      final startDate = DateTime(2026, 11, 16); // Monday

      // 1. Overbooking blocked
      final overbooked = RecurringScheduleGenerator.generate(
        options: RecurringScheduleOptions(
          title: 'Спліт',
          branchId: 'kyiv',
          category: 'Спліт',
          coachId: 'c1',
          coachName: 'Тренер',
          maxCapacity: 2,
          startDate: startDate,
          hour: 10,
          minute: 0,
          weekdays: const {1},
          durationWeeks: 2,
          enrolledChildIds: const ['p1', 'p2', 'p3'],
        ),
      );
      expect(overbooked.classesToCreate, isEmpty);
      expect(overbooked.conflicts, isNotEmpty);

      // 2. Remaining passes cap (2 passes -> only 2 weekly classes created out of 4 weeks)
      final passCapped = RecurringScheduleGenerator.generate(
        options: RecurringScheduleOptions(
          title: 'Індивідуальне',
          branchId: 'kyiv',
          category: 'Індивідуальне',
          coachId: 'c1',
          coachName: 'Тренер',
          maxCapacity: 1,
          startDate: startDate,
          hour: 11,
          minute: 0,
          weekdays: const {1},
          durationWeeks: 4,
          enrolledChildIds: const ['student_1'],
          participantRemainingPasses: const {'student_1': 2},
        ),
      );
      expect(passCapped.classesToCreate.length, equals(2));
      expect(passCapped.skippedDates.length, equals(2));

      // 3. Pending approval participant blocked
      final pendingBlocked = RecurringScheduleGenerator.generate(
        options: RecurringScheduleOptions(
          title: 'Індивідуальне',
          branchId: 'kyiv',
          category: 'Індивідуальне',
          coachId: 'c1',
          coachName: 'Тренер',
          maxCapacity: 1,
          startDate: startDate,
          hour: 12,
          minute: 0,
          weekdays: const {1},
          durationWeeks: 2,
          enrolledChildIds: const ['student_pending'],
          pendingApprovalParticipantIds: const {'student_pending'},
        ),
      );
      expect(pendingBlocked.classesToCreate, isEmpty);
      expect(pendingBlocked.conflicts.first.type, equals(ClassConflictType.subscriptionExpired));
    });

    test('ScheduleSeriesAndCleanupService.validateSeriesSlotEnrollment enforces format, pass count, and expiry', () {
      final slotStart = DateTime.utc(2026, 12, 10, 9, 0);
      final targetSlot = GroupClass(
        id: 'slot_1',
        title: 'Індивідуальне',
        category: 'Індивідуальне',
        startTime: slotStart,
        endTime: slotStart.add(const Duration(hours: 1)),
        coachId: 'c1',
        coachName: 'Тренер',
        maxCapacity: 1,
        branchId: 'kyiv',
      );

      const groupSub = Subscription(
        id: 'sub_grp',
        userId: 'u1',
        serviceName: '8 занять на місяць',
        totalClasses: 8,
        remainingClasses: 4,
        isActive: true,
        branchId: 'kyiv',
      );

      final mismatchConflict = ScheduleSeriesAndCleanupService.validateSeriesSlotEnrollment(
        targetClass: targetSlot,
        existingClasses: [targetSlot],
        subscription: groupSub,
        participantId: 'u1',
      );
      expect(mismatchConflict, isNotNull);

      const indivSub = Subscription(
        id: 'sub_ind',
        userId: 'u1',
        serviceName: 'Індивідуальне тренування',
        totalClasses: 4,
        remainingClasses: 2,
        isActive: true,
        branchId: 'kyiv',
      );

      final exhaustedInSeries = ScheduleSeriesAndCleanupService.validateSeriesSlotEnrollment(
        targetClass: targetSlot,
        existingClasses: [targetSlot],
        subscription: indivSub,
        participantId: 'u1',
        alreadyAllocatedPasses: 2,
      );
      expect(exhaustedInSeries, isNotNull);

      final validSlot = ScheduleSeriesAndCleanupService.validateSeriesSlotEnrollment(
        targetClass: targetSlot,
        existingClasses: [targetSlot],
        subscription: indivSub,
        participantId: 'u1',
        alreadyAllocatedPasses: 1,
      );
      expect(validSlot, isNull);
    });
  });

  group('Phase B.4: Analytics Period Isolation, Coach Rating Deduplication & 4-Locale Parity', () {
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    test('OwnerAnalyticsNotifier isolates payouts by explicit periodKey and bounds future payments', () {
      const owner = AppUser(
        id: 'owner_b4',
        name: 'Owner',
        role: UserRole.owner,
        organizationId: 'cityswim',
        branchIds: ['kyiv', 'vienna'],
      );

      final now = DateTime.now();
      final thisMonthStart = DateTime(now.year, now.month, 1, 12, 0);
      final nextMonthFuture = DateTime(now.year, now.month + 1, 5, 12, 0);
      final prevMonthDate = DateTime(now.year, now.month - 1, 1);
      final prevMonthKey = '${prevMonthDate.year}-${prevMonthDate.month.toString().padLeft(2, '0')}';
      final currentMonthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';

      final payments = <PaymentTransaction>[
        PaymentTransaction(
          id: 'p_cur',
          branchId: 'vienna',
          clientId: 'c_v_1',
          clientName: 'Anna',
          packageId: 'vienna_kid_1',
          packageName: 'Einzeltraining Kinder 6-8 J.',
          amount: 25,
          currency: 'EUR',
          currencySymbol: '€',
          paymentGateway: 'stripe',
          transactionId: 'tx_1',
          receiptNumber: 'R-1',
          createdAt: thisMonthStart,
        ),
        PaymentTransaction(
          id: 'p_cur_ind',
          branchId: 'vienna',
          clientId: 'c_v_2',
          clientName: 'Lukas',
          packageId: 'vienna_indiv_1',
          packageName: 'Einzelunterricht 4er Block',
          amount: 75,
          currency: 'EUR',
          currencySymbol: '€',
          paymentGateway: 'stripe',
          transactionId: 'tx_2',
          receiptNumber: 'R-2',
          createdAt: thisMonthStart,
        ),
        // Future-dated payment outside current month must NOT leak into current month's revenue
        PaymentTransaction(
          id: 'p_future',
          branchId: 'vienna',
          clientId: 'c_v_3',
          clientName: 'Future',
          packageId: 'vienna_8',
          packageName: '8er Block',
          amount: 500,
          currency: 'EUR',
          currencySymbol: '€',
          paymentGateway: 'stripe',
          transactionId: 'tx_3',
          receiptNumber: 'R-3',
          createdAt: nextMonthFuture,
        ),
      ];

      final payouts = <PayoutRecord>[
        // Previous month's salary paid on the 2nd of THIS month -> must NOT inflate this month's expenses!
        PayoutRecord.fromMap({
          'staffId': 'coach_v1',
          'staffName': 'Coach Vienna',
          'branchId': 'vienna',
          'currency': '€',
          'amount': 999,
          'period': 'Prev Month',
          'periodKey': prevMonthKey,
          'createdAt': Timestamp.fromDate(thisMonthStart),
        }, id: 'po_prev_paid_late'),
        // Current month's salary
        PayoutRecord.fromMap({
          'staffId': 'coach_v1',
          'staffName': 'Coach Vienna',
          'branchId': 'vienna',
          'currency': '€',
          'amount': 40,
          'period': 'Current Month',
          'periodKey': currentMonthKey,
          'createdAt': Timestamp.fromDate(thisMonthStart),
        }, id: 'po_cur'),
      ];

      final container = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(() => _FakeOwnerAuthController(owner)),
          adminDashboardProvider.overrideWith((ref) => AdminDashboardState()),
          ownerPaymentsProvider.overrideWithValue(payments),
          ownerPayoutsProvider.overrideWithValue(payouts),
          ownerClassesProvider.overrideWithValue(const []),
          ownerSubscriptionsProvider.overrideWithValue(const []),
        ],
      );
      addTearDown(container.dispose);

      final analytics = container.read(ownerAnalyticsControllerProvider);
      expect(analytics.vienna.totalRevenue, equals(100.0)); // 25 + 75 (500 future excluded)
      expect(analytics.vienna.expenses, equals(40.0)); // 999 prevMonthKey excluded!
      expect(analytics.vienna.netProfit, equals(60.0));
      // 25 EUR single group visit ('Einzeltraining') = 25%, 75 EUR individual ('Einzelunterricht 4er') = 75%
      expect(analytics.vienna.singleVisitSharePercent, equals(25));
      expect(analytics.vienna.individualSharePercent, equals(75));
    });

    test('CoachRatingNotifier deduplicates legacy random-ID ratings into canonical classId_clientId keys', () async {
      final legacyCache = jsonEncode({
        'random_legacy_doc_1': {
          'id': 'random_legacy_doc_1',
          'classId': 'cls_10',
          'coachId': 'coach_1',
          'coachName': 'Олена',
          'clientId': 'client_1',
          'clientName': 'Ірина',
          'stars': 3,
          'createdAt': '2026-10-01T10:00:00.000Z',
          'updatedAt': '2026-10-01T10:00:00.000Z',
        },
        'cls_10_client_1': {
          'id': 'cls_10_client_1',
          'classId': 'cls_10',
          'coachId': 'coach_1',
          'coachName': 'Олена',
          'clientId': 'client_1',
          'clientName': 'Ірина',
          'stars': 5,
          'createdAt': '2026-10-01T10:00:00.000Z',
          'updatedAt': '2026-10-02T10:00:00.000Z',
        },
      });
      SharedPreferences.setMockInitialValues({
        'cached_coach_ratings_v1': legacyCache,
      });
      final localPrefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(localPrefs),
        ],
      );
      addTearDown(container.dispose);

      final avg = container.read(coachAverageRatingProvider('coach_1'));
      expect(avg.count, equals(1));
      expect(avg.rating, equals(5.0));
    });

    test('All 4 translation files have Phase B keys & firestore.rules enforces deterministic coach_ratings ID', () {
      const locales = ['uk', 'en', 'de', 'ru'];
      for (final locale in locales) {
        final raw = jsonDecode(
          File('assets/translations/$locale.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        final schedule = raw['schedule'] as Map<String, dynamic>;
        final payment = raw['payment'] as Map<String, dynamic>;
        final parent = raw['parent'] as Map<String, dynamic>;

        expect(schedule['err_sub_pending_approval'], isNotEmpty);
        expect(schedule['err_incompatible_sub_format'], isNotEmpty);
        expect(schedule['err_group_sub_for_individual_class'], isNotEmpty);
        expect(schedule['err_individual_sub_for_group_class'], isNotEmpty);
        expect(payment['duplicate_pending_iban_err'], isNotEmpty);
        expect(parent['payment_under_review_short'], isNotEmpty);
        expect(parent['qr_locked_pending_approval'], isNotEmpty);
        expect(raw['owner.load_more_history'], isNotEmpty);
        expect(raw['owner.staff.password_hidden_copy_hint'], isNotEmpty);
      }

      final rules = File('firestore.rules').readAsStringSync();
      expect(
        rules,
        contains("ratingId == request.resource.data.classId + '_' + request.resource.data.clientId"),
      );
    });
  });
}
