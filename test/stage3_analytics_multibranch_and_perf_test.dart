import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/owner/controllers/owner_analytics_controller.dart';
import 'package:swimming_school_app/features/payment/models/payment_transaction.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_data_integrity_validator.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_invitation_service.dart';
import 'package:swimming_school_app/features/tenancy/utils/branch_timezone_helper.dart';
import 'package:swimming_school_app/shared/utils/currency_formatter.dart';
import 'package:swimming_school_app/shared/widgets/avatar_picker.dart';

class _FakeAuthController extends AuthController {
  final AppUser? _user;
  _FakeAuthController(this._user);

  @override
  AppUser? build() => _user;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('Stage 3.1: Honest Owner Analytics Formulas (No Fake Constants)', () {
    const ownerUser = AppUser(
      id: 'owner_stage3',
      name: 'Власник',
      role: UserRole.owner,
      organizationId: 'cityswim',
      branchIds: ['kyiv', 'vienna'],
    );

    test('Empty classes and subscriptions report honest 0% occupancy and 0.0% churn', () {
      final container = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(() => _FakeAuthController(ownerUser)),
          adminDashboardProvider.overrideWith((ref) => AdminDashboardState()),
          ownerPaymentsProvider.overrideWithValue(const []),
          ownerPayoutsProvider.overrideWithValue(const []),
          ownerClassesProvider.overrideWithValue(const []),
          ownerSubscriptionsProvider.overrideWithValue(const []),
        ],
      );
      addTearDown(container.dispose);

      final analytics = container.read(ownerAnalyticsControllerProvider);
      expect(analytics.kyiv.occupancyPercent, equals(0));
      expect(analytics.kyiv.churnPercent, equals(0.0));
      expect(analytics.kyiv.revenueGrowth, equals(0.0));
      expect(analytics.vienna.occupancyPercent, equals(0));
      expect(analytics.vienna.churnPercent, equals(0.0));
      expect(
        analytics.revenueCategoryShares,
        equals((groupPercent: 0, individualPercent: 0, singleVisitPercent: 0)),
      );
    });

