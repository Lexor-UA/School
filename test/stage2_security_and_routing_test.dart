import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:swimming_school_app/core/router/app_router.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/shared/utils/password_security_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Stage 2.1 — Firestore Security Rules Structural Hardening', () {
    late String rules;

    setUpAll(() {
      rules = File('firestore.rules').readAsStringSync();
    });

    test('blocks anonymous auth outside own recovery_<uid> chat and adds /coaches rules', () {
      expect(rules.contains('function isNonAnonymous()'), isTrue);
      expect(rules.contains("sign_in_provider != 'anonymous'"), isTrue);
      expect(rules.contains('match /coaches/{coachId}'), isTrue);
      expect(rules.contains("'recovery_' + request.auth.uid"), isTrue);
    });

    test('fixes broken isResourceOwnerOrFamily wildcard and protects /payouts', () {
      // Must never grant blanket ownership to all client.*@cityswim.app accounts
      expect(rules.contains(r'^client\..*@cityswim\.app$'), isFalse);

      // /payouts must be strictly locked to Owner / SuperAdmin (no coaches, admins, or parents)
      final payoutsIndex = rules.indexOf('match /payouts/{payoutId}');
      expect(payoutsIndex, greaterThan(0));
      final payoutsSlice = rules.substring(payoutsIndex, payoutsIndex + 160);
      expect(payoutsSlice.contains('allow read, write: if isOwner() || isSuperAdmin();'), isTrue);
      expect(payoutsSlice.contains('isStaff()'), isFalse);
    });
  });

  group('Stage 2.2 — Salted Password Hashing, Rehash & UI Masking', () {
    test('salted SHA-256 hashes never collide and maskForDisplay hides credentials', () {
      final hashA = PasswordSecurityHelper.hashPassword('SwimSecret2026');
      final hashB = PasswordSecurityHelper.hashPassword('SwimSecret2026');

      expect(hashA, startsWith('sha256\$'));
      expect(hashA, isNot(equals(hashB)));
      expect(PasswordSecurityHelper.needsRehash(hashA), isFalse);

      final legacyUnsalted = PasswordSecurityHelper.legacyHashPassword('SwimSecret2026');
      expect(PasswordSecurityHelper.verifyPassword('SwimSecret2026', legacyUnsalted), isTrue);
      expect(PasswordSecurityHelper.needsRehash(legacyUnsalted), isTrue);
      expect(PasswordSecurityHelper.needsRehash('1'), isTrue);

      expect(PasswordSecurityHelper.maskForDisplay(hashA), PasswordSecurityHelper.maskedPlaceholder);
      expect(PasswordSecurityHelper.maskForDisplay('1'), PasswordSecurityHelper.maskedPlaceholder);
      expect(PasswordSecurityHelper.maskForDisplay('myPlainPass'), PasswordSecurityHelper.maskedPlaceholder);
    });
  });

  group('Stage 2.3 — GoRouter RBAC Route Guards', () {
    const parentUser = AppUser(id: 'u_parent', name: 'Parent', role: UserRole.parent);
    const coachUser = AppUser(id: 'u_coach', name: 'Coach', role: UserRole.coach);
    const adminUser = AppUser(id: 'u_admin', name: 'Admin', role: UserRole.admin);
    const ownerUser = AppUser(id: 'u_owner', name: 'Owner', role: UserRole.owner);
    const superAdminUser = AppUser(id: 'u_super', name: 'Super', role: UserRole.superAdmin);

    test('unauthenticated user can open public routes but is redirected from all protected portals', () {
      expect(resolveRouteGuardRedirect(matchedLocation: '/', user: null), isNull);
      expect(resolveRouteGuardRedirect(matchedLocation: '/register/vienna', user: null), isNull);
      expect(resolveRouteGuardRedirect(matchedLocation: '/password-recovery', user: null), isNull);

      for (final protectedPath in [
        '/onboarding',
        '/parent',
        '/coach',
        '/admin',
        '/admin/chat',
        '/owner',
        '/owner/payouts',
        '/owner/staff',
        '/superadmin',
      ]) {
        expect(
          resolveRouteGuardRedirect(matchedLocation: protectedPath, user: null),
          '/?skipSplash=true',
          reason: 'Unauthenticated access to $protectedPath must be blocked',
        );
      }
    });

    test('parent cannot escalate to coach, admin, owner, or superadmin routes', () {
      expect(resolveRouteGuardRedirect(matchedLocation: '/parent', user: parentUser), isNull);
      expect(resolveRouteGuardRedirect(matchedLocation: '/onboarding', user: parentUser), isNull);

      expect(resolveRouteGuardRedirect(matchedLocation: '/coach', user: parentUser), '/parent');
      expect(resolveRouteGuardRedirect(matchedLocation: '/admin', user: parentUser), '/parent');
      expect(resolveRouteGuardRedirect(matchedLocation: '/admin/chat', user: parentUser), '/parent');
      expect(resolveRouteGuardRedirect(matchedLocation: '/owner', user: parentUser), '/parent');
      expect(resolveRouteGuardRedirect(matchedLocation: '/owner/payouts', user: parentUser), '/parent');
      expect(resolveRouteGuardRedirect(matchedLocation: '/superadmin', user: parentUser), '/parent');
    });

    test('coach and admin stay isolated from /owner and /superadmin', () {
      expect(resolveRouteGuardRedirect(matchedLocation: '/coach', user: coachUser), isNull);
      expect(resolveRouteGuardRedirect(matchedLocation: '/admin', user: coachUser), '/coach');
      expect(resolveRouteGuardRedirect(matchedLocation: '/owner', user: coachUser), '/coach');
      expect(resolveRouteGuardRedirect(matchedLocation: '/superadmin', user: coachUser), '/coach');

      expect(resolveRouteGuardRedirect(matchedLocation: '/admin', user: adminUser), isNull);
      expect(resolveRouteGuardRedirect(matchedLocation: '/admin/chat', user: adminUser), isNull);
      expect(resolveRouteGuardRedirect(matchedLocation: '/owner', user: adminUser), '/admin');
      expect(resolveRouteGuardRedirect(matchedLocation: '/owner/payouts', user: adminUser), '/admin');
      expect(resolveRouteGuardRedirect(matchedLocation: '/superadmin', user: adminUser), '/admin');
    });

    test('owner and superAdmin can access both /owner and /superadmin', () {
      expect(resolveRouteGuardRedirect(matchedLocation: '/owner', user: ownerUser), isNull);
      expect(resolveRouteGuardRedirect(matchedLocation: '/owner/payouts', user: ownerUser), isNull);
      expect(resolveRouteGuardRedirect(matchedLocation: '/superadmin', user: ownerUser), isNull);
      expect(resolveRouteGuardRedirect(matchedLocation: '/parent', user: ownerUser), '/owner');

      expect(resolveRouteGuardRedirect(matchedLocation: '/superadmin', user: superAdminUser), isNull);
      expect(resolveRouteGuardRedirect(matchedLocation: '/owner', user: superAdminUser), isNull);
      expect(resolveRouteGuardRedirect(matchedLocation: '/parent', user: superAdminUser), '/superadmin');
    });
  });

  group('Stage 2.4 — Anti-Hijack Phone Auto-Merge Guard', () {
    test('blocks hijacking staff accounts, already-onboarded clients, and mismatched emails', () {
      // Staff roles must NEVER be auto-merged by phone entry
      for (final staffRole in ['owner', 'admin', 'coach', 'superAdmin']) {
        expect(
          AuthController.canAutoMergeByUnverifiedPhone(
            {'role': staffRole, 'phone': '+380685566322'},
            currentUserEmail: 'attacker@gmail.com',
          ),
          isFalse,
          reason: 'Role $staffRole must never be auto-merged by unverified phone',
        );
      }

      // Already-onboarded client with a different or empty email must NEVER be hijacked
      expect(
        AuthController.canAutoMergeByUnverifiedPhone(
          {
            'role': 'parent',
            'phone': '+380685566322',
            'onboardingCompleted': true,
            'email': 'real.victim@gmail.com',
          },
          currentUserEmail: 'attacker@gmail.com',
        ),
        isFalse,
      );
      expect(
        AuthController.canAutoMergeByUnverifiedPhone(
          {
            'role': 'parent',
            'phone': '+380685566322',
            'onboardingCompleted': true,
          },
          currentUserEmail: 'attacker@gmail.com',
        ),
        isFalse,
      );

      // Already-merged stub must not be merged twice
      expect(
        AuthController.canAutoMergeByUnverifiedPhone(
          {
            'role': 'parent',
            'phone': '+380685566322',
            'mergedInto': 'some_uid',
          },
          currentUserEmail: 'parent@gmail.com',
        ),
        isFalse,
      );
    });

    test('blocks unverified reception stubs by phone and allows ONLY verified same-email re-linking (Variant A)', () {
      // Unverified reception-created stub (no personal email) must NOT auto-merge on raw phone entry
      expect(
        AuthController.canAutoMergeByUnverifiedPhone(
          {
            'role': 'parent',
            'phone': '+380685566322',
          },
          currentUserEmail: 'new.parent@gmail.com',
        ),
        isFalse,
      );

      // Reception stub with synthetic client.*@cityswim.app placeholder must NOT auto-merge on raw phone entry
      expect(
        AuthController.canAutoMergeByUnverifiedPhone(
          {
            'role': 'parent',
            'phone': '+380685566322',
            'email': 'client.client123@cityswim.app',
          },
          currentUserEmail: 'new.parent@gmail.com',
        ),
        isFalse,
      );

      // Verified same-email account re-authenticating IS permitted
      expect(
        AuthController.canAutoMergeByUnverifiedPhone(
          {
            'role': 'parent',
            'phone': '+380685566322',
            'onboardingCompleted': true,
            'email': 'verified.parent@gmail.com',
          },
          currentUserEmail: 'verified.parent@gmail.com',
        ),
        isTrue,
      );
    });
  });

  group('Stage 2.5 — Server-Side LiqPay Catalog Synchronization', () {
    test('functions/index.js KYIV_PACKAGE_CATALOG covers every paid Kyiv package', () {
      final jsContent = File('functions/index.js').readAsStringSync();
      final paidKyivPackages = SubscriptionPackageCatalog.kyivPackages.where((p) => p.price > 0);
      expect(paidKyivPackages, isNotEmpty);

      for (final pkg in paidKyivPackages) {
        expect(
          jsContent.contains('${pkg.id}: {'),
          isTrue,
          reason: 'Paid Kyiv package ${pkg.id} (${pkg.name}) must exist in functions/index.js KYIV_PACKAGE_CATALOG',
        );
        expect(
          jsContent.contains('price: ${pkg.price},'),
          isTrue,
          reason: 'Price ${pkg.price} for ${pkg.id} must match functions/index.js',
        );
      }

      // Free trial must NOT be billable in KYIV_PACKAGE_CATALOG
      expect(jsContent.contains('kyiv_trial: {'), isFalse);
      expect(jsContent.contains('validateLiqPaySettlementPayload'), isTrue);
      expect(jsContent.contains('reverseKyivOrderAndSubscription'), isTrue);
    });
  });
}

