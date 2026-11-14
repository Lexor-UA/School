import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/config/app_environment.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/core/router/app_router.dart';
import 'package:swimming_school_app/core/services/push_notification_service.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/presentation/onboarding_screen.dart';
import 'package:swimming_school_app/features/payment/models/branch_payment_config.dart';
import 'package:swimming_school_app/features/payment/models/payment_receipt.dart';
import 'package:swimming_school_app/features/payment/models/payment_transaction.dart';
import 'package:swimming_school_app/features/payment/services/branch_payment_service.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_invitation_service.dart';
import 'package:swimming_school_app/features/tenancy/utils/branch_timezone_helper.dart';
import 'package:swimming_school_app/firebase_options.dart';

class _PhaseDAuthController extends AuthController {
  final AppUser? _user;
  _PhaseDAuthController(this._user);

  @override
  AppUser? build() => _user;
}

class _RealJsonAssetLoader extends AssetLoader {
  const _RealJsonAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

List<String> _flattenKeys(Map<String, dynamic> map, [String prefix = '']) {
  final keys = <String>[];
  for (final entry in map.entries) {
    final fullKey = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
    final val = entry.value;
    if (val is Map<String, dynamic>) {
      keys.addAll(_flattenKeys(val, fullKey));
    } else {
      keys.add(fullKey);
    }
  }
  keys.sort();
  return keys;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  tearDown(() {
    BranchInvitationService.removeBranch('warsaw');
    BranchPaymentConfig.removeBranchConfig('warsaw');
    BranchTimezoneHelper.removeBranchTimezone('miami_branch');
  });

  group('Phase D.1: Native Push Channels, Multi-Device FCM & Tap Routing', () {
    test('AndroidManifest, iOS configurations, and Web Service Worker declare push & deep-link infrastructure', () {
      final androidManifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(androidManifest, contains('android.permission.POST_NOTIFICATIONS'));
      expect(
        androidManifest,
        contains('com.google.firebase.messaging.default_notification_channel_id'),
      );
      expect(androidManifest, contains('high_importance_channel'));
      expect(androidManifest, contains('flutter_deeplinking_enabled'));
      expect(androidManifest, contains('android:scheme="cityswim"'));
      expect(androidManifest, contains('android:host="cityswim.app"'));

      final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(infoPlist, contains('FlutterDeepLinkingEnabled'));
      expect(infoPlist, contains('<string>cityswim</string>'));

      final entitlements = File('ios/Runner/Runner.entitlements').readAsStringSync();
      expect(entitlements, contains('aps-environment'));
      expect(entitlements, contains('com.apple.developer.applesignin'));

      final webSw = File('web/firebase-messaging-sw.js');
      expect(webSw.existsSync(), isTrue);
      expect(webSw.readAsStringSync(), contains('onBackgroundMessage'));

      final assetLinks = jsonDecode(
        File('web/.well-known/assetlinks.json').readAsStringSync(),
      ) as List<dynamic>;
      expect(assetLinks, isNotEmpty);

      final aasa = jsonDecode(
        File('web/.well-known/apple-app-site-association').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(aasa.containsKey('applinks'), isTrue);
    });

    test('PushNotificationService.resolveTargetRouteForPayload enforces RBAC and maps chat dialogs cleanly', () {
      const adminUser = AppUser(
        id: 'admin_vienna',
        name: 'Admin Vienna',
        role: UserRole.admin,
        branchId: 'vienna',
        branchIds: ['vienna'],
      );
      const parentUser = AppUser(
        id: 'parent_1',
        name: 'Parent',
        role: UserRole.parent,
        branchId: 'kyiv',
        branchIds: ['kyiv'],
      );

      // Admin tapping support chat push opens the specific dialog
      expect(
        PushNotificationService.resolveTargetRouteForPayload(
          {
            'type': 'chat_push',
            'actionType': 'chat',
            'dialogId': 'support_u1',
            'senderId': 'u1',
          },
          adminUser,
        ),
        equals('/admin/chat?dialogId=support_u1&clientId=u1'),
      );

      // Parent attempting to follow a crafted explicit /owner route in push data is redirected to /parent
      expect(
        PushNotificationService.resolveTargetRouteForPayload(
          {'route': '/owner'},
          parentUser,
        ),
        equals('/parent'),
      );

      // Unauthenticated tap safely lands on login screen without crash
      expect(
        PushNotificationService.resolveTargetRouteForPayload(
          {'type': 'chat_push'},
          null,
        ),
        equals('/?skipSplash=true'),
      );
    });

    test('Backend index.js collectUserFcmTokens deduplicates multi-device tokens and getLiqPayReturnPageI18n localizes all 4 languages', () async {
      const script = r'''
const assert = require('assert');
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

const tokens = h.collectUserFcmTokens({
  fcmToken: 'tok_ios_1',
  fcmTokens: ['tok_ios_1', '  tok_android_2 ', '', null, 'tok_web_3'],
});
assert.deepStrictEqual(tokens, ['tok_ios_1', 'tok_android_2', 'tok_web_3']);
assert.deepStrictEqual(h.collectUserFcmTokens(null), []);

assert.strictEqual(h.getLiqPayReturnPageI18n('uk').lang, 'uk');
assert.strictEqual(h.getLiqPayReturnPageI18n('en').lang, 'en');
assert.strictEqual(h.getLiqPayReturnPageI18n('de-AT').lang, 'de');
assert.strictEqual(h.getLiqPayReturnPageI18n('ru').lang, 'ru');
console.log('INDEX_D1_OK');
''';

      final res = await Process.run(
        'node',
        ['-e', script],
        workingDirectory: Directory.current.path,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      expect(res.exitCode, equals(0), reason: 'stderr: ${res.stderr}');
      expect(res.stdout.toString(), contains('INDEX_D1_OK'));
    });
  });

  group('Phase D.2: Custom-Scheme & Universal/App Link Deep Link Routing', () {
    test('normalizeIncomingDeepLinkUri & BranchInvitationService resolve 3rd-branch QR links and payment returns', () {
      final warsaw = Branch(
        id: 'warsaw',
        organizationId: 'cityswim',
        name: 'CitySwim Warsaw',
        city: 'Warsaw',
        country: 'PL',
        timezone: 'Europe/Warsaw',
        currency: 'PLN',
        currencySymbol: 'zł',
        paymentProvider: 'bank_transfer',
        defaultLanguage: 'en',
        createdAt: DateTime(2026, 1, 1),
      );
      BranchInvitationService.registerBranch(warsaw);

      expect(
        BranchInvitationService.resolveBranchFromUrlOrCode('cityswim://register/warsaw'),
        equals('warsaw'),
      );
      expect(
        BranchInvitationService.resolveBranchFromUrlOrCode('https://cityswim.app/register/warsaw'),
        equals('warsaw'),
      );

      expect(
        normalizeIncomingDeepLinkUri(Uri.parse('cityswim://register/warsaw')),
        equals('/register/warsaw'),
      );
      expect(
        normalizeIncomingDeepLinkUri(
          Uri.parse('cityswim://payment/return?order_id=ord_kyiv_123'),
        ),
        equals('/payment/return?order_id=ord_kyiv_123'),
      );
      expect(
        normalizeIncomingDeepLinkUri(
          Uri.parse('https://cityswim.app/register/vienna?ref=qr'),
        ),
        equals('/register/vienna?ref=qr'),
      );

      // Payment return deep link routes authenticated parent straight to /parent
      const parentUser = AppUser(
        id: 'p1',
        name: 'Anna',
        role: UserRole.parent,
      );
      expect(
        resolveRouteGuardRedirect(
          matchedLocation: '/payment/return',
          user: parentUser,
        ),
        equals('/parent'),
      );
      expect(
        resolveRouteGuardRedirect(
          matchedLocation: '/payment/return',
          user: null,
        ),
        equals('/?skipSplash=true'),
      );
    });
  });

  group('Phase D.3: AppEnvironmentConfig Staging Isolation & STRICT_ENV_ISOLATION Guard', () {
    test('Staging isolates to custom Firebase project and throws StateError under STRICT_ENV_ISOLATION if pointing to prod', () {
      const baseProd = DefaultFirebaseOptions.web;

      // 1. Prod -> no non-prod banner
      expect(
        AppEnvironmentConfig.nonProductionBannerText(
          environmentOverride: AppEnvironment.prod,
          baseOptionsOverride: baseProd,
        ),
        isNull,
      );

      // 2. Staging without custom project -> allowed when strict=false with warning badge, blocked when strict=true
      expect(
        AppEnvironmentConfig.nonProductionBannerText(
          environmentOverride: AppEnvironment.staging,
          baseOptionsOverride: baseProd,
        ),
        equals('STAGING • SHARED-DB'),
      );

      expect(
        () => AppEnvironmentConfig.resolveFirebaseOptions(
          environmentOverride: AppEnvironment.staging,
          baseOptionsOverride: baseProd,
          strictIsolationOverride: true,
        ),
        throwsStateError,
      );

      // 3. Staging with dedicated project -> passes strict=true and rewrites bucket & authDomain
      final isolatedOpts = AppEnvironmentConfig.resolveFirebaseOptions(
        environmentOverride: AppEnvironment.staging,
        baseOptionsOverride: baseProd,
        projectIdOverride: 'city-swim-staging',
        apiKeyOverride: 'AIzaStagingKey',
        appIdOverride: '1:999:web:staging',
        messagingSenderIdOverride: '999',
        strictIsolationOverride: true,
      );
      expect(isolatedOpts.projectId, equals('city-swim-staging'));
      expect(isolatedOpts.storageBucket, equals('city-swim-staging.firebasestorage.app'));
      expect(isolatedOpts.authDomain, equals('city-swim-staging.firebaseapp.com'));
      expect(
        AppEnvironmentConfig.nonProductionBannerText(
          environmentOverride: AppEnvironment.staging,
          baseOptionsOverride: baseProd,
          projectIdOverride: 'city-swim-staging',
        ),
        equals('STAGING'),
      );
    });
  });

  group('Phase D.4 & D.5: 4-Locale Parity, Clean Production Receipts, US/EU DST & 3-Branch Onboarding Widget', () {
    test('uk.json, en.json, de.json, and ru.json have 100% key parity with dead XP keys removed and chat push keys added', () {
      final ukMap =
          jsonDecode(File('assets/translations/uk.json').readAsStringSync())
              as Map<String, dynamic>;
      final ukKeys = _flattenKeys(ukMap);

      expect(ukKeys, contains('chat.push_from_coach_named'));
      expect(ukKeys, contains('chat.photo_attachment'));
      expect(ukKeys.contains('parent.xp'), isFalse);
      expect(ukKeys.contains('coach.bonus_xp_btn'), isFalse);
      expect(ukKeys.contains('coach.to_next_level'), isFalse);

      for (final locale in ['en', 'de', 'ru']) {
        final map = jsonDecode(
          File('assets/translations/$locale.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        final keys = _flattenKeys(map);
        expect(keys, equals(ukKeys), reason: 'Key parity mismatch in $locale.json');
      }
    });

    test('Production LiqPay and IBAN receipts omit (ТЕСТ)/(Mock) markers across all 4 languages', () {
      final service = BranchPaymentService();
      final kyivPkg = SubscriptionPackageCatalog.getById('kyiv_month_8')!;

      final prodReceipt = service.buildReceiptFromLiqPayOrder(
        orderData: {
          'paymentDocId': 'pay_live_1',
          'clientId': 'u_1',
          'clientName': 'Оксана Мельник',
          'transactionId': 'TX-KYIV-LIVE-001',
          'receiptNumber': 'REC-CS-UA-001',
          'paymentMethod': 'card',
          'liqpayStatus': 'success',
        },
        package: kyivPkg,
      );

      expect(prodReceipt.isTestMode, isFalse);
      for (final lang in ['uk', 'en', 'de', 'ru']) {
        final text = prodReceipt.formatPlainText(langCode: lang);
        expect(text.contains('Mock'), isFalse, reason: 'Unexpected Mock in $lang receipt');
        expect(text.contains('(ТЕСТ)'), isFalse, reason: 'Unexpected (ТЕСТ) in $lang receipt');
        expect(text.contains('(TEST)'), isFalse, reason: 'Unexpected (TEST) in $lang receipt');
      }

      // Pending IBAN receipt shows pending bank confirmation status instead of paid test
      final pendingTx = PaymentTransaction(
        id: 'pay_iban_1',
        branchId: 'vienna',
        clientId: 'u_v1',
        clientName: 'Lukas Gruber',
        packageId: 'vienna_monat_8',
        packageName: '8 Einheiten',
        amount: 130,
        currency: 'EUR',
        currencySymbol: '€',
        paymentGateway: 'BankTransfer',
        status: PaymentStatus.pending,
        transactionId: 'TX-VIE-BANK-1',
        receiptNumber: 'REC-VIE-REQ-1',
        paymentMethod: 'bank_transfer',
        createdAt: DateTime(2026, 11, 12, 10, 0),
        metadata: const {'isMockPayment': false},
      );
      final pendingReceipt = PaymentReceipt.fromTransaction(
        transaction: pendingTx,
        config: BranchPaymentConfig.vienna,
      );
      expect(pendingReceipt.isTestMode, isFalse);
      expect(
        pendingReceipt.formatPlainText(langCode: 'de'),
        contains('WARTET AUF BANKBESTÄTIGUNG'),
      );
    });

    test('BranchTimezoneHelper separates North American DST from European DST during March and October transition gaps', () {
      BranchTimezoneHelper.registerBranchTimezone('miami_branch', 'America/New_York');

      // 2026-03-15 15:00 UTC -> US already switched to EDT (2nd Sun = Mar 8), EU still on winter time (last Sun = Mar 29)
      final marchGapUtc = DateTime.utc(2026, 3, 15, 15, 0);
      expect(
        BranchTimezoneHelper.getUtcOffset(marchGapUtc, 'miami_branch'),
        equals(const Duration(hours: -4)),
      );
      expect(
        BranchTimezoneHelper.getUtcOffset(marchGapUtc, 'vienna'),
        equals(const Duration(hours: 1)),
      );
      expect(
        BranchTimezoneHelper.getUtcOffset(marchGapUtc, 'kyiv'),
        equals(const Duration(hours: 2)),
      );

      // 2026-10-28 15:00 UTC -> EU already switched to winter time (last Sun = Oct 25), US still on EDT until Nov 1
      final octGapUtc = DateTime.utc(2026, 10, 28, 15, 0);
      expect(
        BranchTimezoneHelper.getUtcOffset(octGapUtc, 'miami_branch'),
        equals(const Duration(hours: -4)),
      );
      expect(
        BranchTimezoneHelper.getUtcOffset(octGapUtc, 'vienna'),
        equals(const Duration(hours: 1)),
      );
    });

    testWidgets('OnboardingScreen dynamically renders 3rd branch (Warsaw PLN zł) without overflow', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final warsaw = Branch(
        id: 'warsaw',
        organizationId: 'cityswim',
        name: 'CitySwim Warsaw',
        city: 'Warsaw',
        country: 'PL',
        timezone: 'Europe/Warsaw',
        currency: 'PLN',
        currencySymbol: 'zł',
        paymentProvider: 'bank_transfer',
        defaultLanguage: 'en',
        createdAt: DateTime(2026, 1, 1),
      );

      SharedPreferences.setMockInitialValues({
        'cached_custom_branches_v1': jsonEncode([warsaw.toJson()]),
      });
      final prefs = await SharedPreferences.getInstance();

      const parentUser = AppUser(
        id: 'u_new',
        name: 'Marek Kowalski',
        role: UserRole.parent,
        branchId: 'warsaw',
        branchIds: ['warsaw'],
      );

      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: const [Locale('uk'), Locale('en'), Locale('de'), Locale('ru')],
          path: 'assets/translations',
          assetLoader: const _RealJsonAssetLoader(),
          fallbackLocale: const Locale('uk'),
          startLocale: const Locale('en'),
          saveLocale: false,
          useOnlyLangCode: true,
          child: ProviderScope(
            overrides: [
              sharedPrefsProvider.overrideWithValue(prefs),
              authControllerProvider.overrideWith(() => _PhaseDAuthController(parentUser)),
            ],
            child: Builder(
              builder: (context) => MaterialApp(
                localizationsDelegates: context.localizationDelegates,
                supportedLocales: context.supportedLocales,
                locale: context.locale,
                home: const OnboardingScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.textContaining('Warsaw'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