    test('Computes real occupancy, churn, revenue growth, category shares, and chart buckets', () {
      final now = DateTime.now();
      final currentMonthDate = DateTime(now.year, now.month, 1, 12, 0);
      final prevMonthDate = DateTime(now.year, now.month - 1, 15, 12, 0);
      final currentMonthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';

      final payments = <PaymentTransaction>[
        // Previous month: 10 000 ₴
        PaymentTransaction(
          id: 'pay_prev_1',
          branchId: 'kyiv',
          clientId: 'client_1',
          clientName: 'Клієнт 1',
          packageId: 'pkg_group_8',
          packageName: 'Групове плавання 8 занять',
          amount: 10000,
          currency: 'UAH',
          currencySymbol: '₴',
          paymentGateway: 'liqpay',
          status: PaymentStatus.completed,
          transactionId: 'tx_prev_1',
          receiptNumber: 'REC-P-1',
          paymentMethod: 'card',
          createdAt: prevMonthDate,
        ),
        // Current month: 9 000 ₴ group + 4 500 ₴ individual + 1 500 ₴ single visit = 15 000 ₴ (+50% growth)
        PaymentTransaction(
          id: 'pay_cur_group',
          branchId: 'kyiv',
          clientId: 'client_1',
          clientName: 'Клієнт 1',
          packageId: 'pkg_child_group',
          packageName: 'Груповий абонемент',
          amount: 9000,
          currency: 'UAH',
          currencySymbol: '₴',
          paymentGateway: 'liqpay',
          status: PaymentStatus.completed,
          transactionId: 'tx_cur_1',
          receiptNumber: 'REC-C-1',
          paymentMethod: 'card',
          createdAt: currentMonthDate,
        ),
        PaymentTransaction(
          id: 'pay_cur_ind',
          branchId: 'kyiv',
          clientId: 'client_2',
          clientName: 'Клієнт 2',
          packageId: 'pkg_ind_4',
          packageName: 'Індивідуальне тренування',
          amount: 4500,
          currency: 'UAH',
          currencySymbol: '₴',
          paymentGateway: 'liqpay',
          status: PaymentStatus.completed,
          transactionId: 'tx_cur_2',
          receiptNumber: 'REC-C-2',
          paymentMethod: 'card',
          createdAt: currentMonthDate,
        ),
        PaymentTransaction(
          id: 'pay_cur_single',
          branchId: 'kyiv',
          clientId: 'client_3',
          clientName: 'Клієнт 3',
          packageId: 'pkg_single_1',
          packageName: 'Разовий візит',
          amount: 1500,
          currency: 'UAH',
          currencySymbol: '₴',
          paymentGateway: 'liqpay',
          status: PaymentStatus.completed,
          transactionId: 'tx_cur_3',
          receiptNumber: 'REC-C-3',
          paymentMethod: 'card',
          createdAt: currentMonthDate,
        ),
      ];

      final payouts = <PayoutRecord>[
        PayoutRecord(
          id: 'po_1',
          branchId: 'kyiv',
          staffId: 'coach_1',
          staffName: 'Тренер',
          amount: 5000,
          currency: '₴',
          period: 'Localized Unknown Month Label',
          periodKey: currentMonthKey,
          createdAt: prevMonthDate, // Even if created earlier, periodKey matches current month!
        ),
      ];

      // 2 classes in Kyiv this month: 6/8 + 2/2 = 8/10 = 80% occupancy
      final classes = <GroupClass>[
        GroupClass(
          id: 'c_1',
          title: 'Група Дельфіни',
          category: 'Групове',
          startTime: currentMonthDate.toUtc(),
          endTime: currentMonthDate.add(const Duration(hours: 1)).toUtc(),
          coachId: 'coach_1',
          coachName: 'Тренер 1',
          lane: 'Доріжка 1',
          maxCapacity: 8,
          enrolledChildIds: const ['s1', 's2', 's3', 's4', 's5', 's6'],
          branchId: 'kyiv',
          timezone: 'Europe/Kyiv',
        ),
        GroupClass(
          id: 'c_2',
          title: 'Спліт тренування',
          category: 'Спліт',
          startTime: currentMonthDate.toUtc(),
          endTime: currentMonthDate.add(const Duration(hours: 1)).toUtc(),
          coachId: 'coach_1',
          coachName: 'Тренер 1',
          lane: 'Доріжка 2',
          maxCapacity: 2,
          enrolledChildIds: const ['s7', 's8'],
          branchId: 'kyiv',
          timezone: 'Europe/Kyiv',
        ),
      ];

      // 4 distinct subscription owners in Kyiv: 3 active, 1 expired/exhausted -> 25.0% churn
      final subscriptions = <Subscription>[
        Subscription(
          id: 'sub_1',
          userId: 'u1',
          ownerName: 'Дитина 1',
          totalClasses: 8,
          remainingClasses: 5,
          isActive: true,
          branchId: 'kyiv',
          expiryDate: now.add(const Duration(days: 20)),
        ),
        Subscription(
          id: 'sub_2',
          userId: 'u2',
          ownerName: 'Дитина 2',
          totalClasses: 8,
          remainingClasses: 3,
          isActive: true,
          branchId: 'kyiv',
          expiryDate: now.add(const Duration(days: 20)),
        ),
        Subscription(
          id: 'sub_3',
          userId: 'u3',
          ownerName: 'Дитина 3',
          totalClasses: 4,
          remainingClasses: 2,
          isActive: true,
          branchId: 'kyiv',
          expiryDate: now.add(const Duration(days: 20)),
        ),
        Subscription(
          id: 'sub_4_churned',
          userId: 'u4',
          ownerName: 'Дитина 4',
          totalClasses: 8,
          remainingClasses: 0,
          isActive: false,
          branchId: 'kyiv',
          expiryDate: now.subtract(const Duration(days: 5)),
        ),
      ];

      final container = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(() => _FakeAuthController(ownerUser)),
          adminDashboardProvider.overrideWith((ref) => AdminDashboardState()),
          ownerPaymentsProvider.overrideWithValue(payments),
          ownerPayoutsProvider.overrideWithValue(payouts),
          ownerClassesProvider.overrideWithValue(classes),
          ownerSubscriptionsProvider.overrideWithValue(subscriptions),
        ],
      );
      addTearDown(container.dispose);

      final analytics = container.read(ownerAnalyticsControllerProvider);
      expect(analytics.kyiv.totalRevenue, equals(15000.0));
      expect(analytics.kyiv.expenses, equals(5000.0));
      expect(analytics.kyiv.netProfit, equals(10000.0));
      expect(analytics.kyiv.revenueGrowth, equals(50.0));
      expect(analytics.kyiv.occupancyPercent, equals(80));
      expect(analytics.kyiv.churnPercent, equals(25.0));

