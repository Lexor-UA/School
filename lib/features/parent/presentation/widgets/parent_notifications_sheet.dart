import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/parent/controllers/parent_notifications_controller.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_chat_screen.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_main.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';

class ParentNotificationsSheet extends ConsumerStatefulWidget {
  const ParentNotificationsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      isScrollControlled: true,
      useSafeArea: false,
      builder: (_) => const ParentNotificationsSheet(),
    );
  }

  @override
  ConsumerState<ParentNotificationsSheet> createState() => _ParentNotificationsSheetState();
}

class _ParentNotificationsSheetState extends ConsumerState<ParentNotificationsSheet> {
  String _localizeNotificationText(String text, String langCode) {
    if (langCode == 'uk' || text.isEmpty) return text;
    var result = text;
    const phrases = <String>[
      'Індивідуальні тренування для дорослих',
      'Індивідуальні тренування для дітей',
      'Спліт-тренування (2 особи)',
      'Плавання для дорослих',
      'Дитяча група (6-8 років)',
      'Дитяча група (9-15 років)',
      'Індивідуальне тренування',
      'Групове тренування',
      'Спліт-тренування',
      'Дитяча група',
      'Пробне заняття',
      'Аквааеробіка',
      'Стрибки',
    ];
    for (final phrase in phrases) {
      if (result.contains(phrase)) {
        result = result.replaceAll(
          phrase,
          SubscriptionPackageCatalog.localizeServiceName(phrase, langCode),
        );
      }
    }
    result = result.replaceAllMapped(
      RegExp(r'Доріжка\s*\d+'),
      (m) => BranchConfig.localizeLaneName(m.group(0)!, langCode),
    );
    return result;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(parentNotificationsControllerProvider.notifier).markAllAsRead();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final notifState = ref.watch(parentNotificationsControllerProvider);
    final notifications = notifState.notifications;
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDarkMode = themeConfig.isDark;
    final textColor = themeConfig.textPrimary;
    final textSubColor = themeConfig.textSecondary;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 550,
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDarkMode
                  ? const [
                      Color(0xFF0B2238), // Solid rich oceanic at top
                      Color(0xFF07192C), // Oceanic depth tone
                      Color(0xFF04101D), // Deep rich oceanic at bottom
                    ]
                  : const [
                      Color(0xFFFAFDFF),
                      Color(0xFFEEF7FF),
                      Color(0xFFE2F0FE),
                    ],
              stops: isDarkMode ? null : const [0.0, 0.55, 1.0],
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDarkMode
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.24)
                  : Colors.white,
              width: isDarkMode ? 1.1 : 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: isDarkMode
                    ? const Color(0xFF0284C7).withValues(alpha: 0.16)
                    : const Color(0xFF0284C7).withValues(alpha: 0.16),
                blurRadius: 30,
                offset: const Offset(0, -6),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: isDarkMode ? 0.90 : 0.10),
                blurRadius: 32,
                offset: const Offset(0, -10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
                    top: false,
                    bottom: true,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Top drag handle
                          Center(
                            child: Container(
                              width: 44,
                              height: 4.5,
                              decoration: BoxDecoration(
                                color: isDarkMode
                                    ? Colors.white.withValues(alpha: 0.35)
                                    : const Color(0xFF94A3B8),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Header row
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: isDarkMode
                                        ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                        : const [Color(0xFF38BDF8), Color(0xFF0284C7)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  border: isDarkMode
                                      ? null
                                      : Border.all(
                                          color: Colors.white.withValues(alpha: 0.55),
                                          width: 1.2,
                                        ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF0284C7).withValues(alpha: isDarkMode ? 0.24 : 0.24),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  LucideIcons.bell,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        'parent.notifications'.tr() == 'parent.notifications'
                                            ? 'Сповіщення'
                                            : 'parent.notifications'.tr(),
                                        style: TextStyle(
                                          color: textColor,
                                          fontSize: 19,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: isDarkMode
                                              ? const Color(0xFF10B981).withValues(alpha: 0.18)
                                              : const Color(0xFF10B981).withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(
                                            color: isDarkMode
                                                ? const Color(0xFF10B981).withValues(alpha: 0.35)
                                                : const Color(0xFF059669).withValues(alpha: 0.25),
                                            width: 1.0,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              LucideIcons.checkCheck,
                                              size: 13,
                                              color: isDarkMode
                                                  ? const Color(0xFF34D399)
                                                  : const Color(0xFF059669),
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              'notifications.all_read'.tr(),
                                              style: TextStyle(
                                                color: isDarkMode
                                                    ? const Color(0xFF34D399)
                                                    : const Color(0xFF059669),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (notifications.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Tooltip(
                                  message: 'notifications.clear_all_tooltip'.tr(),
                                  child: InkWell(
                                    onTap: () => _confirmClearAll(context, ref, isDarkMode),
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      height: 36,
                                      padding: const EdgeInsets.symmetric(horizontal: 8),
                                      decoration: BoxDecoration(
                                        color: isDarkMode
                                            ? const Color(0xFFEF4444).withValues(alpha: 0.14)
                                            : const Color(0xFFFFF1F2),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: isDarkMode
                                              ? const Color(0xFFEF4444).withValues(alpha: 0.40)
                                              : const Color(0xFFFECDD3),
                                          width: 1.0,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            LucideIcons.trash2,
                                            color: isDarkMode ? const Color(0xFFF87171) : const Color(0xFFE11D48),
                                            size: 14,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'notifications.clear'.tr(),
                                            style: TextStyle(
                                              color: isDarkMode ? const Color(0xFFF87171) : const Color(0xFFE11D48),
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              // Sleek Circular Glass Close Button
                              InkWell(
                                onTap: () => Navigator.pop(context),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: isDarkMode
                                        ? Colors.white.withValues(alpha: 0.10)
                                        : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isDarkMode
                                          ? Colors.white.withValues(alpha: 0.18)
                                          : const Color(0xFFCBD5E1),
                                      width: 1.0,
                                    ),
                                  ),
                                  child: Center(
                                    child: Icon(
                                      LucideIcons.x,
                                      color: isDarkMode ? Colors.white70 : const Color(0xFF475569),
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),

                          // Notifications list (wraps content adaptively without empty void)
                          Flexible(
                            child: notifications.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 32.0),
                                    child: Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(18),
                                            decoration: BoxDecoration(
                                              color: (isDarkMode
                                                      ? const Color(0xFF38BDF8)
                                                      : const Color(0xFF0284C7))
                                                  .withValues(alpha: 0.14),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: (isDarkMode
                                                        ? const Color(0xFF38BDF8)
                                                        : const Color(0xFF0284C7))
                                                    .withValues(alpha: 0.35),
                                                width: 1.1,
                                              ),
                                            ),
                                            child: Icon(
                                              LucideIcons.bellOff,
                                              size: 38,
                                              color: isDarkMode
                                                  ? const Color(0xFF38BDF8)
                                                  : const Color(0xFF0284C7),
                                            ),
                                          ),
                                          const SizedBox(height: 14),
                                          Text(
                                            'notifications.no_notifications'.tr(),
                                            style: TextStyle(
                                              color: isDarkMode ? Colors.white : textColor,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 17,
                                              letterSpacing: -0.2,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Text(
                                            'notifications.no_notifications_desc'.tr(),
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: isDarkMode ? const Color(0xFFE2E8F0) : textSubColor,
                                              fontSize: 13.5,
                                              height: 1.4,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    shrinkWrap: true,
                                    physics: const BouncingScrollPhysics(),
                                    itemCount: notifications.length,
                                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                                    itemBuilder: (ctx, index) {
                                      final notif = notifications[index];
                                      return Dismissible(
                                        key: ValueKey(notif.id),
                                        direction: DismissDirection.endToStart,
                                        background: Container(
                                          alignment: Alignment.centerRight,
                                          padding: const EdgeInsets.only(right: 20),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEF4444).withValues(alpha: isDarkMode ? 0.25 : 0.15),
                                            borderRadius: BorderRadius.circular(20),
                                            border: Border.all(
                                              color: const Color(0xFFEF4444).withValues(alpha: isDarkMode ? 0.50 : 0.35),
                                              width: 1.0,
                                            ),
                                          ),
                                          child: const Icon(LucideIcons.trash2, color: Color(0xFFEF4444), size: 22),
                                        ),
                                        onDismissed: (_) {
                                          ref.read(parentNotificationsControllerProvider.notifier).deleteNotification(notif.id);
                                        },
                                        child: _buildNotificationCard(
                                          context: context,
                                          ref: ref,
                                          notif: notif,
                                          isDark: isDarkMode,
                                          textColor: textColor,
                                          textSubColor: textSubColor,
                                        ),
                                      );
                                    },
                                  ),
                          ),
                          const SizedBox(height: 16),

                          // Premium Tactile Close Button (Contrast Sapphire in Dark / Sky-Sapphire Satin in Light)
                          InkWell(
                            onTap: () => Navigator.pop(context),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: isDarkMode
                                      ? const [
                                          Color(0xFF0E2E50), // Elevated rich sapphire
                                          Color(0xFF081C32), // Deep sapphire
                                        ]
                                      : const [
                                          Color(0xFFE6F4FE),
                                          Color(0xFFD2ECFD),
                                        ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isDarkMode
                                      ? const Color(0xFF38BDF8).withValues(alpha: 0.40)
                                      : const Color(0xFF93C5FD),
                                  width: isDarkMode ? 1.1 : 1.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF0284C7).withValues(alpha: isDarkMode ? 0.18 : 0.10),
                                    blurRadius: 12,
                                    offset: const Offset(0, 2),
                                  ),
                                  if (isDarkMode)
                                    BoxShadow(
                                      color: const Color(0xFF021020).withValues(alpha: 0.60),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                ],
                              ),
                              child: Center(
                                child: Text(
                                  'parent.close'.tr() == 'parent.close' ? 'Закрити' : 'parent.close'.tr(),
                                  style: TextStyle(
                                    color: isDarkMode ? const Color(0xFFE0F7FA) : const Color(0xFF0C1E35),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15.5,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ),
            ),
          ),
        );
  }

  Widget _buildNotificationCard({
    required BuildContext context,
    required WidgetRef ref,
    required ParentNotification notif,
    required bool isDark,
    required Color textColor,
    required Color textSubColor,
  }) {
    // Determine category-specific jewel colors for icons (Variant 1 Jewel Gradients)
    List<Color> badgeColors;
    Color badgeGlow;

    final lowerTitle = notif.title.toLowerCase();
    final lowerMsg = notif.message.toLowerCase();

    if (notif.actionType == 'family_invite' || lowerTitle.contains('сім')) {
      badgeColors = isDark
          ? const [Color(0xFF10B981), Color(0xFF06B6D4)]
          : const [Color(0xFF10B981), Color(0xFF059669)];
      badgeGlow = const Color(0xFF10B981);
    } else if (notif.actionType == 'calendar' || lowerTitle.contains('тренуван') || lowerTitle.contains('розклад')) {
      badgeColors = isDark
          ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
          : const [Color(0xFF38BDF8), Color(0xFF0284C7)];
      badgeGlow = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    } else if (lowerTitle.contains('досягнен') || lowerTitle.contains('бейдж') || lowerTitle.contains('нагород') || lowerMsg.contains('акула')) {
      badgeColors = const [Color(0xFF6366F1), Color(0xFF4F46E5)];
      badgeGlow = const Color(0xFF6366F1);
    } else if (notif.actionType == 'subscription' || lowerTitle.contains('абонемент') || lowerTitle.contains('оплат')) {
      badgeColors = const [Color(0xFFF59E0B), Color(0xFFD97706)];
      badgeGlow = const Color(0xFFF59E0B);
    } else if (notif.actionType == 'chat' || lowerTitle.contains('чат') || lowerTitle.contains('повідомлен')) {
      badgeColors = const [Color(0xFF10B981), Color(0xFF059669)];
      badgeGlow = const Color(0xFF10B981);
    } else {
      badgeColors = const [Color(0xFF38BDF8), Color(0xFF0284C7)];
      badgeGlow = const Color(0xFF0284C7);
    }

    final isFamilyInvite = notif.actionType == 'family_invite';

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? (notif.isRead
                  ? const [
                      Color(0xFF0E2D4A),
                      Color(0xFF081C30),
                    ]
                  : const [
                      Color(0xFF123B62),
                      Color(0xFF0B253F),
                    ])
              : (notif.isRead
                  ? const [Color(0xFFFFFFFF), Color(0xFFEEF7FF)]
                  : const [Color(0xFFFFFFFF), Color(0xFFE4F2FE)]),
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: notif.isRead
              ? (isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.18)
                  : Colors.white)
              : (isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.42)
                  : const Color(0xFF7DD3FC)),
          width: isDark ? (notif.isRead ? 1.1 : 1.2) : 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: badgeGlow.withValues(alpha: isDark ? 0.12 : 0.12),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.25)
                : const Color(0xFF0284C7).withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Vibrant Jewel Gradient Icon Badge (Variant 1)
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: badgeColors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              border: isDark
                  ? null
                  : Border.all(
                      color: Colors.white.withValues(alpha: 0.55),
                      width: 1.2,
                    ),
              boxShadow: [
                BoxShadow(
                  color: badgeGlow.withValues(alpha: isDark ? 0.40 : 0.30),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                notif.icon,
                color: Colors.white,
                size: 21,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        _localizeNotificationText(notif.title, context.locale.languageCode),
                        style: TextStyle(
                          color: textColor,
                          fontWeight: notif.isRead ? FontWeight.w700 : FontWeight.w800,
                          fontSize: 15.5,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                    if (!notif.isRead)
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(left: 6),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.45 : 0.35),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _localizeNotificationText(notif.message, context.locale.languageCode),
                  style: TextStyle(
                    color: isDark ? const Color(0xFFCBD5E1) : textSubColor,
                    fontSize: 13.5,
                    height: 1.35,
                    fontWeight: FontWeight.w400,
                  ),
                ),

                // If Family Invite, render interactive accept/decline buttons
                if (isFamilyInvite)
                  _buildFamilyInviteActions(context, ref, notif, isDark),

                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Text(
                        _formatTimeAgo(notif.timestamp),
                        style: TextStyle(
                          color: isDark ? Colors.white54 : const Color(0xFF94A3B8),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (!isFamilyInvite && notif.actionType != null)
                        InkWell(
                          onTap: () {
                            final user = ref.read(authControllerProvider);
                            Navigator.pop(context);
                            if (notif.actionType == 'coach_chat') {
                              final cName = (notif.senderName != null && notif.senderName!.trim().isNotEmpty)
                                  ? notif.senderName!.trim()
                                  : 'common.coach_fallback'.tr();
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ParentChatScreen(
                                    dialogId: notif.dialogId,
                                    recipientId: notif.senderId ?? '',
                                    recipientName: cName,
                                    coachId: notif.senderId,
                                    coachName: cName,
                                    clientId: user?.id,
                                    clientName: user?.name,
                                    type: 'coach_client',
                                    title: cName,
                                    subtitle: 'parent.pool_coach_subtitle'.tr(),
                                  ),
                                ),
                              );
                            } else if (notif.actionType == 'chat') {
                              final explicitDialogId =
                                  (notif.dialogId != null && notif.dialogId!.trim().isNotEmpty)
                                      ? notif.dialogId!.trim()
                                      : null;
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ParentChatScreen(
                                    dialogId: explicitDialogId,
                                  ),
                                ),
                              );
                            } else if (notif.actionType == 'calendar') {
                              ref.read(parentTabProvider.notifier).setTab(1);
                            } else if (notif.actionType == 'subscription') {
                              ref.read(parentTabProvider.notifier).setTab(2);
                            }
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              gradient: isDark
                                  ? null
                                  : const LinearGradient(
                                      colors: [Color(0xFFDCEFFE), Color(0xFFBAE6FD)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                              color: isDark
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.14)
                                  : null,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                                    : const Color(0xFF7DD3FC),
                                width: 1.1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    (notif.actionType == 'chat' || notif.actionType == 'coach_chat')
                                        ? 'notifications.go_to_chat'.tr()
                                        : (notif.actionType == 'calendar'
                                            ? 'notifications.go_to_schedule'.tr()
                                            : (notif.actionType == 'subscription'
                                                ? 'notifications.go_to_subscriptions'.tr()
                                                : 'notifications.details'.tr())),
                                    style: TextStyle(
                                      color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  LucideIcons.arrowRight,
                                  size: 13,
                                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFamilyInviteActions(BuildContext context, WidgetRef ref, ParentNotification notif, bool isDark) {
    if (notif.inviteStatus == 'accepted') {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.20 : 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.45 : 0.35),
            width: 0.9,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.checkCircle2, color: Color(0xFF10B981), size: 14),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'notifications.invite_accepted_badge'.tr(),
                style: const TextStyle(color: Color(0xFF10B981), fontSize: 11.5, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
    }

    if (notif.inviteStatus == 'declined') {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark ? Colors.white12 : const Color(0xFFCBD5E1),
            width: 0.9,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.xCircle, color: isDark ? Colors.white54 : Colors.black45, size: 14),
            const SizedBox(width: 6),
            Text(
              'notifications.invite_declined_badge'.tr(),
              style: TextStyle(color: isDark ? Colors.white54 : Colors.black54, fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
    }

    // Pending: Action Buttons
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          // Accept Button
          Expanded(
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF10B981), Color(0xFF059669)],
                ),
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF10B981).withValues(alpha: 0.30),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () async {
                  final error = await ref.read(familyControllerProvider).respondToInvite(
                        notif.id,
                        notif.inviteCode ?? '',
                        true,
                      );
                  if (context.mounted) {
                    if (error != null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(error), backgroundColor: const Color(0xFFE11D48), behavior: SnackBarBehavior.floating),
                      );
                    } else {
                      HapticFeedback.heavyImpact();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Row(
                            children: [
                              const Icon(LucideIcons.heartHandshake, color: Color(0xFF34D399), size: 20),
                              const SizedBox(width: 8),
                              Expanded(child: Text('family.accounts_linked_success'.tr())),
                            ],
                          ),
                          backgroundColor: const Color(0xFF064E3B),
                        ),
                      );
                    }
                  }
                },
                icon: const Icon(LucideIcons.check, size: 15),
                label: Text(
                  'notifications.accept_btn'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Decline Button
          Expanded(
            child: SizedBox(
              height: 36,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: isDark ? const Color(0xFFFDA4AF) : const Color(0xFFE11D48),
                  side: BorderSide(
                    color: isDark ? const Color(0xFFFDA4AF).withValues(alpha: 0.5) : const Color(0xFFE11D48).withValues(alpha: 0.4),
                  ),
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () async {
                  await ref.read(familyControllerProvider).respondToInvite(
                        notif.id,
                        notif.inviteCode ?? '',
                        false,
                      );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('notifications.invite_declined_badge'.tr()),
                        backgroundColor: const Color(0xFF1E293B),
                      ),
                    );
                  }
                },
                icon: const Icon(LucideIcons.x, size: 15),
                label: Text(
                  'notifications.decline_btn'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatTimeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'notifications.just_now'.tr();
    if (diff.inMinutes < 60) return 'notifications.mins_ago'.tr(args: [diff.inMinutes.toString()]);
    if (diff.inHours < 24) return 'notifications.hours_ago'.tr(args: [diff.inHours.toString()]);
    if (diff.inDays == 1) return 'common.yesterday'.tr();
    return 'notifications.days_ago'.tr(args: [diff.inDays.toString()]);
  }

  Future<void> _confirmClearAll(BuildContext context, WidgetRef ref, bool isDark) async {
    final themeConfig = ref.read(appThemeControllerProvider);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF0F2643) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.25) : const Color(0xFFBAE6FD),
            width: 1.2,
          ),
        ),
        contentPadding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.20 : 0.12),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.45 : 0.30),
                  width: 1.2,
                ),
              ),
              child: const Icon(
                LucideIcons.trash2,
                color: Color(0xFFEF4444),
                size: 26,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'notifications.clear_all_title'.tr(),
              style: TextStyle(
                color: themeConfig.textPrimary,
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'notifications.clear_all_desc'.tr(),
              style: TextStyle(
                color: themeConfig.textSecondary,
                fontSize: 13.5,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: isDark ? Colors.white24 : Colors.black12,
                          width: 1,
                        ),
                      ),
                    ),
                    child: Text(
                      'common.cancel'.tr(),
                      style: TextStyle(
                        color: isDark ? Colors.white70 : const Color(0xFF64748B),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEF4444),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(LucideIcons.trash2, size: 15),
                        const SizedBox(width: 6),
                        Text(
                          'notifications.clear'.tr(),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (confirm == true) {
      await ref.read(parentNotificationsControllerProvider.notifier).clearAll();
    }
  }
}
