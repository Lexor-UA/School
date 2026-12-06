import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/chat/models/chat_dialog.dart';
import 'package:swimming_school_app/features/chat/models/chat_message.dart';
import 'package:swimming_school_app/features/chat/providers/chat_providers.dart';
import 'package:swimming_school_app/features/chat/repositories/chat_repository.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_chat_screen.dart';
import 'package:swimming_school_app/shared/utils/decoded_image_cache.dart';
import 'package:swimming_school_app/shared/widgets/avatar_picker.dart';
import 'package:swimming_school_app/shared/widgets/ios_keyboard_dismiss_wrapper.dart';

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

class _PaginatedFakeChatRepository extends ChatRepository {
  final List<ChatMessage> storedMessages;
  final List<int> requestedLimits = [];

  _PaginatedFakeChatRepository(this.storedMessages);

  @override
  Stream<List<ChatDialog>> streamClientDialogs(String clientId) {
    return Stream<List<ChatDialog>>.value(const <ChatDialog>[]);
  }

  @override
  Stream<List<ChatMessage>> streamMessages(
    String dialogId, {
    Duration initialEmptyFallbackTimeout = const Duration(milliseconds: 2500),
    int limit = ChatRepository.defaultMessagePageSize,
  }) {
    requestedLimits.add(limit);
    final slice = storedMessages.length > limit
        ? storedMessages.sublist(storedMessages.length - limit)
        : storedMessages;
    return Stream<List<ChatMessage>>.value(
      List<ChatMessage>.unmodifiable(slice),
    );
  }

  @override
  Future<void> markMessagesAsRead(
    String dialogId, {
    bool isAdmin = false,
    bool isCoach = false,
    bool isClient = false,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    await EasyLocalization.ensureInitialized();
  });

  group('1. resolveAppTextScaler (iOS Dynamic Type clamping)', () {
    test('respects system textScaler within [0.92, 1.20] and [0.92, 1.12] <360dp', () {
      for (final width in [340.0, 375.0, 390.0, 800.0]) {
        final maxExpected = width < 360.0 ? 1.12 : 1.20;
        final cases = <(double input, double expected)>[
          (0.60, 0.92),
          (1.00, 1.00),
          (1.15, width < 360.0 ? 1.12 : 1.15),
          (2.00, maxExpected),
        ];
        for (final (input, expected) in cases) {
          final mq = MediaQueryData(
            size: Size(width, 844),
            textScaler: TextScaler.linear(input),
          );
          final resolved = resolveAppTextScaler(mq);
          expect(
            resolved.scale(100),
            closeTo(expected * 100, 0.01),
            reason: 'width=$width input=$input',
          );
        }
      }
    });
  });

