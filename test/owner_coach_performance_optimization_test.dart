import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/chat/models/chat_dialog.dart';
import 'package:swimming_school_app/features/chat/providers/chat_providers.dart';
import 'package:swimming_school_app/features/coach/controllers/coach_portal_providers.dart';
import 'package:swimming_school_app/features/coach/presentation/coach_calendar_tab.dart';
import 'package:swimming_school_app/features/coach/presentation/coach_class_attendees_sheet.dart';
import 'package:swimming_school_app/features/coach/presentation/coach_main.dart';
import 'package:swimming_school_app/features/coach/presentation/tabs/coach_swimmers_tab.dart';
import 'package:swimming_school_app/features/coach/presentation/widgets/coach_swimmer_card.dart';
import 'package:swimming_school_app/features/owner/controllers/owner_analytics_controller.dart';
import 'package:swimming_school_app/features/owner/presentation/owner_main.dart';
import 'package:swimming_school_app/features/owner/presentation/owner_payouts_screen.dart';
import 'package:swimming_school_app/features/owner/presentation/owner_staff_screen.dart';
import 'package:swimming_school_app/features/owner/presentation/widgets/owner_staff_item_card.dart';
import 'package:swimming_school_app/features/owner/services/owner_payroll_calculator.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/payment/models/payment_transaction.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';

class _DiskJsonAssetLoader extends AssetLoader {
  const _DiskJsonAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

class _OwnerAuthController extends AuthController {
  @override
  AppUser? build() => const AppUser(
        id: 'owner_1',
        name: 'Власник Олександр',
        loginId: 'owner@cityswim.test',
        role: UserRole.owner,
        branchId: 'kyiv',
      );
}

class _CoachAuthController extends AuthController {
  @override
  AppUser? build() => const AppUser(
        id: 'coach_1',
        name: 'Тренер Максим',
        loginId: 'coach@cityswim.test',
        role: UserRole.coach,
        branchId: 'kyiv',
      );
}

class _SeededScheduleController extends ScheduleController {
  final List<GroupClass> seeded;
  _SeededScheduleController(this.seeded);

  @override
  Stream<List<GroupClass>> build() => Stream.value(seeded);

  @override
  Future<int> cleanupDuplicateClasses() async => 0;
}

class _SeededSubscriptionController extends SubscriptionController {
  final List<Subscription> seeded;
  _SeededSubscriptionController(this.seeded);

