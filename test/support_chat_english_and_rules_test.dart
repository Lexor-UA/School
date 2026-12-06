import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/chat/models/chat_dialog.dart';
import 'package:swimming_school_app/features/chat/models/chat_message.dart';
import 'package:swimming_school_app/features/chat/providers/chat_providers.dart';
import 'package:swimming_school_app/features/chat/repositories/chat_repository.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_chat_screen.dart';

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

class _RecordedSendCall {
  final String dialogId;
  final String senderId;
  final String clientId;
  final String type;
  final String text;
  final String? branchId;

  const _RecordedSendCall({
    required this.dialogId,
    required this.senderId,
    required this.clientId,
    required this.type,
    required this.text,
    this.branchId,
  });
}

class _FakeChatRepository extends ChatRepository {
  final List<ChatDialog> clientDialogs;
  final List<_RecordedSendCall> sendCalls = [];
  final List<String> markedReadDialogIds = [];
  bool shouldFailSend = false;
  bool shouldFailNextStream = false;
  int streamSubscriptionCount = 0;

  final StreamController<List<ChatMessage>> _messagesController =
      StreamController<List<ChatMessage>>.broadcast();
  final List<ChatMessage> _storedMessages = [];

  _FakeChatRepository({
    this.clientDialogs = const <ChatDialog>[],
    List<ChatMessage> initialMessages = const <ChatMessage>[],
  }) {
    _storedMessages.addAll(initialMessages);
  }

  void dispose() {
    _messagesController.close();
  }

  @override
  Stream<List<ChatDialog>> streamClientDialogs(String clientId) {
    return Stream<List<ChatDialog>>.value(clientDialogs);
  }

  @override
  Stream<List<ChatMessage>> streamMessages(
    String dialogId, {
    Duration initialEmptyFallbackTimeout = const Duration(milliseconds: 2500),
    int limit = ChatRepository.defaultMessagePageSize,
  }) {
    streamSubscriptionCount++;
    if (shouldFailNextStream) {
      shouldFailNextStream = false;
      return Stream<List<ChatMessage>>.error(
        StateError('Simulated permission-denied'),
      );
    }

    List<ChatMessage> sliceTail(List<ChatMessage> items) {
      if (limit > 0 && items.length > limit) {
        return List<ChatMessage>.unmodifiable(
          items.sublist(items.length - limit),
        );
      }
      return List<ChatMessage>.unmodifiable(items);
    }

    late final StreamController<List<ChatMessage>> subController;
    StreamSubscription<List<ChatMessage>>? innerSub;
    subController = StreamController<List<ChatMessage>>(
      onListen: () {
        subController.add(sliceTail(_storedMessages));
        innerSub = _messagesController.stream.listen(
          (items) {
            if (!subController.isClosed) {
              subController.add(sliceTail(items));
            }
          },
        );
      },
      onCancel: () async {
        await innerSub?.cancel();
      },
    );
    return subController.stream;
  }

  @override
  Future<void> sendMessage({
    required String dialogId,
    required String senderId,
    String? senderName,
    String? senderRole,
    required String text,
    String? imageUrl,
    required String clientId,
    required String clientName,
    String clientAvatar = '',
    String? coachId,
    String? coachName,
    String? coachAvatar,
    String? childName,
    String type = 'support',
    String? clientRole,
    String? organizationId,
    String? branchId,
  }) async {
    sendCalls.add(
      _RecordedSendCall(
        dialogId: dialogId,
        senderId: senderId,
        clientId: clientId,
        type: ChatRepository.normalizeDialogType(type),
        text: text,
        branchId: branchId,
      ),
    );
    if (shouldFailSend) {
      throw StateError('Simulated network / Firestore write failure');
    }
    _storedMessages.add(
      ChatMessage(
        id: 'msg_${_storedMessages.length + 1}',
        dialogId: dialogId,
        senderId: senderId,
        senderName: senderName,
        senderRole: senderRole,
        text: text,
        timestamp: DateTime(2026, 11, 14, 22, 12),
      ),
    );
    _messagesController.add(List<ChatMessage>.unmodifiable(_storedMessages));
  }

  @override
  Future<void> markMessagesAsRead(
    String dialogId, {
    bool isAdmin = false,
    bool isCoach = false,
    bool isClient = false,
  }) async {
    markedReadDialogIds.add(dialogId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    await EasyLocalization.ensureInitialized();
  });

