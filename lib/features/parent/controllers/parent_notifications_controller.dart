import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/chat/providers/chat_providers.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/class_activity.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/notification/services/branch_notification_service.dart';

class ParentNotification {
  final String id;
  final String title;
  final String message;
  final DateTime timestamp;
  final IconData icon;
  final Color? iconColor;
  final bool isRead;
  final String? actionType; // 'chat', 'coach_chat', 'calendar', 'subscription', 'family_invite'
  final String? dialogId;
  final String? inviteCode;
  final String? senderId;
  final String? senderName;
  final String? inviteStatus; // 'pending', 'accepted', 'declined'

  const ParentNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.timestamp,
    required this.icon,
    this.iconColor,
    this.isRead = false,
    this.actionType,
    this.dialogId,
    this.inviteCode,
    this.senderId,
    this.senderName,
    this.inviteStatus,
  });

  ParentNotification copyWith({
    bool? isRead,
    String? inviteStatus,
  }) {
    return ParentNotification(
      id: id,
      title: title,
      message: message,
      timestamp: timestamp,
      icon: icon,
      iconColor: iconColor,
      isRead: isRead ?? this.isRead,
      actionType: actionType,
      dialogId: dialogId,
      inviteCode: inviteCode,
      senderId: senderId,
      senderName: senderName,
      inviteStatus: inviteStatus ?? this.inviteStatus,
    );
  }
}

class ParentNotificationsState {
  final List<ParentNotification> notifications;
  final Set<String> readIds;

  const ParentNotificationsState({
    required this.notifications,
    required this.readIds,
  });

  int get unreadCount => notifications.where((n) => !n.isRead).length;
  bool get hasUnread => unreadCount > 0;
}

final parentFirestoreNotificationsStreamProvider =
    StreamProvider.family<List<ParentNotification>, String>((ref, userId) {
  return FirebaseFirestore.instance
      .collection('notifications')
      .where('userId', isEqualTo: userId)
      .snapshots()
      .map((snapshot) {
    final list = <ParentNotification>[];
    for (final doc in snapshot.docs) {
      try {
        final data = doc.data();
        if (data['type'] == 'chat_push') {
          // Real-time chat notifications are synthesized directly from chats stream in step 2
          continue;
        }
        final iconName = data['icon']?.toString() ?? 'bell';
        IconData iconData;
        switch (iconName) {
          case 'heartHandshake':
            iconData = LucideIcons.heartHandshake;
            break;
          case 'creditCard':
            iconData = LucideIcons.creditCard;
            break;
          case 'messageSquare':
            iconData = LucideIcons.messageSquare;
            break;
          case 'calendarClock':
            iconData = LucideIcons.calendarClock;
            break;
          case 'snowflake':
            iconData = LucideIcons.snowflake;
            break;
          case 'award':
            iconData = LucideIcons.award;
            break;
          case 'bellRing':
          default:
            iconData = LucideIcons.bellRing;
            break;
        }

        Color? iconColor;
        if (data['iconColor'] != null && data['iconColor'] is int) {
          iconColor = Color(data['iconColor'] as int);
        }

        DateTime timestamp = DateTime.now();
        if (data['timestamp'] is Timestamp) {
          timestamp = (data['timestamp'] as Timestamp).toDate();
        } else if (data['timestamp'] is String) {
          timestamp = DateTime.tryParse(data['timestamp'] as String) ?? DateTime.now();
        }

        list.add(
          ParentNotification(
            id: doc.id,
            title: ClassActivity.sanitizeNotificationText(
              data['title']?.toString() ?? 'notifications.sub_reminder_title'.tr(),
            ),
            message: ClassActivity.sanitizeNotificationText(
              data['message']?.toString() ?? '',
            ),
            timestamp: timestamp,
            icon: iconData,
            iconColor: iconColor ?? const Color(0xFFF59E0B),
            isRead: data['isRead'] as bool? ?? false,
            actionType: data['actionType']?.toString() ?? 'subscription',
            dialogId: data['dialogId']?.toString(),
            inviteCode: data['inviteCode']?.toString(),
            senderId: data['senderId']?.toString(),
            senderName: data['senderName']?.toString(),
            inviteStatus: data['status']?.toString() ?? 'pending',
          ),
        );
      } catch (e) {
        debugPrint('Error parsing notification ${doc.id}: $e');
      }
    }
    return list;
  });
});