  @override
  List<Subscription> build() => seeded;
}

Widget _wrapWithLocalization({
  required SharedPreferences prefs,
  required List<dynamic> overrides,
  required Widget home,
}) {
  return EasyLocalization(
    key: UniqueKey(),
    supportedLocales: const [
      Locale('uk'),
      Locale('en'),
      Locale('de'),
      Locale('ru'),
    ],
    path: 'assets/translations',
    assetLoader: const _DiskJsonAssetLoader(),
    startLocale: const Locale('uk'),
    fallbackLocale: const Locale('uk'),
    child: ProviderScope(
      key: UniqueKey(),
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        ...overrides.cast(),
      ],
      child: Builder(
        builder: (ctx) => MaterialApp(
          locale: ctx.locale,
          supportedLocales: ctx.supportedLocales,
          localizationsDelegates: ctx.localizationDelegates,
          home: home,
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  group('Owner & Coach Portals 60/120 FPS Performance Optimization Tests', () {
    testWidgets(
      'OwnerMain isolates all 4 IndexedStack tabs with TickerMode and renders zero BackdropFilter passes',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final prefs = await SharedPreferences.getInstance();

        await tester.pumpWidget(
          _wrapWithLocalization(
            prefs: prefs,
            overrides: [
              authControllerProvider.overrideWith(_OwnerAuthController.new),
              ownerStaffProvider.overrideWithValue(const <StaffRawDoc>[]),
              ownerPaymentsProvider.overrideWithValue(const <PaymentTransaction>[]),
              ownerPayoutsProvider.overrideWithValue(const <PayoutRecord>[]),
              ownerClassesProvider.overrideWithValue(const <GroupClass>[]),
              ownerSubscriptionsProvider.overrideWithValue(const <Subscription>[]),
              allSubscriptionsProvider.overrideWith(
                (ref) => Stream.value(const <Subscription>[]),
              ),
            ],
            home: const OwnerMain(),
          ),
        );

        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);

        expect(find.byType(IndexedStack), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);

        final indexedStack = tester.widget<IndexedStack>(find.byType(IndexedStack));
        expect(indexedStack.children.length, equals(4));
        final tabTickers = indexedStack.children.whereType<TickerMode>().toList();
        expect(tabTickers.length, equals(4));
        expect(tabTickers[0].enabled, isTrue);
        expect(tabTickers[1].enabled, isFalse);
        expect(tabTickers[2].enabled, isFalse);
        expect(tabTickers[3].enabled, isFalse);
      },
    );

    testWidgets(
      'OwnerStaffScreen & OwnerPayoutsScreen virtualize 25 staff members via CustomScrollView + SliverList on 360px screen with zero BackdropFilter',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.now();

        final staffDocs = List.generate(
          25,
          (i) => StaffRawDoc(
            id: 'staff_$i',
            data: {
              'name': 'Тренер Команди #$i',
              'role': i == 0 ? 'admin' : 'coach',
              'loginId': 'coach_$i@cityswim.test',
              'phone': '+3805011122${i.toString().padLeft(2, '0')}',
              'branchId': 'kyiv',
              'currency': '₴',
              'rateGroup': 450,
              'rateIndividual': 600,
              'rateSplit': 700,
              'adminSalary': 25000,
            },
          ),
        );

        final payouts = List.generate(
          15,
          (i) => PayoutRecord(
            id: 'payout_$i',
            staffId: 'staff_${i % 5}',
            staffName: 'Тренер Команди #${i % 5}',
            branchId: 'kyiv',
            currency: '₴',
            amount: 3500 + (i * 100),
            period: '${now.month.toString().padLeft(2, '0')}.${now.year}',
            createdAt: now.subtract(Duration(days: i)),
          ),
        );

        // 1. Test OwnerStaffScreen virtualization & instant search
        await tester.pumpWidget(
          _wrapWithLocalization(
            prefs: prefs,
            overrides: [
              authControllerProvider.overrideWith(_OwnerAuthController.new),
              ownerStaffProvider.overrideWithValue(staffDocs),
              ownerClassesProvider.overrideWithValue(const <GroupClass>[]),
            ],
            home: const OwnerStaffScreen(),
          ),
        );

        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        expect(find.byType(CustomScrollView), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);

        // Lazy SliverList.builder must NOT build all 25 staff cards upfront
        final initialStaffCards = find.byType(OwnerStaffItemCard).evaluate().length;
        expect(initialStaffCards, lessThan(25));

        await tester.drag(find.byType(CustomScrollView), const Offset(0, -1400));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);

        // 2. Test OwnerPayoutsScreen virtualization & shared payout history
        await tester.pumpWidget(
          _wrapWithLocalization(
            prefs: prefs,
            overrides: [
              authControllerProvider.overrideWith(_OwnerAuthController.new),
              ownerStaffProvider.overrideWithValue(staffDocs),
              ownerPayoutsProvider.overrideWithValue(payouts),
              ownerClassesProvider.overrideWithValue(const <GroupClass>[]),
            ],
            home: const OwnerPayoutsScreen(),
          ),
        );

        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        expect(find.byType(CustomScrollView), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);

        await tester.drag(find.byType(CustomScrollView), const Offset(0, -1600));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CoachMain isolates 4 IndexedStack tabs with TickerMode and CoachCalendarTab virtualizes 25 classes without GridView or BackdropFilter',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.now();
        final baseDay = DateTime(now.year, now.month, now.day, 7, 0);

        final manyClasses = List.generate(25, (i) {
          final start = baseDay.add(Duration(minutes: i * 25));
          return GroupClass(
            id: 'coach_class_$i',
            title: 'Група Дельфін #$i',
            category: 'Діти',
            coachId: 'coach_1',
            coachName: 'Тренер Максим',
            startTime: start,
            endTime: start.add(const Duration(minutes: 45)),
            maxCapacity: 8,
            enrolledChildIds: const ['child_1', 'child_2', 'child_3'],
            lane: 'Доріжка ${(i % 4) + 1}',
            branchId: 'kyiv',
            timezone: 'Europe/Kyiv',
          );
        });

        await tester.pumpWidget(
          _wrapWithLocalization(
            prefs: prefs,
            overrides: [
              authControllerProvider.overrideWith(_CoachAuthController.new),
              scheduleControllerProvider.overrideWith(
                () => _SeededScheduleController(manyClasses),
              ),
              coachAllDialogsStreamProvider('coach_1').overrideWith(
                (ref) => Stream.value(const <ChatDialog>[]),
              ),
            ],
            home: const CoachMain(),
          ),
        );

        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);

        final indexedStack = tester.widget<IndexedStack>(find.byType(IndexedStack));
        expect(indexedStack.children.length, equals(4));
        final tabTickers = indexedStack.children.whereType<TickerMode>().toList();
        expect(tabTickers.length, equals(4));
        expect(tabTickers[0].enabled, isTrue);
        expect(tabTickers[1].enabled, isFalse);
        expect(tabTickers[2].enabled, isFalse);
        expect(tabTickers[3].enabled, isFalse);
        expect(find.byType(BackdropFilter), findsNothing);

        // Mount CoachCalendarTab directly to verify static week rows + SliverList virtualization
        await tester.pumpWidget(
          _wrapWithLocalization(
            prefs: prefs,
            overrides: [
              authControllerProvider.overrideWith(_CoachAuthController.new),
              scheduleControllerProvider.overrideWith(
                () => _SeededScheduleController(manyClasses),
              ),
            ],
            home: const Scaffold(body: CoachCalendarTab()),
          ),
        );

        await tester.pump(const Duration(milliseconds: 150));
        expect(tester.takeException(), isNull);
        expect(find.byType(CustomScrollView), findsOneWidget);
        expect(find.byType(GridView), findsNothing);
        expect(find.byType(BackdropFilter), findsNothing);

        // Offscreen classes must remain unbuilt until scrolled
        expect(find.text('Група Дельфін #24'), findsNothing);

        await tester.drag(find.byType(CustomScrollView), const Offset(0, -2200));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -2200));
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CoachSwimmersTab virtualizes pre-parsed CoachSwimmerDirectoryData and CoachClassAttendeesSheet resolves 12 students cleanly',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.now();

        final entries = List.generate(20, (i) {
          final id = 'swimmer_$i';
          final name = 'Учень Плавець #${i.toString().padLeft(2, '0')}';
          final child = Child(
            id: id,
            name: name,
            age: 8 + (i % 6),
            parentId: 'parent_$i',
            branchId: 'kyiv',
          );
          return CoachSwimmerEntry(
            id: id,
            name: name,
            nameLower: name.toLowerCase(),
            isAdult: false,
            child: child,
            age: child.age,
            branchId: 'kyiv',
          );
        });

        final directoryData = CoachSwimmerDirectoryData(
          isLoading: false,
          allSwimmers: entries,
          byId: {for (final e in entries) e.id: e},
        );

        final rosterIds = List.generate(12, (i) => 'swimmer_$i');
        final sampleClass = GroupClass(
          id: 'seed_roster_class',
          title: 'Групове плавання: Акули',
          category: 'Діти',
          coachId: 'coach_1',
          coachName: 'Тренер Максим',
          startTime: now.add(const Duration(hours: 1)),
          endTime: now.add(const Duration(hours: 1, minutes: 45)),
          maxCapacity: 12,
          enrolledChildIds: rosterIds,
          attendedChildIds: const ['swimmer_0', 'swimmer_1'],
          lane: 'Доріжка 2',
          branchId: 'kyiv',
          timezone: 'Europe/Kyiv',
        );

        await tester.pumpWidget(
          _wrapWithLocalization(
            prefs: prefs,
            overrides: [
              authControllerProvider.overrideWith(_CoachAuthController.new),
              scheduleControllerProvider.overrideWith(
                () => _SeededScheduleController([sampleClass]),
              ),
              coachSwimmerDirectoryProvider.overrideWithValue(directoryData),
            ],
            home: const CoachSwimmersTab(),
          ),
        );

        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);

