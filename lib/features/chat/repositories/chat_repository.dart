import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:swimming_school_app/features/chat/models/chat_dialog.dart';
import 'package:swimming_school_app/features/chat/models/chat_message.dart';

class ChatRepository {
  final FirebaseFirestore? _injectedFirestore;

  ChatRepository({FirebaseFirestore? firestore})
    : _injectedFirestore = firestore;

  FirebaseFirestore get _firestore =>
      _injectedFirestore ?? FirebaseFirestore.instance;

  CollectionReference get _chats => _firestore.collection('chats');

  /// Resolves the canonical support dialog ID for [userId].
  ///
  /// Defaults to [userId] (matching `firestore.rules` `chatId == request.auth.uid` /
  /// `effectiveAuthUserId()`), while preserving an already-populated legacy
  /// `support_admin_{userId}` thread if no canonical `{userId}` thread exists yet.
  static String resolveSupportDialogId(
    String userId, {
    Iterable<ChatDialog> existingDialogs = const <ChatDialog>[],
  }) {
    final cleanUserId = userId.trim();
    if (cleanUserId.isEmpty) return '';

    ChatDialog? canonicalDialog;
    ChatDialog? legacySupportDialog;
    final legacyId = 'support_admin_$cleanUserId';

    for (final dialog in existingDialogs) {
      if (dialog.type == 'coach_client' || dialog.type == 'recovery') continue;
      if (dialog.id == cleanUserId) {
        canonicalDialog = dialog;
        break;
      }
      if (dialog.id == legacyId && dialog.lastMessage.trim().isNotEmpty) {
        legacySupportDialog = dialog;
      }
    }

    if (canonicalDialog != null) return cleanUserId;
    if (legacySupportDialog != null) return legacyId;
    return cleanUserId;
  }

  /// Normalizes any support/admin alias type (e.g. `'client_admin'`) to canonical values.
  static String normalizeDialogType(String rawType) {
    final trimmed = rawType.trim();
    if (trimmed == 'coach_client' || trimmed == 'recovery') {
      return trimmed;
    }
    return 'support';
  }

  static String _trOrFallback(
    String key,
    String fallback, {
    Map<String, String>? namedArgs,
  }) {
    try {
      final translated = namedArgs != null
          ? key.tr(namedArgs: namedArgs)
          : key.tr();
      if (translated == key || translated.trim().isEmpty) {
        return fallback;
      }
      return translated;
    } catch (_) {
      return fallback;
    }
  }

  /// Stream all dialogs for the Admin Support & Monitoring Center
  Stream<List<ChatDialog>> streamAdminDialogs({String? branchId}) {
    return _chats.orderBy('updatedAt', descending: true).snapshots().map((
      snapshot,
    ) {
      final list = snapshot.docs
          .map((doc) => ChatDialog.fromJson(doc.data() as Map<String, dynamic>))
          .toList();
      if (branchId == null || branchId.isEmpty) {
        return list;
      }
      return list.where((d) {
        final effectiveBranch = d.branchId.isEmpty ? 'kyiv' : d.branchId;
        return effectiveBranch == branchId;
      }).toList();
    });
  }

  /// Backward compatible single client support dialog stream
  Stream<ChatDialog?> streamClientDialog(String clientId) {
    final cleanId = clientId.trim();
    if (cleanId.isEmpty) return Stream.value(null);
    return _chats.where('clientId', isEqualTo: cleanId).snapshots().map((
      snapshot,
    ) {
      if (snapshot.docs.isEmpty) return null;
      for (final doc in snapshot.docs) {
        final d = ChatDialog.fromJson(doc.data() as Map<String, dynamic>);
        if (d.type != 'coach_client') return d;
      }
      return ChatDialog.fromJson(
        snapshot.docs.first.data() as Map<String, dynamic>,
      );
    });
  }

  /// Stream all dialogs relevant to a specific Client (Support + Coach chats)
  Stream<List<ChatDialog>> streamClientDialogs(String clientId) {
    final cleanId = clientId.trim();
    if (cleanId.isEmpty) return Stream.value(const <ChatDialog>[]);
    return _chats
        .where('participantIds', arrayContains: cleanId)
        .snapshots()
        .map((snapshot) {
          final dialogs = snapshot.docs
              .map(
                (doc) =>
                    ChatDialog.fromJson(doc.data() as Map<String, dynamic>),
              )
              .toList();
          dialogs.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          return dialogs;
        });
  }