  group('ChatRepository — Canonical Support Dialog Resolution & Type Normalization', () {
    test('resolveSupportDialogId defaults to canonical user.id and preserves populated legacy thread only when needed', () {
      const uid = 'uid_english_parent_42';
      final now = DateTime(2026, 11, 14, 22, 0);

      // 1. Brand-new client with zero dialogs -> canonical uid
      expect(
        ChatRepository.resolveSupportDialogId(uid),
        equals(uid),
      );

      // 2. Populated legacy support_admin_{uid} without canonical {uid} -> preserves legacy thread
      final legacyDialog = ChatDialog(
        id: 'support_admin_$uid',
        clientId: uid,
        clientName: 'Alex English',
        lastMessage: 'Need schedule help',
        lastMessageTime: now,
        updatedAt: now,
        type: 'support',
      );
      expect(
        ChatRepository.resolveSupportDialogId(uid, existingDialogs: [legacyDialog]),
        equals('support_admin_$uid'),
      );

      // 3. Both canonical {uid} and legacy support_admin_{uid} exist -> prefers canonical {uid}
      final canonicalDialog = ChatDialog(
        id: uid,
        clientId: uid,
        clientName: 'Alex English',
        lastMessage: 'Hello CitySwim',
        lastMessageTime: now,
        updatedAt: now,
        type: 'support',
      );
      expect(
        ChatRepository.resolveSupportDialogId(
          uid,
          existingDialogs: [legacyDialog, canonicalDialog],
        ),
        equals(uid),
      );

      // 4. Empty legacy dialog (lastMessage == '') is ignored -> canonical uid
      final emptyLegacy = legacyDialog.copyWith(lastMessage: '   ');
      expect(
        ChatRepository.resolveSupportDialogId(uid, existingDialogs: [emptyLegacy]),
        equals(uid),
      );
    });

    test('normalizeDialogType maps client_admin and aliases to canonical support', () {
      expect(ChatRepository.normalizeDialogType('client_admin'), equals('support'));
      expect(ChatRepository.normalizeDialogType('support'), equals('support'));
      expect(ChatRepository.normalizeDialogType(''), equals('support'));
      expect(ChatRepository.normalizeDialogType('coach_client'), equals('coach_client'));
      expect(ChatRepository.normalizeDialogType('recovery'), equals('recovery'));
    });
  });

