import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/presentation/role_selection_screen.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/shared/widgets/premium_language_switcher.dart';

class _DiskJsonAssetLoader extends AssetLoader {
  const _DiskJsonAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

class _NullAuthController extends AuthController {
  @override
  AppUser? build() => null;
}

class _EmptyScheduleController extends ScheduleController {
  @override
  Stream<List<GroupClass>> build() => Stream.value(const <GroupClass>[]);
}

void _expectZeroEllipsis(WidgetTester tester) {
  for (final element in tester.allElements) {
    final widget = element.widget;
    var insideSdkDecorator = false;
    element.visitAncestorElements((ancestor) {
      if (ancestor.widget is InputDecorator) {
        insideSdkDecorator = true;
        return false;
      }
      return true;
    });
    if (insideSdkDecorator) continue;

    if (widget is Text) {
      expect(widget.overflow, isNot(equals(TextOverflow.ellipsis)));
    } else if (widget is RichText) {
      expect(widget.overflow, isNot(equals(TextOverflow.ellipsis)));
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  group('PremiumLanguageSwitcher & RoleSelectionScreen Language UX Tests', () {
    testWidgets('Displays UA (not UK) for Ukrainian and switches between UA / DE / EN / RU via floating glass popover on 360px screen', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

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
          child: Builder(
            builder: (ctx) => MaterialApp(
              locale: ctx.locale,
              supportedLocales: ctx.supportedLocales,
              localizationsDelegates: ctx.localizationDelegates,
              home: Scaffold(
                backgroundColor: const Color(0xFF001F3F),
                body: SafeArea(
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      child: const PremiumLanguageSwitcher(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      _expectZeroEllipsis(tester);

      // Ukrainian shows 'UA', never confusing 'UK'
      expect(find.text('UA'), findsOneWidget);
      expect(find.text('UK'), findsNothing);

      // Open floating glass popover
      await tester.tap(find.byType(PremiumLanguageSwitcher));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      _expectZeroEllipsis(tester);
      expect(find.text('Українська'), findsOneWidget);
      expect(find.text('Deutsch'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Русский'), findsOneWidget);

      // Switch to Deutsch -> pill updates to DE
      await tester.tap(find.text('Deutsch'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('DE'), findsOneWidget);
      expect(find.text('UA'), findsNothing);

      // Open again and switch to English -> pill updates to EN
      await tester.tap(find.byType(PremiumLanguageSwitcher));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('EN'), findsOneWidget);
    });

    testWidgets('RoleSelectionScreen renders PremiumLanguageSwitcher cleanly on narrow 360x780 mobile', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(() => _NullAuthController()),
            scheduleControllerProvider.overrideWith(() => _EmptyScheduleController()),
          ],
          child: EasyLocalization(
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
            child: Builder(
              builder: (ctx) => MaterialApp(
                locale: ctx.locale,
                supportedLocales: ctx.supportedLocales,
                localizationsDelegates: ctx.localizationDelegates,
                home: const RoleSelectionScreen(skipSplash: true),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      expect(tester.takeException(), isNull);
      _expectZeroEllipsis(tester);
      expect(find.byType(PremiumLanguageSwitcher), findsOneWidget);
      expect(find.text('UA'), findsOneWidget);
      expect(find.text('UK'), findsNothing);
    });
  });
}
