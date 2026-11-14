import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/owner/controllers/owner_analytics_controller.dart';
import 'package:swimming_school_app/features/owner/services/owner_payroll_calculator.dart';
import 'package:swimming_school_app/features/payment/models/branch_payment_config.dart';
import 'package:swimming_school_app/features/payment/models/payment_transaction.dart';
import 'package:swimming_school_app/features/payment/services/branch_payment_service.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_invitation_service.dart';

class _TestAuthController extends AuthController {
  final AppUser? _user;
  _TestAuthController(this._user);

  @override
  AppUser? build() => _user;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final warsawBranch = Branch(
    id: 'warsaw',
    organizationId: 'cityswim',
    name: 'CitySwim Warsaw',
    city: 'Warsaw',
    country: 'PL',
    timezone: 'Europe/Warsaw',
    currency: 'PLN',
    currencySymbol: 'zł',
    paymentProvider: 'bank_transfer',
    defaultLanguage: 'en',
    createdAt: DateTime(2026, 1, 1),
  );

  tearDown(() {
    BranchPaymentConfig.removeBranchConfig('warsaw');
    BranchPaymentConfig.removeBranchConfig('prague');
    AuthGatewayClient.debugTransportOverride = null;
  });

  group('Phase C.1 & C.2: Dynamic 3+ Branch SaaS Tenancy & Payment Routing', () {
    test(
      'Creating a 3rd branch (Warsaw PLN zł) persists in SharedPreferences and survives cold restart without resetting to kyiv',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        const ownerUser = AppUser(
          id: 'owner',
          name: 'Owner',
          role: UserRole.owner,
          branchId: 'kyiv',
          branchIds: ['kyiv', 'vienna'],
          organizationId: 'cityswim',
        );

        final container1 = ProviderContainer(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(() => _TestAuthController(ownerUser)),
          ],
        );
        addTearDown(container1.dispose);

        await container1.read(tenancyControllerProvider.notifier).createBranch(warsawBranch);
        await container1.read(tenancyControllerProvider.notifier).switchBranch('warsaw');

        final state1 = container1.read(tenancyControllerProvider);
        expect(state1.activeBranchId, equals('warsaw'));
        expect(state1.activeBranch?.currencySymbol, equals('zł'));
        expect(prefs.getString('selected_branch_id'), equals('warsaw'));
        expect(prefs.getString('cached_custom_branches_v1'), isNotNull);

        // Verify BranchPaymentConfig & SubscriptionPackageCatalog registered dynamically
        final warsawPayConfig = BranchPaymentConfig.forBranch('warsaw');
        expect(warsawPayConfig.branchId, equals('warsaw'));
        expect(warsawPayConfig.provider, equals('bank_transfer'));
        expect(warsawPayConfig.currency, equals('PLN'));
        expect(warsawPayConfig.currencySymbol, equals('zł'));
        expect(warsawPayConfig.legalEntityDetails['taxIdLabel'], equals('NIP'));

        final warsawPackages = SubscriptionPackageCatalog.forBranch('warsaw');
        expect(warsawPackages, isNotEmpty);
        expect(warsawPackages.first.currency, equals('PLN'));
        expect(warsawPackages.first.currencySymbol, equals('zł'));

        // Simulate cold start in a brand-new container sharing only persisted SharedPreferences
        BranchPaymentConfig.removeBranchConfig('warsaw');
        final container2 = ProviderContainer(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(() => _TestAuthController(ownerUser)),
          ],
        );
        addTearDown(container2.dispose);

        final coldState = container2.read(tenancyControllerProvider);
        expect(coldState.activeBranchId, equals('warsaw'));
        expect(coldState.isAllLocations, isFalse);
        expect(coldState.availableBranches.any((b) => b.id == 'warsaw'), isTrue);
        expect(BranchPaymentConfig.forBranch('warsaw').currencySymbol, equals('zł'));
      },
    );

    test(
      'Single-branch admin of a 3rd branch (Warsaw) is strictly locked to warsaw even on fresh cold start before /branches stream arrives',
      () async {
        SharedPreferences.setMockInitialValues({
          'userRole': 'admin',
          'userBranchId': 'warsaw',
        });
        final prefs = await SharedPreferences.getInstance();

        const warsawAdmin = AppUser(
          id: 'admin_warsaw_1',
          name: 'Admin Warsaw',
          role: UserRole.admin,
          branchId: 'warsaw',
          branchIds: ['warsaw'],
          organizationId: 'cityswim',
        );

        final container = ProviderContainer(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(() => _TestAuthController(warsawAdmin)),
          ],
        );
        addTearDown(container.dispose);

        final tenancyState = container.read(tenancyControllerProvider);
        expect(tenancyState.activeBranchId, equals('warsaw'));
        expect(tenancyState.isAllLocations, isFalse);

        // Attempting to switch to Kyiv or All Locations must be rejected for single-branch admin
        await container.read(tenancyControllerProvider.notifier).switchBranch('kyiv');
        expect(container.read(tenancyControllerProvider).activeBranchId, equals('warsaw'));

        await container.read(tenancyControllerProvider.notifier).switchBranch('all');
        expect(container.read(tenancyControllerProvider).isAllLocations, isFalse);
        expect(container.read(tenancyControllerProvider).activeBranchId, equals('warsaw'));
      },
    );

    test(
      'PaymentReceipt and BranchPaymentService generate clean PLN zł receipts for 3rd branch without ArgumentError',
      () async {
        BranchInvitationService.registerBranch(warsawBranch);
        BranchPaymentConfig.registerBranchConfig(
          branchId: 'warsaw',
          organizationId: 'cityswim',
          branchName: 'CitySwim Warsaw',
          city: 'Warsaw',
          country: 'PL',
          currency: 'PLN',
          currencySymbol: 'zł',
          provider: 'bank_transfer',
          legalEntityDetails: const {
            'companyName': 'CitySwim Polska Sp. z o.o.',
            'branchName': 'CitySwim Warsaw',
            'taxIdLabel': 'NIP',
            'taxId': '5250001122',
            'address': 'ul. Marszalkowska 10, Warszawa',
            'iban': 'PL61109010140000071219812874',
            'country': 'PL',
          },
        );
        SubscriptionPackageCatalog.getPackagesForBranch('warsaw', 'PLN', 'zł');

        final warsawPkg = SubscriptionPackageCatalog.forBranch('warsaw').first;
        final service = BranchPaymentService();

        final receipt = await service.processMockPayment(
          branchId: 'warsaw',
          clientId: 'client_marek',
          clientName: 'Marek Kowalski',
          package: warsawPkg,
          paymentMethod: 'bank_transfer',
          latency: Duration.zero,
        );

        expect(receipt.branchId, equals('warsaw'));
        expect(receipt.branchName, equals('CitySwim Warsaw'));
        expect(receipt.currency, equals('PLN'));
        expect(receipt.currencySymbol, equals('zł'));
        expect(receipt.transactionId, startsWith('TX-WARSAW-'));
        expect(receipt.receiptNumber, startsWith('REC-CS-PL-'));
        expect(receipt.legalDetails['iban'], equals('PL61109010140000071219812874'));

        // Unregistered unknown branch still falls back safely to Kyiv
        expect(BranchPaymentConfig.forBranch('unknown_branch').provider, equals('liqpay'));
      },
    );
  });

  group('Phase C.2 & C.3: Multi-Currency Payroll Fund & 3+ Branch Analytics', () {
    test(
      'OwnerPayrollCalculator isolates UAH (₴), EUR (€), and PLN (zł) funds without leaking PLN into totalPayoutFundUah',
      () {
        final targetMonth = DateTime(2026, 11, 1);
        final classTime = DateTime.utc(2026, 11, 10, 15, 0);

        final staffDocs = [
          const StaffRawDoc(
            id: 'admin_kyiv',
            data: {
              'name': 'Адмін Київ',
              'role': 'admin',
              'branchId': 'kyiv',
              'currency': '₴',
              'adminSalary': 20000,
            },
          ),
          const StaffRawDoc(
            id: 'admin_vienna',
            data: {
              'name': 'Admin Vienna',
              'role': 'admin',
              'branchId': 'vienna',
              'currency': '€',
              'adminSalary': 1900,
            },
          ),
          const StaffRawDoc(
            id: 'admin_warsaw',
            data: {
              'name': 'Admin Warsaw',
              'role': 'admin',
              'branchId': 'warsaw',
              'currency': 'zł',
              'adminSalary': 6500,
            },
          ),
          const StaffRawDoc(
            id: 'coach_warsaw_1',
            data: {
              'name': 'Jan Nowak',
              'role': 'coach',
              'branchId': 'warsaw',
              'currency': 'zł',
              'rateGroup': 100,
              'rateIndividual': 140,
              'rateSplit': 170,
            },
          ),
        ];

        final classes = [
          GroupClass(
            id: 'cls_w1',
            title: 'Group Kids',
            coachId: 'coach_warsaw_1',
            coachName: 'Jan Nowak',
            startTime: classTime,
            endTime: classTime.add(const Duration(hours: 1)),
            maxCapacity: 8,
            enrolledChildIds: const ['c1', 'c2'],
            attendedChildIds: const ['c1', 'c2'],
            lane: '1',
            category: 'Групові',
            branchId: 'warsaw',
            timezone: 'Europe/Warsaw',
          ),
          GroupClass(
            id: 'cls_w2',
            title: 'Individual Pro',
            coachId: 'coach_warsaw_1',
            coachName: 'Jan Nowak',
            startTime: classTime.add(const Duration(hours: 2)),
            endTime: classTime.add(const Duration(hours: 3)),
            maxCapacity: 1,
            enrolledChildIds: const ['c3'],
            attendedChildIds: const ['c3'],
            lane: '2',
            category: 'Індивідуальне',
            branchId: 'warsaw',
            timezone: 'Europe/Warsaw',
          ),
        ];

        final payouts = [
          const PayoutRecordRawDoc(
            id: 'pay_w_admin',
            data: {
              'staffId': 'admin_warsaw',
              'staffName': 'Admin Warsaw',
              'branchId': 'warsaw',
              'currency': 'zł',
              'amount': 6500,
              'period': 'Листопад 2026',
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
          branchCurrencies: const {'kyiv': '₴', 'vienna': '€', 'warsaw': 'zł'},
        );

        // Warsaw coach earned 100 + 140 = 240 zł; Warsaw total = 6500 + 240 = 6740 zł
        expect(summary.totalsByCurrency['₴'], equals(20000));
        expect(summary.totalsByCurrency['€'], equals(1900));
        expect(summary.totalsByCurrency['zł'], equals(6740));

        // Legacy UAH & EUR fields MUST NOT contain PLN zł!
        expect(summary.totalPayoutFundUah, equals(20000));
        expect(summary.totalPayoutFundEur, equals(1900));

        // Remaining after paying Admin Warsaw (6500 zł): 240 zł left
        expect(summary.remainingByCurrency['₴'], equals(20000));
        expect(summary.remainingByCurrency['€'], equals(1900));
        expect(summary.remainingByCurrency['zł'], equals(240));
        expect(summary.remainingFundUah, equals(20000));
        expect(summary.remainingFundEur, equals(1900));
        expect(summary.unpaidCount, equals(3));

        final multiFormatted = OwnerPayrollCalculator.formatMultiCurrencyMap(
          summary.totalsByCurrency,
          preferredCurrencies: const ['₴', '€', 'zł'],
        );
        expect(multiFormatted, equals('20 000 ₴ • € 1 900 • 6 740 zł'));
      },
    );

    test(
      'OwnerAnalyticsNotifier builds isolated financial summary for 3rd branch (Warsaw PLN zł) with fallback coach count',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.now();

        const ownerUser = AppUser(
          id: 'owner',
          name: 'Owner',
          role: UserRole.owner,
          branchId: 'kyiv',
          branchIds: ['kyiv', 'vienna', 'warsaw'],
          organizationId: 'cityswim',
        );

        final container = ProviderContainer(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(() => _TestAuthController(ownerUser)),
            adminDashboardProvider.overrideWith((ref) => AdminDashboardState()),
            ownerClassesProvider.overrideWithValue(const []),
            ownerSubscriptionsProvider.overrideWithValue(const []),
            ownerPaymentsProvider.overrideWithValue([
              PaymentTransaction(
                id: 'tx_w1',
                branchId: 'warsaw',
                clientId: 'u_w1',
                clientName: 'Anna Kowalska',
                packageId: 'warsaw_month_8',
                packageName: '8 classes',
                amount: 600,
                currency: 'PLN',
                currencySymbol: 'zł',
                paymentGateway: 'bank_transfer',
                transactionId: 'TX-WARSAW-1',
                receiptNumber: 'REC-CS-PL-1',
                createdAt: now,
              ),
            ]),
            ownerPayoutsProvider.overrideWithValue([
              PayoutRecord(
                id: 'po_w1',
                staffId: 'coach_w1',
                staffName: 'Jan Nowak',
                branchId: 'warsaw',
                currency: 'zł',
                amount: 240,
                period: 'Current',
                periodKey: '${now.year}-${now.month.toString().padLeft(2, '0')}',
                createdAt: now,
              ),
            ]),
            ownerStaffProvider.overrideWithValue(const [
              StaffRawDoc(
                id: 'coach_w1',
                data: {'name': 'Jan Nowak', 'role': 'coach', 'branchId': 'warsaw'},
              ),
            ]),
          ],
        );
        addTearDown(container.dispose);

        await container.read(tenancyControllerProvider.notifier).createBranch(warsawBranch);
        await container.read(tenancyControllerProvider.notifier).switchBranch('warsaw');

        final analytics = container.read(ownerAnalyticsControllerProvider);
        final warsawSummary = analytics.summaryForBranch('warsaw');
        expect(warsawSummary, isNotNull);
        expect(warsawSummary!.currencySymbol, equals('zł'));
        expect(warsawSummary.currencyCode, equals('PLN'));
        expect(warsawSummary.totalRevenue, equals(600.0));
        expect(warsawSummary.expenses, equals(240.0));
        expect(warsawSummary.netProfit, equals(360.0));
        expect(warsawSummary.coachCount, equals(1));
        expect(analytics.currentBranchSummary.branchId, equals('warsaw'));
      },
    );
  });

  group('Phase C.4: Atomic Server-Side clientN LoginId Allocation', () {
    test('AuthGatewayClient.allocateClientLoginId returns normalized sequential loginId', () async {
      Map<String, dynamic>? capturedPayload;
      bool? capturedRequireAuth;
      AuthGatewayClient.debugTransportOverride = (payload, {bool requireAuth = false}) async {
        capturedPayload = payload;
        capturedRequireAuth = requireAuth;
        return {'ok': true, 'loginId': 'CLIENT58'};
      };

      final allocated = await AuthGatewayClient.allocateClientLoginId();
      expect(allocated, equals('client58'));
      expect(capturedPayload?['action'], equals('allocateClientLoginId'));
      expect(capturedRequireAuth, isTrue);
    });

    test(
      'Backend auth_gateway.js allocateNextClientLoginId bootstraps once, increments atomically, and skips collisions',
      () async {
        const nodeScript = r'''
const assert = require('assert');
const Module = require('module');
const origLoad = Module._load;
Module._load = function(request, parent, isMain) {
  if (request === 'firebase-functions/v2/https') {
    return { onRequest: (_opts, fn) => fn, HttpsError: Error };
  }
  if (request === 'firebase-admin/auth') {
    return { getAuth: () => ({}) };
  }
  if (request === 'firebase-admin/firestore') {
    return {
      getFirestore: () => ({}),
      FieldValue: {
        serverTimestamp: () => 'SERVER_TIMESTAMP',
        increment: (n) => n,
        arrayUnion: (...args) => args,
        arrayRemove: (...args) => args,
      },
      Timestamp: { now: () => ({ toMillis: () => Date.now() }) },
    };
  }
  if (!request.startsWith('.') && request !== 'crypto' && request !== 'assert') {
    throw new Error('Unmocked external dependency in CI: ' + request);
  }
  return origLoad.apply(this, arguments);
};
const { authTestHelpers } = require('./functions/auth_gateway.js');

assert.strictEqual(
  authTestHelpers.extractMaxClientLoginNumber(['client1', 'client42', 'coach_ivan', 'client7', 'clientabc']),
  42
);

// Build in-memory transactional Firestore mock
const counterStore = {};
const existingLogins = new Set(['client1', 'client42']);
let usersFullScanCount = 0;

const fakeDb = {
  collection(name) {
    if (name === 'system_counters') {
      return {
        doc(id) {
          return {
            _col: name,
            _id: id,
            async get() {
              const val = counterStore[id];
              return { exists: !!val, data: () => val };
            },
          };
        },
      };
    }
    if (name === 'users') {
      return {
        select() {
          return {
            async get() {
              usersFullScanCount++;
              return {
                docs: Array.from(existingLogins).map((l) => ({ data: () => ({ loginId: l }) })),
              };
            },
          };
        },
        where(field, op, value) {
          return {
            limit() {
              return { _queryLogin: value };
            },
          };
        },
      };
    }
    throw new Error('Unexpected collection: ' + name);
  },
  async runTransaction(fn) {
    const tx = {
      async get(refOrQuery) {
        if (refOrQuery._queryLogin) {
          const taken = existingLogins.has(refOrQuery._queryLogin);
          return { empty: !taken };
        }
        const val = counterStore[refOrQuery._id];
        return { exists: !!val, data: () => val };
      },
      set(ref, data) {
        counterStore[ref._id] = { ...(counterStore[ref._id] || {}), ...data };
      },
    };
    return fn(tx);
  },
};

(async () => {
  // 1st allocation: bootstraps from max=42 -> allocates client43
  const first = await authTestHelpers.allocateNextClientLoginId(fakeDb);
  existingLogins.add(first);
  assert.strictEqual(first, 'client43');
  assert.strictEqual(usersFullScanCount, 1);

  // Simulate a manual/legacy loginId 'client44' already taken in users collection
  existingLogins.add('client44');

  // 2nd allocation: client44 is ALREADY in existingLogins -> must skip collision and allocate client45 WITHOUT scanning users!
  const second = await authTestHelpers.allocateNextClientLoginId(fakeDb);
  existingLogins.add(second);
  assert.strictEqual(second, 'client45');
  assert.strictEqual(usersFullScanCount, 1);

  // 3rd allocation: allocates client46 WITHOUT scanning users!
  const third = await authTestHelpers.allocateNextClientLoginId(fakeDb);
  assert.strictEqual(third, 'client46');
  assert.strictEqual(usersFullScanCount, 1);

  console.log('ALLOCATE_LOGIN_ID_OK');
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
''';

        final result = await Process.run(
          'node',
          ['-e', nodeScript],
          workingDirectory: Directory.current.path,
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );

        expect(result.exitCode, equals(0), reason: 'stderr: ${result.stderr}');
        expect(result.stdout.toString(), contains('ALLOCATE_LOGIN_ID_OK'));
      },
    );
  });
}
