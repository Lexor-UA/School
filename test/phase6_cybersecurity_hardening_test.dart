import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/shared/utils/password_security_helper.dart';

void main() {
  group('Phase 6 — Enterprise Cybersecurity Hardening', () {
    test('PasswordSecurityHelper.generateSecureTemporaryPassword creates >=8 unambiguous chars', () {
      final p1 = PasswordSecurityHelper.generateSecureTemporaryPassword();
      final p2 = PasswordSecurityHelper.generateSecureTemporaryPassword(length: 4);
      final p3 = PasswordSecurityHelper.generateSecureTemporaryPassword(length: 12);

      expect(p1.length, 8);
      expect(p2.length, 8);
      expect(p3.length, 12);
      expect(p1, isNot(equals(p2)));
      expect(RegExp(r'^[A-Za-z0-9]+$').hasMatch(p1), isTrue);
    });

    test('No production sheet passes hardcoded "1" to manageCredentials or graduateChild', () {
      for (final path in [
        'lib/features/admin/presentation/add_client_sheet.dart',
        'lib/features/admin/presentation/add_coach_sheet.dart',
        'lib/features/admin/presentation/admin_clients_screen.dart',
        'lib/features/tenancy/controllers/tenancy_controller.dart',
        'lib/features/parent/presentation/graduate_child_sheet.dart',
        'lib/features/parent/controllers/children_controller.dart',
      ]) {
        final content = File(path).readAsStringSync();
        expect(
          RegExp(r"password:\s*'1'").hasMatch(content),
          isFalse,
          reason: '$path must not pass hardcoded password "1"',
        );
      }

      final ownerAddStaff = File(
        'lib/features/owner/presentation/owner_add_staff_sheet.dart',
      ).readAsStringSync();
      expect(ownerAddStaff.contains('List.generate(\n      10,'), isTrue);
    });

    test('Public /coaches writes never include phone, loginId, or salary rates', () {
      final addCoach = File(
        'lib/features/admin/presentation/add_coach_sheet.dart',
      ).readAsStringSync();
      final editCoach = File(
        'lib/features/admin/presentation/edit_coach_sheet.dart',
      ).readAsStringSync();
      final ownerAdd = File(
        'lib/features/owner/presentation/owner_add_staff_sheet.dart',
      ).readAsStringSync();
      final ownerEdit = File(
        'lib/features/owner/presentation/owner_edit_salary_sheet.dart',
      ).readAsStringSync();

      expect(addCoach.contains('Public /coaches') || addCoach.contains('public-safe coach fields'), isTrue);
      expect(editCoach.contains("db.collection('coaches').doc(widget.coachId).set(\n        {'name':"), isTrue);
      expect(ownerAdd.contains("db.collection('coaches').doc(docId).set({"), isTrue);
      expect(ownerEdit.contains(".collection('coaches')"), isFalse);
    });

    test('AuthGatewayClient.claimExistingClientProfile sends Variant A payload cleanly', () async {
      final captured = <Map<String, dynamic>>[];
      AuthGatewayClient.debugTransportOverride = (payload, {bool requireAuth = false}) async {
        captured.add({...payload, '_requireAuth': requireAuth});
        return {
          'ok': true,
          'user': {
            'id': 'claimed_uid',
            'role': 'parent',
            'name': 'Олена',
            'loginId': 'client15',
            'branchId': 'kyiv',
          },
        };
      };
      addTearDown(() => AuthGatewayClient.debugTransportOverride = null);

      final userMap = await AuthGatewayClient.claimExistingClientProfile(
        login: ' client15 ',
        password: ' StrongPass12 ',
      );

      expect(captured, hasLength(1));
      expect(captured.first['action'], 'claimExistingClientProfile');
      expect(captured.first['login'], 'client15');
      expect(captured.first['password'], 'StrongPass12');
      expect(captured.first['_requireAuth'], isTrue);
      expect(userMap['loginId'], 'client15');
    });

    test('functions/auth_gateway.js enforces scrypt, dual rate-limit, CORS allowlist, and claimExistingClientProfile', () {
      final js = File('functions/auth_gateway.js').readAsStringSync();
      expect(js.contains('.scryptSync('), isTrue);
      expect(js.contains('MIN_PASSWORD_LENGTH = 8'), isTrue);
      expect(js.contains('ACCOUNT_LOCKOUT_MAX_FAILURES'), isTrue);
      expect(js.contains('findMatchedTotpStep'), isTrue);
      expect(js.contains('lastUsedTotpStep'), isTrue);
      expect(js.contains('verifyIdToken(idToken, true)'), isTrue);
      expect(js.contains('revokeRefreshTokens('), isTrue);
      expect(js.contains('action === "claimExistingClientProfile"'), isTrue);
      expect(js.contains('cors: CORS_ALLOWLIST'), isTrue);
      expect(js.contains('cors: true'), isFalse);
      expect(js.contains('String(body.password || "1")'), isFalse);
    });

    test('functions/index.js enforces timingSafeEqual, server-owned IDs, checkRevoked, and CORS allowlist', () {
      final js = File('functions/index.js').readAsStringSync();
      expect(js.contains('crypto.timingSafeEqual'), isTrue);
      expect(js.contains('buildServerOrderTargetIds'), isTrue);
      expect(js.contains('pay_lq_'), isTrue);
      expect(js.contains('sub_lq_'), isTrue);
      expect(js.contains('order.subscriptionId ||'), isFalse);
      expect(js.contains('order.paymentDocId ||'), isFalse);
      expect(js.contains('verifyIdToken(idToken, true)'), isTrue);
      expect(js.contains('cors: CORS_ALLOWLIST'), isTrue);
      expect(js.contains('cors: true'), isFalse);
      expect(js.contains('/^[A-Za-z0-9_-]{6,100}\$/'), isTrue);
      expect(js.contains('exports.onChatMessagePushNotify = onDocumentCreated('), isTrue);
    });

    test('Client LiqPay orders, chat push batching, and branch switching stay aligned with hardened rules', () {
      final paymentSvc = File(
        'lib/features/payment/services/branch_payment_service.dart',
      ).readAsStringSync();
      final liqpayCreateSlice = paymentSvc.substring(
        paymentSvc.indexOf("collection('liqpay_orders').doc(orderId).set"),
        paymentSvc.indexOf('return orderId;'),
      );
      expect(liqpayCreateSlice.contains("'paymentDocId':"), isFalse);
      expect(liqpayCreateSlice.contains("'subscriptionId':"), isFalse);
      expect(liqpayCreateSlice.contains("'status': 'pending'"), isTrue);

      final chatRepo = File(
        'lib/features/chat/repositories/chat_repository.dart',
      ).readAsStringSync();
      expect(chatRepo.contains('canWriteClientNotif'), isTrue);

      final gatewayJs = File('functions/auth_gateway.js').readAsStringSync();
      expect(gatewayJs.contains('action === "switchClientBranch"'), isTrue);

      final authCtrl = File(
        'lib/features/auth/controllers/auth_controller.dart',
      ).readAsStringSync();
      expect(authCtrl.contains('AuthGatewayClient.switchClientBranch(newBranchId)'), isTrue);
    });

    test('storage.rules blocks recovery_guest and restricts /chats folder access', () {
      final rules = File('storage.rules').readAsStringSync();
      expect(rules.contains("role', '') != 'recovery_guest'"), isTrue);
      expect(rules.contains("recoveryOnly', false) != true"), isTrue);
      expect(rules.contains('function canAccessChatFolder(chatId)'), isTrue);
      expect(rules.contains('allow read: if isSignedInNonAnon() && canAccessChatFolder(chatId);'), isTrue);
      expect(rules.contains('firestore.exists(/databases/(default)/documents/users/\$(effectiveUserId()))'), isTrue);
    });

    test('firestore.rules enforces Phase 6 RBAC, payouts, families, notifications, classes & subscriptions locks', () {
      final rules = File('firestore.rules').readAsStringSync();
      expect(rules.contains('match /payouts/{payoutId}'), isTrue);
      expect(rules.contains('match /families/{familyId}'), isTrue);
      expect(rules.contains('match /family_connections/{connId}'), isTrue);
      expect(rules.contains('allow read: if isNonAnonymous();'), isFalse);
      expect(rules.contains('allow read, write: if isOwner() || isSuperAdmin();'), isTrue);
      expect(rules.contains('createdByUserId'), isTrue);
      expect(rules.contains("request.resource.data.userId == effectiveAuthUserId()"), isTrue);
      expect(rules.contains("!( 'subscriptionId' in request.resource.data )") || rules.contains("!('subscriptionId' in request.resource.data)"), isTrue);
    });

    test('firebase.json sets security headers and AndroidManifest disables backup & cleartext', () {
      final firebaseJson = jsonDecode(File('firebase.json').readAsStringSync()) as Map<String, dynamic>;
      final headers = (firebaseJson['hosting']['headers'] as List).cast<Map<String, dynamic>>();
      final wildcard = headers.firstWhere((h) => h['source'] == '**');
      final headerNames = (wildcard['headers'] as List)
          .cast<Map<String, dynamic>>()
          .map((e) => e['key'].toString())
          .toSet();
      expect(headerNames, containsAll([
        'Strict-Transport-Security',
        'X-Content-Type-Options',
        'X-Frame-Options',
        'Referrer-Policy',
        'Permissions-Policy',
      ]));

      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest.contains('android:allowBackup="false"'), isTrue);
      expect(manifest.contains('android:fullBackupContent="false"'), isTrue);
      expect(manifest.contains('android:usesCleartextTraffic="false"'), isTrue);
    });

    test('All 4 translation locales contain Variant A claim_card_* keys with zero Cyrillic in en/de', () {
      const keys = [
        'claim_card_btn',
        'claim_card_title',
        'claim_card_subtitle',
        'claim_card_login_hint',
        'claim_card_password_hint',
        'claim_card_submit',
        'claim_card_fill_error',
        'claim_card_success',
      ];
      final cyrillicRe = RegExp(r'[\u0400-\u04FF]');
      for (final locale in ['uk', 'en', 'de', 'ru']) {
        final raw = jsonDecode(
          File('assets/translations/$locale.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        final onboarding = raw['onboarding'] as Map<String, dynamic>;
        for (final k in keys) {
          final val = onboarding[k]?.toString() ?? '';
          expect(val.trim(), isNotEmpty, reason: 'Missing onboarding.$k in $locale');
          if (locale == 'en' || locale == 'de') {
            expect(cyrillicRe.hasMatch(val), isFalse, reason: 'Cyrillic found in $locale onboarding.$k');
          }
        }
      }
    });
  });
}
