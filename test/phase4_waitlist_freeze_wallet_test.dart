import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/core/services/screen_brightness_service.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_freeze_requests_section.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/coach/models/qr_check_in_result.dart';
import 'package:swimming_school_app/features/coach/services/offline_qr_checkin_queue.dart';
import 'package:swimming_school_app/features/schedule/controllers/class_waitlist_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/presentation/widgets/class_waitlist_button.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_freeze_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/subscription/presentation/widgets/subscription_freeze_sheet.dart';
import 'package:swimming_school_app/features/subscription/presentation/widgets/wallet_pass_sheet.dart';
import 'package:swimming_school_app/shared/widgets/interactive_3d_card.dart';
import 'package:swimming_school_app/shared/widgets/subscription_flip_card.dart';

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

Widget _wrapWithApp({
  required SharedPreferences prefs,
  required Widget child,
  AppUser? user,
}) {
  return ProviderScope(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      authControllerProvider.overrideWith(() => _FixedUserAuthController(user)),
    ],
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
          builder: (ctx, c) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(
              textScaler: const TextScaler.linear(1.10),
            ),
            child: c!,
          ),
          home: Scaffold(body: child),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('city.swim.school/screen_brightness');

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ScreenBrightnessService.instance.resetForTest();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    ScreenBrightnessService.instance.resetForTest();
  });

  group('1. Subscription Freeze Model, Expiry Math & QR Check-In Guard', () {
    test('parses freeze fields from Timestamp and ISO strings cleanly', () {
      final start = DateTime(2026, 12, 1, 9, 0);
      final until = DateTime(2026, 12, 10, 23, 59);

      final fromTimestamp = Subscription.fromJson({
        'id': 'sub_ts',
        'userId': 'u1',
        'totalClasses': 8,
        'remainingClasses': 6,
        'isActive': true,
        'expiryDate': Timestamp.fromDate(DateTime(2026, 12, 31)),
        'freezeStartDate': Timestamp.fromDate(start),
        'frozenUntil': Timestamp.fromDate(until),
        'freezeReason': 'Застуда',
      });
      expect(fromTimestamp.freezeStartDate, equals(start));
      expect(fromTimestamp.frozenUntil, equals(until));
      expect(fromTimestamp.freezeReason, equals('Застуда'));
      expect(
        fromTimestamp.isCurrentlyFrozen(DateTime(2026, 12, 5, 12, 0)),
        isTrue,
      );
      expect(
        fromTimestamp.isCurrentlyFrozen(DateTime(2026, 12, 12, 12, 0)),
        isFalse,
      );

      final fromIso = Subscription.fromJson({
        'id': 'sub_iso',
        'userId': 'u1',
        'totalClasses': 4,
        'remainingClasses': 4,
        'isActive': true,
        'freezeStartDate': start.toIso8601String(),
        'frozenUntil': until.toIso8601String(),
        'freezeReason': 'Vacation',
      });
      expect(fromIso.frozenUntil, equals(until));
      expect(fromIso.freezeReason, equals('Vacation'));
      expect(fromIso.isCurrentlyFrozen(DateTime(2026, 12, 4)), isTrue);
    });

    test('computeNewExpiry adds approvedDays onto active expiry or now', () {
      final now = DateTime(2026, 12, 6, 10, 0);
      final futureExpiry = DateTime(2026, 12, 20, 23, 59);
      final pastExpiry = DateTime(2026, 11, 30, 23, 59);

      expect(
        SubscriptionFreezeService.computeNewExpiry(futureExpiry, now, 7),
        equals(futureExpiry.add(const Duration(days: 7))),
      );
      expect(
        SubscriptionFreezeService.computeNewExpiry(pastExpiry, now, 7),
        equals(now.add(const Duration(days: 7))),
      );
      expect(
        SubscriptionFreezeService.computeNewExpiry(null, now, 5),
        equals(now.add(const Duration(days: 5))),
      );
    });

    test('processQrCheckIn blocks deduction while subscription is frozen', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day, 14, 0);

      final targetClass = GroupClass(
        id: 'cls_frozen_check',
        title: '8 занять на місяць',
        startTime: todayStart,
        endTime: todayStart.add(const Duration(minutes: 45)),
        coachId: 'coach1',
        coachName: 'Олексій',
        maxCapacity: 8,
        category: 'Групове',
        branchId: 'kyiv',
        timezone: 'Europe/Kyiv',
      );

      final frozenSub = Subscription(
        id: 'sub_frozen_1',
        userId: 'parent_frozen_1',
        totalClasses: 8,
        remainingClasses: 6,
        isActive: true,
        serviceName: '8 занять на місяць',
        ownerName: 'Марія',
        expiryDate: now.add(const Duration(days: 25)),
        freezeStartDate: now.subtract(const Duration(days: 1)),
        frozenUntil: now.add(const Duration(days: 6)),
        freezeReason: 'Відпустка',
      );

      final container = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(
            () => _FixedUserAuthController(null),
          ),
          qrConnectivityProbeProvider.overrideWithValue(() async => false),
          subscriptionControllerProvider.overrideWith(
            () => _CachedSubscriptionController([frozenSub]),
          ),
        ],
      );
      addTearDown(container.dispose);

      final res = await container
          .read(subscriptionControllerProvider.notifier)
          .processQrCheckIn(
            code: 'SWIM_SUB:sub_frozen_1',
            targetClass: targetClass,
          );

      expect(res.status, equals(QrCheckInStatus.expiredOrEmpty));
      expect(res.queuedOffline, isFalse);
      expect(res.remainingClasses, equals(6));
      expect(
        container.read(offlineQrCheckInControllerProvider).pendingCount,
        equals(0),
      );
    });
  });

  group('2. ScreenBrightnessService, FlipCard & WalletPassSheet Auto-Boost', () {
    test(
      'ScreenBrightnessService reference counts tokens cleanly across channel calls',
      () async {
        final calls = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              calls.add(call.method);
              return true;
            });

        final svc = ScreenBrightnessService.instance;
        final t1 = svc.acquireBoost();
        await Future<void>.delayed(Duration.zero);
        expect(svc.isBoosted, isTrue);
        expect(svc.activeTokenCount, equals(1));
        expect(calls, equals(['boostMax']));

        final t2 = svc.acquireBoost();
        await Future<void>.delayed(Duration.zero);
        expect(svc.activeTokenCount, equals(2));
        expect(calls, equals(['boostMax']));

        await svc.releaseBoost(t1);
        expect(svc.isBoosted, isTrue);
        expect(calls, equals(['boostMax']));

        await svc.releaseBoost(t2);
        expect(svc.isBoosted, isFalse);
        expect(calls, equals(['boostMax', 'restore']));
      },
    );

    testWidgets(
      'SubscriptionFlipCard boosts on flip to QR back and restores on flip back to front',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final calls = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              calls.add(call.method);
              return true;
            });

        SharedPreferences.setMockInitialValues({'app_theme_mode': 'darkOcean'});
        final prefs = await SharedPreferences.getInstance();

        final activeSub = Subscription(
          id: 'sub_flip_bright',
          userId: 'parent_1',
          totalClasses: 1,
          remainingClasses: 1,
          isActive: true,
          serviceName: 'Пробне заняття',
          ownerName: 'QA Test4',
          expiryDate: DateTime.now().add(const Duration(days: 14)),
        );

        await tester.pumpWidget(
          _wrapWithApp(
            prefs: prefs,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  height: 230,
                  child: SubscriptionFlipCard(currentSub: activeSub),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(ScreenBrightnessService.instance.isBoosted, isFalse);
        expect(calls, isEmpty);

        // Flip to back -> boosts brightness once QR side is visible
        await tester.tap(find.byType(Interactive3DCard));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        expect(ScreenBrightnessService.instance.isBoosted, isTrue);
        expect(calls, contains('boostMax'));

        // Flip back to front (tap card header corner so we don't hit center QR modal)
        await tester.tapAt(
          tester.getTopLeft(find.byType(Interactive3DCard)) +
              const Offset(24, 24),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(ScreenBrightnessService.instance.isBoosted, isFalse);
        expect(calls.last, equals('restore'));
      },
    );
  });

  group('3. Narrow Viewport (360x780 @ 1.1x) & Full-Scroll UI Checks', () {
    testWidgets(
      'WalletPassSheet renders in dark & light modes, scrolls to bottom, triggers boost & fetcher',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final isDark in [true, false]) {
          final calls = <String>[];
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, (call) async {
                calls.add(call.method);
                return true;
              });

          SharedPreferences.setMockInitialValues({
            'app_theme_mode': isDark ? 'darkOcean' : 'lightAzure',
          });
          final prefs = await SharedPreferences.getInstance();
          bool fetchedWallet = false;

          final sub = Subscription(
            id: 'sub_wallet_1',
            userId: 'parent_w1',
            totalClasses: 8,
            remainingClasses: 7,
            isActive: true,
            serviceName: '8 занять на місяць',
            ownerName: 'Олександр',
            expiryDate: DateTime(2026, 12, 31),
          );

          await tester.pumpWidget(
            _wrapWithApp(
              prefs: prefs,
              child: WalletPassSheet(
                sub: sub,
                qrData: 'SWIM_SUB:sub_wallet_1:parent_w1',
                walletPassFetcher: (_) async {
                  fetchedWallet = true;
                  return {
                    'status': 'unconfigured',
                    'provider': 'google',
                  };
                },
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.byType(BackdropFilter), findsNothing);
          expect(calls, contains('boostMax'));

          // Scroll all the way down and tap the Wallet CTA button
          final walletBtn = find.byType(ElevatedButton);
          await tester.ensureVisible(walletBtn);
          await tester.pumpAndSettle();
          await tester.tap(walletBtn);
          await tester.pumpAndSettle();

          expect(fetchedWallet, isTrue);
          expect(
            find.text('wallet.wallet_quick_pass_fallback'.tr()),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);

          // Unmount current sheet so releaseBoost() restores before next theme pass
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          expect(ScreenBrightnessService.instance.isBoosted, isFalse);
          expect(calls.last, equals('restore'));
        }
      },
    );

    testWidgets(
      'SubscriptionFreezeSheet renders in dark & light modes at 360x780@1.1x, scrolls to bottom and submits',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final isDark in [true, false]) {
          SharedPreferences.setMockInitialValues({
            'app_theme_mode': isDark ? 'darkOcean' : 'lightAzure',
          });
          final prefs = await SharedPreferences.getInstance();
          int? submittedDays;
          String? submittedReason;

          final sub = Subscription(
            id: 'sub_fr_1',
            userId: 'parent_f1',
            totalClasses: 8,
            remainingClasses: 6,
            isActive: true,
            serviceName: '8 занять на місяць',
            ownerName: 'Софія',
            expiryDate: DateTime(2026, 12, 31),
          );

          await tester.pumpWidget(
            _wrapWithApp(
              prefs: prefs,
              child: Builder(
                builder: (ctx) => ElevatedButton(
                  key: const ValueKey('open_freeze_sheet_btn'),
                  onPressed: () {
                    SubscriptionFreezeSheet.show(
                      ctx,
                      sub: sub,
                      userId: 'parent_f1',
                      onSubmitOverride: ({
                        required Subscription sub,
                        required String userId,
                        required int requestedDays,
                        String? reason,
                        String? photoBase64,
                      }) async {
                        submittedDays = requestedDays;
                        submittedReason = reason;
                      },
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('open_freeze_sheet_btn')));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.byType(BackdropFilter), findsNothing);

          // Select 10 days quick chip
          await tester.tap(find.text('freeze.days_value'.tr(namedArgs: {'days': '10'})));
          await tester.pump();

          await tester.enterText(find.byType(TextField), 'Застуда');
          await tester.pump();

          final submitBtn = find.descendant(
            of: find.byType(SubscriptionFreezeSheet),
            matching: find.byType(ElevatedButton),
          );
          await tester.ensureVisible(submitBtn);
          await tester.pumpAndSettle();
          await tester.tap(submitBtn);
          await tester.pumpAndSettle();

          expect(submittedDays, equals(10));
          expect(submittedReason, equals('Застуда'));
          expect(find.byType(SubscriptionFreezeSheet), findsNothing);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'AdminFreezeRequestsSection & ClassWaitlistButton render cleanly without overflow at 360x780@1.1x',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        SharedPreferences.setMockInitialValues({'app_theme_mode': 'lightAzure'});
        final prefs = await SharedPreferences.getInstance();

        final req = const SubscriptionFreezeRequest(
          id: 'fr_req_1',
          subscriptionId: 'sub_1',
          userId: 'parent_1',
          ownerName: 'Максим',
          serviceName: '8 занять на місяць',
          branchId: 'kyiv',
          requestedDays: 7,
          reason: 'Поїздка',
          status: 'pending',
        );

        final fullClass = GroupClass(
          id: 'cls_wait_1',
          title: 'Дитяча група 6-8 років',
          startTime: DateTime(2026, 12, 8, 17, 0),
          endTime: DateTime(2026, 12, 8, 17, 45),
          coachId: 'coach1',
          coachName: 'Олексій',
          maxCapacity: 8,
          enrolledChildIds: const ['c1', 'c2', 'c3', 'c4', 'c5', 'c6', 'c7', 'c8'],
          category: 'Групове',
          branchId: 'kyiv',
        );

        const user = AppUser(
          id: 'parent_1',
          name: 'Ольга',
          role: UserRole.parent,
        );

        await tester.pumpWidget(
          _wrapWithApp(
            prefs: prefs,
            user: user,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AdminFreezeRequestsSection(overrideRequests: [req]),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'waitlist.full_spots_zero'.tr(),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      ClassWaitlistButton(
                        groupClass: fullClass,
                        targetChildId: 'all',
                        user: user,
                        children: const [],
                        overrideEntries: const [],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClassWaitlistButton(
                    groupClass: fullClass,
                    targetChildId: 'parent_1',
                    user: user,
                    children: const [],
                    overrideEntries: const [
                      WaitlistEntry(
                        id: 'cls_wait_1_parent_1',
                        classId: 'cls_wait_1',
                        userId: 'parent_1',
                        participantId: 'parent_1',
                        participantName: 'Ольга',
                        branchId: 'kyiv',
                        classTitle: 'Дитяча група 6-8 років',
                        status: 'waiting',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.text('freeze.admin_section_title'.tr()), findsOneWidget);
        expect(find.text('waitlist.notify_spot_btn'.tr()), findsOneWidget);
        expect(find.text('waitlist.in_waitlist_btn'.tr()), findsOneWidget);

        // Step days up on AdminFreezeRequestsSection (+1 -> 8 days)
        final plusBtn = find.byType(IconButton).last;
        await tester.tap(plusBtn);
        await tester.pump();
        expect(
          find.text('freeze.admin_days_label'.tr(namedArgs: {'days': '8'})),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
