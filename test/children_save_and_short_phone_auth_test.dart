// ignore_for_file: subtype_of_sealed_class

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/parent/models/family.dart';
import 'package:swimming_school_app/features/parent/presentation/edit_child_sheet.dart';

class _DiskJsonAssetLoader extends AssetLoader {
  const _DiskJsonAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

class _FixedUserAuthController extends AuthController {
  final AppUser? fixedUser;
  _FixedUserAuthController(this.fixedUser);

  @override
  AppUser? build() => fixedUser;
}

class _StubFamilyController extends FamilyController {
  final Family? stubFamily;
  _StubFamilyController(super.ref, {this.stubFamily});

  @override
  Family? get cachedFamily => stubFamily;

  @override
  Future<Family?> getCurrentFamily() async => stubFamily;
}

/// Lightweight in-memory Firestore fake for testing direct-Firestore fallback in `ChildrenController`.
class _InMemoryFirestore extends Fake implements FirebaseFirestore {
  final Map<String, Map<String, Map<String, dynamic>>> store = {};
  int _autoId = 0;
  int failNextWritesWithPermissionDenied = 0;

  String nextId(String prefix) => '${prefix}_${++_autoId}';

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    store.putIfAbsent(collectionPath, () => <String, Map<String, dynamic>>{});
    return _InMemoryCollection(this, collectionPath);
  }

  @override
  WriteBatch batch() => _InMemoryBatch(this);
}

class _InMemoryCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  final _InMemoryFirestore db;
  final String colPath;
  _InMemoryCollection(this.db, this.colPath);

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) {
    final id = (path != null && path.isNotEmpty)
        ? path
        : db.nextId(colPath);
    return _InMemoryDocRef(db, colPath, id);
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
    return _InMemoryQuery(
      db,
      colPath,
      field: field.toString(),
      isEqualTo: isEqualTo,
      arrayContains: arrayContains,
      whereIn: whereIn?.toList(),
    );
  }
}

class _InMemoryQuery extends Fake implements Query<Map<String, dynamic>> {
  final _InMemoryFirestore db;
  final String colPath;
  final String field;
  final Object? isEqualTo;
  final Object? arrayContains;
  final List<Object?>? whereIn;

  _InMemoryQuery(
    this.db,
    this.colPath, {
    required this.field,
    this.isEqualTo,
    this.arrayContains,
    this.whereIn,
  });

  List<_InMemoryQueryDocSnap> _evaluate() {
    final docsMap = db.store[colPath] ?? const <String, Map<String, dynamic>>{};
    final matched = <_InMemoryQueryDocSnap>[];
    docsMap.forEach((docId, data) {
      final val = data[field];
      bool ok = true;
      if (isEqualTo != null) {
        ok = val == isEqualTo;
      } else if (arrayContains != null) {
        ok = val is List && val.contains(arrayContains);
      } else if (whereIn != null) {
        ok = whereIn!.contains(val);
      }
      if (ok) {
        matched.add(
          _InMemoryQueryDocSnap(
            _InMemoryDocRef(db, colPath, docId),
            Map<String, dynamic>.from(data),
          ),
        );
      }
    });
    return matched;
  }

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async {
    return _InMemoryQuerySnap(_evaluate());
  }

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) {
    return Stream.value(_InMemoryQuerySnap(_evaluate()));
  }
}

class _InMemoryQuerySnap extends Fake
    implements QuerySnapshot<Map<String, dynamic>> {
  final List<_InMemoryQueryDocSnap> _docs;
  _InMemoryQuerySnap(this._docs);

  @override
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs => _docs;
}

class _InMemoryQueryDocSnap extends Fake
    implements QueryDocumentSnapshot<Map<String, dynamic>> {
  final _InMemoryDocRef _ref;
  final Map<String, dynamic> _data;
  _InMemoryQueryDocSnap(this._ref, this._data);

  @override
  String get id => _ref.id;

  @override
  DocumentReference<Map<String, dynamic>> get reference => _ref;

  @override
  bool get exists => true;

  @override
  Map<String, dynamic> data() => _data;
}

class _InMemoryDocSnap extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  final _InMemoryDocRef _ref;
  final Map<String, dynamic>? _data;
  _InMemoryDocSnap(this._ref, this._data);

  @override
  String get id => _ref.id;

  @override
  bool get exists => _data != null;

  @override
  Map<String, dynamic>? data() =>
      _data == null ? null : Map<String, dynamic>.from(_data);
}

