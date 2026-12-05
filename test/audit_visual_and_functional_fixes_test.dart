import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_activity_log_sheet.dart';
import 'package:swimming_school_app/features/coach/models/qr_check_in_result.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/services/schedule_domain_engine.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';

Map<String, dynamic> _flattenJsonKeys(
  Map<String, dynamic> source, [
  String prefix = '',
]) {
  final out = <String, dynamic>{};
  source.forEach((key, value) {
    final fullKey = prefix.isEmpty ? key : '$prefix.$key';
    if (value is Map<String, dynamic>) {
      out.addAll(_flattenJsonKeys(value, fullKey));
    } else {
      out[fullKey] = value;
    }
  });
  return out;
}

void main() {
  group('F-6: QR Check-In double-scan protection in multi-child families', () {
    final targetClass = GroupClass(
      id: 'cls_kids_1',
      title: 'Дитяча група 6-9р',
      startTime: DateTime.utc(2026, 12, 1, 15, 0),
      endTime: DateTime.utc(2026, 12, 1, 16, 0),
      coachId: 'coach_1',
      coachName: 'Coach Test',
      maxCapacity: 8,
      category: 'Плавання (Діти)',
      lane: 'Доріжка 1',
      branchId: 'kyiv',
    );

    final familySub = Subscription(
      id: 'sub_child_1',
      userId: 'parent_1',
      totalClasses: 8,
      remainingClasses: 7,
      isActive: true,
      serviceName: 'Дитяча група 8 занять',
      ownerName: 'Марко',
      branchId: 'kyiv',
    );

    final twoChildrenMap = <String, String>{
      'child_1': 'Марко',
      'child_2': 'Софія',
    };

    test(
      'accidental second QR scan after pre-booked child attended returns alreadyAttended and never deducts walk-in pass for sibling',
      () {
        // First scan: child_1 is pre-booked, not yet attended
        final firstScan = ScheduleDomainEngine.evaluateQrCheckIn(
          targetClass: targetClass,
          subscription: familySub,
          liveRemainingClasses: 7,
          liveIsSubActive: true,
          initialAttendeeId: 'parent_1',
          initialStudentName: 'Parent One',
          liveEnrolledChildIds: const ['child_1'],
          liveAttendedChildIds: const [],
          liveBookedSubscriptions: const {'child_1': 'sub_child_1'},
          familyChildrenById: twoChildrenMap,
        );

        expect(firstScan.result.status, QrCheckInStatus.success);
        expect(firstScan.resolvedAttendeeId, 'child_1');
        expect(firstScan.passesDeducted, 0);
        expect(firstScan.updatedAttendedChildIds, ['child_1']);
        expect(firstScan.updatedEnrolledChildIds, ['child_1']);

        // Second scan (double-tap / camera bounce): child_1 is now attended, child_2 is NOT pre-booked
        final secondScan = ScheduleDomainEngine.evaluateQrCheckIn(
          targetClass: targetClass,
          subscription: familySub,
          liveRemainingClasses: 7,
          liveIsSubActive: true,
          initialAttendeeId: 'parent_1',
          initialStudentName: 'Parent One',
          liveEnrolledChildIds: firstScan.updatedEnrolledChildIds,
          liveAttendedChildIds: firstScan.updatedAttendedChildIds,
          liveBookedSubscriptions: firstScan.updatedBookedSubscriptions,
          familyChildrenById: twoChildrenMap,
        );

        expect(secondScan.result.status, QrCheckInStatus.alreadyAttended);
        expect(secondScan.resolvedAttendeeId, 'child_1');
        expect(secondScan.passesDeducted, 0);
        expect(secondScan.shouldUpdateClass, isFalse);
        expect(secondScan.shouldUpdateSubscription, isFalse);
        expect(secondScan.updatedRemainingClasses, 7);
        expect(secondScan.updatedEnrolledChildIds, ['child_1']);
      },
    );

    test('true walk-in with no pre-booking still checks in first child and deducts 1 pass', () {
      final walkIn = ScheduleDomainEngine.evaluateQrCheckIn(
        targetClass: targetClass,
        subscription: familySub,
        liveRemainingClasses: 7,
        liveIsSubActive: true,
        initialAttendeeId: 'parent_1',
        initialStudentName: 'Parent One',
        liveEnrolledChildIds: const [],
        liveAttendedChildIds: const [],
        liveBookedSubscriptions: const {},
        familyChildrenById: twoChildrenMap,
      );

      expect(walkIn.result.status, QrCheckInStatus.success);
      expect(walkIn.resolvedAttendeeId, 'child_1');
      expect(walkIn.passesDeducted, 1);
      expect(walkIn.updatedRemainingClasses, 6);
      expect(walkIn.updatedEnrolledChildIds, ['child_1']);
      expect(walkIn.updatedAttendedChildIds, ['child_1']);
    });
  });

  group('F-10: Exhausted subscriptions dashboard counter & IBAN branchId contract', () {
    test(
      'countExhaustedSubscriptionOwners counts deactivated 0-remaining subs unless owner renewed, and ignores pendingApproval',
      () {
        final subs = <Subscription>[
          // Client A exhausted their pass (isActive flipped to false when remaining hit 0)
          const Subscription(
            id: 's1',
            userId: 'u_a',
            totalClasses: 8,
            remainingClasses: 0,
            isActive: false,
            ownerName: 'Client A',
          ),
          // Client B exhausted an old pass, BUT already bought a fresh active pass -> not a debtor!
          const Subscription(
            id: 's2_old',
            userId: 'u_b',
            totalClasses: 8,
            remainingClasses: 0,
            isActive: false,
            ownerName: 'Client B',
          ),
          const Subscription(
            id: 's2_new',
            userId: 'u_b',
            totalClasses: 8,
            remainingClasses: 8,
            isActive: true,
            ownerName: 'Client B',
          ),
          // Client C has a pending IBAN transfer awaiting admin confirmation -> not counted as exhausted
          const Subscription(
            id: 's3_pending',
            userId: 'u_c',
            totalClasses: 8,
            remainingClasses: 0,
            isActive: false,
            pendingApproval: true,
            ownerName: 'Client C',
          ),
          // Client D has isActive: true, remainingClasses: 0
          const Subscription(
            id: 's4',
            userId: 'u_d',
            totalClasses: 4,
            remainingClasses: 0,
            isActive: true,
            ownerName: 'Client D',
          ),
        ];

        expect(countExhaustedSubscriptionOwners(subs), 2);
      },
    );

    test('confirmPendingSubscription writes branchId and organizationId onto /payments merge payload', () {
      final paymentServiceSource = File(
        'lib/features/payment/services/branch_payment_service.dart',
      ).readAsStringSync();
      expect(paymentServiceSource.contains("'branchId': branchId"), isTrue);
      expect(paymentServiceSource.contains("'organizationId': orgId"), isTrue);
    });

    test('partner subscription purchase passes partner ownerName as clientName (F-1)', () {
      final catalogSource = File(
        'lib/features/parent/presentation/widgets/parent_package_catalog_sheet.dart',
      ).readAsStringSync();
      expect(
        RegExp(
          r'clientName:\s*isPartner\s*\?\s*effectiveOwner\s*:\s*\(currentUser\?\.name\s*\?\?\s*effectiveOwner\)',
        ).hasMatch(catalogSource),
        isTrue,
      );
    });
  });

  group('F-7 & F-12: Store Account Deletion, Legal Links & Firestore Coach Rule', () {
    test('functions/auth_gateway.js implements deleteOwnAccount preserving past attendance & partner family', () {
      final gatewayJs = File('functions/auth_gateway.js').readAsStringSync();
      expect(gatewayJs.contains('action === "deleteOwnAccount"'), isTrue);
      expect(gatewayJs.contains('adminAuth.deleteUser'), isTrue);
      expect(gatewayJs.contains('remainingPartnerIds'), isTrue);
    });

    test('parent_profile_tab.dart and role_selection_screen.dart expose account deletion & legal URLs', () {
      final profileSource = File(
        'lib/features/parent/presentation/parent_profile_tab.dart',
      ).readAsStringSync();
      final authSource = File(
        'lib/features/auth/presentation/role_selection_screen.dart',
      ).readAsStringSync();
      final legalSheetSource = File(
        'lib/shared/widgets/legal_documents_sheet.dart',
      ).readAsStringSync();
      expect(profileSource.contains('parent.delete_account_btn'), isTrue);
      expect(profileSource.contains('LegalLinksFooter'), isTrue);
      expect(authSource.contains('LegalLinksFooter'), isTrue);
      expect(legalSheetSource.contains('common.privacy_policy'), isTrue);
      expect(legalSheetSource.contains('common.terms_of_service'), isTrue);
    });

    test('firestore.rules allows branch-scoped coaches to materialize recurring class docs on attendance', () {
      final rules = File('firestore.rules').readAsStringSync();
      expect(rules.contains('match /classes/{classId}'), isTrue);
      expect(rules.contains('(isAdmin() || isCoach())'), isTrue);
    });
  });

  group('V-6 & Repo Guardrails: Multi-language Activity Log, 4-locale parity & 0 ellipsis / <=2000 lines', () {
    test('AdminActivityLogSheetState classifies actions across UK, EN, DE, and RU', () {
      final theme = AppThemeConfig.darkOcean;

      // Destructive / Cancel
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Видалено абонемент клієнта'),
        LucideIcons.trash2,
      );
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Deleted subscription for Max'),
        LucideIcons.trash2,
      );
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Abonnement gelöscht'),
        LucideIcons.trash2,
      );
      expect(
        AdminActivityLogSheetState.resolveActionColor('Booking cancelled', theme),
        const Color(0xFFF43F5E),
      );

      // Payments / IBAN
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Payment confirmed (IBAN)'),
        LucideIcons.wallet,
      );
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Zahlung bestätigt'),
        LucideIcons.wallet,
      );
      expect(
        AdminActivityLogSheetState.resolveActionColor('Оплата підтверджена', theme),
        const Color(0xFF10B981),
      );

      // Subscriptions
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Assigned subscription Adult 8'),
        LucideIcons.creditCard,
      );
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Neues Abonnement zugewiesen'),
        LucideIcons.creditCard,
      );

      // Coaches
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Added coach Anna'),
        LucideIcons.award,
      );
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Trainer hinzugefügt'),
        LucideIcons.award,
      );

      // Clients / Swimmers
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Updated client profile'),
        LucideIcons.userCheck,
      );
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Neuer Schüler hinzugefügt'),
        LucideIcons.userCheck,
      );

      // Classes / Schedule
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Created recurring group'),
        LucideIcons.calendar,
      );
      expect(
        AdminActivityLogSheetState.resolveActionIcon('Training aktualisiert'),
        LucideIcons.calendar,
      );
    });

    test('all 4 translation files have 100% key parity and EN/DE contain zero Cyrillic characters', () {
      final uk = _flattenJsonKeys(
        jsonDecode(File('assets/translations/uk.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final en = _flattenJsonKeys(
        jsonDecode(File('assets/translations/en.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final de = _flattenJsonKeys(
        jsonDecode(File('assets/translations/de.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final ru = _flattenJsonKeys(
        jsonDecode(File('assets/translations/ru.json').readAsStringSync())
            as Map<String, dynamic>,
      );

      expect(en.keys.toSet(), equals(uk.keys.toSet()));
      expect(de.keys.toSet(), equals(uk.keys.toSet()));
      expect(ru.keys.toSet(), equals(uk.keys.toSet()));

      final cyrillicRegex = RegExp(r'[А-Яа-яІіЇїЄєҐґЁё]');
      for (final entry in en.entries) {
        expect(
          cyrillicRegex.hasMatch(entry.value.toString()),
          isFalse,
          reason: 'Cyrillic found in en.json key ${entry.key}: ${entry.value}',
        );
      }
      for (final entry in de.entries) {
        expect(
          cyrillicRegex.hasMatch(entry.value.toString()),
          isFalse,
          reason: 'Cyrillic found in de.json key ${entry.key}: ${entry.value}',
        );
      }
    });

    test('all lib/*.dart files have 0 TextOverflow.ellipsis and <= 2000 lines', () {
      final libDir = Directory('lib');
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        expect(
          content.contains('TextOverflow.ellipsis'),
          isFalse,
          reason: 'Forbidden TextOverflow.ellipsis found in ${entity.path}',
        );
        final lineCount = content.split('\n').length;
        expect(
          lineCount <= 2000,
          isTrue,
          reason: 'File ${entity.path} exceeds 2000 lines ($lineCount lines)',
        );
      }
    });

    test('Visual QA & Auth fixes: recovery guest rules, login hint, and zero Aquatix brand strings', () {
      final rules = File('firestore.rules').readAsStringSync();
      expect(rules, contains('function isRecoveryGuest()'));
      expect(rules, contains('!isRecoveryGuest()'));
      expect(rules, contains("chatId == 'recovery_' + request.auth.uid"));

      final forbiddenBrandRegex = RegExp(r'(Aquatix|Акватікс|Акватикс)');
      for (final lang in ['uk', 'en', 'de', 'ru']) {
        final raw = File('assets/translations/$lang.json').readAsStringSync();
        expect(
          forbiddenBrandRegex.hasMatch(raw),
          isFalse,
          reason: 'Legacy Aquatix brand name found in assets/translations/$lang.json',
        );
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final authMap = decoded['auth'] as Map<String, dynamic>;
        final loginHint = authMap['email_login'] as String;
        expect(
          loginHint.toLowerCase(),
          anyOf(contains('телефон'), contains('phone'), contains('telefon')),
        );
        expect(
          loginHint.toLowerCase(),
          anyOf(contains('login'), contains('логін'), contains('логин')),
        );
      }
    });
  });
}
