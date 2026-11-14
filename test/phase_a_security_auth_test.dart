import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swimming_school_app/core/config/app_environment.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/presentation/role_selection_screen.dart';
import 'package:swimming_school_app/features/auth/services/auth_account_linking_service.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/auth/services/auth_staff_lookup_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    AuthGatewayClient.debugTransportOverride = null;
  });

  group('Phase A.1 — Zero Hardcoded Credentials & @cityswim.app Elimination', () {
    test('lib/ contains zero hardcoded technical passwords, synthetic @cityswim.app logins, or deterministic TOTP seeds', () {
      final forbiddenPatterns = <String>[
        'owner123456',
        'kyiv123456',
        'vienna123456',
        'coach123456',
        'client123456',
        'lookup_session_2026',
        'cityswim_totp_seed_2026',
        'superadmin@cityswim.app',
        'owner@cityswim.app',
        'admin.kyiv@cityswim.app',
        'admin.vienna@cityswim.app',
        'coach.kyiv@cityswim.app',
        'coach.vienna@cityswim.app',
      ];

      final libDir = Directory('lib');
      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();

      expect(dartFiles, isNotEmpty);

      for (final file in dartFiles) {
        final content = file.readAsStringSync();
        for (final forbidden in forbiddenPatterns) {
          expect(
            content.contains(forbidden),
            isFalse,
            reason: 'Forbidden secret/backdoor "$forbidden" found in ${file.path}',
          );
        }
      }
    });

    test('lib/ never writes password or totpSecret fields into Firestore /users or /coaches', () {
      final libDir = Directory('lib');
      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => !f.path.replaceAll('\\', '/').endsWith('auth_gateway_client.dart'))
          .toList();

      for (final file in dartFiles) {
        final content = file.readAsStringSync();
        expect(
          RegExp(r"""['"]password['"]\s*:""").hasMatch(content),
          isFalse,
          reason: 'Direct Firestore password field write found in ${file.path}',
        );
        expect(
          RegExp(r"""['"]totpSecret['"]\s*:""").hasMatch(content),
          isFalse,
          reason: 'Direct Firestore totpSecret field write found in ${file.path}',
        );
      }
    });
  });

  group('Phase A.2 — Verified-Email & Anti-Hijack Account Linking Guards', () {
    test('canAutoMergeByEmail requires emailVerified == true or trusted OAuth provider', () {
      const targetParent = {
        'role': 'parent',
        'email': 'victim@example.com',
      };

      // Unverified email/password registration MUST NOT merge into existing profile!
      expect(
        AuthAccountLinkingService.canAutoMergeByEmail(
          targetParent,
          emailVerified: false,
          providerIds: const ['password'],
        ),
        isFalse,
      );

      // Verified email CAN merge into matching parent profile
      expect(
        AuthAccountLinkingService.canAutoMergeByEmail(
          targetParent,
          emailVerified: true,
          providerIds: const ['password'],
        ),
        isTrue,
      );

      // Trusted Google / Apple OAuth provider CAN merge into matching parent profile
      expect(
        AuthAccountLinkingService.canAutoMergeByEmail(
          targetParent,
          emailVerified: false,
          providerIds: const ['google.com'],
        ),
        isTrue,
      );
      expect(
        AuthAccountLinkingService.canAutoMergeByEmail(
          targetParent,
          emailVerified: false,
          providerIds: const ['apple.com'],
        ),
        isTrue,
      );

      // Staff profile MUST NEVER be merged by email even if verified
      for (final staffRole in ['owner', 'admin', 'coach', 'superAdmin']) {
        expect(
          AuthAccountLinkingService.canAutoMergeByEmail(
            {'role': staffRole, 'email': 'staff@example.com'},
            emailVerified: true,
            providerIds: const ['google.com'],
          ),
          isFalse,
        );
      }
    });

    test('AuthController.canAutoMergeByEmail delegates consistently', () {
      expect(
        AuthController.canAutoMergeByEmail(
          {'role': 'parent', 'email': 'user@example.com'},
          emailVerified: false,
          providerIds: const ['password'],
        ),
        isFalse,
      );
      expect(
        AuthController.canAutoMergeByEmail(
          {'role': 'parent', 'email': 'user@example.com'},
          emailVerified: true,
          providerIds: const ['password'],
        ),
        isTrue,
      );
    });
  });

  group('Phase A.3 — Dynamic Staff Identifier Detection & Gateway Client', () {
    test('isStaffLoginIdentifier recognizes owner, coaches, and dynamic 3rd+ branch admins', () {
      expect(AuthStaffLookupService.isStaffLoginIdentifier('owner'), isTrue);
      expect(AuthStaffLookupService.isStaffLoginIdentifier('admin'), isTrue);
      expect(AuthStaffLookupService.isStaffLoginIdentifier('admin_kyiv'), isTrue);
      expect(AuthStaffLookupService.isStaffLoginIdentifier('admin_vienna'), isTrue);
      expect(AuthStaffLookupService.isStaffLoginIdentifier('admin_warsaw'), isTrue);
      expect(AuthStaffLookupService.isStaffLoginIdentifier('admin.warsaw@cityswim.at'), isTrue);
      expect(AuthStaffLookupService.isStaffLoginIdentifier('coach1'), isTrue);
      expect(AuthStaffLookupService.isStaffLoginIdentifier('coach15'), isTrue);

      expect(AuthStaffLookupService.isStaffLoginIdentifier('client1'), isFalse);
      expect(AuthStaffLookupService.isStaffLoginIdentifier('parent@gmail.com'), isFalse);
      expect(AuthStaffLookupService.isStaffLoginIdentifier('+380685566322'), isFalse);
    });

    test('AuthGatewayClient routes manageCredentials, inviteFamilyPartner, and graduateChildToAdult payloads cleanly', () async {
      final capturedCalls = <Map<String, dynamic>>[];
      AuthGatewayClient.debugTransportOverride = (payload, {bool requireAuth = false}) async {
        capturedCalls.add({...payload, '_requireAuth': requireAuth});
        if (payload['action'] == 'inviteFamilyPartner') {
          return {'ok': true, 'targetUserName': 'Олена Коваленко'};
        }
        if (payload['action'] == 'graduateChildToAdult') {
          return {
            'ok': true,
            'targetUserId': 'adult_123',
            'assignedLoginId': 'client42',
            'totalTransferredClasses': 5,
          };
        }
        return {'ok': true};
      };

      await AuthGatewayClient.manageCredentials(
        targetUserId: 'coach_7',
        loginId: 'Coach7',
        password: 'NewStrongPassword!',
        role: 'coach',
        branchId: 'warsaw',
        branchIds: const ['warsaw'],
      );

      final inviteRes = await AuthGatewayClient.inviteFamilyPartner(
        rawPhone: '+380 (67) 111-22-33',
        inviteCode: 'SWIM99',
        senderName: 'Ігор',
        title: 'Сімейне запрошення',
        message: 'Приєднуйтесь до сімʼї',
      );
      expect(inviteRes.error, isNull);
      expect(inviteRes.targetUserName, equals('Олена Коваленко'));

      final adultId = await AuthGatewayClient.graduateChildToAdult(
        childId: 'child_16yo',
        cleanPhone: '+380671112233',
        password: 'AdultPass123',
      );
      expect(adultId, equals('adult_123'));

      expect(capturedCalls.length, equals(3));
      expect(capturedCalls[0]['action'], equals('manageCredentials'));
      expect(capturedCalls[0]['loginId'], equals('coach7'));
      expect(capturedCalls[0]['_requireAuth'], isTrue);
      expect(capturedCalls[1]['action'], equals('inviteFamilyPartner'));
      expect(capturedCalls[2]['action'], equals('graduateChildToAdult'));
    });

    test('AppEnvironment enum distinguishes prod from staging and dev', () {
      expect(AppEnvironment.parse('prod').isProduction, isTrue);
      expect(AppEnvironment.parse('staging').isProduction, isFalse);
      expect(AppEnvironment.parse('dev').isProduction, isFalse);
    });

    test('RoleSelectionScreen.shouldAutoLoginOnColdStart blocks unfinished parent drafts and allows completed accounts', () {
      const unfinishedParent = AppUser(
        id: 'u_draft',
        name: 'Oleksandr Spiian',
        role: UserRole.parent,
      );
      const completedParent = AppUser(
        id: 'u_done',
        name: 'Oleksandr Spiian',
        role: UserRole.parent,
        phone: '+380671112233',
      );
      const staffUser = AppUser(
        id: 'admin_vienna',
        name: 'Admin Vienna',
        role: UserRole.admin,
        branchId: 'vienna',
      );

      // Guest -> stay on login screen
      expect(
        RoleSelectionScreen.shouldAutoLoginOnColdStart(
          user: null,
          needsOnboardingPref: false,
        ),
        isFalse,
      );

      // Unfinished parent (needsOnboarding == true or missing phone when pref is null) -> stay on login screen
      expect(
        RoleSelectionScreen.shouldAutoLoginOnColdStart(
          user: unfinishedParent,
          needsOnboardingPref: true,
        ),
        isFalse,
      );
      expect(
        RoleSelectionScreen.shouldAutoLoginOnColdStart(
          user: unfinishedParent,
          needsOnboardingPref: null,
        ),
        isFalse,
      );

      // Completed parent -> auto-login allowed
      expect(
        RoleSelectionScreen.shouldAutoLoginOnColdStart(
          user: completedParent,
          needsOnboardingPref: false,
        ),
        isTrue,
      );
      expect(
        RoleSelectionScreen.shouldAutoLoginOnColdStart(
          user: unfinishedParent,
          needsOnboardingPref: false,
        ),
        isTrue,
      );

      // Staff -> auto-login allowed regardless of onboarding flag
      expect(
        RoleSelectionScreen.shouldAutoLoginOnColdStart(
          user: staffUser,
          needsOnboardingPref: true,
        ),
        isTrue,
      );
    });
  });

  group('Phase A.4 — Zero-Trust Firestore & Storage Security Rules Audit', () {
    test('firestore.rules and storage.rules enforce server-only secrets, verified RBAC, and chat/payment lockdown', () {
      final firestoreRules = File('firestore.rules').readAsStringSync();
      final firestoreRulesWithoutComments = firestoreRules
          .split('\n')
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      final storageRules = File('storage.rules').readAsStringSync();

      // 1. Zero @cityswim.app email regex privilege escalation in executable firestore.rules
      expect(firestoreRulesWithoutComments.contains('@cityswim.app'), isFalse);
      expect(firestoreRulesWithoutComments.contains(r'@cityswim\.app'), isFalse);

      // 2. Server-only collections locked to false AND root catch-all is false
      expect(firestoreRules.contains('match /user_secrets/{'), isTrue);
      expect(firestoreRules.contains('match /auth_rate_limits/{'), isTrue);
      expect(firestoreRules.contains('match /payment_secrets/{'), isTrue);
      expect(
        RegExp(r'match\s+/\{document=\*\*\}\s*\{\s*allow\s+read,\s*write:\s*if\s+false;', multiLine: true)
            .hasMatch(firestoreRules),
        isTrue,
        reason: 'Root fallback match /{document=**} must deny all so secret collections stay Admin-SDK only',
      );

      // 3. Explicit admin_logs and pools rules exist
      expect(firestoreRules.contains('match /admin_logs/{'), isTrue);
      expect(firestoreRules.contains('match /pools/{'), isTrue);

      // 4. Old /users takeover holes (mergedInto / password self-update) are gone
      expect(firestoreRules.contains("hasOnly(['mergedInto'"), isFalse);
      expect(firestoreRules.contains("hasOnly(['password'])"), isFalse);

      // 5. Storage rules guard firestore.exists before get() and cover /chats/{chatId}/{fileName}
      expect(storageRules.contains('firestore.exists('), isTrue);
      expect(storageRules.contains('match /chats/{chatId}/{fileName}'), isTrue);
      expect(storageRules.contains('match /avatars/{userId}/{fileName}'), isTrue);
    });
  });
}