  group('English (en) Support Chat UI — Loading, Sending, Error Recovery & Retry', () {
    const testUser = AppUser(
      id: 'client_en_1',
      name: 'Emma Watson',
      loginId: 'emma@example.com',
      role: UserRole.parent,
      branchId: 'vienna',
    );

    Widget buildEnglishChatHarness({
      required _FakeChatRepository fakeRepo,
      String? explicitDialogId,
    }) {
      return EasyLocalization(
        supportedLocales: const [
          Locale('uk'),
          Locale('en'),
          Locale('de'),
          Locale('ru'),
        ],
        path: 'assets/translations',
        assetLoader: const _DiskJsonAssetLoader(),
        startLocale: const Locale('en'),
        fallbackLocale: const Locale('en'),
        child: ProviderScope(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            authControllerProvider.overrideWith(
              () => _FixedUserAuthController(testUser),
            ),
            chatRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: Builder(
            builder: (ctx) => MaterialApp(
              locale: ctx.locale,
              supportedLocales: ctx.supportedLocales,
              localizationsDelegates: ctx.localizationDelegates,
              home: ParentChatScreen(
                dialogId: explicitDialogId,
                title: 'CitySwim Support',
                subtitle: 'School Administration',
                recipientId: 'admin',
                recipientName: 'CitySwim Support',
                type: 'support',
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('Loads English CitySwim Support empty state cleanly and sends message to canonical user.id dialog', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeRepo = _FakeChatRepository();
      addTearDown(fakeRepo.dispose);

      await tester.pumpWidget(buildEnglishChatHarness(fakeRepo: fakeRepo));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Header & English empty-state text render without spinning CircularProgressIndicator
      expect(find.text('CitySwim Support'), findsOneWidget);
      expect(find.text('School Administration'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.text('No messages.\nWrite to us, and we will gladly help you!'),
        findsOneWidget,
      );
      expect(find.text('Message...'), findsOneWidget);

      // Type a message in English and press Send
      await tester.enterText(find.byType(TextField), 'Hello, when is the next swim class?');
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Verify canonical dialogId & support type were sent
      expect(fakeRepo.sendCalls, hasLength(1));
      expect(fakeRepo.sendCalls.single.dialogId, equals('client_en_1'));
      expect(fakeRepo.sendCalls.single.type, equals('support'));
      expect(fakeRepo.sendCalls.single.senderId, equals('client_en_1'));
      expect(fakeRepo.sendCalls.single.branchId, equals('vienna'));
      expect(
        fakeRepo.sendCalls.single.text,
        equals('Hello, when is the next swim class?'),
      );

      // Sent message bubble appears in the conversation and input is cleared
      expect(find.text('Hello, when is the next swim class?'), findsOneWidget);
      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.controller?.text, isEmpty);
    });

    testWidgets('Restores unsent text and shows localized English error SnackBar when sendMessage fails', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeRepo = _FakeChatRepository()..shouldFailSend = true;
      addTearDown(fakeRepo.dispose);

      await tester.pumpWidget(buildEnglishChatHarness(fakeRepo: fakeRepo));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      const draft = 'Important question that must not be lost';
      await tester.enterText(find.byType(TextField), draft);
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Unsent draft is restored to TextField
      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.controller?.text, equals(draft));

      // Localized English error feedback is shown
      expect(
        find.text('Failed to send message. Please check your connection and try again.'),
        findsOneWidget,
      );
    });

    testWidgets('Renders Try again button on stream error and recovers cleanly when tapped', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeRepo = _FakeChatRepository()..shouldFailNextStream = true;
      addTearDown(fakeRepo.dispose);

      await tester.pumpWidget(buildEnglishChatHarness(fakeRepo: fakeRepo));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Try again'), findsOneWidget);
      expect(fakeRepo.streamSubscriptionCount, equals(1));

      // Tap Try again -> invalidates stream provider and loads empty state cleanly
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakeRepo.streamSubscriptionCount, equals(2));
      expect(
        find.text('No messages.\nWrite to us, and we will gladly help you!'),
        findsOneWidget,
      );
    });

    testWidgets('Preserves populated legacy support_admin_ thread when no canonical dialog exists yet', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime(2026, 11, 14, 21, 0);
      final fakeRepo = _FakeChatRepository(
        clientDialogs: [
          ChatDialog(
            id: 'support_admin_client_en_1',
            clientId: 'client_en_1',
            clientName: 'Emma Watson',
            lastMessage: 'Previous legacy support message',
            lastMessageTime: now,
            updatedAt: now,
            type: 'support',
          ),
        ],
      );
      addTearDown(fakeRepo.dispose);

      await tester.pumpWidget(buildEnglishChatHarness(fakeRepo: fakeRepo));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.enterText(find.byType(TextField), 'Follow-up in legacy thread');
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(fakeRepo.sendCalls, hasLength(1));
      expect(fakeRepo.sendCalls.single.dialogId, equals('support_admin_client_en_1'));
      expect(fakeRepo.sendCalls.single.type, equals('support'));
    });
  });

  group('Source & Security Rules Regression Audit', () {
    test('parent_home_tab.dart uses canonical resolvedClientSupportDialogIdProvider and support type', () {
      final content = File('lib/features/parent/presentation/parent_home_tab.dart')
          .readAsStringSync();

      expect(content.contains('support_admin_\${user.id}'), isFalse);
      expect(content.contains("type: 'client_admin'"), isFalse);
      expect(content.contains("recipientId: 'admin_support'"), isFalse);
      expect(
        content.contains('resolvedClientSupportDialogIdProvider(user.id)'),
        isTrue,
      );
    });

    test('firestore.rules permits canonical, legacy support_admin_, and atomic WriteBatch getAfter chat messages', () {
      final rules = File('firestore.rules').readAsStringSync();

      expect(rules.contains("'support_admin_' + request.auth.uid"), isTrue);
      expect(rules.contains("'support_admin_' + effectiveAuthUserId()"), isTrue);
      expect(
        rules.contains('existsAfter(/databases/\$(database)/documents/chats/\$(chatId))'),
        isTrue,
      );
      expect(
        rules.contains('getAfter(/databases/\$(database)/documents/chats/\$(chatId))'),
        isTrue,
      );
    });
  });
}