class ParentNotificationsController extends Notifier<ParentNotificationsState> {
  static const _prefsKeyPrefix = 'read_parent_notifications_v1_';
  static const _clearedPrefsKeyPrefix = 'cleared_parent_notifications_v1_';

  String _getPrefsKey(String userId) => '$_prefsKeyPrefix$userId';
  String _getClearedPrefsKey(String userId) => '$_clearedPrefsKeyPrefix$userId';

  @override
  ParentNotificationsState build() {
    final user = ref.watch(authControllerProvider);
    final prefs = ref.watch(sharedPrefsProvider);
    final userId = user?.id ?? 'guest';

    final savedReadIds = prefs.getStringList(_getPrefsKey(userId))?.toSet() ?? <String>{};
    final savedClearedIds = prefs.getStringList(_getClearedPrefsKey(userId))?.toSet() ?? <String>{};
    final allNotifications = <ParentNotification>[];

    // 1. Cloud Notifications from Firestore (Admin reminders & alerts)
    if (user != null) {
      final cloudNotifsAsync = ref.watch(parentFirestoreNotificationsStreamProvider(user.id));
      cloudNotifsAsync.whenData((notifs) {
        for (final item in notifs) {
          final isRead = item.isRead || savedReadIds.contains(item.id);
          allNotifications.add(item.copyWith(isRead: isRead));
        }
      });
    }

    // 2. Chat dialogs with admin or coach (unread messages or reminders)
    if (user != null) {
      final clientDialogsAsync = ref.watch(clientAllDialogsStreamProvider(user.id));
      clientDialogsAsync.whenData((dialogs) {
        for (final dialog in dialogs) {
          final isUnread = dialog.unreadClientCount > 0;
          final msgText = dialog.lastMessage.toLowerCase();
          final isReminder = msgText.contains('абонемент') ||
              msgText.contains('нагаду') ||
              msgText.contains('cityswim');

          if (isUnread || isReminder) {
            final id = 'chat_dialog_${dialog.id}_${dialog.lastMessageTime.millisecondsSinceEpoch}';
            final isRead = !isUnread || savedReadIds.contains(id);
            final isCoach = dialog.type == 'coach_client';
            final coachName = (dialog.coachName != null && dialog.coachName!.isNotEmpty) ? ' ${dialog.coachName}' : '';
            allNotifications.add(
              ParentNotification(
                id: id,
                title: isReminder
                    ? 'notifications.admin_reminder_title'.tr()
                    : (isCoach ? '${'notifications.coach_msg_title'.tr()}$coachName' : 'notifications.admin_msg_title'.tr()),
                message: dialog.lastMessage.isNotEmpty
                    ? dialog.lastMessage
                    : (isCoach ? 'notifications.new_coach_msg'.tr() : 'notifications.new_support_msg'.tr()),
                timestamp: dialog.lastMessageTime,
                icon: isReminder
                    ? LucideIcons.creditCard
                    : (isCoach ? LucideIcons.userCheck : LucideIcons.messageSquare),
                iconColor: isReminder
                    ? const Color(0xFFF59E0B)
                    : (isCoach ? const Color(0xFF10B981) : const Color(0xFF38BDF8)),
                isRead: isRead,
                actionType: isReminder ? 'subscription' : (isCoach ? 'coach_chat' : 'chat'),
                dialogId: dialog.id,
                senderId: isCoach ? dialog.coachId : 'admin',
                senderName: isCoach ? dialog.coachName : 'chat.admin_title'.tr(),
              ),
            );
          }
        }
      });
    }

    // 3. Class activities (cancellations, rescheduling, bookings)
    final activitiesAsync = ref.watch(classActivitiesStreamProvider);
    final childrenAsync = ref.watch(childrenControllerProvider);
    final childIds = childrenAsync.value?.map((c) => c.id).toSet() ?? <String>{};

    activitiesAsync.whenData((activities) {
      for (final activity in activities.take(10)) {
        final isRelevant = (user != null && activity.attendeeId == user.id) ||
            (activity.attendeeId != null && childIds.contains(activity.attendeeId)) ||
            (user != null &&
                activity.parentName != null &&
                activity.parentName!.toLowerCase() == user.name.toLowerCase());

        if (isRelevant) {
          final id = 'activity_${activity.id}';
          final isRead = savedReadIds.contains(id);
          allNotifications.add(
            ParentNotification(
              id: id,
              title: activity.classTitle.isNotEmpty ? activity.classTitle : 'notifications.schedule_update_title'.tr(),
              message: activity.localizedMessage,
              timestamp: activity.timestamp,
              icon: LucideIcons.calendarClock,
              iconColor: const Color(0xFF38BDF8),
              isRead: isRead,
              actionType: 'calendar',
            ),
          );
        }
      }
    });

    // 4. Subscription status
    if (user != null) {
      final allSubs = ref.watch(subscriptionControllerProvider.notifier).getSubscriptionsForUser(user.id);
      final activeSubs = allSubs.where((s) => s.isActive).toList();
      for (final sub in activeSubs) {
        if (sub.remainingClasses <= 2) {
          final id = 'sub_low_${sub.id}_${sub.remainingClasses}';
          final isRead = savedReadIds.contains(id);
          allNotifications.add(
            ParentNotification(
              id: id,
              title: 'notifications.sub_expiring_title'.tr(),
              message: 'notifications.sub_expiring_msg'.tr(args: [sub.remainingClasses.toString()]),
              timestamp: DateTime.now().subtract(const Duration(hours: 1)),
              icon: LucideIcons.creditCard,
              iconColor: const Color(0xFFF59E0B),
              isRead: isRead,
              actionType: 'subscription',
            ),
          );
        }
      }
    }

    // 5. Automated branch-aware upcoming class reminders (24h and 2h)
    if (user != null) {
      final classesAsync = ref.watch(scheduleControllerProvider);
      final classes = classesAsync.value ?? const <GroupClass>[];
      final branchReminders = BranchNotificationService.generateUpcomingRemindersForClasses(
        classes: classes,
        userId: user.id,
        enrolledChildIds: childIds,
      );

      for (final reminder in branchReminders) {
        final isRead = savedReadIds.contains(reminder.id);
        allNotifications.add(reminder.toParentNotification().copyWith(isRead: isRead));
      }
    }

    // 6. Deduplicate by ID and filter out cleared notifications
    final uniqueMap = <String, ParentNotification>{};
    for (final notif in allNotifications) {
      if (!savedClearedIds.contains(notif.id) && !uniqueMap.containsKey(notif.id)) {
        uniqueMap[notif.id] = notif;
      }
    }
    final uniqueNotifications = uniqueMap.values.toList();

    // Sort notifications: unread first, then by timestamp descending
    uniqueNotifications.sort((a, b) {
      if (a.isRead != b.isRead) {
        return a.isRead ? 1 : -1;
      }
      return b.timestamp.compareTo(a.timestamp);
    });

    return ParentNotificationsState(
      notifications: uniqueNotifications,
      readIds: savedReadIds,
    );
  }