      // Category shares: 9000/15000 = 60%, 4500/15000 = 30%, 1500/15000 = 10%
      expect(analytics.kyiv.groupSharePercent, equals(60));
      expect(analytics.kyiv.individualSharePercent, equals(30));
      expect(analytics.kyiv.singleVisitSharePercent, equals(10));
      expect(
        analytics.kyiv.groupSharePercent +
            analytics.kyiv.individualSharePercent +
            analytics.kyiv.singleVisitSharePercent,
        equals(100),
      );

      // Chart buckets reflect real 15 000 ₴ cumulative revenue
      expect(analytics.kyiv.chartBuckets, isNotEmpty);
      expect(analytics.kyiv.chartBuckets.last.cumulativeRevenue, equals(15000.0));
    });
  });

  group('Stage 3.2: Multi-Currency, Timezones & Dynamic 3+ Branch Support', () {
    const ownerUser = AppUser(
      id: 'owner_multibranch',
      name: 'Власник',
      role: UserRole.owner,
      organizationId: 'cityswim',
      branchIds: ['kyiv', 'vienna', 'warsaw'],
    );

    final warsawBranch = Branch(
      id: 'warsaw',
      organizationId: 'cityswim',
      name: 'CitySwim Warsaw',
      country: 'PL',
      city: 'Warsaw',
      currency: 'PLN',
      currencySymbol: 'zł',
      timezone: 'Europe/Warsaw',
      defaultLanguage: 'en',
      paymentProvider: 'stripe',
      createdAt: DateTime(2026, 1, 1),
    );

    tearDown(() {
      CurrencyFormatter.removeBranchCurrency('warsaw');
      BranchTimezoneHelper.removeBranchTimezone('warsaw');
    });

    test('Registering 3rd branch (Warsaw PLN) updates TenancyState, CurrencyFormatter, and OwnerAnalyticsState', () async {
      final now = DateTime.now();
      final container = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(() => _FakeAuthController(ownerUser)),
          adminDashboardProvider.overrideWith((ref) => AdminDashboardState()),
          ownerPaymentsProvider.overrideWithValue([
            PaymentTransaction(
              id: 'pay_pl_1',
              branchId: 'warsaw',
              clientId: 'client_pl_1',
              clientName: 'Jan Kowalski',
              packageId: 'pkg_pl_8',
              packageName: 'Karnet 8 zajęć',
              amount: 9200,
              currency: 'PLN',
              currencySymbol: 'zł',
              paymentGateway: 'stripe',
              status: PaymentStatus.completed,
              transactionId: 'tx_pl_1',
              receiptNumber: 'REC-PL-1',
              paymentMethod: 'card',
              createdAt: now,
            ),
          ]),
          ownerPayoutsProvider.overrideWithValue(const []),
          ownerClassesProvider.overrideWithValue(const []),
          ownerSubscriptionsProvider.overrideWithValue(const []),
        ],
      );
      addTearDown(container.dispose);

      final tenancyNotifier = container.read(tenancyControllerProvider.notifier);
      tenancyNotifier.registerBranch(warsawBranch);
      await tenancyNotifier.switchBranch('all');

      final tenancy = container.read(tenancyControllerProvider);
      expect(tenancy.availableBranches.map((b) => b.id), containsAll(['kyiv', 'vienna', 'warsaw']));
      expect(tenancy.currencySymbol, equals('₴ / € / zł'));
      expect(tenancy.currencyCode, equals('UAH / EUR / PLN'));

      expect(CurrencyFormatter.formatForBranch(250, 'warsaw'), equals('250 zł'));
      expect(
        CurrencyFormatter.formatMulti([
          (amount: 124500, currencyCode: 'UAH', currencySymbol: '₴'),
          (amount: 14850, currencyCode: 'EUR', currencySymbol: '€'),
          (amount: 9200, currencyCode: 'PLN', currencySymbol: 'zł'),
        ]),
        equals('124 500 ₴ • 14 850 € • 9 200 zł'),
      );

      final analytics = container.read(ownerAnalyticsControllerProvider);
      final warsawSummary = analytics.summaryForBranch('warsaw');
      expect(warsawSummary, isNotNull);
      expect(warsawSummary!.totalRevenue, equals(9200.0));
      expect(warsawSummary.formatRevenue(), equals('9 200 zł'));

      BranchInvitationService.registerBranch(warsawBranch);
      final integrityCheck = BranchDataIntegrityValidator.validateAttendanceDeduction(
        subscription: const Subscription(
          id: 'sub_kyiv',
          userId: 'u1',
          totalClasses: 8,
          remainingClasses: 4,
          isActive: true,
          branchId: 'kyiv',
        ),
        groupClass: GroupClass(
          id: 'cls_warsaw',
          title: 'Grupa Warszawa',
          category: 'Групове',
          startTime: now.toUtc(),
          endTime: now.add(const Duration(hours: 1)).toUtc(),
          coachId: 'c_pl',
          coachName: 'Marek',
          maxCapacity: 8,
          branchId: 'warsaw',
          timezone: 'Europe/Warsaw',
        ),
      );
      expect(integrityCheck.isValid, isFalse);
      expect(integrityCheck.errorMessage, contains('CitySwim Warsaw'));
    });

    test('BranchTimezoneHelper supports UK, US, UAE, CET, and EET timezones accurately', () {
      final summerUtc = DateTime.utc(2026, 7, 15, 12, 0);
      final winterUtc = DateTime.utc(2026, 1, 15, 12, 0);

      // London: UTC+1 in summer (BST), UTC+0 in winter (GMT)
      expect(BranchTimezoneHelper.toBranchLocalTime(summerUtc, 'Europe/London').hour, equals(13));
      expect(BranchTimezoneHelper.toBranchLocalTime(winterUtc, 'Europe/London').hour, equals(12));

      // Warsaw: UTC+2 in summer (CEST), UTC+1 in winter (CET)
      expect(BranchTimezoneHelper.toBranchLocalTime(summerUtc, 'Europe/Warsaw').hour, equals(14));
      expect(BranchTimezoneHelper.toBranchLocalTime(winterUtc, 'Europe/Warsaw').hour, equals(13));

      // Dubai: UTC+4 year-round (no DST)
      expect(BranchTimezoneHelper.toBranchLocalTime(summerUtc, 'Asia/Dubai').hour, equals(16));
      expect(BranchTimezoneHelper.toBranchLocalTime(winterUtc, 'Asia/Dubai').hour, equals(16));

      // New York: UTC-4 in summer (EDT), UTC-5 in winter (EST)
      expect(BranchTimezoneHelper.toBranchLocalTime(summerUtc, 'America/New_York').hour, equals(8));
      expect(BranchTimezoneHelper.toBranchLocalTime(winterUtc, 'America/New_York').hour, equals(7));

      // Los Angeles: UTC-7 in summer (PDT), UTC-8 in winter (PST)
      expect(BranchTimezoneHelper.toBranchLocalTime(summerUtc, 'America/Los_Angeles').hour, equals(5));
      expect(BranchTimezoneHelper.toBranchLocalTime(winterUtc, 'America/Los_Angeles').hour, equals(4));
    });
  });

  group('Stage 3.3: Unified GroupClassDateCodec (Canonical UTC ISO-8601)', () {
    test('Parses Timestamp, UTC ISO String, offset ISO String, and naive local String into canonical UTC ISO-8601', () {
      // 1. Canonical UTC ISO string
      final fromUtcIso = GroupClassDateCodec.parseUtc(
        '2026-07-15T07:00:00.000Z',
        branchOrTimezone: 'kyiv',
      ).toIso8601String();
      expect(fromUtcIso, equals('2026-07-15T07:00:00.000Z'));

      // 2. Naive local ISO string in Kyiv summer (UTC+3): 10:00 local -> 07:00Z
      final fromKyivNaive = GroupClassDateCodec.parseUtc(
        '2026-07-15T10:00:00.000',
        branchOrTimezone: 'kyiv',
      ).toIso8601String();
      expect(fromKyivNaive, equals('2026-07-15T07:00:00.000Z'));

      // 3. Naive local ISO string in Vienna summer (UTC+2): 10:00 local -> 08:00Z
      final fromViennaNaive = GroupClassDateCodec.parseUtc(
        '2026-07-15T10:00:00.000',
        branchOrTimezone: 'vienna',
      ).toIso8601String();
      expect(fromViennaNaive, equals('2026-07-15T08:00:00.000Z'));

      // 4. Firestore Timestamp
      final ts = Timestamp.fromDate(DateTime.utc(2026, 7, 15, 7, 0));
      expect(
        GroupClassDateCodec.parseUtc(ts, branchOrTimezone: 'kyiv').toIso8601String(),
        equals('2026-07-15T07:00:00.000Z'),
      );

      // 5. GroupClass.fromJson normalizes legacy naive timestamps while preserving exact branch wall-clock time
      final kyivClass = GroupClass.fromJson({
        'id': 'cls_kyiv_1',
        'title': 'Ранкове плавання',
        'category': 'Групове',
        'startTime': '2026-07-15T10:00:00.000',
        'endTime': '2026-07-15T11:00:00.000',
        'coachId': 'c1',
        'coachName': 'Олена',
        'lane': 'Доріжка 1',
        'maxCapacity': 8,
        'branchId': 'kyiv',
        'timezone': 'Europe/Kyiv',
      });
      expect(kyivClass.startTime.isUtc, isTrue);
      expect(kyivClass.startTime.hour, equals(7));
      expect(kyivClass.formatBranchTime(), equals('10:00'));
      expect(kyivClass.formatBranchTimeRange(), equals('10:00 - 11:00'));
    });
  });

  group('Stage 3.4 & 3.5: Avatars, Storage Rules, Indexes & 4-Locale Parity', () {
    test('AvatarPicker.resolveImageProvider supports Storage HTTPS, legacy Base64, and ignores ui-avatars', () {
      const storageUrl =
          'https://firebasestorage.googleapis.com/v0/b/city-swim.appspot.com/o/avatars%2Fu1%2Favatar_1.jpg?alt=media';
      final storageProvider = AvatarPicker.resolveImageProvider(storageUrl);
      expect(storageProvider, isA<NetworkImage>());
      expect(AvatarPicker.isCustomAvatarUrl(storageUrl), isTrue);

      final pixelBytes = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
      final dataUrl = 'data:image/png;base64,${base64Encode(pixelBytes)}';
      final base64Provider = AvatarPicker.resolveImageProvider(dataUrl);
      expect(base64Provider, isA<MemoryImage>());
      expect(AvatarPicker.isCustomAvatarUrl(dataUrl), isTrue);

      const fallbackUiAvatar = 'https://ui-avatars.com/api/?name=Test+User';
      expect(AvatarPicker.resolveImageProvider(fallbackUiAvatar), isNull);
      expect(AvatarPicker.isCustomAvatarUrl(fallbackUiAvatar), isFalse);
    });

    test('storage.rules, firebase.json, and firestore.indexes.json are properly configured', () {
      final firebaseJson = jsonDecode(File('firebase.json').readAsStringSync()) as Map<String, dynamic>;
      expect(firebaseJson['storage'], isA<Map<String, dynamic>>());
      expect(firebaseJson['storage']['rules'], equals('storage.rules'));

      final storageRules = File('storage.rules').readAsStringSync();
      expect(storageRules, contains('match /avatars/{userId}/{fileName}'));
      expect(storageRules, contains('5 * 1024 * 1024'));
      expect(storageRules, contains("sign_in_provider != 'anonymous'"));

      final indexesJson = jsonDecode(File('firestore.indexes.json').readAsStringSync()) as Map<String, dynamic>;
      final indexes = (indexesJson['indexes'] as List).cast<Map<String, dynamic>>();
      final hasAdminTasksIndex = indexes.any((idx) {
        if (idx['collectionGroup'] != 'admin_tasks') return false;
        final fields = (idx['fields'] as List).cast<Map<String, dynamic>>();
        return fields.length == 2 &&
            fields[0]['fieldPath'] == 'branchId' &&
            fields[1]['fieldPath'] == 'createdAt';
      });
      expect(hasAdminTasksIndex, isTrue);
    });

    test('All 4 translation files contain tenancy.integrity keys', () {
      const locales = ['uk', 'en', 'de', 'ru'];
      const requiredKeys = [
        'sub_branch_mismatch',
        'client_branch_mismatch',
        'coach_branch_mismatch',
        'location_branch_mismatch',
        'pool_branch_mismatch',
        'booking_sub_branch_mismatch',
        'booking_client_branch_mismatch',
      ];

      for (final locale in locales) {
        final raw = jsonDecode(
          File('assets/translations/$locale.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        final tenancyMap = raw['tenancy'] as Map<String, dynamic>?;
        final integrityMap = tenancyMap?['integrity'] as Map<String, dynamic>?;
        expect(integrityMap, isNotNull, reason: 'Missing tenancy.integrity in $locale.json');
        for (final k in requiredKeys) {
          final val = integrityMap![k]?.toString().trim() ?? '';
          expect(val, isNotEmpty, reason: 'Empty tenancy.integrity.$k in $locale.json');
        }
      }
    });
  });
}
