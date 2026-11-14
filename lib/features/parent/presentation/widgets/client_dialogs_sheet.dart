import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/chat/models/chat_dialog.dart';
import 'package:swimming_school_app/features/chat/providers/chat_providers.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_chat_screen.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_main.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';

void showClientDialogsSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (ctx) => const ClientDialogsSheet(),
  );
}

class ClientDialogsSheet extends ConsumerStatefulWidget {
  const ClientDialogsSheet({super.key});

  @override
  ConsumerState<ClientDialogsSheet> createState() => _ClientDialogsSheetState();
}

class _ClientDialogsSheetState extends ConsumerState<ClientDialogsSheet> {
  String _formatTime(DateTime time) {
    final now = DateTime.now();
    if (now.year == time.year &&
        now.month == time.month &&
        now.day == time.day) {
      return DateFormat('HH:mm').format(time);
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (yesterday.year == time.year &&
        yesterday.month == time.month &&
        yesterday.day == time.day) {
      return 'chat.yesterday'.tr();
    }
    return DateFormat('dd.MM').format(time);
  }

  @override
  Widget build(BuildContext context) {
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    final isLight = !isDark;
    final user = ref.watch(authControllerProvider);
    final clientId = user?.id ?? '';

    final children = ref.watch(childrenControllerProvider).value ?? [];
    final family = ref.watch(familyStreamProvider).value;
    final schedule = ref.watch(scheduleControllerProvider).value ?? [];

    final myFamilyIds = <String>{
      if (user != null) user.id,
      if (family != null) ...family.parentIds,
      ...children.map((c) => c.id),
    };

    // Find coaches from enrolled classes
    final Map<String, (String coachName, String classTitle)> myCoachesMap = {};
    for (final c in schedule) {
      final isEnrolled = c.enrolledChildIds.any(
        (id) => myFamilyIds.contains(id),
      );
      if (isEnrolled &&
          c.coachId.isNotEmpty &&
          c.coachName.isNotEmpty &&
          c.coachName != 'Тренер не призначений' &&
          !c.coachName.toLowerCase().contains('не призначен')) {
        myCoachesMap[c.coachId] = (c.coachName, c.title);
      }
    }

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 550,
          maxHeight: MediaQuery.sizeOf(context).height * 0.84,
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isLight
                      ? const [
                          Color(0xFFFAFDFF),
                          Color(0xFFEEF7FF),
                          Color(0xFFE2F0FE),
                        ]
                      : [
                          const Color(0xFF0F2E52).withValues(alpha: 0.96),
                          const Color(0xFF07192F).withValues(alpha: 0.98),
                        ],
                  stops: isLight ? const [0.0, 0.55, 1.0] : null,
                ),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(32),
                ),
                border: Border.all(
                  color: isLight
                      ? Colors.white
                      : const Color(0xFF00E5FF).withValues(alpha: 0.35),
                  width: isLight ? 1.5 : 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color:
                        (isLight
                                ? const Color(0xFF0284C7)
                                : const Color(0xFF00E5FF))
                            .withValues(alpha: 0.20),
                    blurRadius: 30,
                    offset: const Offset(0, -6),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                bottom: true,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Drag Handle
                      Center(
                        child: Container(
                          width: 44,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: isLight
                                ? const Color(0xFF94A3B8)
                                : Colors.white.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Header
                      Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: isLight
                                    ? const [
                                        Color(0xFF38BDF8),
                                        Color(0xFF0284C7),
                                      ]
                                    : const [
                                        Color(0xFF00E5FF),
                                        Color(0xFF0284C7),
                                      ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              border: isLight
                                  ? Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.55,
                                      ),
                                      width: 1.2,
                                    )
                                  : null,
                              boxShadow: [
                                BoxShadow(
                                  color: isLight
                                      ? const Color(
                                          0xFF0284C7,
                                        ).withValues(alpha: 0.28)
                                      : const Color(
                                          0xFF00E5FF,
                                        ).withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Center(
                              child: Icon(
                                LucideIcons.messageSquare,
                                color: Colors.white,
                                size: 21,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'parent.chats_and_messages'.tr(),
                                  style: TextStyle(
                                    color: themeConfig.textPrimary,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'parent.contact_admin_and_coaches'.tr(),
                                  style: TextStyle(
                                    color: themeConfig.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          InkWell(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.pop(context);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: isLight
                                    ? const Color(0xFFE6F4FE)
                                    : Colors.white.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isLight
                                      ? const Color(0xFFBAE6FD)
                                      : Colors.white.withValues(alpha: 0.18),
                                  width: 1.0,
                                ),
                              ),
                              child: Center(
                                child: Icon(
                                  LucideIcons.x,
                                  color: isLight
                                      ? const Color(0xFF0369A1)
                                      : Colors.white70,
                                  size: 18,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Dialogs stream (wraps content adaptively without giant empty void)
                      Flexible(
                        child: clientId.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 32),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            : StreamBuilder<List<ChatDialog>>(
                                stream: ref
                                    .watch(chatRepositoryProvider)
                                    .streamClientDialogs(clientId),
                                builder: (context, snapshot) {
                                  final activeDialogs = snapshot.data ?? [];
                                  final existingCoachIds = <String>{};

                                  final coachDialogs = activeDialogs.where((d) {
                                    if (d.type == 'coach_client' &&
                                        d.coachId != null) {
                                      existingCoachIds.add(d.coachId!);
                                      return true;
                                    }
                                    return false;
                                  }).toList();

                                  // Coaches with whom no dialog exists yet
                                  final availableCoaches = myCoachesMap.entries
                                      .where(
                                        (entry) => !existingCoachIds.contains(
                                          entry.key,
                                        ),
                                      )
                                      .toList();

                                  return ListView(
                                    shrinkWrap: true,
                                    physics: const BouncingScrollPhysics(),
                                    padding: const EdgeInsets.only(
                                      top: 2,
                                      bottom: 8,
                                    ),
                                    children: [
                                      // 1. Admin Support Dialog Tile
                                      _buildAdminSupportTile(
                                        context,
                                        isLight,
                                        themeConfig,
                                      ),
                                      const SizedBox(height: 16),

                                      // 2. Active Coach Chats
                                      if (coachDialogs.isNotEmpty) ...[
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 6,
                                          ),
                                          child: Text(
                                            'parent.dialogs_with_coaches'.tr(
                                              args: ['${coachDialogs.length}'],
                                            ),
                                            style: TextStyle(
                                              color: isLight
                                                  ? const Color(0xFF0369A1)
                                                  : themeConfig.textSecondary,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.2,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        ...coachDialogs.map(
                                          (dialog) =>
                                              _buildActiveCoachDialogTile(
                                                context: context,
                                                dialog: dialog,
                                                user: user,
                                                isLight: isLight,
                                                themeConfig: themeConfig,
                                              ),
                                        ),
                                        const SizedBox(height: 6),
                                      ],

                                      // 3. Available Coaches from Enrolled Classes
                                      if (availableCoaches.isNotEmpty) ...[
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 6,
                                          ),
                                          child: Text(
                                            'parent.coaches_of_classes'.tr(
                                              args: [
                                                '${availableCoaches.length}',
                                              ],
                                            ),
                                            style: TextStyle(
                                              color: isLight
                                                  ? const Color(0xFF0369A1)
                                                  : themeConfig.textSecondary,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.2,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        ...availableCoaches.map(
                                          (entry) => _buildNewCoachContactTile(
                                            context: context,
                                            coachId: entry.key,
                                            coachName: entry.value.$1,
                                            classTitle: entry.value.$2,
                                            user: user,
                                            isLight: isLight,
                                            themeConfig: themeConfig,
                                          ),
                                        ),
                                      ] else if (coachDialogs.isEmpty) ...[
                                        _buildNoCoachesYetState(
                                          context,
                                          isLight,
                                          themeConfig,
                                        ),
                                      ],
                                    ],
                                  );
                                },
                              ),
                      ),
                      const SizedBox(height: 12),

                      // Tactile Close Button
                      InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.pop(context);
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 13.5),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isLight
                                  ? const [Color(0xFFE6F4FE), Color(0xFFD2ECFD)]
                                  : const [
                                      Color(0xFF0E2E50),
                                      Color(0xFF081C32),
                                    ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isLight
                                  ? const Color(0xFF93C5FD)
                                  : const Color(
                                      0xFF00E5FF,
                                    ).withValues(alpha: 0.65),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    (isLight
                                            ? const Color(0xFF0284C7)
                                            : const Color(0xFF00E5FF))
                                        .withValues(
                                          alpha: isLight ? 0.10 : 0.22,
                                        ),
                                blurRadius: 12,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Text(
                              'parent.close'.tr() == 'parent.close'
                                  ? 'Закрити'
                                  : 'parent.close'.tr(),
                              style: TextStyle(
                                color: isLight
                                    ? const Color(0xFF0C1E35)
                                    : const Color(0xFFE0F7FA),
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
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
      ),
    );
  }

  Widget _buildAdminSupportTile(
    BuildContext context,
    bool isLight,
    AppThemeConfig themeConfig,
  ) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: (isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF))
                .withValues(alpha: isLight ? 0.14 : 0.15),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isLight
                  ? const [Color(0xFFFFFFFF), Color(0xFFE6F4FE)]
                  : const [Color(0xFF0E3254), Color(0xFF071B33)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isLight
                  ? const Color(0xFF7DD3FC)
                  : const Color(0xFF00E5FF).withValues(alpha: 0.35),
              width: isLight ? 1.3 : 1.2,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ParentChatScreen()),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isLight
                              ? const [Color(0xFF38BDF8), Color(0xFF0284C7)]
                              : const [Color(0xFF00E5FF), Color(0xFF0284C7)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        border: isLight
                            ? Border.all(
                                color: Colors.white.withValues(alpha: 0.65),
                                width: 1.4,
                              )
                            : null,
                        boxShadow: [
                          BoxShadow(
                            color: isLight
                                ? const Color(
                                    0xFF0284C7,
                                  ).withValues(alpha: 0.28)
                                : const Color(
                                    0xFF00E5FF,
                                  ).withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          LucideIcons.shieldCheck,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'parent.school_admin'.tr(),
                                style: TextStyle(
                                  color: themeConfig.textPrimary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 7.5,
                                height: 7.5,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF10B981),
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Color(0xFF10B981),
                                      blurRadius: 5,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'parent.support_and_subs'.tr(),
                            style: TextStyle(
                              color: themeConfig.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isLight)
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFBAE6FD),
                            width: 1.0,
                          ),
                        ),
                        child: const Center(
                          child: Icon(
                            LucideIcons.chevronRight,
                            color: Color(0xFF0284C7),
                            size: 15,
                          ),
                        ),
                      )
                    else
                      const Icon(
                        LucideIcons.chevronRight,
                        color: Colors.white60,
                        size: 18,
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

  Widget _buildActiveCoachDialogTile({
    required BuildContext context,
    required ChatDialog dialog,
    required dynamic user,
    required bool isLight,
    required AppThemeConfig themeConfig,
  }) {
    final hasUnread = dialog.unreadClientCount > 0;
    final displayName = dialog.coachName ?? 'common.coach_fallback'.tr();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: hasUnread
                ? (isLight
                      ? const Color(0xFF0284C7).withValues(alpha: 0.18)
                      : const Color(0xFF00E5FF).withValues(alpha: 0.18))
                : (isLight
                      ? const Color(0xFF0284C7).withValues(alpha: 0.11)
                      : Colors.black.withValues(alpha: 0.20)),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isLight
                  ? const [Color(0xFFFFFFFF), Color(0xFFF0F8FF)]
                  : const [Color(0xFF0F2E52), Color(0xFF07192F)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: hasUnread
                  ? (isLight
                        ? const Color(0xFF0284C7)
                        : const Color(0xFF00E5FF))
                  : (isLight
                        ? Colors.white
                        : const Color(0xFF00E5FF).withValues(alpha: 0.20)),
              width: hasUnread ? 1.5 : (isLight ? 1.4 : 1.0),
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ParentChatScreen(
                      dialogId: dialog.id,
                      recipientId: dialog.coachId ?? '',
                      recipientName: displayName,
                      coachId: dialog.coachId,
                      coachName: displayName,
                      coachAvatar: dialog.coachAvatar,
                      clientId: user?.id,
                      clientName: user?.name,
                      childName: dialog.childName,
                      type: 'coach_client',
                      title: displayName,
                      subtitle: 'parent.pool_coach'.tr(),
                    ),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(13),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isLight
                              ? const [Color(0xFF38BDF8), Color(0xFF0284C7)]
                              : const [Color(0xFF00E5FF), Color(0xFF0284C7)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        border: isLight
                            ? Border.all(
                                color: Colors.white.withValues(alpha: 0.65),
                                width: 1.4,
                              )
                            : null,
                        boxShadow: [
                          BoxShadow(
                            color: isLight
                                ? const Color(
                                    0xFF0284C7,
                                  ).withValues(alpha: 0.26)
                                : const Color(
                                    0xFF00E5FF,
                                  ).withValues(alpha: 0.30),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          displayName.isNotEmpty
                              ? displayName[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text(
                                  displayName,
                                  style: TextStyle(
                                    color: themeConfig.textPrimary,
                                    fontWeight: hasUnread
                                        ? FontWeight.w900
                                        : FontWeight.w800,
                                    fontSize: 14.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: isLight
                                    ? const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      )
                                    : EdgeInsets.zero,
                                decoration: isLight
                                    ? BoxDecoration(
                                        color: const Color(0xFFE0F2FE),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: const Color(0xFFBAE6FD),
                                          width: 0.8,
                                        ),
                                      )
                                    : null,
                                child: Text(
                                  _formatTime(dialog.lastMessageTime),
                                  style: TextStyle(
                                    color: hasUnread
                                        ? (isLight
                                              ? const Color(0xFF0284C7)
                                              : const Color(0xFF00E5FF))
                                        : (isLight
                                              ? const Color(0xFF0369A1)
                                              : Colors.white54),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3.5),
                          Text(
                            dialog.lastMessage.isNotEmpty
                                ? dialog.lastMessage
                                : 'parent.dialog_created'.tr(),
                            style: TextStyle(
                              color: hasUnread
                                  ? themeConfig.textPrimary
                                  : (isLight
                                        ? const Color(0xFF475569)
                                        : Colors.white60),
                              fontWeight: hasUnread
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontSize: 12.5,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.fade,
                          ),
                        ],
                      ),
                    ),
                    if (hasUnread) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isLight
                                ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                : const [Color(0xFF00E5FF), Color(0xFF0284C7)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: isLight
                                  ? const Color(
                                      0xFF0284C7,
                                    ).withValues(alpha: 0.28)
                                  : const Color(
                                      0xFF00E5FF,
                                    ).withValues(alpha: 0.45),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: Text(
                          '${dialog.unreadClientCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ] else if (isLight) ...[
                      const SizedBox(width: 8),
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0F2FE),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFBAE6FD),
                            width: 1.0,
                          ),
                        ),
                        child: const Center(
                          child: Icon(
                            LucideIcons.chevronRight,
                            color: Color(0xFF0284C7),
                            size: 14,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNewCoachContactTile({
    required BuildContext context,
    required String coachId,
    required String coachName,
    required String classTitle,
    required dynamic user,
    required bool isLight,
    required AppThemeConfig themeConfig,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: (isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF))
                .withValues(alpha: isLight ? 0.05 : 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            color: isLight ? Colors.white : const Color(0xFF0B213B),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isLight
                  ? const Color(0xFFE2E8F0)
                  : const Color(0xFF00E5FF).withValues(alpha: 0.18),
              width: 1.0,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                if (user == null) return;
                final dialogId = 'coach_${coachId}_client_${user.id}';
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ParentChatScreen(
                      dialogId: dialogId,
                      recipientId: coachId,
                      recipientName: coachName,
                      coachId: coachId,
                      coachName: coachName,
                      clientId: user.id,
                      clientName: user.name,
                      type: 'coach_client',
                      title: coachName,
                      subtitle: '${'common.coach_fallback'.tr()} • $classTitle',
                    ),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(13),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isLight
                              ? const [Color(0xFF0284C7), Color(0xFF0369A1)]
                              : const [Color(0xFF0284C7), Color(0xFF00E5FF)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          coachName.isNotEmpty
                              ? coachName[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            coachName,
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            classTitle,
                            style: TextStyle(
                              color: isLight
                                  ? const Color(0xFF0284C7)
                                  : const Color(0xFF38BDF8),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (isLight
                                    ? const Color(0xFF0284C7)
                                    : const Color(0xFF00E5FF))
                                .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color:
                              (isLight
                                      ? const Color(0xFF0284C7)
                                      : const Color(0xFF00E5FF))
                                  .withValues(alpha: 0.35),
                          width: 0.9,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.messageCircle,
                            size: 13,
                            color: isLight
                                ? const Color(0xFF0284C7)
                                : const Color(0xFF00E5FF),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'parent.write_message'.tr(),
                            style: TextStyle(
                              color: isLight
                                  ? const Color(0xFF0284C7)
                                  : const Color(0xFF00E5FF),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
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

  Widget _buildNoCoachesYetState(
    BuildContext context,
    bool isLight,
    AppThemeConfig themeConfig,
  ) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      decoration: BoxDecoration(
        color: isLight
            ? Colors.white.withValues(alpha: 0.85)
            : const Color(0xFF0A223D).withValues(alpha: 0.70),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isLight
              ? const Color(0xFFE2E8F0)
              : const Color(0xFF00E5FF).withValues(alpha: 0.22),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: (isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF))
                .withValues(alpha: isLight ? 0.05 : 0.08),
            blurRadius: 14,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isLight
                    ? [const Color(0xFFE0F2FE), const Color(0xFFBAE6FD)]
                    : const [Color(0xFF0E3D64), Color(0xFF082038)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              border: Border.all(
                color: isLight
                    ? const Color(0xFF38BDF8)
                    : const Color(0xFF00E5FF).withValues(alpha: 0.50),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color:
                      (isLight
                              ? const Color(0xFF0284C7)
                              : const Color(0xFF00E5FF))
                          .withValues(alpha: 0.16),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                LucideIcons.calendarCheck2,
                size: 22,
                color: isLight
                    ? const Color(0xFF0284C7)
                    : const Color(0xFF00E5FF),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'parent.book_a_class'.tr(),
            style: TextStyle(
              color: themeConfig.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 15,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              'parent.after_booking_coach_chat_desc'.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: themeConfig.textSecondary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Sapphire CTA button: "Переглянути розклад"
          Container(
            height: 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isLight
                    ? [const Color(0xFF0284C7), const Color(0xFF0369A1)]
                    : const [Color(0xFF0E3D64), Color(0xFF082038)],
              ),
              border: Border.all(
                color: isLight
                    ? Colors.white.withValues(alpha: 0.4)
                    : const Color(0xFF00E5FF).withValues(alpha: 0.65),
                width: 1.3,
              ),
              boxShadow: [
                BoxShadow(
                  color:
                      (isLight
                              ? const Color(0xFF0284C7)
                              : const Color(0xFF00E5FF))
                          .withValues(alpha: 0.22),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.pop(context);
                ref.read(parentTabProvider.notifier).setTab(1);
              },
              icon: Icon(
                LucideIcons.calendarDays,
                size: 16,
                color: isLight ? Colors.white : const Color(0xFF00E5FF),
              ),
              label: Text(
                'parent.view_schedule'.tr(),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
