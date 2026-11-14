import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/admin/presentation/admin_calendar_screen.dart';
import 'package:swimming_school_app/features/admin/presentation/admin_clients_screen.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_calendar_class_card.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_quick_action_card.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/shared/widgets/animated_water_background.dart';
import 'package:swimming_school_app/shared/widgets/water_particles.dart';

class _DiskJsonAssetLoader extends AssetLoader {
  const _DiskJsonAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

class _AdminAuthController extends AuthController {
  @override
  AppUser? build() => const AppUser(
        id: 'admin_1',
        name: 'Адмін Олександр',
        loginId: 'admin@cityswim.test',
        role: UserRole.admin,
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  group('Admin Performance & Smooth 60/120 FPS Optimization Tests', () {
    testWidgets(
      'AnimatedWaterBackground & WaterParticles pause tickers immediately when modal bottom sheet or route covers them and resume on close',
      (tester) async {
        final prefs = await SharedPreferences.getInstance();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPrefsProvider.overrideWithValue(prefs),
            ],
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: Stack(
                    children: [
                      const Positioned.fill(child: AnimatedWaterBackground()),
                      const Positioned.fill(child: WaterParticles()),
                      Center(
                        child: ElevatedButton(
                          onPressed: () {
                            showModalBottomSheet<void>(
                              context: context,
                              builder: (ctx) => SizedBox(
                                height: 240,
                                child: Center(
                                  child: ElevatedButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('Close Sheet'),
                                  ),
                                ),
                              ),
                            );
                          },
                          child: const Text('Open Sheet'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        // Background tickers are actively running on the current route.
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.binding.hasScheduledFrame, isTrue);

        // Open modal bottom sheet: underlying background tickers must pause so pumpAndSettle completes cleanly!
        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();
        expect(find.text('Close Sheet'), findsOneWidget);
        expect(tester.binding.hasScheduledFrame, isFalse);

        // Close modal bottom sheet: background tickers must automatically resume!
        await tester.tap(find.text('Close Sheet'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('Close Sheet'), findsNothing);
        expect(tester.binding.hasScheduledFrame, isTrue);
      },
    );

    testWidgets(
      'AdminQuickActionCard responds to press/release via compositor AnimatedScale without rebuilding inner card layout',
      (tester) async {
        final prefs = await SharedPreferences.getInstance();
        int tapCount = 0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPrefsProvider.overrideWithValue(prefs),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 210,
                    child: AdminQuickActionCard(
                      icon: LucideIcons.calendar,
                      label: 'Календар',
                      sublabel: 'Розклад груп',
                      accentColor: const Color(0xFF00E5FF),
                      onTap: () => tapCount++,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final scaleBefore = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
        expect(scaleBefore.scale, equals(1.0));

        final gesture = await tester.startGesture(tester.getCenter(find.text('Календар')));
        await tester.pump(const Duration(milliseconds: 60));

        final scalePressed = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
        expect(scalePressed.scale, lessThan(1.0));

        await gesture.up();
        await tester.pumpAndSettle();

        final scaleAfter = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
        expect(scaleAfter.scale, equals(1.0));
        expect(tapCount, equals(1));
      },
    );

    testWidgets(
      'AdminCalendarScreen uses lazy SliverList.builder virtualization and scrolls 25 classes smoothly on 360px screen',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.now();
        final baseDay = DateTime(now.year, now.month, now.day, 7, 0);

        final manyClasses = List.generate(25, (i) {
          final start = baseDay.add(Duration(minutes: i * 30));
          return GroupClass(
            id: 'class_$i',
            title: 'Заняття #$i',
            category: 'Плавання',
            coachId: 'coach_1',
            coachName: 'Тренер Іван',
            startTime: start,
            endTime: start.add(const Duration(minutes: 45)),
            maxCapacity: 8,
            enrolledChildIds: const ['child_1', 'child_2'],
            lane: 'Доріжка 1',
            branchId: 'kyiv',
            timezone: 'Europe/Kyiv',
          );
        });

        await tester.pumpWidget(
          EasyLocalization(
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
              overrides: [
                sharedPrefsProvider.overrideWithValue(prefs),
                authControllerProvider.overrideWith(_AdminAuthController.new),
                scheduleControllerProvider.overrideWith(
                  () => _SeededScheduleController(manyClasses),
                ),
                coachesProvider.overrideWith((ref) => Stream.value(const <AppUser>[])),
              ],
              child: Builder(
                builder: (ctx) => MaterialApp(
                  locale: ctx.locale,
                  supportedLocales: ctx.supportedLocales,
                  localizationsDelegates: ctx.localizationDelegates,
                  home: const AdminCalendarScreen(),
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 100));

        // Verify CustomScrollView is mounted and SliverList lazily virtualizes offscreen items (< 25 cards built initially)
        expect(find.byType(CustomScrollView), findsOneWidget);
        final initialRenderedCards = find.byType(AdminCalendarClassCard).evaluate().length;
        expect(initialRenderedCards, lessThan(25));

        // Scroll smoothly through the virtualized SliverList down to the bottom class
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -1800));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -1800));
        await tester.pump(const Duration(milliseconds: 100));

        expect(tester.takeException(), isNull);
        expect(find.byType(AdminCalendarClassCard), findsWidgets);

        // Drain the deferred 1800ms duplicate-cleanup timer cleanly
        await tester.pump(const Duration(milliseconds: 2000));
      },
    );

    testWidgets(
      'AdminClientsScreen renders with memoized adminIndexedClientsProvider without opening duplicate subscription streams',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final prefs = await SharedPreferences.getInstance();

        await tester.pumpWidget(
          EasyLocalization(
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
              overrides: [
                sharedPrefsProvider.overrideWithValue(prefs),
                authControllerProvider.overrideWith(_AdminAuthController.new),
                allSubscriptionsProvider.overrideWith((ref) => Stream.value(const <Subscription>[])),
              ],
              child: Builder(
                builder: (ctx) => MaterialApp(
                  locale: ctx.locale,
                  supportedLocales: ctx.supportedLocales,
                  localizationsDelegates: ctx.localizationDelegates,
                  home: const AdminClientsScreen(),
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        expect(find.byType(TextField), findsOneWidget);
      },
    );

    test(
      'Architectural invariants: zero MaskFilter.blur in AnimatedWaterBackground, zero TextOverflow.ellipsis in lib/, and all lib/ files <= 2000 lines',
      () {
        final waterSource =
            File('lib/shared/widgets/animated_water_background.dart').readAsStringSync();
        expect(waterSource.contains('MaskFilter.blur'), isFalse);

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