  group('2. IosKeyboardDismissWrapper UX', () {
    testWidgets('shows Done bar above numeric/phone keyboard, hides for text, unfocuses on outside tap', (tester) async {
      final phoneFocus = FocusNode();
      final nameFocus = FocusNode();
      addTearDown(() {
        phoneFocus.dispose();
        nameFocus.dispose();
      });

      Widget buildHarness({double bottomInset = 280}) {
        return MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(390, 844),
              viewInsets: EdgeInsets.only(bottom: bottomInset),
            ),
            child: IosKeyboardDismissWrapper(
              isDark: true,
              doneLabel: 'Готово',
              forceIosToolbarForTest: true,
              child: Scaffold(
                body: Column(
                  children: [
                    const SizedBox(height: 80),
                    Container(
                      key: const Key('empty_outside_space'),
                      height: 80,
                      width: double.infinity,
                      color: Colors.transparent,
                    ),
                    TextField(
                      key: const Key('phone_field'),
                      focusNode: phoneFocus,
                      keyboardType: TextInputType.phone,
                    ),
                    TextField(
                      key: const Key('text_field'),
                      focusNode: nameFocus,
                      keyboardType: TextInputType.text,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildHarness(bottomInset: 280));
      expect(find.byKey(const Key('ios_keyboard_done_button')), findsNothing);

      // Focus phone field -> Done bar appears
      await tester.tap(find.byKey(const Key('phone_field')));
      await tester.pump();
      expect(phoneFocus.hasFocus, isTrue);
      expect(find.byKey(const Key('ios_keyboard_done_button')), findsOneWidget);
      expect(find.text('Готово'), findsOneWidget);

      // Tap Done -> unfocuses and bar disappears
      await tester.tap(find.byKey(const Key('ios_keyboard_done_button')));
      await tester.pump();
      expect(phoneFocus.hasFocus, isFalse);
      expect(find.byKey(const Key('ios_keyboard_done_button')), findsNothing);

      // Focus plain text field -> numeric Done bar stays hidden
      await tester.tap(find.byKey(const Key('text_field')));
      await tester.pump();
      expect(nameFocus.hasFocus, isTrue);
      expect(find.byKey(const Key('ios_keyboard_done_button')), findsNothing);

      // Tap empty outside space -> unfocuses text field
      await tester.tap(find.byKey(const Key('empty_outside_space')));
      await tester.pump();
      expect(nameFocus.hasFocus, isFalse);
    });
  });

  group('3. DecodedImageCache LRU behavior', () {
    setUp(DecodedImageCache.clear);
    tearDown(DecodedImageCache.clear);

    test('returns identical cached Uint8List, handles malformed Base64, and enforces maxEntries LRU', () {
      const tinyPngBase64 =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
      const uri = 'data:image/png;base64,$tinyPngBase64';

      final first = DecodedImageCache.resolveDataUrlBytes(uri);
      final second = DecodedImageCache.resolveDataUrlBytes(uri);
      expect(first, isNotNull);
      expect(identical(first, second), isTrue);
      expect(DecodedImageCache.length, equals(1));

      expect(DecodedImageCache.resolveDataUrlBytes('data:image/png;base64,!!!not_base64!!!'), isNull);
      expect(DecodedImageCache.resolveDataUrlBytes('https://example.com/a.png'), isNull);

      DecodedImageCache.clear();
      for (int i = 0; i < DecodedImageCache.maxEntries + 12; i++) {
        final encoded = base64Encode(utf8.encode('img-payload-$i'));
        final bytes = DecodedImageCache.resolveDataUrlBytes('data:image/png;base64,$encoded');
        expect(bytes, isNotNull);
      }
      expect(DecodedImageCache.length, equals(DecodedImageCache.maxEntries));
    });
  });

  group('4. Chat Pagination (.limitToLast(50) + Load Older Messages)', () {
    testWidgets('initially loads 50 tail messages and loads remaining older messages on tap', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final baseTime = DateTime(2026, 12, 1, 10, 0);
      final messages = List<ChatMessage>.generate(
        55,
        (i) => ChatMessage(
          id: 'msg_${i + 1}',
          dialogId: 'client_pag_1',
          senderId: i.isEven ? 'client_pag_1' : 'admin',
          text: 'Paged message #${i + 1}',
          timestamp: baseTime.add(Duration(minutes: i)),
        ),
      );
      final fakeRepo = _PaginatedFakeChatRepository(messages);

      const user = AppUser(
        id: 'client_pag_1',
        name: 'Maria Koval',
        role: UserRole.parent,
        branchId: 'kyiv',
        organizationId: 'cityswim',
      );

      final container = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(() => _FixedUserAuthController(user)),
          chatRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: EasyLocalization(
            supportedLocales: const [Locale('uk'), Locale('en'), Locale('de'), Locale('ru')],
            path: 'assets/translations',
            fallbackLocale: const Locale('uk'),
            startLocale: const Locale('uk'),
            assetLoader: const _DiskJsonAssetLoader(),
            child: Builder(
              builder: (context) => MaterialApp(
                locale: context.locale,
                localizationsDelegates: context.localizationDelegates,
                supportedLocales: context.supportedLocales,
                home: const ParentChatScreen(dialogId: 'client_pag_1'),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      expect(fakeRepo.requestedLimits, equals([50]));
      expect(find.text('Paged message #55'), findsOneWidget);
      expect(find.text('Paged message #1'), findsNothing);

      // Scroll to top of ListView to reveal "Load older messages" pill
      final listController = tester.widget<ListView>(find.byType(ListView)).controller!;
      listController.jumpTo(0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final loadOlderBtn = find.byKey(const Key('chat_load_older_button'));
      expect(loadOlderBtn, findsOneWidget);

      await tester.tap(loadOlderBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();

      expect(fakeRepo.requestedLimits, equals([50, 100]));
      expect(
        container.read(chatMessagesLimitControllerProvider)['client_pag_1'],
        equals(100),
      );
      expect(find.text('Paged message #1'), findsOneWidget);
      expect(find.byKey(const Key('chat_load_older_button')), findsNothing);
    });
  });

  group('5. Local Poppins font assets & pubspec registration', () {
    test('all 8 Poppins TTFs + OFL.txt exist with exact lengths and pubspec.yaml lists assets/fonts/', () {
      const expected = <String, int>{
        'Poppins-Light.ttf': 156188,
        'Poppins-Regular.ttf': 154628,
        'Poppins-Italic.ttf': 178112,
        'Poppins-Medium.ttf': 152860,
        'Poppins-SemiBold.ttf': 151516,
        'Poppins-Bold.ttf': 150292,
        'Poppins-ExtraBold.ttf': 149072,
        'Poppins-Black.ttf': 147708,
      };
      for (final entry in expected.entries) {
        final f = File('assets/fonts/${entry.key}');
        expect(f.existsSync(), isTrue, reason: 'Missing ${entry.key}');
        expect(f.lengthSync(), equals(entry.value), reason: 'Wrong size ${entry.key}');
      }
      expect(File('assets/fonts/OFL.txt').existsSync(), isTrue);

      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec.contains('- assets/fonts/'), isTrue);
      expect(
        RegExp(r'^version:\s+\d+\.\d+\.\d+\+\d+', multiLine: true).hasMatch(pubspec),
        isTrue,
      );
    });
  });

  group('6. AvatarPicker Camera + Gallery modal (no BackdropFilter, 0 overflow on 360dp)', () {
    testWidgets('shows both Camera and Gallery options without BackdropFilter on narrow 360x780 viewport', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const user = AppUser(
        id: 'client_av_1',
        name: 'Олена Коваль',
        role: UserRole.parent,
        branchId: 'kyiv',
        organizationId: 'cityswim',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(() => _FixedUserAuthController(user)),
          ],
          child: EasyLocalization(
            supportedLocales: const [Locale('uk'), Locale('en'), Locale('de'), Locale('ru')],
            path: 'assets/translations',
            fallbackLocale: const Locale('uk'),
            startLocale: const Locale('uk'),
            assetLoader: const _DiskJsonAssetLoader(),
            child: Builder(
              builder: (context) => MaterialApp(
                locale: context.locale,
                localizationsDelegates: context.localizationDelegates,
                supportedLocales: context.supportedLocales,
                home: const Scaffold(
                  body: Center(
                    child: AvatarPicker(
                      heroTag: 'test_avatar_hero',
                      radius: 40,
                      showCameraIcon: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.byType(AvatarPicker));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byKey(const Key('avatar_take_photo_option')), findsOneWidget);
      expect(find.byKey(const Key('avatar_choose_gallery_option')), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