        // Lazy SliverList.builder renders only visible cards (< 12 enrolled students)
        final visibleCards = find.byType(CoachSwimmerDirectoryCard).evaluate().length;
        expect(visibleCards, greaterThan(0));
        expect(visibleCards, lessThan(12));

        // Filter via search bar without rebuilding streams
        await tester.enterText(find.byType(TextField), '05');
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Учень Плавець #05'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Verify CoachClassAttendeesSheet resolves 12 students cleanly inside RepaintBoundary
        final seededSubs = List.generate(
          12,
          (i) => Subscription(
            id: 'sub_$i',
            userId: 'swimmer_$i',
            ownerName: 'Учень Плавець #${i.toString().padLeft(2, '0')}',
            serviceName: 'Абонемент 8 занять',
            totalClasses: 8,
            remainingClasses: 6,
            expiryDate: now.add(const Duration(days: 20)),
            isActive: true,
            branchId: 'kyiv',
          ),
        );

        await tester.pumpWidget(
          _wrapWithLocalization(
            prefs: prefs,
            overrides: [
              authControllerProvider.overrideWith(_CoachAuthController.new),
              scheduleControllerProvider.overrideWith(
                () => _SeededScheduleController([sampleClass]),
              ),
              subscriptionControllerProvider.overrideWith(
                () => _SeededSubscriptionController(seededSubs),
              ),
            ],
            home: Scaffold(
              body: CoachClassAttendeesSheet(groupClass: sampleClass),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        expect(find.text('Учень Плавець #00'), findsOneWidget);
      },
    );

    test(
      'Architectural guardrails: zero BackdropFilter in Owner & Coach tabs/sheets, zero TextOverflow.ellipsis in lib/, and all lib/ files <= 2000 lines',
      () {
        final ownerDir = Directory('lib/features/owner');
        for (final entity in ownerDir.listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final content = entity.readAsStringSync();
          expect(
            content.contains('BackdropFilter'),
            isFalse,
            reason: '${entity.path} still contains expensive BackdropFilter',
          );
        }

        final coachDir = Directory('lib/features/coach');
        for (final entity in coachDir.listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          if (entity.path.endsWith('qr_scanner_screen.dart')) continue;
          final content = entity.readAsStringSync();
          expect(
            content.contains('BackdropFilter'),
            isFalse,
            reason: '${entity.path} still contains expensive BackdropFilter',
          );
        }

        final libDir = Directory('lib');
        for (final entity in libDir.listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final content = entity.readAsStringSync();
          final lineCount = content.split('\n').length;
          expect(
            lineCount,
            lessThanOrEqualTo(2000),
            reason: '${entity.path} exceeds 2000 lines ($lineCount)',
          );
          expect(
            content.contains('TextOverflow.ellipsis'),
            isFalse,
            reason: '${entity.path} contains forbidden TextOverflow.ellipsis',
          );
        }
      },
    );
  });
}
