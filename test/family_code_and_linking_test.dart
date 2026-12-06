import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/parent/models/family.dart';
import 'package:swimming_school_app/features/parent/presentation/family_management_sheet.dart';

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

class _FixedChildrenController extends ChildrenController {
  @override
  Stream<List<Child>> build() => Stream<List<Child>>.value(const <Child>[]);
}

class _FakeSheetFamilyController extends FamilyController {
  Future<Family> Function() onGetOrCreate;
  Future<String?> Function(String rawCode)? onJoinFamily;
  int getOrCreateCalls = 0;
  final List<String> joinCalls = <String>[];
  Family? _fakeCached;

  _FakeSheetFamilyController(
    super.ref, {
    required this.onGetOrCreate,
    this.onJoinFamily,
  });

  @override
  Family? get cachedFamily => _fakeCached;

  @override
  Future<Family> getOrCreateFamily() async {
    getOrCreateCalls++;
    final res = await onGetOrCreate();
    _fakeCached = res;
    return res;
  }

  @override
  Future<String?> joinFamily(String rawCode) async {
    final normalized = FamilyController.normalizeInviteCode(rawCode);
    joinCalls.add(normalized);
    if (onJoinFamily != null) {
      return onJoinFamily!(normalized);
    }
    return null;
  }

  void setFakeCachedFamily(Family? family) {
    _fakeCached = family;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const testUser = AppUser(
    id: 'parent_nelia_1',
    name: 'Неля Сологуб',
    role: UserRole.parent,
    phone: '+380671112233',
    loginId: '380671112233',
    organizationId: 'cityswim',
    branchId: 'kyiv',
  );

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await EasyLocalization.ensureInitialized();
  });

  tearDown(() {
    AuthGatewayClient.debugTransportOverride = null;
  });

  Future<SharedPreferences> createPrefs() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    return SharedPreferences.getInstance();
  }

  Widget wrapWithEnglishApp({
    required SharedPreferences prefs,
    required Widget child,
    required List<dynamic> overrides,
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
                () => _FixedUserAuthController(testUser),
              ),
              childrenControllerProvider.overrideWith(
                () => _FixedChildrenController(),
              ),
              ...overrides.cast(),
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

  group('FamilyController unit & gateway behavior', () {
    test('normalizeInviteCode and generateInviteCode format FAM-XXXXXX cleanly', () {
      expect(FamilyController.normalizeInviteCode('777888'), 'FAM-777888');
      expect(FamilyController.normalizeInviteCode('fam 654321'), 'FAM-654321');
      expect(FamilyController.normalizeInviteCode('FAM-123456'), 'FAM-123456');
      expect(FamilyController.normalizeInviteCode('   '), '');
      expect(FamilyController.normalizeInviteCode('FAM-'), '');

      final generated = FamilyController.generateInviteCode();
      expect(RegExp(r'^FAM-\d{6}$').hasMatch(generated), isTrue);
    });

    test('getOrCreateFamily uses authGateway, passes tenant context, and deduplicates concurrent calls', () async {
      final prefs = await createPrefs();
      int gatewayHits = 0;
      Map<String, dynamic>? capturedPayload;

      AuthGatewayClient.debugTransportOverride =
          (payload, {bool requireAuth = false}) async {
        expect(requireAuth, isTrue);
        if (payload['action'] == 'getOrCreateFamily') {
          gatewayHits++;
          capturedPayload = payload;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return <String, dynamic>{
            'ok': true,
            'family': <String, dynamic>{
              'id': 'fam_parent_nelia_1',
              'primaryParentId': 'parent_nelia_1',
              'parentIds': <String>['parent_nelia_1'],
              'parentNames': <String, String>{'parent_nelia_1': 'Неля Сологуб'},
              'parentPhones': <String, String>{'parent_nelia_1': '+380671112233'},
              'inviteCode': 'FAM-777888',
              'createdAt': '2026-11-14T22:15:00.000Z',
              'organizationId': 'cityswim',
              'branchId': 'kyiv',
            },
          };
        }
        return <String, dynamic>{'ok': false, 'error': 'Unexpected action'};
      };

      final container = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(
            () => _FixedUserAuthController(testUser),
          ),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(familyControllerProvider);
      final results = await Future.wait(<Future<Family>>[
        controller.getOrCreateFamily(),
        controller.getOrCreateFamily(),
      ]);

      expect(gatewayHits, 1);
      expect(capturedPayload?['organizationId'], 'cityswim');
      expect(capturedPayload?['branchId'], 'kyiv');
      expect(results[0].inviteCode, 'FAM-777888');
      expect(results[1].inviteCode, 'FAM-777888');
      expect(controller.cachedFamily?.inviteCode, 'FAM-777888');
    });

    testWidgets('joinFamily maps gateway errors and caches paired family on success in English', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final prefs = await createPrefs();
      String simulatedMode = 'not_found';

      AuthGatewayClient.debugTransportOverride =
          (payload, {bool requireAuth = false}) async {
        expect(payload['action'], 'joinFamilyByCode');
        if (simulatedMode == 'not_found') {
          return <String, dynamic>{
            'ok': false,
            'errorCode': 'code_not_found',
            'error': 'Family code not found.',
          };
        }
        if (simulatedMode == 'full') {
          return <String, dynamic>{
            'ok': false,
            'errorCode': 'already_2_parents',
            'error': 'Family already has 2 parents.',
          };
        }
        return <String, dynamic>{
          'ok': true,
          'family': <String, dynamic>{
            'id': 'fam_partner_1',
            'primaryParentId': 'partner_1',
            'parentIds': <String>['partner_1', 'parent_nelia_1'],
            'parentNames': <String, String>{
              'partner_1': 'Олександр Сологуб',
              'parent_nelia_1': 'Неля Сологуб',
            },
            'parentPhones': <String, String>{
              'partner_1': '+380679998877',
              'parent_nelia_1': '+380671112233',
            },
            'inviteCode': 'FAM-555444',
            'createdAt': '2026-11-14T22:15:00.000Z',
            'organizationId': 'cityswim',
            'branchId': 'kyiv',
          },
        };
      };

      late FamilyController capturedController;
      await tester.pumpWidget(
        wrapWithEnglishApp(
          prefs: prefs,
          overrides: const [],
          child: Consumer(
            builder: (context, ref, _) {
              capturedController = ref.watch(familyControllerProvider);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final errNotFound = await capturedController.joinFamily('999000');
      expect(
        errNotFound,
        'Code not found. Please check the entered code.',
      );

      simulatedMode = 'full';
      final errFull = await capturedController.joinFamily('FAM-555444');
      expect(
        errFull,
        'Two parent accounts are already linked in this family.',
      );

      simulatedMode = 'ok';
      final errOk = await capturedController.joinFamily('555444');
      expect(errOk, isNull);
      expect(capturedController.cachedFamily?.isPaired, isTrue);
      expect(capturedController.cachedFamily?.inviteCode, 'FAM-555444');
    });
  });

  group('FamilyManagementSheet English UI & Loading... fix', () {
    testWidgets(
      'immediately displays FAM-777888 returned by getOrCreateFamily even when familyStreamProvider emits null',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        String? copiedText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            copiedText = args['text'] as String?;
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final prefs = await createPrefs();
        late _FakeSheetFamilyController fakeController;

        await tester.pumpWidget(
          wrapWithEnglishApp(
            prefs: prefs,
            overrides: [
              // Simulates Firestore initially having 0 family docs (emitting null)
              familyStreamProvider.overrideWith((ref) => Stream<Family?>.value(null)),
              familyControllerProvider.overrideWith((ref) {
                fakeController = _FakeSheetFamilyController(
                  ref,
                  onGetOrCreate: () async => Family(
                    id: 'fam_parent_nelia_1',
                    primaryParentId: 'parent_nelia_1',
                    parentIds: const ['parent_nelia_1'],
                    parentNames: const {'parent_nelia_1': 'Неля Сологуб'},
                    parentPhones: const {'parent_nelia_1': '+380671112233'},
                    inviteCode: 'FAM-777888',
                    createdAt: DateTime(2026, 11, 14),
                    organizationId: 'cityswim',
                    branchId: 'kyiv',
                  ),
                );
                return fakeController;
              }),
            ],
            child: const FamilyManagementSheet(),
          ),
        );

        await tester.pumpAndSettle();

        expect(fakeController.getOrCreateCalls, 1);
        expect(find.text('FAM-777888'), findsOneWidget);
        expect(find.text('Loading...'), findsNothing);
        expect(find.text('Show QR'), findsOneWidget);

        await tester.tap(find.text('Copy'));
        await tester.pump();
        expect(copiedText, 'FAM-777888');
      },
    );

    testWidgets(
      'disables Copy and hides Show QR while code is generating, then enables them once FAM code arrives',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        String? copiedText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            copiedText = args['text'] as String?;
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final prefs = await createPrefs();
        final completer = Completer<Family>();

        await tester.pumpWidget(
          wrapWithEnglishApp(
            prefs: prefs,
            overrides: [
              familyStreamProvider.overrideWith((ref) => Stream<Family?>.value(null)),
              familyControllerProvider.overrideWith((ref) {
                return _FakeSheetFamilyController(
                  ref,
                  onGetOrCreate: () => completer.future,
                );
              }),
            ],
            child: const FamilyManagementSheet(),
          ),
        );

        // Pump a few frames so EasyLocalization loads and post-frame callback starts
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('Loading...'), findsOneWidget);
        expect(find.text('Show QR'), findsNothing);

        // Tapping Copy while still loading must NOT copy "Loading..."
        await tester.tap(find.text('Copy'), warnIfMissed: false);
        await tester.pump();
        expect(copiedText, isNull);

        completer.complete(
          Family(
            id: 'fam_parent_nelia_1',
            primaryParentId: 'parent_nelia_1',
            parentIds: const ['parent_nelia_1'],
            parentNames: const {'parent_nelia_1': 'Неля Сологуб'},
            inviteCode: 'FAM-314159',
            createdAt: DateTime(2026, 11, 14),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('FAM-314159'), findsOneWidget);
        expect(find.text('Loading...'), findsNothing);
        expect(find.text('Show QR'), findsOneWidget);

        await tester.tap(find.text('Copy'));
        await tester.pump();
        expect(copiedText, 'FAM-314159');
      },
    );

    testWidgets(
      'shows localized error and Try again button on failure, then recovers on retry',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final prefs = await createPrefs();
        bool shouldFail = true;

        await tester.pumpWidget(
          wrapWithEnglishApp(
            prefs: prefs,
            overrides: [
              familyStreamProvider.overrideWith((ref) => Stream<Family?>.value(null)),
              familyControllerProvider.overrideWith((ref) {
                return _FakeSheetFamilyController(
                  ref,
                  onGetOrCreate: () async {
                    if (shouldFail) {
                      throw Exception('Simulated permission-denied');
                    }
                    return Family(
                      id: 'fam_parent_nelia_1',
                      primaryParentId: 'parent_nelia_1',
                      parentIds: const ['parent_nelia_1'],
                      parentNames: const {'parent_nelia_1': 'Неля Сологуб'},
                      inviteCode: 'FAM-888999',
                      createdAt: DateTime(2026, 11, 14),
                    );
                  },
                );
              }),
            ],
            child: const FamilyManagementSheet(),
          ),
        );

        await tester.pumpAndSettle();

        expect(
          find.text(
            'Failed to load family code. Please check your connection and try again.',
          ),
          findsOneWidget,
        );
        expect(find.text('Try again'), findsOneWidget);
        expect(find.text('Loading...'), findsNothing);

        shouldFail = false;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();

        expect(find.text('FAM-888999'), findsOneWidget);
        expect(find.text('Try again'), findsNothing);
      },
    );

    testWidgets(
      'entering partner code and tapping Link accounts links family and switches to paired view',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final prefs = await createPrefs();
        late _FakeSheetFamilyController fakeController;

        await tester.pumpWidget(
          wrapWithEnglishApp(
            prefs: prefs,
            overrides: [
              familyStreamProvider.overrideWith((ref) => Stream<Family?>.value(null)),
              familyControllerProvider.overrideWith((ref) {
                fakeController = _FakeSheetFamilyController(
                  ref,
                  onGetOrCreate: () async => Family(
                    id: 'fam_parent_nelia_1',
                    primaryParentId: 'parent_nelia_1',
                    parentIds: const ['parent_nelia_1'],
                    parentNames: const {'parent_nelia_1': 'Неля Сологуб'},
                    inviteCode: 'FAM-777888',
                    createdAt: DateTime(2026, 11, 14),
                  ),
                  onJoinFamily: (code) async {
                    fakeController.setFakeCachedFamily(
                      Family(
                        id: 'fam_partner_1',
                        primaryParentId: 'partner_1',
                        parentIds: const ['partner_1', 'parent_nelia_1'],
                        parentNames: const {
                          'partner_1': 'Олександр Сологуб',
                          'parent_nelia_1': 'Неля Сологуб',
                        },
                        parentPhones: const {
                          'partner_1': '+380679998877',
                          'parent_nelia_1': '+380671112233',
                        },
                        inviteCode: code,
                        createdAt: DateTime(2026, 11, 14),
                      ),
                    );
                    return null;
                  },
                );
                return fakeController;
              }),
            ],
            child: const FamilyManagementSheet(),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.text('FAM-777888'), findsOneWidget);

        await tester.ensureVisible(find.byType(TextField));
        await tester.enterText(find.byType(TextField), '555444');
        await tester.ensureVisible(find.text('Link accounts'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Link accounts'));
        await tester.pumpAndSettle();

        expect(fakeController.joinCalls, <String>['FAM-555444']);
        expect(find.text('Joint management as a couple'), findsOneWidget);
        expect(find.text('Олександр Сологуб'), findsOneWidget);
        expect(find.text('Unlink Second Account'), findsOneWidget);
      },
    );
  });

  group('Zero-Trust backend & security rules invariants for Family', () {
    test('firestore.rules and auth_gateway.js preserve canonical IDs and family access', () {
      final rules = File('firestore.rules').readAsStringSync();
      expect(rules.contains('match /families/{familyId}'), isTrue);
      expect(
        rules.contains('request.resource.data.parentIds.size() == 1'),
        isTrue,
      );
      expect(
        rules.contains('effectiveAuthUserId() in resource.data.get(\'parentIds\', [])'),
        isTrue,
      );

      final gateway = File('functions/auth_gateway.js').readAsStringSync();
      expect(
        gateway.contains('copy.id = String(docId || copy.id || "").trim();'),
        isTrue,
      );
      expect(gateway.contains('action === "getOrCreateFamily"'), isTrue);
      expect(gateway.contains('action === "joinFamilyByCode"'), isTrue);
      expect(gateway.contains('action === "leaveFamily"'), isTrue);
    });
  });
}
