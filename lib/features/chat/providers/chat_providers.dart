import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/chat/models/chat_dialog.dart';
import 'package:swimming_school_app/features/chat/models/chat_message.dart';
import 'package:swimming_school_app/features/chat/repositories/chat_repository.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';

import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository();
});

final adminChatDialogsStreamProvider = StreamProvider<List<ChatDialog>>((ref) {
  final user = ref.watch(authControllerProvider);
  if (user == null) {
    return const Stream.empty();
  }
  final repo = ref.watch(chatRepositoryProvider);
  final tenancy = ref.watch(tenancyControllerProvider);
  final branchId = tenancy.isAllLocationsSelected
      ? null
      : tenancy.effectiveBranch.id;
  return repo.streamAdminDialogs(branchId: branchId);
});

final clientChatDialogStreamProvider =
    StreamProvider.family<ChatDialog?, String>((ref, clientId) {
      final authUserId = ref.watch(authControllerProvider.select((u) => u?.id));
      final cleanId = clientId.trim();
      if (authUserId == null || cleanId.isEmpty) {
        return Stream.value(null);
      }
      final repo = ref.watch(chatRepositoryProvider);
      return repo.streamClientDialog(cleanId);
    });

final clientAllDialogsStreamProvider =
    StreamProvider.family<List<ChatDialog>, String>((ref, clientId) {
      final authUserId = ref.watch(authControllerProvider.select((u) => u?.id));
      final cleanId = clientId.trim();
      if (authUserId == null || cleanId.isEmpty) {
        return Stream.value(const <ChatDialog>[]);
      }
      final repo = ref.watch(chatRepositoryProvider);
      return repo.streamClientDialogs(cleanId);
    });

final coachAllDialogsStreamProvider =
    StreamProvider.family<List<ChatDialog>, String>((ref, coachId) {
      final authUserId = ref.watch(authControllerProvider.select((u) => u?.id));
      final cleanId = coachId.trim();
      if (authUserId == null || cleanId.isEmpty) {
        return Stream.value(const <ChatDialog>[]);
      }
      final repo = ref.watch(chatRepositoryProvider);
      return repo.streamCoachDialogs(cleanId);
    });

class ChatMessagesLimitNotifier extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() => const <String, int>{};

  int limitFor(String dialogId) =>
      state[dialogId.trim()] ?? ChatRepository.defaultMessagePageSize;

  void loadMore(String dialogId) {
    final key = dialogId.trim();
    if (key.isEmpty) return;
    final current = state[key] ?? ChatRepository.defaultMessagePageSize;
    state = <String, int>{
      ...state,
      key: current + ChatRepository.messagePageStep,
    };
  }
}

final chatMessagesLimitControllerProvider =
    NotifierProvider<ChatMessagesLimitNotifier, Map<String, int>>(
      ChatMessagesLimitNotifier.new,
    );

final chatMessagesStreamProvider =
    StreamProvider.family<List<ChatMessage>, String>((ref, dialogId) {
      final cleanId = dialogId.trim();
      if (cleanId.isEmpty) {
        return Stream.value(const <ChatMessage>[]);
      }
      final authUserId = ref.watch(authControllerProvider.select((u) => u?.id));
      if (authUserId == null && !cleanId.startsWith('recovery_')) {
        return Stream.value(const <ChatMessage>[]);
      }
      final limit = ref.watch(
        chatMessagesLimitControllerProvider.select(
          (limits) => limits[cleanId] ?? ChatRepository.defaultMessagePageSize,
        ),
      );
      final repo = ref.watch(chatRepositoryProvider);
      return repo.streamMessages(cleanId, limit: limit);
    });

/// Resolves the active support dialog ID for a client (`user.id` by default,
/// or an already-populated legacy `support_admin_{user.id}` dialog if present).
final resolvedClientSupportDialogIdProvider = Provider.family<String, String>((
  ref,
  userId,
) {
  final cleanUserId = userId.trim();
  if (cleanUserId.isEmpty) return '';
  final dialogs =
      ref.watch(clientAllDialogsStreamProvider(cleanUserId)).value ??
      const <ChatDialog>[];
  return ChatRepository.resolveSupportDialogId(
    cleanUserId,
    existingDialogs: dialogs,
  );
});

// A provider that maps userId and name to user role ('coach', 'parent', 'admin'),
// sharing adminAllUsersDocsProvider instead of opening a duplicate 'users' listener.
final usersRoleMapProvider = StreamProvider<Map<String, String>>((ref) async* {
  final user = ref.watch(authControllerProvider);
  if (user == null) {
    yield const <String, String>{};
    return;
  }
  final docs = await ref.watch(adminAllUsersDocsProvider.future);
  final map = <String, String>{};
  for (final doc in docs) {
    final data = doc.data();
    final role = data['role']?.toString().toLowerCase() ?? 'parent';
    map[doc.id] = role;
    final name = data['name']?.toString().trim().toLowerCase();
    if (name != null && name.isNotEmpty) {
      map['name_$name'] = role;
    }
  }
  yield map;
});

// Total unread dialogs count for Admin Support Center (only support/recovery, excluding coach_client)
final unreadAdminChatBadgeProvider = Provider<int>((ref) {
  final dialogsAsync = ref.watch(adminChatDialogsStreamProvider);
  return dialogsAsync.maybeWhen(
    data: (dialogs) {
      int count = 0;
      for (final dialog in dialogs) {
        if (dialog.unreadAdminCount > 0) {
          count++;
        }
      }
      return count;
    },
    orElse: () => 0,
  );
});

// Total unread count for a Coach across their dialogs
final coachUnreadBadgeProvider = Provider.family<int, String>((ref, coachId) {
  final dialogsAsync = ref.watch(coachAllDialogsStreamProvider(coachId));
  return dialogsAsync.maybeWhen(
    data: (dialogs) {
      int count = 0;
      for (final d in dialogs) {
        if (d.type == 'support' && d.unreadClientCount > 0) {
          count += d.unreadClientCount;
        } else if (d.type == 'coach_client' && d.unreadCoachCount > 0) {
          count += d.unreadCoachCount;
        }
      }
      return count;
    },
    orElse: () => 0,
  );
});

// Total unread count for a Client across their dialogs
final clientUnreadBadgeProvider = Provider.family<int, String>((ref, clientId) {
  final dialogsAsync = ref.watch(clientAllDialogsStreamProvider(clientId));
  return dialogsAsync.maybeWhen(
    data: (dialogs) {
      int count = 0;
      for (final d in dialogs) {
        if (d.unreadClientCount > 0) {
          count += d.unreadClientCount;
        }
      }
      return count;
    },
    orElse: () => 0,
  );
});
