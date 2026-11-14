import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/presentation/role_selection_screen.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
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

Map<String, String> _flattenTranslations(
  Map<String, dynamic> raw, [
  String prefix = '',
]) {
  final out = <String, String>{};
  raw.forEach((key, value) {
    final fullKey = prefix.isEmpty ? key : '$prefix.$key';
    if (value is Map<String, dynamic>) {
      out.addAll(_flattenTranslations(value, fullKey));
    } else if (value is Map) {
      out.addAll(
        _flattenTranslations(Map<String, dynamic>.from(value), fullKey),
      );
    } else if (value is String) {
      out[fullKey] = value;
    }
  });
  return out;
}

Set<String> _extractPlaceholders(String text) {
  return RegExp(r'\{([a-zA-Z0-9_]+)\}')
      .allMatches(text)
      .map((m) => m.group(1)!)
      .toSet();
}

void _expectNoCyrillicOnScreen(WidgetTester tester, {required String contextLabel}) {
  final cyrillic = RegExp(r'[А-Яа-яІіЇїЄєҐґ]');
  for (final element in tester.allElements) {
    final widget = element.widget;
    if (widget is Text && widget.data != null) {
      final text = widget.data!.trim();
      if (text.isEmpty || text == 'Українська' || text == 'Русский') continue;
      expect(
        cyrillic.hasMatch(text),
        isFalse,
        reason: 'Found untranslated Cyrillic "$text" in $contextLabel',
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

  group('1. Translation Dictionaries Parity & Zero-Leak Audit (UA / DE / EN / RU)', () {
    test('All 4 JSON files have 100% key parity, placeholder parity, and zero Cyrillic leaks in DE/EN', () {
      final uk = _flattenTranslations(
        jsonDecode(File('assets/translations/uk.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final de = _flattenTranslations(
        jsonDecode(File('assets/translations/de.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final en = _flattenTranslations(
        jsonDecode(File('assets/translations/en.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final ru = _flattenTranslations(
        jsonDecode(File('assets/translations/ru.json').readAsStringSync())
            as Map<String, dynamic>,
      );

      expect(uk.length, greaterThanOrEqualTo(2390));
      expect(de.keys.toSet(), equals(uk.keys.toSet()));
      expect(en.keys.toSet(), equals(uk.keys.toSet()));
      expect(ru.keys.toSet(), equals(uk.keys.toSet()));

      final cyrillic = RegExp(r'[А-Яа-яІіЇїЄєҐґ]');

      for (final key in uk.keys) {
        final ukVal = uk[key]!;
        final deVal = de[key]!;
        final enVal = en[key]!;
        final ruVal = ru[key]!;

        expect(deVal.trim(), isNotEmpty, reason: 'Empty DE value for $key');
        expect(enVal.trim(), isNotEmpty, reason: 'Empty EN value for $key');
        expect(ruVal.trim(), isNotEmpty, reason: 'Empty RU value for $key');

        // Placeholder parity across all 4 languages
        final ukPlaceholders = _extractPlaceholders(ukVal);
        expect(
          _extractPlaceholders(deVal),
          equals(ukPlaceholders),
          reason: 'Placeholder mismatch in de.json for $key',
        );
        expect(
          _extractPlaceholders(enVal),
          equals(ukPlaceholders),
          reason: 'Placeholder mismatch in en.json for $key',
        );
        expect(
          _extractPlaceholders(ruVal),
          equals(ukPlaceholders),
          reason: 'Placeholder mismatch in ru.json for $key',
        );

        // Zero Cyrillic leaks in German and English dictionaries
        expect(
          cyrillic.hasMatch(deVal),
          isFalse,
          reason: 'Cyrillic leak in de.json [$key]: $deVal',
        );
        expect(
          cyrillic.hasMatch(enVal),
          isFalse,
          reason: 'Cyrillic leak in en.json [$key]: $enVal',
        );
      }
    });
  });

  group('2. AuthErrorLocalizer Multi-Language Error & Role Name Localization', () {
    test('Sanitizes IAM signBlob & localizes Cloud Function Ukrainian errors into DE / EN / UA / RU', () {
      const signBlobErr =
          "Exception: Permission 'iam.serviceAccounts.signBlob' denied on resource "
          '(or it may not exist). https://console.cloud.google.com/iam-admin/troubleshooter';

      final deIam = AuthErrorLocalizer.localize(signBlobErr, languageCode: 'de');
      final enIam = AuthErrorLocalizer.localize(signBlobErr, languageCode: 'en');
      expect(deIam.contains('console.cloud.google.com'), isFalse);
      expect(enIam.contains('signBlob'), isFalse);
      expect(deIam, contains('Server-Konfigurationsfehler'));
      expect(enIam, contains('Temporary token server configuration issue'));

      const staffErr =
          'Exception: Співробітника з логіном "coach_max" не знайдено або невірний пароль';
      expect(
        AuthErrorLocalizer.localize(staffErr, languageCode: 'de'),
        equals(
          'Mitarbeiter mit Login „coach_max“ nicht gefunden oder falsches Passwort',
        ),
      );
      expect(
        AuthErrorLocalizer.localize(staffErr, languageCode: 'en'),
        equals('Staff member "coach_max" not found or incorrect password'),
      );

      const clientErr =
          'Exception: Клієнта з логіном "client7" не знайдено або невірний пароль';
      expect(
        AuthErrorLocalizer.localize(clientErr, languageCode: 'de'),
        equals(
          'Kunde mit Login „client7“ nicht gefunden oder falsches Passwort',
        ),
      );

      const portalRedirectErr =
          'Для входу персоналу скористайтесь службовим входом';
      expect(
        AuthErrorLocalizer.localize(portalRedirectErr, languageCode: 'de'),
        contains('Mitarbeiter-Login'),
      );
      expect(
        AuthErrorLocalizer.localize(portalRedirectErr, languageCode: 'en'),
        contains('Staff Login'),
      );
    });

    test('Localizes system role names while preserving real human staff names', () {
      expect(
        AuthErrorLocalizer.localizeStaffOrRoleName(
          'Owner',
          role: 'owner',
          languageCode: 'uk',
        ),
        equals('Власник'),
      );
      expect(
        AuthErrorLocalizer.localizeStaffOrRoleName(
          'Власник',
          role: 'owner',
          languageCode: 'de',
        ),
        equals('Inhaber'),
      );
      expect(
        AuthErrorLocalizer.localizeStaffOrRoleName(
          'Адміністратор Відень',
          role: 'admin',
          languageCode: 'de',
        ),
        equals('Administrator Wien'),
      );
      expect(
        AuthErrorLocalizer.localizeStaffOrRoleName(
          'Адміністратор Київ',
          role: 'admin',
          languageCode: 'en',
        ),
        equals('Administrator Kyiv'),
      );
      expect(
        AuthErrorLocalizer.localizeStaffOrRoleName(
          'Lukas Gruber',
          role: 'coach',
          languageCode: 'uk',
        ),
        equals('Lukas Gruber'),
      );
    });
  });

  group('3. Vienna QR Auto-DE & Multi-Language Auth Modals on 360x780 Mobile', () {
    testWidgets('Vienna QR registration (/register/vienna) auto-switches to DE unless manually chosen', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(() => _NullAuthController()),
            scheduleControllerProvider.overrideWith(
              () => _EmptyScheduleController(),
            ),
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
                home: const RoleSelectionScreen(
                  skipSplash: true,
                  initialBranchId: 'vienna',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 600));

      expect(tester.takeException(), isNull);
      // Automatically switched to DE & opened Vienna registration modal cleanly on 360px!
      expect(find.text('DE', skipOffstage: false), findsOneWidget);
      _expectNoCyrillicOnScreen(
        tester,
        contextLabel: 'Vienna QR Registration Modal (DE)',
      );

      // Dismiss modal so top-right PremiumLanguageSwitcher is accessible
      Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(tester.takeException(), isNull);
      expect(find.text('DE'), findsOneWidget);

      // User can still switch manually via PremiumLanguageSwitcher to EN
      await tester.tap(find.byType(PremiumLanguageSwitcher));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('English'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(tester.takeException(), isNull);
      expect(find.text('EN'), findsOneWidget);
      expect(
        prefs.getBool(AuthErrorLocalizer.manualLanguagePrefKey),
        isTrue,
      );
      _expectNoCyrillicOnScreen(tester, contextLabel: 'RoleSelectionScreen (EN)');
    });

    testWidgets('Client Auth Modal and Staff Login Modal render 100% in Deutsch with zero Cyrillic leaks', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      SharedPreferences.setMockInitialValues({
        AuthErrorLocalizer.manualLanguagePrefKey: true,
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(() => _NullAuthController()),
            scheduleControllerProvider.overrideWith(
              () => _EmptyScheduleController(),
            ),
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
            startLocale: const Locale('de'),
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
      expect(find.text('DE'), findsOneWidget);
      _expectNoCyrillicOnScreen(tester, contextLabel: 'Main Login Screen (DE)');

      // Open Client Login/Register Modal
      await tester.tap(find.byIcon(LucideIcons.mail));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      _expectNoCyrillicOnScreen(tester, contextLabel: 'Client Login Modal (DE)');

      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Open Staff Login Modal
      final staffBtn = find.byIcon(LucideIcons.shieldCheck);
      expect(staffBtn, findsOneWidget);
      await tester.tap(staffBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(tester.takeException(), isNull);
      _expectNoCyrillicOnScreen(tester, contextLabel: 'Staff Login Modal (DE)');
    });
  });
}
