// ignore_for_file: subtype_of_sealed_class

import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/presentation/onboarding_screen.dart';
import 'package:swimming_school_app/features/auth/services/auth_account_linking_service.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';

class _DiskJsonAssetLoader extends AssetLoader {
  const _DiskJsonAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

class _DraftOnboardingAuthController extends AuthController {
  final AppUser initialDraftUser;
  _DraftOnboardingAuthController(this.initialDraftUser);

  @override
  AppUser? build() => initialDraftUser;
}

class _HostileFirestore extends Fake implements FirebaseFirestore {
  int childrenAccessCount = 0;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    if (collectionPath == 'children') {
      childrenAccessCount++;
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Missing or insufficient permissions.',
      );
    }
    throw UnimplementedError('Unexpected collection: $collectionPath');
  }
}

class _RecordingFirestore extends Fake implements FirebaseFirestore {
  final Map<String, Map<String, Map<String, dynamic>>> store = {};
  int _seq = 0;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    store.putIfAbsent(collectionPath, () => <String, Map<String, dynamic>>{});
    return _RecordingCollection(this, collectionPath);
  }
}

class _RecordingCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  final _RecordingFirestore db;
  final String colPath;
  _RecordingCollection(this.db, this.colPath);

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) {
    final id = (path != null && path.isNotEmpty)
        ? path
        : '${colPath}_${++db._seq}';
    return _RecordingDocRef(db, colPath, id);
  }

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) {
    return _RecordingQuery(db, colPath, field.toString(), isEqualTo);
  }
}

class _RecordingQuery extends Fake implements Query<Map<String, dynamic>> {
  final _RecordingFirestore db;
  final String colPath;
  final String field;
  final Object? isEqualTo;

  _RecordingQuery(this.db, this.colPath, this.field, this.isEqualTo);

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    final col = db.store[colPath] ?? const {};
    final docs = <_RecordingQueryDocSnap>[];
    col.forEach((id, data) {
      if (data[field] == isEqualTo) {
        docs.add(_RecordingQueryDocSnap(id, Map<String, dynamic>.from(data)));
      }
    });
    return _RecordingQuerySnap(docs);
  }
}

class _RecordingQuerySnap extends Fake
    implements QuerySnapshot<Map<String, dynamic>> {
  final List<_RecordingQueryDocSnap> _docs;
  _RecordingQuerySnap(this._docs);

  @override
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs => _docs;
}

class _RecordingQueryDocSnap extends Fake
    implements QueryDocumentSnapshot<Map<String, dynamic>> {
  final String _id;
  final Map<String, dynamic> _data;
  _RecordingQueryDocSnap(this._id, this._data);

  @override
  String get id => _id;

  @override
  Map<String, dynamic> data() => _data;
}