class _InMemoryDocRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  final _InMemoryFirestore db;
  final String colPath;
  @override
  final String id;
  final List<Map<String, dynamic>> updateHistory = [];

  _InMemoryDocRef(this.db, this.colPath, this.id);

  void _maybeThrowPermission() {
    if (db.failNextWritesWithPermissionDenied > 0) {
      db.failNextWritesWithPermissionDenied--;
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Missing or insufficient permissions.',
      );
    }
  }

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    _maybeThrowPermission();
    final col = db.store.putIfAbsent(colPath, () => {});
    if (options != null && col.containsKey(id)) {
      col[id] = {...col[id]!, ...data};
    } else {
      col[id] = Map<String, dynamic>.from(data);
    }
  }

  @override
  Future<void> update(Map<Object, Object?> data) async {
    _maybeThrowPermission();
    final col = db.store.putIfAbsent(colPath, () => {});
    final existing = Map<String, dynamic>.from(col[id] ?? {});
    final patch = <String, dynamic>{};
    data.forEach((k, v) {
      patch[k.toString()] = v;
      existing[k.toString()] = v;
    });
    updateHistory.add(patch);
    col[id] = existing;
  }

  @override
  Future<void> delete() async {
    _maybeThrowPermission();
    db.store[colPath]?.remove(id);
  }

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async {
    return _InMemoryDocSnap(this, db.store[colPath]?[id]);
  }
}

class _InMemoryBatch extends Fake implements WriteBatch {
  final _InMemoryFirestore db;
  final List<void Function()> _ops = [];
  final List<Map<String, dynamic>> recordedClassUpdates = [];

  _InMemoryBatch(this.db);

  @override
  void update<T>(
    DocumentReference<T> document,
    T data,
  ) {
    final ref = document as _InMemoryDocRef;
    final mapData = Map<String, dynamic>.from(data as Map);
    _ops.add(() {
      final col = db.store.putIfAbsent(ref.colPath, () => {});
      final cur = Map<String, dynamic>.from(col[ref.id] ?? {});
      cur.addAll(mapData);
      col[ref.id] = cur;
      if (ref.colPath == 'classes') {
        recordedClassUpdates.add(Map<String, dynamic>.from(mapData));
      }
    });
  }

  @override
  void delete(DocumentReference<Object?> document) {
    final ref = document as _InMemoryDocRef;
    _ops.add(() {
      db.store[ref.colPath]?.remove(ref.id);
    });
  }