  bool _isCloudNotification(String id) {
    return !id.startsWith('default_') &&
        !id.startsWith('chat_') &&
        !id.startsWith('activity_') &&
        !id.startsWith('sub_') &&
        !id.startsWith('rem24h_') &&
        !id.startsWith('rem2h_');
  }

  Future<void> markAllAsRead() async {
    final user = ref.read(authControllerProvider);
    final prefs = ref.read(sharedPrefsProvider);
    final userId = user?.id ?? 'guest';

    final updatedReadIds = Set<String>.from(state.readIds);
    final cloudIdsToUpdate = <String>[];
    for (final notif in state.notifications) {
      updatedReadIds.add(notif.id);
      if (!notif.isRead && _isCloudNotification(notif.id)) {
        cloudIdsToUpdate.add(notif.id);
      }
    }

    await prefs.setStringList(_getPrefsKey(userId), updatedReadIds.toList());

    final updatedNotifications = state.notifications.map((n) => n.copyWith(isRead: true)).toList();

    state = ParentNotificationsState(
      notifications: updatedNotifications,
      readIds: updatedReadIds,
    );

    if (cloudIdsToUpdate.isNotEmpty) {
      try {
        final batch = FirebaseFirestore.instance.batch();
        for (final docId in cloudIdsToUpdate) {
          batch.update(
            FirebaseFirestore.instance.collection('notifications').doc(docId),
            {'isRead': true},
          );
        }
        await batch.commit();
      } catch (_) {}
    }
  }