class _RecordingDocRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  final _RecordingFirestore db;
  final String colPath;
  final String _id;
  _RecordingDocRef(this.db, this.colPath, this._id);

  @override
  String get id => _id;

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    final col = db.store.putIfAbsent(
      colPath,
      () => <String, Map<String, dynamic>>{},
    );
    col[_id] = Map<String, dynamic>.from(data);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  tearDown(() {
    AuthGatewayClient.debugTransportOverride = null;
    AuthAccountLinkingService.debugFirestoreOverride = null;
  });

  group('New User Registration & OnboardingScreen Fixes', () {
    testWidgets(
      'Adult swimmer ("Плаваю сам(а)", Олена Соло, 380978061219, 35) completes onboarding cleanly with ZERO /children Firestore queries',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        SharedPreferences.setMockInitialValues({
          'needsOnboarding': true,
          'userBranchId': 'kyiv',
        });
        final prefs = await SharedPreferences.getInstance();
        final hostileDb = _HostileFirestore();
        AuthAccountLinkingService.debugFirestoreOverride = hostileDb;

        final capturedPayloads = <Map<String, dynamic>>[];
        AuthGatewayClient.debugTransportOverride =
            (payload, {bool requireAuth = false}) async {
              capturedPayloads.add(Map<String, dynamic>.from(payload));
              return {
                'ok': true,
                'childrenSaved': true,
                'claims': {
                  'role': 'parent',
                  'appUserId': 'uid_olena_solo',
                  'branchId': payload['branchId'] ?? 'kyiv',
                },
                'user': {
                  'id': 'uid_olena_solo',
                  'name': payload['name'],
                  'role': 'parent',
                  'phone': payload['phone'],
                  'loginId': 'client101',
                  'branchId': payload['branchId'] ?? 'kyiv',
                  'branchIds': [payload['branchId'] ?? 'kyiv'],
                  'organizationId': 'cityswim',
                  'isAdultOnly': true,
                  'age': payload['age'],
                  'onboardingCompleted': true,
                },
              };
            };

        const draftUser = AppUser(
          id: 'uid_olena_solo',
          name: 'Олена Соло',
          role: UserRole.parent,
          branchId: 'kyiv',
          branchIds: ['kyiv'],
        );

        final router = GoRouter(
          initialLocation: '/onboarding',
          routes: [
            GoRoute(
              path: '/onboarding',
              builder: (context, state) => const OnboardingScreen(),
            ),
            GoRoute(
              path: '/parent',
              builder: (context, state) =>
                  const Scaffold(body: Center(child: Text('PARENT_HOME_OK'))),
            ),
          ],
        );

        late ProviderContainer container;
        await tester.pumpWidget(
          EasyLocalization(
            supportedLocales: const [
              Locale('uk'),
              Locale('en'),
              Locale('de'),
              Locale('ru'),
            ],
            path: 'assets/translations',
            fallbackLocale: const Locale('uk'),
            startLocale: const Locale('uk'),
            assetLoader: const _DiskJsonAssetLoader(),
            child: Builder(
              builder: (context) {
                return ProviderScope(
                  overrides: [
                    sharedPrefsProvider.overrideWithValue(prefs),
                    authControllerProvider.overrideWith(
                      () => _DraftOnboardingAuthController(draftUser),
                    ),
                  ],
                  child: Consumer(
                    builder: (context, ref, _) {
                      container = ProviderScope.containerOf(context);
                      return MaterialApp.router(
                        locale: context.locale,
                        supportedLocales: context.supportedLocales,
                        localizationsDelegates: context.localizationDelegates,
                        routerConfig: router,
                      );
                    },
                  ),
                );
              },
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 600));

        // Fill phone & age (name is already pre-filled with 'Олена Соло')
        final textFields = find.byType(TextFormField);
        expect(textFields, findsNWidgets(3));
        await tester.enterText(textFields.at(1), '380978061219');
        await tester.enterText(textFields.at(2), '35');
        await tester.pump(const Duration(milliseconds: 100));

        final submitBtn = find.byType(ElevatedButton);
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));

        // Navigated to /parent without any permission-denied SnackBar!
        expect(find.text('PARENT_HOME_OK'), findsOneWidget);
        expect(hostileDb.childrenAccessCount, 0);
        expect(capturedPayloads.length, 1);
        expect(capturedPayloads.first['action'], 'syncAuthenticatedSession');
        expect(capturedPayloads.first['name'], 'Олена Соло');
        expect(capturedPayloads.first['phone'], '380978061219');
        expect(capturedPayloads.first['age'], 35);
        expect(capturedPayloads.first['isAdultOnly'], true);
        expect(capturedPayloads.first['onboardingCompleted'], true);
        expect(capturedPayloads.first.containsKey('children'), isFalse);

        final updatedUser = container.read(authControllerProvider);
        expect(updatedUser?.id, 'uid_olena_solo');
        expect(updatedUser?.phone, '380978061219');
        expect(updatedUser?.loginId, 'client101');
        expect(prefs.getBool('needsOnboarding'), isFalse);
      },
    );

    test(
      'Parent with children + Vienna branch selection sends atomic children payload to syncAuthenticatedSession and updates branch',
      () async {
        SharedPreferences.setMockInitialValues({
          'needsOnboarding': true,
          'userBranchId': 'kyiv',
        });
        final prefs = await SharedPreferences.getInstance();
        final hostileDb = _HostileFirestore();
        AuthAccountLinkingService.debugFirestoreOverride = hostileDb;

        Map<String, dynamic>? capturedSyncPayload;
        AuthGatewayClient.debugTransportOverride =
            (payload, {bool requireAuth = false}) async {
              capturedSyncPayload = Map<String, dynamic>.from(payload);
              return {
                'ok': true,
                'childrenSaved': true,
                'user': {
                  'id': 'uid_parent_vienna',
                  'name': payload['name'],
                  'role': 'parent',
                  'phone': payload['phone'],
                  'loginId': 'client102',
                  'branchId': 'vienna',
                  'branchIds': ['vienna'],
                  'organizationId': 'cityswim',
                  'isAdultOnly': false,
                  'onboardingCompleted': true,
                },
              };
            };

        const draftUser = AppUser(
          id: 'uid_parent_vienna',
          name: 'Марія Коваль',
          role: UserRole.parent,
          branchId: 'kyiv',
          branchIds: ['kyiv'],
        );

        final container = ProviderContainer(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(
              () => _DraftOnboardingAuthController(draftUser),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(authControllerProvider.notifier)
            .completeOnboarding(
              'Марія Коваль',
              '+436601234567',
              branchId: 'vienna',
              isAdultOnly: false,
              children: [
                {'name': 'Софія', 'age': 8},
                {'name': 'Тимофій', 'age': 5},
              ],
            );

        expect(capturedSyncPayload, isNotNull);
        expect(capturedSyncPayload!['branchId'], 'vienna');
        expect(capturedSyncPayload!['isAdultOnly'], false);
        expect(capturedSyncPayload!['children'], hasLength(2));
        // Because server returned childrenSaved: true, zero client /children calls occurred
        expect(hostileDb.childrenAccessCount, 0);

        final updated = container.read(authControllerProvider);
        expect(updated?.branchId, 'vienna');
        expect(container.read(currentUserBranchIdProvider), 'vienna');
        expect(prefs.getString('userBranchId'), 'vienna');
        expect(prefs.getString('selected_branch_id'), 'vienna');
        expect(prefs.getBool('needsOnboarding'), isFalse);
      },
    );

    test(
      'Fallback saveOnboardingChildren falls back cleanly when server does not yet support childrenSaved or saveChild',
      () async {
        final fakeDb = _RecordingFirestore();
        AuthAccountLinkingService.debugFirestoreOverride = fakeDb;

        final actionsCalled = <String>[];
        AuthGatewayClient.debugTransportOverride =
            (payload, {bool requireAuth = false}) async {
              actionsCalled.add(payload['action'] as String);
              // Simulate an older deployed gateway that does not recognize saveChild
              return {
                'ok': false,
                'error': 'Unknown action: ${payload['action']}',
              };
            };

        await AuthAccountLinkingService.saveOnboardingChildren(
          parentId: 'uid_fallback_parent',
          branchId: 'vienna',
          organizationId: 'cityswim',
          isAdultOnly: false,
          children: [
            {'name': 'Марко', 'age': 9},
            {'name': 'марко', 'age': 9}, // duplicate case-insensitive ignored
          ],
        );

        expect(actionsCalled, contains('saveChild'));
        final savedDocs = fakeDb.store['children']?.values.toList() ?? const [];
        expect(savedDocs, hasLength(1));
        expect(savedDocs.first['name'], 'Марко');
        expect(savedDocs.first['age'], 9);
        expect(savedDocs.first['parentId'], 'uid_fallback_parent');
        expect(savedDocs.first['branchId'], 'vienna');
      },
    );

    test(
      'Permission-denied errors are cleanly localized across uk, en, de, and ru without raw technical prefixes',
      () {
        const rawErr =
            '[cloud_firestore/permission-denied] Missing or insufficient permissions.';
        for (final lang in ['uk', 'en', 'de', 'ru']) {
          final localized = AuthErrorLocalizer.localize(
            rawErr,
            languageCode: lang,
          );
          expect(localized.contains('cloud_firestore'), isFalse);
          expect(localized.contains('permission-denied'), isFalse);
          expect(localized.trim(), isNotEmpty);
        }
      },
    );

    test(
      'firestore.rules defines direct top-level O(1) owner equality clauses on all parent-queried collections',
      () {
        final rulesText = File('firestore.rules').readAsStringSync();

        expect(
          rulesText,
          contains(
            '(isNonAnonymous() && resource.data.parentId == request.auth.uid)',
          ),
        );
        expect(
          rulesText,
          contains(
            '(isNonAnonymous() && resource.data.parentId == effectiveAuthUserId())',
          ),
        );
        expect(
          rulesText,
          contains(
            '(isNonAnonymous() && resource.data.userId == request.auth.uid)',
          ),
        );
        expect(
          rulesText,
          contains(
            '(isNonAnonymous() && resource.data.userId == effectiveAuthUserId())',
          ),
        );
        expect(
          rulesText,
          contains(
            '(isNonAnonymous() && resource.data.clientId == request.auth.uid)',
          ),
        );
        expect(
          rulesText,
          contains(
            '(isNonAnonymous() && resource.data.clientId == effectiveAuthUserId())',
          ),
        );
      },
    );
  });
}
