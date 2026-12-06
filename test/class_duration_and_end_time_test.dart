import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/admin/presentation/create_class_sheet.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/apple_time_wheel_picker.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/class_conflict.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/services/recurring_schedule_generator.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/features/tenancy/utils/branch_timezone_helper.dart';

class _DiskJsonAssetLoader extends AssetLoader {
  const _DiskJsonAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

class _FakeAuthController extends AuthController {
  final AppUser? _user;
  _FakeAuthController(this._user);

  @override
  AppUser? build() => _user;
}

class _FakeScheduleController extends ScheduleController {
  final List<GroupClass> _initial;
  _FakeScheduleController([this._initial = const []]);

  @override
  Stream<List<GroupClass>> build() => Stream.value(_initial);
}

void _expectNoEllipsisInTree(WidgetTester tester) {
  for (final element in tester.allElements) {
    final widget = element.widget;
    var insideSdkEllipsisContainer = false;
    element.visitAncestorElements((ancestor) {
      final w = ancestor.widget;
      if (w is InputDecorator || w is DropdownButton || w is Tooltip) {
        insideSdkEllipsisContainer = true;
        return false;
      }
      return true;
    });
    if (insideSdkEllipsisContainer) continue;

    if (widget is Text) {
      expect(
        widget.overflow,
        isNot(equals(TextOverflow.ellipsis)),
        reason: 'Unexpected TextOverflow.ellipsis on "${widget.data}"',
      );
    } else if (widget is RichText) {
      expect(
        widget.overflow,
        isNot(equals(TextOverflow.ellipsis)),
        reason: 'Unexpected TextOverflow.ellipsis on "${widget.text.toPlainText()}"',
      );
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  group('1. Vienna & Kyiv Custom Lesson Duration (30 / 45 / 60 / 90 min) & Back-to-Back Scheduling', () {
    test('Vienna (Europe/Vienna): generates 30-min (3-4y) and 45-min (5-8y) back-to-back series with zero conflicts', () {
      final startDate = DateTime(2026, 6, 2); // Tuesday

      // 1) Молодша група 3-4р: 16:00 - 16:30 (30 хв)
      final junior34Result = RecurringScheduleGenerator.generate(
        options: RecurringScheduleOptions(
          title: 'Молодша група 3-4р',
          branchId: 'vienna',
          organizationId: 'cityswim',
          locationId: 'happyland',
          poolId: 'sports_pool',
          lane: 'Lane 1',
          category: 'Kinder',
          coachId: 'coach_maria',
          coachName: 'Maria Huber',
          maxCapacity: 6,
          startDate: startDate,
          hour: 16,
          minute: 0,
          durationMinutes: 30,
          weekdays: {DateTime.tuesday, DateTime.thursday},
          durationWeeks: 4,
        ),
      );

      expect(junior34Result.createdCount, equals(8));
      expect(junior34Result.conflicts, isEmpty);
      for (final c in junior34Result.classesToCreate) {
        expect(c.endTime.difference(c.startTime).inMinutes, equals(30));
        expect(c.formatBranchTimeRange(), equals('16:00 - 16:30'));
        expect(c.branchStartTime.hour, equals(16));
        expect(c.branchStartTime.minute, equals(0));
        expect(c.branchEndTime.hour, equals(16));
        expect(c.branchEndTime.minute, equals(30));
      }

      // 2) Група 5-6-7-8: 16:30 - 17:15 (45 хв) right after 16:00 - 16:30 on SAME lane & SAME coach!
      final junior58Result = RecurringScheduleGenerator.generate(
        options: RecurringScheduleOptions(
          title: 'Молодша група 5-6-7-8',
          branchId: 'vienna',
          organizationId: 'cityswim',
          locationId: 'happyland',
          poolId: 'sports_pool',
          lane: 'Lane 1',
          category: 'Kinder',
          coachId: 'coach_maria',
          coachName: 'Maria Huber',
          maxCapacity: 8,
          startDate: startDate,
          hour: 16,
          minute: 30,
          durationMinutes: 45,
          weekdays: {DateTime.tuesday, DateTime.thursday},
          durationWeeks: 4,
        ),
        existingClasses: junior34Result.classesToCreate,
      );

      expect(junior58Result.createdCount, equals(8));
      expect(junior58Result.hasSkipped, isFalse);
      expect(junior58Result.conflicts, isEmpty);
      for (final c in junior58Result.classesToCreate) {
        expect(c.endTime.difference(c.startTime).inMinutes, equals(45));
        expect(c.formatBranchTimeRange(), equals('16:30 - 17:15'));
      }

      // 3) Персональне тренування: 17:15 - 18:00 (45 хв) right after 16:30 - 17:15 on SAME lane & SAME coach!
      final personal45Result = RecurringScheduleGenerator.generate(
        options: RecurringScheduleOptions(
          title: 'Персональне тренування',
          branchId: 'vienna',
          organizationId: 'cityswim',
          locationId: 'happyland',
          poolId: 'sports_pool',
          lane: 'Lane 1',
          category: 'Індивідуальне',
          coachId: 'coach_maria',
          coachName: 'Maria Huber',
          maxCapacity: 1,
          startDate: startDate,
          hour: 17,
          minute: 15,
          durationMinutes: 45,
          weekdays: {DateTime.tuesday},
          durationWeeks: 2,
        ),
        existingClasses: [
          ...junior34Result.classesToCreate,
          ...junior58Result.classesToCreate,
        ],
      );

      expect(personal45Result.createdCount, equals(2));
      expect(personal45Result.conflicts, isEmpty);
      expect(personal45Result.classesToCreate.first.formatBranchTimeRange(), equals('17:15 - 18:00'));
    });

    test('Kyiv (Europe/Kyiv): preserves 30-min and 45-min start/end times across DST and formats conflict ranges', () {
      // Crosses EU/UA March 29, 2026 DST boundary
      final startDate = DateTime(2026, 3, 24); // Tuesday (winter UTC+2 -> next Tuesday March 31 is summer UTC+3)
      final kyiv45Result = RecurringScheduleGenerator.generate(
        options: RecurringScheduleOptions(
          title: 'Молодша група 5-8р',
          branchId: 'kyiv',
          organizationId: 'cityswim',
          locationId: 'kyiv_main',
          poolId: 'pool_25m',
          lane: 'Доріжка 1',
          category: 'Плавання',
          coachId: 'coach_igor',
          coachName: 'Ігор Мельник',
          maxCapacity: 8,
          startDate: startDate,
          hour: 16,
          minute: 0,
          durationMinutes: 45,
          weekdays: {DateTime.tuesday},
          durationWeeks: 2,
        ),
      );

      expect(kyiv45Result.createdCount, equals(2));
      for (final c in kyiv45Result.classesToCreate) {
        expect(c.formatBranchTimeRange(), equals('16:00 - 16:45'));
        expect(c.endTime.difference(c.startTime).inMinutes, equals(45));
      }

      // Attempt overlapping 16:30 - 17:00 on same lane -> must report conflict with full "16:00 - 16:45" range!
      final overlapStartUtc = BranchTimezoneHelper.toUtc(DateTime(2026, 3, 24, 16, 30), 'kyiv');
      final overlapEndUtc = overlapStartUtc.add(const Duration(minutes: 30));

      final conflict = RecurringScheduleGenerator.evaluateConflict(
        classes: kyiv45Result.classesToCreate,
        startTimeUtc: overlapStartUtc,
        endTimeUtc: overlapEndUtc,
        branchId: 'kyiv',
        poolId: 'pool_25m',
        lane: 'Доріжка 1',
        coachId: 'coach_other',
      );

      expect(conflict, isNotNull);
      expect(conflict!.type, equals(ClassConflictType.laneConflict));
      expect(conflict.message, contains('16:00 - 16:45'));
    });
  });

  group('2. Junior Group Age Compatibility (3-4y, 5-6-7-8, 5-8y) & Vienna Universal Passes', () {
    test('parseAgeRange supports both standard (3-4, 6-8) and chained (5-6-7-8) age notations', () {
      expect(parseAgeRange('Молодша група 3-4р'), equals((3, 4)));
      expect(parseAgeRange('Група 5-6-7-8'), equals((5, 8)));
      expect(parseAgeRange('Kindergruppe 5-8 J.'), equals((5, 8)));
      expect(parseAgeRange('Дитяча група 6-8 років'), equals((6, 8)));
      expect(parseAgeRange('Підлітки 9-15 років'), equals((9, 15)));
    });

    test('GroupClass.isAgeCompatible allows 3-5yo in explicitly named junior groups while blocking 6-8 groups', () {
      final now = DateTime.utc(2026, 6, 2, 14, 0);

      final group34 = GroupClass(
        id: 'g_34',
        title: 'Молодша група 3-4р',
        startTime: now,
        endTime: now.add(const Duration(minutes: 30)),
        coachId: 'c1',
        coachName: 'Coach',
        maxCapacity: 6,
        category: 'Плавання',
        branchId: 'vienna',
      );

      final group58 = GroupClass(
        id: 'g_58',
        title: 'Молодша група 5-6-7-8',
        startTime: now,
        endTime: now.add(const Duration(minutes: 45)),
        coachId: 'c1',
        coachName: 'Coach',
        maxCapacity: 8,
        category: 'Плавання',
        branchId: 'vienna',
      );

      final group68 = GroupClass(
        id: 'g_68',
        title: 'Дитяча група 6-8 років',
        startTime: now,
        endTime: now.add(const Duration(minutes: 60)),
        coachId: 'c1',
        coachName: 'Coach',
        maxCapacity: 8,
        category: 'Плавання',
        branchId: 'kyiv',
      );

      // 3 & 4 yo fit 3-4р, do NOT fit 5-8 or 6-8
      expect(group34.isAgeCompatible(3), isTrue);
      expect(group34.isAgeCompatible(4), isTrue);
      expect(group34.isAgeCompatible(6), isFalse);
      expect(group34.isAgeCompatible(18), isFalse);

      // 5, 6, 7, 8 yo fit 5-6-7-8
      expect(group58.isAgeCompatible(4), isFalse);
      expect(group58.isAgeCompatible(5), isTrue);
      expect(group58.isAgeCompatible(7), isTrue);
      expect(group58.isAgeCompatible(8), isTrue);
      expect(group58.isAgeCompatible(9), isFalse);

      // Standard 6-8 group still rejects 4 yo and 5 yo
      expect(group68.isAgeCompatible(4), isFalse);
      expect(group68.isAgeCompatible(5), isFalse);
      expect(group68.isAgeCompatible(7), isTrue);
    });

    test('Subscription.isAgeCompatible supports Vienna universal passes and explicit toddler subscriptions', () {
      final now = DateTime.utc(2026, 6, 1);

      final viennaUniversal = Subscription(
        id: 'sub_vienna_4',
        userId: 'u1',
        totalClasses: 4,
        remainingClasses: 4,
        isActive: true,
        expiryDate: now.add(const Duration(days: 30)),
        serviceName: '4 Einheiten pro Monat',
        branchId: 'vienna',
        currency: 'EUR',
      );

      final kyivJunior34 = Subscription(
        id: 'sub_kyiv_34',
        userId: 'u1',
        totalClasses: 4,
        remainingClasses: 4,
        isActive: true,
        expiryDate: now.add(const Duration(days: 30)),
        serviceName: 'Молодша група 3-4р (4 тренування)',
        branchId: 'kyiv',
        currency: 'UAH',
      );

      final kyivStandard68 = Subscription(
        id: 'sub_kyiv_68',
        userId: 'u1',
        totalClasses: 4,
        remainingClasses: 4,
        isActive: true,
        expiryDate: now.add(const Duration(days: 30)),
        serviceName: 'Дитячий абонемент 6-8 років (4 тренування)',
        branchId: 'kyiv',
        currency: 'UAH',
      );

      expect(viennaUniversal.isAgeCompatible(4), isTrue);
      expect(kyivJunior34.isAgeCompatible(4), isTrue);
      expect(kyivJunior34.isAgeCompatible(6), isFalse);
      expect(kyivStandard68.isAgeCompatible(4), isFalse);
    });
  });

  group('3. AppleTimeWheelPicker & CreateClassSheet Mobile UI Tests (360x780 across uk/en/de/ru)', () {
    testWidgets('AppleTimeWheelPicker updates duration chips (30/45/60/90) and toggles Start/End wheel cleanly on 360px screen', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      TimeOfDay latestStart = const TimeOfDay(hour: 16, minute: 0);
      int latestDuration = 60;

      for (final lang in ['uk', 'de', 'en', 'ru']) {
        await tester.pumpWidget(
          EasyLocalization(
            key: ValueKey('easy_$lang'),
            supportedLocales: const [Locale('uk'), Locale('en'), Locale('de'), Locale('ru')],
            path: 'assets/translations',
            assetLoader: const _DiskJsonAssetLoader(),
            startLocale: Locale(lang),
            fallbackLocale: const Locale('uk'),
            saveLocale: false,
            child: Builder(
              builder: (ctx) => MaterialApp(
                locale: ctx.locale,
                supportedLocales: ctx.supportedLocales,
                localizationsDelegates: ctx.localizationDelegates,
                home: Scaffold(
                  backgroundColor: const Color(0xFF070E1A),
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: StatefulBuilder(
                      builder: (context, setLocalState) {
                        return AppleTimeWheelPicker(
                          initialTime: latestStart,
                          durationMinutes: latestDuration,
                          isDark: true,
                          onTimeChanged: (t) => setLocalState(() => latestStart = t),
                          onDurationChanged: (d) => setLocalState(() => latestDuration = d),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: 'No layout overflow in locale $lang');
        _expectNoEllipsisInTree(tester);

        if (lang == 'uk') {
          expect(find.textContaining('16:00 – 17:00'), findsOneWidget);

          // Tap 30 хв chip -> range updates to 16:00 – 16:30
          await tester.tap(find.text('30 хв'));
          await tester.pumpAndSettle();
          expect(latestDuration, equals(30));
          expect(find.textContaining('16:00 – 16:30'), findsOneWidget);

          // Tap 45 хв chip -> range updates to 16:00 – 16:45
          await tester.tap(find.text('45 хв'));
          await tester.pumpAndSettle();
          expect(latestDuration, equals(45));
          expect(find.textContaining('16:00 – 16:45'), findsOneWidget);

          // Tap End Time capsule -> switches wheel mode to End Time without error
          await tester.tap(find.text('16:45'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          _expectNoEllipsisInTree(tester);
        }
      }
    });

    testWidgets('CreateClassSheet works in both Vienna and Kyiv on 360px mobile and preserves 45-min duration when editing', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final prefs = await SharedPreferences.getInstance();

      for (final branch in [Branch.vienna, Branch.kyiv]) {
        final adminUser = AppUser(
          id: 'admin_${branch.id}',
          name: 'Admin ${branch.name}',
          role: UserRole.admin,
          branchId: branch.id,
        );

        final startUtc = BranchTimezoneHelper.toUtc(DateTime(2026, 6, 2, 16, 0), branch.id);
        final existing45MinClass = GroupClass(
          id: 'edit_45_${branch.id}',
          title: 'Молодша група 5-8р',
          startTime: startUtc,
          endTime: startUtc.add(const Duration(minutes: 45)),
          coachId: 'coach_1',
          coachName: 'Coach Test',
          maxCapacity: 8,
          category: 'Плавання',
          lane: branch.id == 'vienna' ? 'Lane 1' : 'Доріжка 1',
          branchId: branch.id,
          timezone: branch.timezone,
        );

        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey('scope_${branch.id}'),
            overrides: [
              sharedPrefsProvider.overrideWithValue(prefs),
              effectiveBranchProvider.overrideWithValue(branch),
              activeBranchProvider.overrideWithValue(branch),
              authControllerProvider.overrideWith(() => _FakeAuthController(adminUser)),
              scheduleControllerProvider.overrideWith(() => _FakeScheduleController([existing45MinClass])),
              coachesProvider.overrideWith((ref) => Stream.value(const <AppUser>[])),
            ],
            child: EasyLocalization(
              supportedLocales: const [Locale('uk'), Locale('en'), Locale('de'), Locale('ru')],
              path: 'assets/translations',
              assetLoader: const _DiskJsonAssetLoader(),
              startLocale: const Locale('uk'),
              fallbackLocale: const Locale('uk'),
              saveLocale: false,
              child: Builder(
                builder: (ctx) => MaterialApp(
                  locale: ctx.locale,
                  supportedLocales: ctx.supportedLocales,
                  localizationsDelegates: ctx.localizationDelegates,
                  theme: ThemeData.dark(),
                  home: Scaffold(
                    body: CreateClassSheet(
                      key: ValueKey('sheet_${branch.id}'),
                      classToEdit: existing45MinClass,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: 'CreateClassSheet rendered cleanly for ${branch.id}');
        _expectNoEllipsisInTree(tester);

        // Verify saved 45-min duration (16:00 – 16:45) is preserved when editing!
        expect(find.textContaining('16:00 – 16:45'), findsWidgets);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });
}
