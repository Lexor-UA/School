import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_quick_action_card.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/presentation/onboarding_screen.dart';
import 'package:swimming_school_app/features/owner/presentation/widgets/owner_payout_item_card.dart';
import 'package:swimming_school_app/features/owner/presentation/widgets/owner_staff_item_card.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/features/tenancy/presentation/branch_invitation_qr_dialog.dart';

class _TestFakeAuthController extends AuthController {
  final AppUser? _user;
  _TestFakeAuthController([this._user]);

  @override
  AppUser? build() => _user;
}

class _DiskJsonAssetLoader extends AssetLoader {
  const _DiskJsonAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

Map<String, String> _flattenMap(Map<String, dynamic> map, [String prefix = '']) {
  final out = <String, String>{};
  for (final entry in map.entries) {
    final fullKey = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
    if (entry.value is Map<String, dynamic>) {
      out.addAll(_flattenMap(entry.value as Map<String, dynamic>, fullKey));
    } else {
      out[fullKey] = '${entry.value}';
    }
  }
  return out;
}

void _expectNoEllipsisWidgets(WidgetTester tester) {
  for (final element in tester.allElements) {
    final widget = element.widget;
    // Skip Flutter SDK's internal InputDecorator hint/label Text widget inside TextField
    var isInsideSdkInputDecorator = false;
    element.visitAncestorElements((ancestor) {
      if (ancestor.widget is InputDecorator) {
        isInsideSdkInputDecorator = true;
        return false;
      }
      return true;
    });
    if (isInsideSdkInputDecorator) continue;

    if (widget is Text) {
      expect(
        widget.overflow,
        isNot(equals(TextOverflow.ellipsis)),
        reason: 'Found Text widget with TextOverflow.ellipsis: "${widget.data}"',
      );
    } else if (widget is RichText) {
      expect(
        widget.overflow,
        isNot(equals(TextOverflow.ellipsis)),
        reason: 'Found RichText widget with TextOverflow.ellipsis: "${widget.text.toPlainText()}"',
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

  group('1. Repo-Wide Anti-Ellipsis, File Ceiling & Translation Parity Guards', () {
    test('lib/ contains zero TextOverflow.ellipsis usages and every .dart file is <= 2000 lines', () {
      final libDir = Directory('lib');
      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();

      expect(dartFiles, isNotEmpty);

      for (final file in dartFiles) {
        final content = file.readAsStringSync();
        final lineCount = content.split('\n').length;
        expect(
          lineCount,
          lessThanOrEqualTo(2000),
          reason: '${file.path} exceeds 2000-line ceiling ($lineCount lines)',
        );
        expect(
          content.contains('TextOverflow.ellipsis'),
          isFalse,
          reason: 'Forbidden TextOverflow.ellipsis found in ${file.path}',
        );
      }
    });

    test('uk, en, de, ru translation files have 100% key parity and concise staff button copy', () {
      final locales = <String, Map<String, String>>{};

      for (final code in ['uk', 'en', 'de', 'ru']) {
        final file = File('assets/translations/$code.json');
        expect(file.existsSync(), isTrue);
        final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        locales[code] = _flattenMap(decoded);
      }

      final ukKeys = locales['uk']!.keys.toSet();
      for (final code in ['en', 'de', 'ru']) {
        final langKeys = locales[code]!.keys.toSet();
        expect(
          langKeys.difference(ukKeys),
          isEmpty,
          reason: '$code.json has extra keys missing in uk.json',
        );
        expect(
          ukKeys.difference(langKeys),
          isEmpty,
          reason: '$code.json is missing keys present in uk.json',
        );
      }

      expect(locales['uk']!['tenancy.qr_dialog.fullscreen_btn'], equals('На весь екран'));
      expect(locales['uk']!['tenancy.qr_dialog.copy_link_btn'], equals('Скопіювати посилання'));
    });
  });

  Future<void> pumpLocalizedViewport(
    WidgetTester tester, {
    required Size viewport,
    required Locale locale,
    required Widget child,
    AppUser? user,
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
            authControllerProvider.overrideWith(() => _TestFakeAuthController(user)),
          ],
          child: Builder(
            builder: (context) => MaterialApp(
              localizationsDelegates: context.localizationDelegates,
              supportedLocales: context.supportedLocales,
              locale: context.locale,
              home: Scaffold(body: child),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  group('2. BranchInvitationQrDialog («QR рецепції») Vertical Button Stack & Mobile Viewports', () {
    const ownerUser = AppUser(
      id: 'owner_1',
      name: 'Oleksandr Spiian',
      role: UserRole.owner,
      branchId: 'kyiv',
      branchIds: ['kyiv', 'vienna'],
    );

    for (final viewport in const [
      Size(360, 780),
      Size(375, 667),
      Size(393, 852),
      Size(430, 932),
    ]) {
      testWidgets(
        'renders cleanly without overflow or ellipsis on ${viewport.width.toInt()}x${viewport.height.toInt()} (UK)',
        (tester) async {
          await pumpLocalizedViewport(
            tester,
            viewport: viewport,
            locale: const Locale('uk'),
            user: ownerUser,
            child: const BranchInvitationQrDialog(initialBranchId: 'kyiv'),
          );

          expect(tester.takeException(), isNull);
          _expectNoEllipsisWidgets(tester);

          final fullscreenFinder = find.text('На весь екран');
          final copyFinder = find.text('Скопіювати посилання');
          expect(fullscreenFinder, findsOneWidget);
          expect(copyFinder, findsOneWidget);

          // Primary «На весь екран» button must be stacked vertically ABOVE «Скопіювати посилання»
          final fullscreenRect = tester.getRect(fullscreenFinder);
          final copyRect = tester.getRect(copyFinder);
          expect(
            fullscreenRect.top,
            lessThan(copyRect.top),
            reason: 'Primary fullscreen button must sit above secondary copy-link button',
          );
        },
      );
    }

    for (final lang in const ['en', 'de', 'ru']) {
      testWidgets(
        'renders cleanly on narrow 360x780 phone in locale "$lang"',
        (tester) async {
          await pumpLocalizedViewport(
            tester,
            viewport: const Size(360, 780),
            locale: Locale(lang),
            user: ownerUser,
            child: const BranchInvitationQrDialog(initialBranchId: 'vienna'),
          );

          expect(tester.takeException(), isNull);
          _expectNoEllipsisWidgets(tester);
        },
      );
    }
  });

  group('3. Staff Portal Cards & Grids on Narrow 360x780 Mobile Across All 4 Locales', () {
    for (final lang in const ['uk', 'en', 'de', 'ru']) {
      testWidgets(
        'AdminQuickActionCard 2-column grid + OwnerStaffItemCard + OwnerPayoutItemCard fit cleanly in "$lang"',
        (tester) async {
          final theme = AppThemeConfig.allPresets.first;
          final sampleCoachStaff = <String, dynamic>{
            'id': 'coach_vienna_1',
            'name': 'Maximilian von Habsburg-Lothringen',
            'role': 'coach',
            'avatarUrl': '',
            'earnedSum': 14850,
            'scheduledSum': 18400,
            'conductedTotal': 42,
            'conductedG': 20,
            'conductedI': 14,
            'conductedS': 8,
            'phone': '+43 664 1234567',
            'loginId': 'max.coach.vienna',
            'rateGroup': 35,
            'rateIndividual': 55,
            'rateSplit': 45,
            'adminSalary': 0,
            'branchId': 'vienna',
            'currency': '€',
            'isPaid': false,
          };

          await pumpLocalizedViewport(
            tester,
            viewport: const Size(360, 780),
            locale: Locale(lang),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Builder(
                builder: (context) => Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: AdminQuickActionCard(
                            icon: LucideIcons.qrCode,
                            label: 'admin.qr_reception'.tr(),
                            sublabel: 'admin.qr_reception_subtitle'.tr(),
                            accentColor: const Color(0xFF00E5FF),
                            onTap: () {},
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AdminQuickActionCard(
                            icon: LucideIcons.users,
                            label: 'admin.clients_menu'.tr(),
                            sublabel: 'admin.sub_base'.tr(),
                            accentColor: const Color(0xFF38BDF8),
                            onTap: () {},
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    OwnerStaffItemCard(
                      staff: sampleCoachStaff,
                      currencySymbol: '€',
                      availableBranches: [Branch.kyiv, Branch.vienna],
                      themeConfig: theme,
                      branchShortLabel: (b) => b.localizedCity(lang),
                      formatMoney: (amount, sym) => '$amount $sym',
                      formatLessonsCount: (cnt) => '$cnt',
                      onEditSalary: ({
                        required staffId,
                        required name,
                        required role,
                        required phone,
                        required loginId,
                        required password,
                        required rateGroup,
                        required rateIndividual,
                        required rateSplit,
                        required adminSalary,
                        required currencySymbol,
                      }) {},
                      onCopyCredentials: ({
                        required name,
                        required role,
                        required loginId,
                        required password,
                      }) {},
                    ),
                    OwnerPayoutItemCard(
                      item: sampleCoachStaff,
                      periodName: 'owner.month_current_tab'.tr(),
                      themeConfig: theme,
                      onEditSalary: () {},
                      onRecordPayout: () {},
                      onCancelPayout: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          _expectNoEllipsisWidgets(tester);
        },
      );
    }

    testWidgets('OnboardingScreen branch cards render full address without ellipsis on narrow 360x780 phone', (tester) async {
      const parentUser = AppUser(
        id: 'u_narrow_onboarding',
        name: 'Oleksandr Spiian',
        role: UserRole.parent,
        branchId: 'kyiv',
        branchIds: ['kyiv'],
      );

      await pumpLocalizedViewport(
        tester,
        viewport: const Size(360, 780),
        locale: const Locale('uk'),
        user: parentUser,
        child: const OnboardingScreen(),
      );

      expect(tester.takeException(), isNull);
      _expectNoEllipsisWidgets(tester);
    });
  });
}