  Future<void> markAsRead(String id) async {
    final user = ref.read(authControllerProvider);
    final prefs = ref.read(sharedPrefsProvider);
    final userId = user?.id ?? 'guest';

    final updatedReadIds = Set<String>.from(state.readIds)..add(id);
    await prefs.setStringList(_getPrefsKey(userId), updatedReadIds.toList());

    if (_isCloudNotification(id)) {
      try {
        await FirebaseFirestore.instance.collection('notifications').doc(id).update({'isRead': true});
      } catch (_) {}
    }

    final updatedNotifications = state.notifications.map((n) {
      if (n.id == id) {
        return n.copyWith(isRead: true);
      }
      return n;
    }).toList();

    state = ParentNotificationsState(
      notifications: updatedNotifications,
      readIds: updatedReadIds,
    );
  }

  Future<void> clearAll() async {
    final user = ref.read(authControllerProvider);
    final prefs = ref.read(sharedPrefsProvider);
    final userId = user?.id ?? 'guest';

    final updatedClearedIds = prefs.getStringList(_getClearedPrefsKey(userId))?.toSet() ?? <String>{};
    final cloudIdsToDelete = <String>[];
    for (final notif in state.notifications) {
      updatedClearedIds.add(notif.id);
      if (_isCloudNotification(notif.id)) {
        cloudIdsToDelete.add(notif.id);
      }
    }

    await prefs.setStringList(_getClearedPrefsKey(userId), updatedClearedIds.toList());

    state = ParentNotificationsState(
      notifications: [],
      readIds: state.readIds,
    );

    if (cloudIdsToDelete.isNotEmpty) {
      try {
        final batch = FirebaseFirestore.instance.batch();
        for (final docId in cloudIdsToDelete) {
          batch.delete(
            FirebaseFirestore.instance.collection('notifications').doc(docId),
          );
        }
        await batch.commit();
      } catch (_) {}
    }
  }

  Future<void> deleteNotification(String id) async {
    final user = ref.read(authControllerProvider);
    final prefs = ref.read(sharedPrefsProvider);
    final userId = user?.id ?? 'guest';

    final updatedClearedIds = prefs.getStringList(_getClearedPrefsKey(userId))?.toSet() ?? <String>{};
    updatedClearedIds.add(id);
    await prefs.setStringList(_getClearedPrefsKey(userId), updatedClearedIds.toList());

    if (_isCloudNotification(id)) {
      try {
        await FirebaseFirestore.instance.collection('notifications').doc(id).delete();
      } catch (_) {}
    }

    final updatedNotifications = state.notifications.where((n) => n.id != id).toList();
    state = ParentNotificationsState(
      notifications: updatedNotifications,
      readIds: state.readIds,
    );
  }
}

final parentNotificationsControllerProvider =
    NotifierProvider<ParentNotificationsController, ParentNotificationsState>(() {
  return ParentNotificationsController();
});

final pushNotificationsEnabledProvider =
    NotifierProvider<PushNotificationsController, bool>(() {
  return PushNotificationsController();
});

class PushNotificationsController extends Notifier<bool> {
  static const _key = 'push_notifications_enabled';

  @override
  bool build() {
    final prefs = ref.watch(sharedPrefsProvider);
    return prefs.getBool(_key) ?? true;
  }

  Future<void> toggle(bool value) async {
    state = value;
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setBool(_key, value);
  }
}


