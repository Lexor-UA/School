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
import 'package:swimming_school_app/features/auth/presentation/onboarding_screen.dart';
import 'package:swimming_school_app/features/auth/presentation/role_selection_screen.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';
import 'package:swimming_school_app/features/tenancy/models/white_label_config.dart';
import 'package:swimming_school_app/firebase_options.dart';

class _AuditFakeAuthController extends AuthController {
  final AppUser? _user;
  _AuditFakeAuthController([this._user]);

  @override
  AppUser? build() => _user;
}

class _AuditDiskJsonAssetLoader extends AssetLoader {
  const _AuditDiskJsonAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });
  group('iOS Visual, Assets & Functional Readiness Audit', () {
    test('1. Translation JSON files are valid and contain all essential keys', () {
      final translationDir = Directory('assets/translations');
      expect(translationDir.existsSync(), isTrue, reason: 'assets/translations directory must exist');

      final files = ['uk.json', 'en.json', 'de.json', 'ru.json'];
      for (final fileName in files) {
        final file = File('assets/translations/$fileName');
        expect(file.existsSync(), isTrue, reason: '$fileName must exist');

        final content = file.readAsStringSync();
        expect(content.isNotEmpty, isTrue, reason: '$fileName must not be empty');

        final Map<String, dynamic> jsonMap = json.decode(content);
        expect(jsonMap.containsKey('auth'), isTrue, reason: '$fileName must contain "auth" section');
        expect(jsonMap.containsKey('parent'), isTrue, reason: '$fileName must contain "parent" section');
        expect(jsonMap.containsKey('admin'), isTrue, reason: '$fileName must contain "admin" section');

        // Check key auth translations
        final authSection = jsonMap['auth'] as Map<String, dynamic>;
        expect(authSection.containsKey('staff_portal'), isTrue, reason: '$fileName auth missing staff_portal');
        expect(authSection.containsKey('login_google'), isTrue, reason: '$fileName auth missing login_google');
        expect(authSection.containsKey('welcome_back'), isTrue, reason: '$fileName auth missing welcome_back');
      }
    });

    test('2. All registered assets and iOS icons physically exist and are non-empty', () {
      final assets = [
        'assets/images/google_logo.png',
        'assets/images/logo_light.png',
        'assets/images/modern_matte_texture.jpg',
        'assets/images/new_background.jpg',
        'assets/images/sci_fi_swimmer_anatomy.jpg',
        'assets/icon/app_icon.jpg',
      ];

      for (final path in assets) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: 'Asset file $path must exist on disk');
        expect(file.lengthSync(), greaterThan(0), reason: 'Asset file $path must not be empty');
      }

      // Check iOS AppIcon set
      final iconDir = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
      expect(iconDir.existsSync(), isTrue, reason: 'iOS AppIcon asset set must exist');
      final contentsJson = File('ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json');
      expect(contentsJson.existsSync(), isTrue, reason: 'iOS AppIcon Contents.json must exist');
    });

    test('3. iOS Bundle ID and Firebase configuration alignment for iPhone builds', () {
      // 1. GoogleService-Info.plist check
      final googleServiceInfo = File('ios/Runner/GoogleService-Info.plist');
      expect(googleServiceInfo.existsSync(), isTrue, reason: 'GoogleService-Info.plist must exist for iOS build');
      final plistContent = googleServiceInfo.readAsStringSync();
      expect(plistContent.contains('<string>city.swim.school</string>'), isTrue,
          reason: 'GoogleService-Info.plist must have BUNDLE_ID city.swim.school');
      expect(plistContent.contains('<string>city-swim</string>'), isTrue,
          reason: 'GoogleService-Info.plist must point to city-swim Firebase project');

      // 2. DefaultFirebaseOptions check
      expect(DefaultFirebaseOptions.ios.iosBundleId, equals('city.swim.school'));
      expect(DefaultFirebaseOptions.ios.projectId, equals('city-swim'));

      // 3. Info.plist check
      final infoPlist = File('ios/Runner/Info.plist');
      expect(infoPlist.existsSync(), isTrue);
      final infoPlistContent = infoPlist.readAsStringSync();
      expect(infoPlistContent.contains('NSCameraUsageDescription'), isTrue,
          reason: 'Camera usage description required for QR scanner on iOS');
      expect(infoPlistContent.contains('NSPhotoLibraryUsageDescription'), isTrue,
          reason: 'Photo library usage description required for avatar upload on iOS');
      expect(infoPlistContent.contains('NSFaceIDUsageDescription'), isTrue,
          reason: 'Face ID usage description required for biometric login on iOS');

      // 4. project.pbxproj check
      final pbxproj = File('ios/Runner.xcodeproj/project.pbxproj');
      expect(pbxproj.existsSync(), isTrue);
      final pbxprojContent = pbxproj.readAsStringSync();
      expect(pbxprojContent.contains('PRODUCT_BUNDLE_IDENTIFIER = city.swim.school;'), isTrue);
      expect(pbxprojContent.contains('IPHONEOS_DEPLOYMENT_TARGET = 15.0;'), isTrue);
    });

    test('4. Visual Theme Consistency: Light Azure & Dark Ocean Contrast & Palettes', () {
      final dark = AppThemeConfig.darkOcean;
      final light = AppThemeConfig.lightAzure;

      // Dark Theme validation
      expect(dark.isDark, isTrue);
      expect(dark.scaffoldBg, isNotNull);
      expect(dark.cardBg, isNotNull);
      expect(dark.accentPrimary, isNotNull);
      expect(dark.textPrimary, isNotNull);
      expect(dark.bgGradient.length, greaterThanOrEqualTo(2));
      expect(dark.textPrimary.computeLuminance(), greaterThan(0.5),
          reason: 'Dark theme primary text should have high luminance for legibility');

      // Light Theme validation
      expect(light.isDark, isFalse);
      expect(light.scaffoldBg, isNotNull);
      expect(light.cardBg, isNotNull);
      expect(light.accentPrimary, isNotNull);
      expect(light.textPrimary, isNotNull);
      expect(light.bgGradient.length, greaterThanOrEqualTo(2));
      expect(light.textPrimary.computeLuminance(), lessThan(0.5),
          reason: 'Light theme primary text should have low luminance for contrast against light background');

      // Preset collection sanity
      expect(AppThemeConfig.allPresets.length, greaterThanOrEqualTo(2));
    });

    test('5. Multi-Tenancy Data & Currency Correctness across Vienna and Kyiv', () {
      final viennaBranch = Branch.vienna;
      final kyivBranch = Branch.kyiv;
      final viennaConfig = BranchConfig.viennaConfig;
      final kyivConfig = BranchConfig.kyivConfig;

      // Vienna Branch & Config
      expect(viennaBranch.id, equals('vienna'));
      expect(viennaBranch.currency, equals('EUR'));
      expect(viennaBranch.currencySymbol, equals('€'));
      expect(viennaBranch.timezone, equals('Europe/Vienna'));
      expect(viennaBranch.country, equals('AT'));
      expect(viennaBranch.defaultLanguage, equals('de'));
      expect(viennaConfig.locations.isNotEmpty, isTrue);
      expect(viennaConfig.locations.first.pools.isNotEmpty, isTrue);

      // Kyiv Branch & Config
      expect(kyivBranch.id, equals('kyiv'));
      expect(kyivBranch.currency, equals('UAH'));
      expect(kyivBranch.currencySymbol, equals('₴'));
      expect(kyivBranch.timezone, equals('Europe/Kyiv'));
      expect(kyivBranch.country, equals('UA'));
      expect(kyivBranch.defaultLanguage, equals('uk'));
      expect(kyivConfig.locations.isNotEmpty, isTrue);
      expect(kyivConfig.locations.first.pools.isNotEmpty, isTrue);
    });

    test('6. WhiteLabelConfig Theme and Brand Customization', () {
      final defaultWl = WhiteLabelConfig.citySwimDefault;
      expect(defaultWl.appName, equals('CitySwim'));
      expect(defaultWl.primaryColor, equals(const Color(0xFF00E5FF)));
      expect(defaultWl.supportEmail, contains('@'));
      expect(defaultWl.featuresEnabled['qrAttendance'], isTrue);
      expect(defaultWl.featuresEnabled['multiBranch'], isTrue);
    });

    Future<void> pumpRealScreen(
      WidgetTester tester, {
      required Size viewport,
      required Widget screen,
      AppUser? user,
      Locale startLocale = const Locale('uk'),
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
          assetLoader: const _AuditDiskJsonAssetLoader(),
          fallbackLocale: const Locale('uk'),
          startLocale: startLocale,
          saveLocale: false,
          useOnlyLangCode: true,
          child: ProviderScope(
            overrides: [
              sharedPrefsProvider.overrideWithValue(prefs),
              authControllerProvider.overrideWith(() => _AuditFakeAuthController(user)),
            ],
            child: Builder(
              builder: (context) => MaterialApp(
                localizationsDelegates: context.localizationDelegates,
                supportedLocales: context.supportedLocales,
                locale: context.locale,
                home: screen,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
    }

    testWidgets('7. iPhone SE Viewport (375x667) Real RoleSelectionScreen Overflow Prevention', (tester) async {
      await pumpRealScreen(
        tester,
        viewport: const Size(375, 667),
        screen: const RoleSelectionScreen(skipSplash: true),
      );
      expect(find.byType(RoleSelectionScreen), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Must not trigger RenderFlex overflow on iPhone SE');
    });

    testWidgets('8. iPhone 15/16 Viewport (393x852) Real RoleSelectionScreen Layout Sanity', (tester) async {
      await pumpRealScreen(
        tester,
        viewport: const Size(393, 852),
        screen: const RoleSelectionScreen(skipSplash: true),
        startLocale: const Locale('en'),
      );
      expect(find.byType(RoleSelectionScreen), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Must render without errors on iPhone 15');
    });

    testWidgets('9. iPhone Pro Max Viewport (430x932) Real OnboardingScreen Layout Sanity', (tester) async {
      const parentUser = AppUser(
        id: 'u_ios_pro_max',
        name: 'Anna Koval',
        role: UserRole.parent,
        branchId: 'kyiv',
        branchIds: ['kyiv'],
      );
      await pumpRealScreen(
        tester,
        viewport: const Size(430, 932),
        screen: const OnboardingScreen(),
        user: parentUser,
      );
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Must render without errors on iPhone Pro Max');
    });

    testWidgets('10. iPhone 17 Viewport (402x874 - 6.3") Real OnboardingScreen Layout Sanity (DE)', (tester) async {
      const viennaParent = AppUser(
        id: 'u_ios_17',
        name: 'Lukas Gruber',
        role: UserRole.parent,
        branchId: 'vienna',
        branchIds: ['vienna'],
      );
      await pumpRealScreen(
        tester,
        viewport: const Size(402, 874),
        screen: const OnboardingScreen(),
        user: viennaParent,
        startLocale: const Locale('de'),
      );
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Must render seamlessly on iPhone 17 display');
    });

    testWidgets('11. iPhone 17/18 Pro Max Viewport (440x956 - 6.9") Real RoleSelectionScreen Layout Sanity (RU)', (tester) async {
      await pumpRealScreen(
        tester,
        viewport: const Size(440, 956),
        screen: const RoleSelectionScreen(skipSplash: true),
        startLocale: const Locale('ru'),
      );
      expect(find.byType(RoleSelectionScreen), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Must render seamlessly on iPhone 17/18 Pro Max 6.9" display');
    });
  });
}


