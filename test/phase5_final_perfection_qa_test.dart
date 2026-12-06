import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/owner/presentation/widgets/owner_payout_item_card.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/shared/widgets/legal_documents_sheet.dart';

class _DiskJsonAssetLoader extends AssetLoader {
  const _DiskJsonAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  group('Phase 5: Translation Parity, Zero Cyrillic & Static .tr() Key Guard', () {
    test('all 4 locales have identical keys, placeholders, 0 Cyrillic in en/de, and all static .tr() keys resolve', () {
      const codes = ['uk', 'en', 'de', 'ru'];
      final locales = <String, Map<String, String>>{};
      for (final code in codes) {
        final file = File('assets/translations/$code.json');
        expect(file.existsSync(), isTrue, reason: 'Missing $code.json');
        locales[code] = _flattenTranslations(
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
        );
      }

      final ukKeys = locales['uk']!.keys.toSet();
      final cyrillicRegex = RegExp(r'[А-Яа-яІіЇїЄєҐґ]');
      for (final code in ['en', 'de', 'ru']) {
        final keys = locales[code]!.keys.toSet();
        expect(keys.difference(ukKeys), isEmpty, reason: '$code extra keys');
        expect(ukKeys.difference(keys), isEmpty, reason: '$code missing keys');

        for (final key in ukKeys) {
          expect(
            _extractPlaceholders(locales[code]![key]!),
            equals(_extractPlaceholders(locales['uk']![key]!)),
            reason: 'Placeholder mismatch for $code:$key',
          );
          if (code == 'en' || code == 'de') {
            final value = locales[code]![key]!;
            if (key == 'languages.uk' || key == 'languages.ru') continue;
            expect(
              cyrillicRegex.hasMatch(value),
              isFalse,
              reason: 'Cyrillic character leaked into $code.json at "$key": $value',
            );
          }
        }
      }

      // Scan lib/ for literal 'section.key'.tr( calls and verify existence
      final libDir = Directory('lib');
      final trCallRegex = RegExp(r"'([a-z0-9_]+\.[a-z0-9_.]+)'\.tr\(");
      final missing = <String>[];
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        for (final match in trCallRegex.allMatches(content)) {
          final key = match.group(1)!;
          if (!ukKeys.contains(key)) {
            missing.add('${entity.path}: $key');
          }
        }
      }
      expect(missing, isEmpty, reason: 'Missing .tr() keys: $missing');
    });
  });

  group('Phase 5: Service Name & UAH Currency Localization Helpers', () {
    test('SubscriptionPackageCatalog.localizeServiceName covers group/individual/split/legacy names', () {
      expect(
        SubscriptionPackageCatalog.localizeServiceName('Індивідуальні тренування для дорослих', 'de'),
        equals('Einzeltraining Erwachsene'),
      );
      expect(
        SubscriptionPackageCatalog.localizeServiceName('Індивідуальні тренування для дорослих', 'en'),
        equals('Adult Individual Training'),
      );
      expect(
        SubscriptionPackageCatalog.localizeServiceName('Індивідуальні тренування для дітей', 'de'),
        equals('Einzeltraining Kinder'),
      );
      expect(
        SubscriptionPackageCatalog.localizeServiceName('Спліт-тренування (2 особи)', 'de'),
        equals('Split-Training (2 Personen)'),
      );
      expect(
        SubscriptionPackageCatalog.localizeServiceName('Плавання для дорослих', 'de'),
        equals('Erwachsenenschwimmen'),
      );
      expect(
        SubscriptionPackageCatalog.localizeServiceName('Дитяча група', 'de'),
        equals('Kindergruppe'),
      );
      expect(
        SubscriptionPackageCatalog.localizeServiceName('Аквааеробіка', 'en'),
        equals('Aqua Aerobics'),
      );
      expect(
        SubscriptionPackageCatalog.localizeServiceName('Стрибки', 'en'),
        equals('Diving'),
      );
      expect(
        SubscriptionPackageCatalog.localizeServiceName('kyiv_adult_8', 'de'),
        equals('Erwachsenen-Abo (8 Einheiten)'),
      );
    });

    test('SubscriptionPackage.localizedCurrencySymbol uses ₴ in en/de for UAH and грн in uk/ru', () {
      const kyivPkg = SubscriptionPackage(
        id: 'kyiv_adult_8',
        name: 'Абонемент для дорослих (8 занять)',
        branchId: 'kyiv',
        price: 3400,
        currency: 'UAH',
        currencySymbol: 'грн',
        classes: 8,
        validityDays: 30,
        isAdult: true,
      );
      const viennaPkg = SubscriptionPackage(
        id: 'vienna_adult_8',
        name: 'Абонемент для дорослих (8 занять)',
        branchId: 'vienna',
        price: 160,
        currency: 'EUR',
        currencySymbol: '€',
        classes: 8,
        validityDays: 30,
        isAdult: true,
      );

      expect(kyivPkg.localizedCurrencySymbol('uk'), equals('грн'));
      expect(kyivPkg.localizedCurrencySymbol('ru'), equals('грн'));
      expect(kyivPkg.localizedCurrencySymbol('en'), equals('₴'));
      expect(kyivPkg.localizedCurrencySymbol('de'), equals('₴'));
      expect(kyivPkg.formatLocalizedPrice('de'), contains('₴'));
      expect(kyivPkg.formatLocalizedPrice('de'), isNot(contains('грн')));
      expect(viennaPkg.localizedCurrencySymbol('de'), equals('€'));
      expect(viennaPkg.formatLocalizedPrice('de'), contains('€'));
    });
  });

  group('Phase 5: Narrow 320dp/360dp + 1.15x Font Scale Overflow Guards', () {
    Future<void> pumpInViewport(
      WidgetTester tester, {
      required Size viewport,
      required Locale locale,
      required Widget child,
    }) async {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: const [Locale('uk'), Locale('en'), Locale('de'), Locale('ru')],
          path: 'assets/translations',
          assetLoader: const _DiskJsonAssetLoader(),
          fallbackLocale: const Locale('uk'),
          startLocale: locale,
          saveLocale: false,
          useOnlyLangCode: true,
          child: ProviderScope(
            overrides: [
              sharedPrefsProvider.overrideWithValue(prefs),
            ],
            child: Builder(
              builder: (context) => MaterialApp(
                localizationsDelegates: context.localizationDelegates,
                supportedLocales: context.supportedLocales,
                locale: context.locale,
                home: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(1.15),
                  ),
                  child: Scaffold(body: Center(child: child)),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final lang in const ['uk', 'de', 'en']) {
      testWidgets('LegalLinksFooter fits without overflow at 320dp + 1.15x in "$lang"', (tester) async {
        await pumpInViewport(
          tester,
          viewport: const Size(320, 720),
          locale: Locale(lang),
          child: const SizedBox(
            width: 300,
            child: LegalLinksFooter(showConsentPrefix: true),
          ),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('OwnerPayoutItemCard localizes Адміністратор Відень and fits at 360dp + 1.15x in DE', (tester) async {
      await pumpInViewport(
        tester,
        viewport: const Size(360, 780),
        locale: const Locale('de'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: OwnerPayoutItemCard(
            item: const <String, dynamic>{
              'id': 'admin_vienna',
              'role': 'admin',
              'name': 'Адміністратор Відень',
              'avatarUrl': '',
              'earnedSum': 1200,
              'scheduledSum': 1200,
              'conductedTotal': 0,
              'conductedG': 0,
              'conductedI': 0,
              'conductedS': 0,
              'phone': '+43 664 0000000',
              'loginId': 'admin.vienna',
              'rateGroup': 0,
              'rateIndividual': 0,
              'rateSplit': 0,
              'adminSalary': 1200,
              'branchId': 'vienna',
              'currency': '€',
              'isPaid': false,
              'payoutDocId': null,
            },
            periodName: 'Dezember 2026',
            themeConfig: AppThemeConfig.allPresets.first,
            onEditSalary: () {},
            onRecordPayout: () {},
            onCancelPayout: (_) {},
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Адміністратор'), findsNothing);
      expect(find.textContaining('Administrator'), findsOneWidget);
    });
  });
}