  /// Stream all dialogs relevant to a specific Coach (Support + Client chats)
  Stream<List<ChatDialog>> streamCoachDialogs(String coachId) {
    final cleanId = coachId.trim();
    if (cleanId.isEmpty) return Stream.value(const <ChatDialog>[]);
    return _chats
        .where('participantIds', arrayContains: cleanId)
        .snapshots()
        .map((snapshot) {
          final dialogs = snapshot.docs
              .map(
                (doc) =>
                    ChatDialog.fromJson(doc.data() as Map<String, dynamic>),
              )
              .toList();
          dialogs.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          return dialogs;
        });
  }

  Future<bool> _refreshAuthTokenBestEffort() async {
    if (Firebase.apps.isEmpty) return false;
    try {
      final current = FirebaseAuth.instance.currentUser;
      if (current == null) return false;
      await current.getIdToken(true).timeout(const Duration(seconds: 4));
      return true;
    } catch (_) {
      return false;
    }
  }

  static const int defaultMessagePageSize = 50;
  static const int messagePageStep = 50;

  /// Stream paginated messages for a specific dialog with instant local-cache priming,
  /// iOS initial-handshake stall protection, and one-shot token refresh retry.
  Stream<List<ChatMessage>> streamMessages(
    String dialogId, {
    Duration initialEmptyFallbackTimeout = const Duration(milliseconds: 2500),
    int limit = defaultMessagePageSize,
  }) {
    final cleanDialogId = dialogId.trim();
    if (cleanDialogId.isEmpty) {
      return Stream.value(const <ChatMessage>[]);
    }

    final effectiveLimit = limit > 0 ? limit : defaultMessagePageSize;

    late final StreamController<List<ChatMessage>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sub;
    Timer? initialFallbackTimer;
    bool hasSettledInitial = false;
    bool hasRetriedPermissionDenied = false;

    final query = _chats
        .doc(cleanDialogId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .limitToLast(effectiveLimit);

    void attachLiveSubscription() {
      sub?.cancel();
      sub = query.snapshots().listen(
        (snapshot) {
          hasSettledInitial = true;
          initialFallbackTimer?.cancel();
          if (!controller.isClosed) {
            final items = snapshot.docs
                .map((doc) => ChatMessage.fromJson(doc.data()))
                .toList();
            controller.add(items);
          }
        },
        onError: (Object error, StackTrace stackTrace) async {
          final isPermDenied =
              error is FirebaseException &&
              (error.code == 'permission-denied' ||
                  error.code == 'unauthenticated');
          if (isPermDenied && !hasRetriedPermissionDenied) {
            hasRetriedPermissionDenied = true;
            final refreshed = await _refreshAuthTokenBestEffort();
            if (refreshed && !controller.isClosed) {
              attachLiveSubscription();
              return;
            }
          }
          hasSettledInitial = true;
          initialFallbackTimer?.cancel();
          if (!controller.isClosed) {
            controller.addError(error, stackTrace);
          }
        },
      );
    }

    controller = StreamController<List<ChatMessage>>(
      onListen: () {
        // 1. Prime immediately from local disk cache if messages already exist locally
        query
            .get(const GetOptions(source: Source.cache))
            .then((cachedSnap) {
              if (!hasSettledInitial &&
                  !controller.isClosed &&
                  cachedSnap.docs.isNotEmpty) {
                hasSettledInitial = true;
                initialFallbackTimer?.cancel();
                controller.add(
                  cachedSnap.docs
                      .map((doc) => ChatMessage.fromJson(doc.data()))
                      .toList(),
                );
              }
            })
            .catchError((_) {});

        // 2. Guard against iOS empty-subcollection gRPC stall so spinner never spins forever
        initialFallbackTimer = Timer(initialEmptyFallbackTimeout, () {
          if (!hasSettledInitial && !controller.isClosed) {
            hasSettledInitial = true;
            controller.add(const <ChatMessage>[]);
          }
        });

        // 3. Attach live real-time Firestore subscription
        attachLiveSubscription();
      },
      onCancel: () async {
        initialFallbackTimer?.cancel();
        await sub?.cancel();
      },
    );

    return controller.stream;
  }

  /// Send message in any dialog (support or coach_client)
  Future<void> sendMessage({
    required String dialogId,
    required String senderId, // 'admin', coachId, or clientId
    String? senderName,
    String? senderRole, // 'coach', 'parent', 'admin', 'client'
    required String text,
    String? imageUrl,
    required String clientId,
    required String clientName,
    String clientAvatar = '',
    String? coachId,
    String? coachName,
    String? coachAvatar,
    String? childName,
    String type = 'support', // 'support', 'coach_client', 'recovery'
    String? clientRole,
    String? organizationId,
    String? branchId,
  }) async {
    final cleanDialogId = dialogId.trim();
    if (cleanDialogId.isEmpty) {
      throw ArgumentError('dialogId cannot be empty');
    }

    final normalizedType = normalizeDialogType(type);
    final messageId = _chats.doc(cleanDialogId).collection('messages').doc().id;
    final notifDocId = _firestore.collection('notifications').doc().id;
    final now = DateTime.now();

    final effectiveRole =
        senderRole ??
        (senderId == 'admin'
            ? 'admin'
            : (coachId != null && senderId == coachId ? 'coach' : 'parent'));

    final message = ChatMessage(
      id: messageId,
      dialogId: cleanDialogId,
      senderId: senderId,
      senderName: senderName,
      senderRole: effectiveRole,
      text: text,
      timestamp: now,
      isRead: false,
      imageUrl: imageUrl,
    );

    // 2. Determine unread increments and participants
    final isCoachSender = coachId != null && senderId == coachId;
    final isAdminSender = senderId == 'admin';

    dynamic unreadAdminCount;
    dynamic unreadCoachCount;
    dynamic unreadClientCount;

    if (normalizedType == 'coach_client') {
      // In Coach <-> Client chat: Admin is strictly stealth (unreadAdminCount stays 0)
      unreadAdminCount = FieldValue.increment(0);
      if (isCoachSender) {
        unreadClientCount = FieldValue.increment(1);
        unreadCoachCount = 0;
      } else {
        unreadCoachCount = FieldValue.increment(1);
        unreadClientCount = 0;
      }
    } else {
      // Support dialog (Client/Coach <-> Admin)
      unreadAdminCount = !isAdminSender
          ? FieldValue.increment(1)
          : FieldValue.increment(0);
      unreadClientCount = isAdminSender
          ? FieldValue.increment(1)
          : FieldValue.increment(0);
      unreadCoachCount = 0;
    }

    final participants = <String>{};
    if (clientId.isNotEmpty) participants.add(clientId);
    if (coachId != null && coachId.isNotEmpty) participants.add(coachId);
    if (normalizedType == 'support') participants.add('admin');

    final summaryText = text.isNotEmpty
        ? text
        : (imageUrl != null
              ? _trOrFallback('chat.photo_attachment', '📷 Фотографія')
              : '');

    // 3. Create push notification record in 'notifications' collection for FCM/APNs delivery
    String targetUserId = '';
    String notifTitle = 'CitySwim';
    String notifActionType = 'chat';

    if (normalizedType == 'coach_client') {
      notifActionType = 'coach_chat';
      if (isCoachSender) {
        targetUserId = clientId;
        final trimmedCoach = coachName?.trim() ?? '';
        notifTitle = trimmedCoach.isNotEmpty
            ? _trOrFallback(
                'chat.push_from_coach_named',
                'Повідомлення від тренера $trimmedCoach',
                namedArgs: {'name': trimmedCoach},
              )
            : _trOrFallback('chat.push_from_coach', 'Повідомлення від тренера');
      } else {
        targetUserId = coachId ?? '';
        final trimmedClient = clientName.trim();
        notifTitle = trimmedClient.isNotEmpty
            ? _trOrFallback(
                'chat.push_from_client_named',
                'Повідомлення від $trimmedClient',
                namedArgs: {'name': trimmedClient},
              )
            : _trOrFallback(
                'chat.push_from_client',
                'Нове повідомлення від клієнта',
              );
      }
    } else {
      notifActionType = 'chat';
      if (isAdminSender) {
        targetUserId = clientId;
        notifTitle = _trOrFallback(
          'chat.push_from_admin',
          'Повідомлення від адміністратора',
        );
      } else {
        final normBranch = (branchId ?? '').trim().toLowerCase();
        targetUserId = (normBranch.isEmpty || normBranch == 'kyiv')
            ? 'admin'
            : 'admin_$normBranch';
        final trimmedClient = clientName.trim();
        notifTitle = trimmedClient.isNotEmpty
            ? _trOrFallback(
                'chat.push_support_from_client',
                'Нове повідомлення: $trimmedClient',
                namedArgs: {'name': trimmedClient},
              )
            : _trOrFallback(
                'chat.push_support_new',
                'Нове звернення у підтримку',
              );
      }
    }

    WriteBatch buildBatch() {
      final batch = _firestore.batch();
      final messageRef = _chats
          .doc(cleanDialogId)
          .collection('messages')
          .doc(messageId);
      batch.set(messageRef, message.toJson());

      final dialogRef = _chats.doc(cleanDialogId);
      batch.set(dialogRef, {
        'id': cleanDialogId,
        'clientId': clientId,
        'clientName': clientName,
        if (clientAvatar.isNotEmpty) 'clientAvatar': clientAvatar,
        'lastMessage': summaryText,
        'lastMessageTime': Timestamp.fromDate(now),
        'updatedAt': Timestamp.fromDate(now),
        'lastSenderId': senderId,
        'unreadAdminCount': unreadAdminCount,
        'unreadClientCount': unreadClientCount,
        'unreadCoachCount': unreadCoachCount,
        'type': normalizedType,
        'participantIds': participants.toList(),
        'coachId': ?coachId,
        'coachName': ?coachName,
        'coachAvatar': ?coachAvatar,
        'childName': ?childName,
        'clientRole': ?clientRole,
        'organizationId': ?organizationId,
        if (branchId != null && branchId.isNotEmpty) 'branchId': branchId,
      }, SetOptions(merge: true));

      final bool canWriteClientNotif =
          isAdminSender || isCoachSender || targetUserId == senderId;
      if (canWriteClientNotif &&
          targetUserId.isNotEmpty &&
          summaryText.isNotEmpty) {
        final notifRef = _firestore.collection('notifications').doc(notifDocId);
        batch.set(notifRef, {
          'id': notifDocId,
          'userId': targetUserId,
          'title': notifTitle,
          'message': summaryText,
          'type': 'chat_push',
          'actionType': notifActionType,
          'dialogId': cleanDialogId,
          'senderId': senderId,
          'senderName':
              senderName ??
              (isAdminSender
                  ? _trOrFallback('chat.sender_admin', 'Адміністратор')
                  : (isCoachSender ? coachName : clientName)),
          'icon': 'messageSquare',
          'isRead': false,
          'timestamp': Timestamp.fromDate(now),
          if (branchId != null && branchId.isNotEmpty) 'branchId': branchId,
        });
      }
      return batch;
    }

    try {
      await buildBatch().commit().timeout(const Duration(seconds: 15));
    } on FirebaseException catch (err) {
      if (err.code == 'permission-denied' || err.code == 'unauthenticated') {
        final refreshed = await _refreshAuthTokenBestEffort();
        if (refreshed) {
          await buildBatch().commit().timeout(const Duration(seconds: 15));
          return;
        }
      }
      rethrow;
    }
  }

  /// Mark messages as read by a specific party
  Future<void> markMessagesAsRead(
    String dialogId, {
    bool isAdmin = false,
    bool isCoach = false,
    bool isClient = false,
  }) async {
    final cleanDialogId = dialogId.trim();
    if (cleanDialogId.isEmpty) return;

    final dialogRef = _chats.doc(cleanDialogId);
    final Map<String, dynamic> updates = {};
    if (isAdmin) updates['unreadAdminCount'] = 0;
    if (isCoach) updates['unreadCoachCount'] = 0;
    if (isClient) updates['unreadClientCount'] = 0;

    if (updates.isNotEmpty) {
      await dialogRef.update(updates).catchError((_) {});
    }
  }
}