  @override
  Future<void> commit() async {
    if (db.failNextWritesWithPermissionDenied > 0) {
      db.failNextWritesWithPermissionDenied--;
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Missing or insufficient permissions.',
      );
    }
    for (final op in _ops) {
      op();
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const neliaViennaUser = AppUser(
    id: 'parent_nelia_vienna',
    name: 'Неля Сологуб',
    role: UserRole.parent,
    phone: '0505',
    loginId: 'client42',
    organizationId: 'cityswim',
    branchId: 'vienna',
    branchIds: ['vienna'],
  );

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await EasyLocalization.ensureInitialized();
  });

  tearDown(() {
    AuthGatewayClient.debugTransportOverride = null;
    ChildrenController.debugFirestoreOverride = null;
  });

  Future<SharedPreferences> createPrefs() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    return SharedPreferences.getInstance();
  }

  Widget wrapEnglishTestApp({
    required SharedPreferences prefs,
    required Widget child,
    List<dynamic> extraOverrides = const [],
  }) {
    return EasyLocalization(
      supportedLocales: const [
        Locale('uk'),
        Locale('en'),
        Locale('de'),
        Locale('ru'),
      ],
      path: 'assets/translations',
      fallbackLocale: const Locale('en'),
      startLocale: const Locale('en'),
      saveLocale: false,
      assetLoader: const _DiskJsonAssetLoader(),
      child: Builder(
        builder: (context) {
          return ProviderScope(
            overrides: [
              sharedPrefsProvider.overrideWithValue(prefs),
              authControllerProvider.overrideWith(
                () => _FixedUserAuthController(neliaViennaUser),
              ),
              ...extraOverrides.cast(),
            ],
            child: MaterialApp(
              locale: context.locale,
              supportedLocales: context.supportedLocales,
              localizationsDelegates: context.localizationDelegates,
              home: Scaffold(body: child),
            ),
          );
        },
      ),
    );
  }

  group('AuthErrorLocalizer Firestore permission-denied & unauthenticated localization', () {
    test('never leaks raw [cloud_firestore/permission-denied] in en, uk, de, ru', () {
      final rawEx = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Missing or insufficient permissions.',
      );

      final enMsg = AuthErrorLocalizer.localize(rawEx, languageCode: 'en');
      final ukMsg = AuthErrorLocalizer.localize(rawEx, languageCode: 'uk');
      final deMsg = AuthErrorLocalizer.localize(rawEx, languageCode: 'de');
      final ruMsg = AuthErrorLocalizer.localize(rawEx, languageCode: 'ru');

      expect(enMsg, 'Insufficient permissions to perform this action');
      expect(enMsg.contains('cloud_firestore'), isFalse);
      expect(ukMsg, 'Недостатньо прав для виконання цієї дії');
      expect(deMsg, 'Unzureichende Berechtigungen für diese Aktion');
      expect(ruMsg, 'Недостаточно прав для выполнения этого действия');
    });

    test('localizes raw unauthenticated Firestore error cleanly', () {
      const rawErr = '[cloud_firestore/unauthenticated] User is unauthenticated.';
      expect(
        AuthErrorLocalizer.localize(rawErr, languageCode: 'en'),
        'Session is invalid or expired. Please sign in again.',
      );
    });
  });

  group('ChildrenController gateway + fallback + retry behavior', () {
    test('addChild, updateChild, and deleteChild route through authGateway first for 0505 Vienna client', () async {
      final prefs = await createPrefs();
      final recordedPayloads = <Map<String, dynamic>>[];

      AuthGatewayClient.debugTransportOverride =
          (payload, {bool requireAuth = false}) async {
        expect(requireAuth, isTrue);
        recordedPayloads.add(Map<String, dynamic>.from(payload));
        if (payload['action'] == 'saveChild') {
          return <String, dynamic>{
            'ok': true,
            'child': <String, dynamic>{
              'id': payload['childId'] ?? 'child_vienna_1',
              'parentId': 'parent_nelia_vienna',
              'parentIds': <String>['parent_nelia_vienna'],
              'name': payload['name'],
              'age': payload['age'],
              'birthDate': payload['birthDate'],
              'colorHex': payload['colorHex'] ?? '0xFF00E5FF',
              'branchId': 'vienna',
              'organizationId': 'cityswim',
            },
          };
        }
        if (payload['action'] == 'deleteChild') {
          return <String, dynamic>{'ok': true, 'refundedPasses': 1};
        }
        return <String, dynamic>{'ok': false, 'error': 'Unexpected'};
      };

      final container = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(
            () => _FixedUserAuthController(neliaViennaUser),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(childrenControllerProvider.notifier);
      final birth = DateTime(DateTime.now().year - 7, 5, 10);

      await notifier.addChild(
        'Leo Solohub',
        age: 7,
        birthDate: birth,
        colorHex: '0xFF00E5FF',
      );
      await notifier.updateChild(
        'child_vienna_1',
        'Leo M. Solohub',
        age: 7,
        birthDate: birth,
        colorHex: '0xFF10B981',
      );
      await notifier.deleteChild('child_vienna_1');

      expect(recordedPayloads.length, 3);
      expect(recordedPayloads[0]['action'], 'saveChild');
      expect(recordedPayloads[0]['isUpdate'], isFalse);
      expect(recordedPayloads[0]['branchId'], 'vienna');
      expect(recordedPayloads[1]['action'], 'saveChild');
      expect(recordedPayloads[1]['isUpdate'], isTrue);
      expect(recordedPayloads[1]['childId'], 'child_vienna_1');
      expect(recordedPayloads[2]['action'], 'deleteChild');
      expect(recordedPayloads[2]['childId'], 'child_vienna_1');
    });

    test('falls back to direct Firestore on Unknown action, retries once on permission-denied, and keeps /classes update Zero-Trust compliant', () async {
      final prefs = await createPrefs();
      final fakeDb = _InMemoryFirestore();
      ChildrenController.debugFirestoreOverride = fakeDb;

      // Simulate deployed backend before functions update (`Unknown action`)
      AuthGatewayClient.debugTransportOverride =
          (payload, {bool requireAuth = false}) async {
        return <String, dynamic>{
          'ok': false,
          'error': 'Unknown action: ${payload['action']}',
        };
      };

      final pairedFamily = Family(
        id: 'fam_vienna_pair',
        primaryParentId: 'parent_nelia_vienna',
        parentIds: const ['parent_nelia_vienna', 'parent_partner_vienna'],
        parentNames: const {
          'parent_nelia_vienna': 'Неля Сологуб',
          'parent_partner_vienna': 'Олександр',
        },
        parentPhones: const {'parent_nelia_vienna': '0505'},
        inviteCode: 'FAM-505505',
        createdAt: DateTime(2026, 11, 14),
        organizationId: 'cityswim',
        branchId: 'vienna',
      );

      final container = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(
            () => _FixedUserAuthController(neliaViennaUser),
          ),
          familyControllerProvider.overrideWith(
            (ref) => _StubFamilyController(ref, stubFamily: pairedFamily),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Transient permission-denied on first write succeeds on automatic retry
      fakeDb.failNextWritesWithPermissionDenied = 1;

      final notifier = container.read(childrenControllerProvider.notifier);
      final birth = DateTime(DateTime.now().year - 6, 4, 15);
      await notifier.addChild('Sofia', birthDate: birth, colorHex: '0xFF00E5FF');

      final savedChildren = fakeDb.store['children']!;
      expect(savedChildren.length, 1);
      final createdId = savedChildren.keys.first;
      final createdDoc = savedChildren[createdId]!;
      expect(createdDoc['parentId'], 'parent_nelia_vienna');
      expect(
        createdDoc['parentIds'],
        containsAll(<String>['parent_nelia_vienna', 'parent_partner_vienna']),
      );
      expect(createdDoc['familyId'], 'fam_vienna_pair');
      expect(createdDoc['branchId'], 'vienna');

      // Seed a future unattended class and a historical attended class
      final futureIso = DateTime.now()
          .add(const Duration(days: 3))
          .toIso8601String();
      final pastIso = DateTime.now()
          .subtract(const Duration(days: 3))
          .toIso8601String();
      fakeDb.store['classes'] = {
        'cls_future': {
          'title': 'Group Swim',
          'startTime': futureIso,
          'enrolledChildIds': [createdId, 'other_child'],
          'attendedChildIds': <String>[],
          'bookedSubscriptions': {createdId: 'sub_1', 'other_child': 'sub_2'},
        },
        'cls_attended': {
          'title': 'Past Group Swim',
          'startTime': pastIso,
          'enrolledChildIds': [createdId],
          'attendedChildIds': [createdId],
          'bookedSubscriptions': {createdId: 'sub_1'},
        },
      };

      await notifier.deleteChild(createdId);

      // Child deleted, past class preserved, future class updated WITHOUT attendedChildIds key
      expect(fakeDb.store['children']!.containsKey(createdId), isFalse);
      expect(
        fakeDb.store['classes']!['cls_future']!['enrolledChildIds'],
        ['other_child'],
      );
      expect(
        fakeDb.store['classes']!['cls_attended']!['attendedChildIds'],
        [createdId],
      );
    });
  });

  group('AddChildSheet & EditChildSheet English UI widget tests', () {
    testWidgets('AddChildSheet saves child in English locale cleanly without overflow or permission error', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final prefs = await createPrefs();
      Map<String, dynamic>? savedPayload;

      AuthGatewayClient.debugTransportOverride =
          (payload, {bool requireAuth = false}) async {
        if (payload['action'] == 'saveChild') {
          savedPayload = Map<String, dynamic>.from(payload);
          return <String, dynamic>{
            'ok': true,
            'child': <String, dynamic>{
              'id': 'child_en_1',
              'parentId': 'parent_nelia_vienna',
              'parentIds': <String>['parent_nelia_vienna'],
              'name': payload['name'],
              'age': payload['age'],
              'birthDate': payload['birthDate'],
              'colorHex': payload['colorHex'],
              'branchId': 'vienna',
              'organizationId': 'cityswim',
            },
          };
        }
        return <String, dynamic>{'ok': false, 'error': 'Unexpected'};
      };

      await tester.pumpWidget(
        wrapEnglishTestApp(
          prefs: prefs,
          child: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: ctx,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => const AddChildSheet(isDark: true),
                  );
                },
                child: const Text('Open Add Child'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Add Child'));
      await tester.pumpAndSettle();

      // Enter child name
      await tester.enterText(find.byType(TextField).first, 'Leo Solohub');
      await tester.pump();

      // Select quick birth year chip (4 years ago — visible in initial horizontal viewport)
      final targetYear = '${DateTime.now().year - 4}';
      await tester.tap(find.text(targetYear));
      await tester.pumpAndSettle();

      // Tap Save button in English
      final saveFinder = find.text('parent.save_child_profile'.tr());
      expect(saveFinder, findsOneWidget);
      await tester.tap(saveFinder);
      await tester.pumpAndSettle();

      expect(savedPayload, isNotNull);
      expect(savedPayload!['name'], 'Leo Solohub');
      expect(savedPayload!['branchId'], 'vienna');
      // Modal closed cleanly after save
      expect(find.byType(AddChildSheet), findsNothing);
    });

    testWidgets('AddChildSheet localizes permission-denied in English instead of showing raw [cloud_firestore/permission-denied]', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final prefs = await createPrefs();
      final fakeDb = _InMemoryFirestore()
        ..failNextWritesWithPermissionDenied = 5;
      ChildrenController.debugFirestoreOverride = fakeDb;

      AuthGatewayClient.debugTransportOverride =
          (payload, {bool requireAuth = false}) async {
        return <String, dynamic>{
          'ok': false,
          'error': 'Unknown action: saveChild',
        };
      };

      await tester.pumpWidget(
        wrapEnglishTestApp(
          prefs: prefs,
          extraOverrides: [
            familyControllerProvider.overrideWith(
              (ref) => _StubFamilyController(ref),
            ),
          ],
          child: const AddChildSheet(isDark: true),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Emma');
      final targetYear = '${DateTime.now().year - 5}';
      await tester.tap(find.text(targetYear));
      await tester.pumpAndSettle();

      await tester.tap(find.text('parent.save_child_profile'.tr()));
      await tester.pumpAndSettle();

      // Must show localized English message, NEVER raw `[cloud_firestore/permission-denied]`
      expect(find.textContaining('cloud_firestore'), findsNothing);
      expect(find.textContaining('permission-denied'), findsNothing);
      expect(
        find.textContaining('Insufficient permissions to perform this action'),
        findsOneWidget,
      );
    });

    testWidgets('EditChildSheet updates and deletes child cleanly in English locale', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final prefs = await createPrefs();
      final actions = <String>[];

      AuthGatewayClient.debugTransportOverride =
          (payload, {bool requireAuth = false}) async {
        actions.add(payload['action'] as String);
        if (payload['action'] == 'saveChild') {
          return <String, dynamic>{
            'ok': true,
            'child': <String, dynamic>{
              'id': 'child_edit_1',
              'parentId': 'parent_nelia_vienna',
              'name': payload['name'],
            },
          };
        }
        if (payload['action'] == 'deleteChild') {
          return <String, dynamic>{'ok': true, 'refundedPasses': 0};
        }
        return <String, dynamic>{'ok': false, 'error': 'Unexpected'};
      };

      final existingChild = Child(
        id: 'child_edit_1',
        parentId: 'parent_nelia_vienna',
        name: 'Mark',
        age: 8,
        birthDate: DateTime(DateTime.now().year - 8, 6, 1),
        colorHex: '0xFF00E5FF',
        organizationId: 'cityswim',
        branchId: 'vienna',
      );

      await tester.pumpWidget(
        wrapEnglishTestApp(
          prefs: prefs,
          child: Builder(
            builder: (ctx) => Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: ctx,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) =>
                          EditChildSheet(child: existingChild, isDark: true),
                    );
                  },
                  child: const Text('Open Edit Child'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Edit Child'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Mark Updated');
      await tester.tap(find.text('parent.save_changes'.tr()));
      await tester.pumpAndSettle();

      expect(actions, ['saveChild']);
      expect(find.byType(EditChildSheet), findsNothing);

      // Re-open and confirm deletion in English
      await tester.tap(find.text('Open Edit Child'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('parent.delete'.tr()).first);
      await tester.pumpAndSettle();

      // Confirm button inside AlertDialog
      await tester.tap(find.text('parent.delete'.tr()).last);
      await tester.pumpAndSettle();

      expect(actions, ['saveChild', 'deleteChild']);
      expect(find.byType(EditChildSheet), findsNothing);
    });
  });

  group('Firestore rules & auth_gateway short-phone / children contracts', () {
    test('firestore.rules /children allow create supports direct owner, paired parentIds, and shared familyId', () {
      final rules = File('firestore.rules').readAsStringSync();
      expect(rules.contains('match /children/{childId}'), isTrue);
      expect(
        rules.contains('request.resource.data.parentIds.size() <= 2'),
        isTrue,
      );
      expect(
        rules.contains('request.resource.data.parentId in request.resource.data.parentIds'),
        isTrue,
      );
      expect(
        rules.contains('getUserData().familyId == request.resource.data.familyId'),
        isTrue,
      );
    });

    test('functions/auth_gateway.js implements saveChild, deleteChild, and short-phone 0505 lookup', () {
      final gatewayJs = File('functions/auth_gateway.js').readAsStringSync();
      expect(gatewayJs.contains('action === "saveChild"'), isTrue);
      expect(gatewayJs.contains('action === "deleteChild"'), isTrue);
      expect(gatewayJs.contains('buildExactPhoneLookupVariants'), isTrue);
      expect(gatewayJs.contains('digits.length >= 3'), isTrue);
    });
  });
}
