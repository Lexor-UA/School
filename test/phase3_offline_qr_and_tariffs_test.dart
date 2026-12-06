import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/coach/models/qr_check_in_result.dart';
import 'package:swimming_school_app/features/coach/services/offline_qr_checkin_queue.dart';
import 'package:swimming_school_app/features/owner/presentation/widgets/owner_tariffs_sheet.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/subscription/controllers/tariff_catalog_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';

class _DiskJsonAssetLoader extends AssetLoader {
  const _DiskJsonAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

class _FixedUserAuthController extends AuthController {
  final AppUser? fixedUser;
  _FixedUserAuthController(this.fixedUser);

  @override
  AppUser? build() => fixedUser;
}

class _CachedSubscriptionController extends SubscriptionController {
  final List<Subscription> initialSubs;
  _CachedSubscriptionController(this.initialSubs);

  @override
  List<Subscription> build() => initialSubs;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SubscriptionPackageCatalog.clearFirestorePackages();
  });

  tearDown(() {
    SubscriptionPackageCatalog.clearFirestorePackages();
  });

  group('1. Offline QR Check-In Idempotent Queue', () {
    test('buildIdempotencyKey produces checkIn_{subId}_{classId}_{yyyyMMdd}', () {
      final date = DateTime(2026, 12, 6, 14, 30);
      expect(
        PendingQrCheckInEntry.buildIdempotencyKey(
          subId: 'sub_abc',
          classId: 'cls_123',
          date: date,
        ),
        equals('checkIn_sub_abc_cls_123_20261206'),
      );
    });

    test(
      'processQrCheckIn completes in <200ms offline, blocks duplicate scans, persists & flushes without double deduction',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        final nowLocal = DateTime.now();
        final todayStart = DateTime(
          nowLocal.year,
          nowLocal.month,
          nowLocal.day,
          12,
          0,
        );
        final todayEnd = todayStart.add(const Duration(minutes: 45));

        final targetClass = GroupClass(
          id: 'cls_pool_offline_1',
          title: 'Плавання (Дорослі)',
          startTime: todayStart,
          endTime: todayEnd,
          coachId: 'coach2',
          coachName: 'Петро',
          maxCapacity: 8,
          category: 'Групове',
          branchId: 'kyiv',
          timezone: 'Europe/Kyiv',
        );

        final cachedSub = Subscription(
          id: 'sub_offline_1',
          userId: 'parent_1',
          totalClasses: 8,
          remainingClasses: 8,
          isActive: true,
          serviceName: '8 занять на місяць',
          ownerName: 'Олександр',
          branchId: 'kyiv',
          currency: 'UAH',
          currencySymbol: '₴',
          expiryDate: nowLocal.add(const Duration(days: 20)),
        );

        final container = ProviderContainer(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(
              () => _FixedUserAuthController(null),
            ),
            qrConnectivityProbeProvider.overrideWithValue(() async => false),
            subscriptionControllerProvider.overrideWith(
              () => _CachedSubscriptionController([cachedSub]),
            ),
          ],
        );
        addTearDown(container.dispose);

        final sw = Stopwatch()..start();
        final firstRes = await container
            .read(subscriptionControllerProvider.notifier)
            .processQrCheckIn(
              code: 'SWIM_SUB:sub_offline_1',
              targetClass: targetClass,
              scanningCoachBranchId: 'kyiv',
            );
        sw.stop();

        final expectedDateKey = DateFormat('yyyyMMdd').format(
          targetClass.branchStartTime,
        );
        expect(sw.elapsedMilliseconds, lessThan(200));
        expect(firstRes.status, equals(QrCheckInStatus.success));
        expect(firstRes.queuedOffline, isTrue);
        expect(
          firstRes.idempotencyKey,
          equals('checkIn_sub_offline_1_cls_pool_offline_1_$expectedDateKey'),
        );
        expect(firstRes.remainingClasses, equals(7));
        expect(
          container.read(subscriptionControllerProvider).first.remainingClasses,
          equals(7),
        );
        expect(
          container.read(offlineQrCheckInControllerProvider).pendingCount,
          equals(1),
        );

        // Second scan of the SAME pass while still offline must block double deduction!
        final secondRes = await container
            .read(subscriptionControllerProvider.notifier)
            .processQrCheckIn(
              code: 'SWIM_SUB:sub_offline_1',
              targetClass: targetClass,
              scanningCoachBranchId: 'kyiv',
            );

        expect(secondRes.status, equals(QrCheckInStatus.alreadyAttended));
        expect(
          container.read(subscriptionControllerProvider).first.remainingClasses,
          equals(7),
        );
        expect(
          container.read(offlineQrCheckInControllerProvider).pendingCount,
          equals(1),
        );

        // Reload queue from SharedPreferences in a fresh container to verify persistence
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final container2 = ProviderContainer(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            qrConnectivityProbeProvider.overrideWithValue(() async => true),
          ],
        );
        addTearDown(container2.dispose);

        expect(
          container2.read(offlineQrCheckInControllerProvider).pendingCount,
          equals(1),
        );

        final flushedKeys = <String>[];
        final synced = await container2
            .read(offlineQrCheckInControllerProvider.notifier)
            .flushPendingCheckIns(
              customExecutor: (entry) async {
                flushedKeys.add(entry.idempotencyKey);
                return true;
              },
            );

        expect(synced, equals(1));
        expect(
          flushedKeys,
          equals(['checkIn_sub_offline_1_cls_pool_offline_1_$expectedDateKey']),
        );
        expect(
          container2.read(offlineQrCheckInControllerProvider).pendingCount,
          equals(0),
        );
      },
    );
  });

  group('2. Dynamic Tariff Catalog & OwnerTariffsSheet UI', () {
    test('SubscriptionPackageCatalog merges overrides, hides inactive packages, and resets cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      // Default catalog before overrides
      final defaultMonth8 = SubscriptionPackageCatalog.getById('kyiv_month_8');
      expect(defaultMonth8, isNotNull);
      expect(defaultMonth8!.price, equals(3000));

      // Save price override & hide trial
      final ctrl = container.read(tariffCatalogControllerProvider.notifier);
      await ctrl.savePackage(defaultMonth8.copyWith(price: 3350));

      final trial = SubscriptionPackageCatalog.getById('kyiv_trial')!;
      await ctrl.savePackage(trial.copyWith(isActive: false));

      final kyivClientPkgs = SubscriptionPackageCatalog.forBranch('kyiv');
      expect(
        kyivClientPkgs.firstWhere((p) => p.id == 'kyiv_month_8').price,
        equals(3350),
      );
      expect(kyivClientPkgs.any((p) => p.id == 'kyiv_trial'), isFalse);

      // Owner view still sees hidden package
      final ownerAll = SubscriptionPackageCatalog.getAllPackagesForOwner('kyiv');
      expect(
        ownerAll.firstWhere((p) => p.id == 'kyiv_trial').isActive,
        isFalse,
      );

      // Reset to built-in default
      await ctrl.resetOrDeletePackage('kyiv_month_8', 'kyiv');
      await ctrl.resetOrDeletePackage('kyiv_trial', 'kyiv');

      expect(
        SubscriptionPackageCatalog.getById('kyiv_month_8')!.price,
        equals(3000),
      );
      expect(
        SubscriptionPackageCatalog.forBranch('kyiv').any((p) => p.id == 'kyiv_trial'),
        isTrue,
      );
    });

    testWidgets(
      'OwnerTariffsSheet renders in Dark & Light modes at 360x780 (1.1x), scrolls to bottom, edits and saves price with 0 overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final preset in [AppThemeMode.darkOcean, AppThemeMode.lightAzure]) {
          SharedPreferences.setMockInitialValues({
            'selected_app_theme_mode': preset.name,
          });
          final prefs = await SharedPreferences.getInstance();
          SubscriptionPackageCatalog.clearFirestorePackages();

          await tester.pumpWidget(
            ProviderScope(
              overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
              child: EasyLocalization(
                supportedLocales: const [
                  Locale('uk'),
                  Locale('en'),
                  Locale('de'),
                  Locale('ru'),
                ],
                path: 'assets/translations',
                fallbackLocale: const Locale('uk'),
                startLocale: const Locale('uk'),
                assetLoader: const _DiskJsonAssetLoader(),
                child: Builder(
                  builder: (context) => MaterialApp(
                    locale: context.locale,
                    localizationsDelegates: context.localizationDelegates,
                    supportedLocales: context.supportedLocales,
                    home: MediaQuery(
                      data: const MediaQueryData(
                        size: Size(360, 780),
                        textScaler: TextScaler.linear(1.10),
                      ),
                      child: const Scaffold(
                        body: OwnerTariffsSheet(initialBranchId: 'kyiv'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(tester.takeException(), isNull);
          expect(find.byType(BackdropFilter), findsNothing);

          // Scroll tariffs list all the way down to the last Kyiv item
          final scrollable = find.descendant(
            of: find.byKey(const ValueKey('owner_tariffs_list')),
            matching: find.byType(Scrollable),
          );
          final splitFinder = find.textContaining('Разове спліт-тренування');
          await tester.scrollUntilVisible(
            splitFinder,
            350,
            scrollable: scrollable,
          );
          await tester.pump();
          expect(tester.takeException(), isNull);

          // In light mode test opening editor modal, scrolling to bottom Save button, and saving
          if (preset == AppThemeMode.lightAzure) {
            await tester.tap(splitFinder.first);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            // Change price from 900 -> 950
            final priceField = find.byType(TextFormField).at(1);
            await tester.enterText(priceField, '950');
            await tester.pump();

            // Scroll editor sheet to the very bottom and tap Save
            final saveBtn = find.text('Зберегти тариф');
            await tester.ensureVisible(saveBtn);
            await tester.tap(saveBtn);
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expect(
              SubscriptionPackageCatalog.getById('kyiv_split_single')?.price,
              equals(950),
            );
          }
        }
      },
    );
  });

  group('3. Cloud Functions Dynamic Pricing & Firestore Rules Invariants', () {
    test('computeVerifiedKyivOrderPricing honors dynamicPackage override, new package, and rejects inactive', () {
      const script = r'''
const Module = require('module');
const origLoad = Module._load;
Module._load = function(request, parent, isMain) {
  if (request === 'firebase-admin/app') return { initializeApp: () => ({}) };
  if (request === 'firebase-admin/auth') return { getAuth: () => ({}) };
  if (request === 'firebase-admin/firestore') {
    return { getFirestore: () => ({}), FieldValue: {}, Timestamp: {} };
  }
  if (request === 'firebase-admin/messaging') return { getMessaging: () => ({}) };
  if (request === 'firebase-functions/v2/firestore') {
    return {
      onDocumentCreated: (_opts, fn) => fn,
      onDocumentUpdated: (_opts, fn) => fn,
      onDocumentWritten: (_opts, fn) => fn,
    };
  }
  if (request === 'firebase-functions/v2/https') {
    return { onRequest: (_opts, fn) => fn, HttpsError: Error };
  }
  if (request === 'firebase-functions/params') {
    return { defineSecret: () => ({ value: () => '' }) };
  }
  if (!request.startsWith('.') && request !== 'crypto' && request !== 'assert') {
    throw new Error('Unmocked external dependency in CI: ' + request);
  }
  return origLoad.apply(this, arguments);
};

const idx = require('./functions/index.js');
const h = idx.__testHelpers;
const overrideRes = h.computeVerifiedKyivOrderPricing({
  packageId: 'kyiv_month_8',
  dynamicPackage: { id: 'kyiv_month_8', branchId: 'kyiv', name: '8 занять (Оновлено)', price: 3200, classes: 8, validityDays: 30, isActive: true },
});
const customRes = h.computeVerifiedKyivOrderPricing({
  packageId: 'kyiv_vip_99',
  dynamicPackage: { id: 'kyiv_vip_99', branchId: 'kyiv', name: 'VIP Custom', price: 5500, classes: 16, validityDays: 45, isActive: true },
});
let inactiveBlocked = false;
try {
  h.computeVerifiedKyivOrderPricing({
    packageId: 'kyiv_month_8',
    dynamicPackage: { id: 'kyiv_month_8', branchId: 'kyiv', name: '8 занять', price: 3000, classes: 8, validityDays: 30, isActive: false },
  });
} catch (_) {
  inactiveBlocked = true;
}
const fallbackRes = h.computeVerifiedKyivOrderPricing({ packageId: 'kyiv_month_4' });
console.log(JSON.stringify({
  overrideAmount: overrideRes.amount,
  customAmount: customRes.amount,
  inactiveBlocked,
  fallbackAmount: fallbackRes.amount,
}));
''';
      final result = Process.runSync('node', ['-e', script]);
      expect(
        result.exitCode,
        equals(0),
        reason: 'Node failed: ${result.stderr}',
      );
      final parsed =
          jsonDecode((result.stdout as String).trim()) as Map<String, dynamic>;
      expect(parsed['overrideAmount'], equals(3200));
      expect(parsed['customAmount'], equals(5500));
      expect(parsed['inactiveBlocked'], isTrue);
      expect(parsed['fallbackAmount'], equals(1600));
    });

    test('firestore.rules defines /subscription_packages/{packageId} with owner/superAdmin write validation', () {
      final rules = File('firestore.rules').readAsStringSync();
      expect(rules.contains('match /subscription_packages/{packageId}'), isTrue);
      expect(rules.contains('isValidSubscriptionPackage()'), isTrue);
      expect(rules.contains('isSuperAdmin() || isOwner()'), isTrue);
      expect(rules.contains('request.resource.data.price >= 0'), isTrue);
      expect(rules.contains('request.resource.data.classes >= 1'), isTrue);
    });
  });
}
