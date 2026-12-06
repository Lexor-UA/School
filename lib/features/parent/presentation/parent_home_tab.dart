import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/shared/widgets/avatar_picker.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/shared/widgets/subscription_front_card.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_main.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';
import 'package:swimming_school_app/features/parent/controllers/parent_notifications_controller.dart';
import 'package:swimming_school_app/features/parent/presentation/widgets/parent_notifications_sheet.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/parent/models/family.dart';
import 'package:swimming_school_app/features/parent/presentation/widgets/coach_selection_sheet.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_chat_screen.dart';
import 'package:swimming_school_app/features/chat/providers/chat_providers.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:collection/collection.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';

String _formatSubClassesCount(int count, [String? langCode]) {
  if (langCode == 'de') {
    return '$count ${count == 1 ? "Einheit" : "Einheiten"}';
  } else if (langCode == 'en') {
    return '$count ${count == 1 ? "class" : "classes"}';
  } else if (langCode == 'ru') {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return '$count занятие';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return '$count занятия';
    return '$count занятий';
  }
  return '$count ${count == 1 ? "заняття" : "занять"}';
}

class ParentHomeTab extends ConsumerStatefulWidget {
  const ParentHomeTab({super.key});

  @override
  ConsumerState<ParentHomeTab> createState() => _ParentHomeTabState();
}

class _ParentHomeTabState extends ConsumerState<ParentHomeTab> {
  void _openCoachChat(BuildContext context) {
    showCoachSelectionSheet(context);
  }

  void _showNotifications(BuildContext context, bool isDark) {
    ParentNotificationsSheet.show(context);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider);
    final notifState = ref.watch(parentNotificationsControllerProvider);

    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    
    final textColor = themeConfig.textPrimary;
    final textSubColor = themeConfig.textSecondary;
    final accentColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);

    final childrenAsync = ref.watch(childrenControllerProvider);
    final children = childrenAsync.value ?? [];
    final scheduleAsync = ref.watch(scheduleControllerProvider);
    final family = ref.watch(familyStreamProvider).value;
    
    final allEnrolledIds = [
      if (user != null) user.id,
      if (family != null) ...family.parentIds,
      ...children.map((c) => c.id),
    ];

    GroupClass? nextEnrolledClass;
    if (scheduleAsync.value != null) {
      final now = DateTime.now();
      final upcomingClasses = scheduleAsync.value!.where((c) {
        if (c.branchStartTime.isBefore(now)) return false;
        return c.enrolledChildIds.any((id) => allEnrolledIds.contains(id));
      }).toList();
      
      upcomingClasses.sort((a, b) => a.branchStartTime.compareTo(b.branchStartTime));
      
      if (upcomingClasses.isNotEmpty) {
        nextEnrolledClass = upcomingClasses.first;
      }
    }

    // Fetch active subscription for the main user or family reactively
    final subscriptions = ref.watch(subscriptionControllerProvider);
    final familyParentIds = (family != null && family.parentIds.isNotEmpty)
        ? family.parentIds
        : (user != null ? [user.id] : <String>[]);
    final allSubs = user != null
        ? subscriptions.where((s) => familyParentIds.contains(s.userId)).toList()
        : <Subscription>[];
    final activeSubs = allSubs.where((s) => s.isActive).toList();
    
    // Sort so primary user's sub comes first if available, else first active
    activeSubs.sort((a, b) {
      if (user != null) {
        if (a.ownerName == user.name && b.ownerName != user.name) return -1;
        if (a.ownerName != user.name && b.ownerName == user.name) return 1;
      }
      return 0;
    });
    
    final currentSub = activeSubs.isNotEmpty ? activeSubs.first : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableHeight = constraints.maxHeight;
        final isShort = availableHeight < 620;
        final isCompact = availableHeight < 690;
        final isTall = availableHeight >= 760;

        final cardAspectRatio = isShort ? 2.05 : (isCompact ? 1.90 : 1.75);
        final subPillVerticalPadding = isShort ? 8.0 : (isCompact ? 10.0 : (isTall ? 14.0 : 12.5));
        final chatPillVerticalPadding = isShort ? 8.0 : (isCompact ? 10.0 : (isTall ? 14.0 : 12.5));
        final iconBoxSize = isShort ? 32.0 : (isCompact ? 36.0 : 40.0);
        final iconSize = isShort ? 16.0 : (isCompact ? 18.0 : 20.0);

        final gapHeaderToClass = isShort ? 6.0 : (isCompact ? 8.0 : (isTall ? 12.0 : 10.0));
        final gapClassToCard = isShort ? 6.0 : (isCompact ? 8.0 : (isTall ? 12.0 : 10.0));
        final gapCardToSubPill = isShort ? 6.0 : (isCompact ? 8.0 : (isTall ? 12.0 : 10.0));
        final gapSubPillToChats = isShort ? 6.0 : (isCompact ? 8.0 : (isTall ? 10.0 : 8.0));
        final bottomClearance = isTall ? 95.0 : 85.0;

        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20.0, isShort ? 6.0 : 10.0, 20.0, bottomClearance),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          // 1. HEADER
          Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: accentColor.withValues(alpha: 0.6), blurRadius: 20, spreadRadius: -5),
                  ],
                ),
                child: const AvatarPicker(
                  heroTag: 'hero_avatar_Клієнтам_home',
                  radius: 28,
                ),
              ).animate().scale(duration: 500.ms, curve: Curves.easeOutBack),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'parent.hello'.tr(),
                          style: TextStyle(
                            color: isDark ? textSubColor : const Color(0xFF0369A1),
                            fontSize: 13.5,
                            fontWeight: isDark ? FontWeight.w600 : FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Text('👋', style: TextStyle(fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        (user?.name != null && user!.name.trim().isNotEmpty && user.name != 'New User')
                            ? user.name
                            : (FirebaseAuth.instance.currentUser?.displayName?.trim().isNotEmpty == true
                                ? FirebaseAuth.instance.currentUser!.displayName!.trim()
                                : 'parent.guest'.tr()),
                        maxLines: 1,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 18.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                  ],
                ).animate().fade(duration: 400.ms).slideX(begin: 0.1, end: 0),
              ),
              const SizedBox(width: 8),
              const ThemeHeaderButton(size: 38),
              const SizedBox(width: 8),
              Stack(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: isDark
                          ? const LinearGradient(
                              colors: [Color(0xFF0E2E50), Color(0xFF081C32)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            )
                          : const LinearGradient(
                              colors: [Color(0xFFFFFFFF), Color(0xFFE6F4FE)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.50) : Colors.white,
                        width: isDark ? 1.1 : 1.4,
                      ),
                      boxShadow: isDark
                          ? [
                              BoxShadow(
                                color: const Color(0xFF38BDF8).withValues(alpha: 0.28),
                                blurRadius: 10,
                                spreadRadius: 1,
                              ),
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.40),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : [
                              BoxShadow(
                                color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                              BoxShadow(
                                color: Colors.white.withValues(alpha: 0.70),
                                blurRadius: 4,
                                offset: const Offset(0, -1),
                              ),
                            ],
                    ),
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: Icon(LucideIcons.bell, color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7), size: 19),
                      onPressed: () => _showNotifications(context, isDark),
                    ),
                  ).animate().fade(delay: 200.ms),
                  if (notifState.hasUnread)
                    Positioned(
                      right: 2,
                      top: 2,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: Colors.redAccent,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.redAccent.withValues(alpha: 0.7),
                              blurRadius: 6,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                      ).animate(onPlay: (c) => c.repeat(reverse: true)).scale(begin: const Offset(1,1), end: const Offset(1.3,1.3), duration: 1.seconds),
                    ),
                ],
              ),
            ],
          ),
          SizedBox(height: gapHeaderToClass),
          
          // 2. MAIN CLASS CARD (Only ONE nearest enrolled class, or empty state)
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(5.5),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                            : const [Color(0xFF38BDF8), Color(0xFF0284C7)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(9),
                      border: isDark
                          ? null
                          : Border.all(
                              color: Colors.white.withValues(alpha: 0.55),
                              width: 1.0,
                            ),
                      boxShadow: [
                        BoxShadow(
                          color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.28 : 0.28),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(
                      LucideIcons.calendarCheck,
                      color: Colors.white,
                      size: 13.5,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'parent.next_class'.tr(),
                    style: TextStyle(
                      color: textColor,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: isShort ? 6 : 8),
          
          if (nextEnrolledClass != null)
            _buildNextClassCard(context, isDark, accentColor, textColor, textSubColor, nextEnrolledClass, user, children, family)
          else
            _buildEmptyStateCard(context, ref, isDark, accentColor, textColor),
          
          SizedBox(height: gapClassToCard),

          // 3. SUBSCRIPTION CARD
          SubscriptionFrontCard(
            currentSub: currentSub,
            aspectRatio: cardAspectRatio,
            onTap: () {
              ref.read(parentTabProvider.notifier).setTab(2); // Navigate to Subscription tab
            },
          ),

          SizedBox(height: gapCardToSubPill),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // A. Subscription balance & status pill
                  if (currentSub != null) ...[
                    GestureDetector(
                      onTap: () {
                        ref.read(parentTabProvider.notifier).setTab(2);
                      },
                      child: Container(
                        width: double.infinity,
                        padding: EdgeInsets.symmetric(horizontal: 16, vertical: subPillVerticalPadding),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: isDark
                                ? const [Color(0xFF0A2239), Color(0xFF051525)]
                                : const [Color(0xFFFAFDFF), Color(0xFFEEF7FF), Color(0xFFE2F0FE)],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.28)
                                : Colors.white,
                            width: isDark ? 1.1 : 1.5,
                          ),
                          boxShadow: [
                            if (isDark) ...[
                              BoxShadow(
                                color: const Color(0xFF38BDF8).withValues(alpha: 0.08),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.45),
                                blurRadius: 12,
                                offset: const Offset(0, 6),
                              ),
                            ] else ...[
                              BoxShadow(
                                color: const Color(0xFF0284C7).withValues(alpha: 0.14),
                                blurRadius: 20,
                                offset: const Offset(0, 6),
                              ),
                              BoxShadow(
                                color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: iconBoxSize,
                              height: iconBoxSize,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: isDark
                                      ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                      : const [Color(0xFF38BDF8), Color(0xFF0284C7)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                border: isDark
                                    ? null
                                    : Border.all(
                                        color: Colors.white.withValues(alpha: 0.55),
                                        width: 1.1,
                                      ),
                                boxShadow: [
                                  BoxShadow(
                                    color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.35 : 0.28),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2.5),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Icon(
                                  LucideIcons.sparkles,
                                  color: Colors.white,
                                  size: iconSize,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Builder(
                                    builder: (context) {
                                      final langCode = context.locale.languageCode;
                                      final rawName = (currentSub.serviceName != null && currentSub.serviceName!.isNotEmpty)
                                          ? SubscriptionPackageCatalog.localizeServiceName(currentSub.serviceName!, langCode)
                                          : 'parent.cityswim_subscription'.tr();
                                      final cleanTitle = rawName.replaceFirst(RegExp(r'^Абонемент\s+(на\s+)?', caseSensitive: false), '').trim();
                                      final displayTitle = cleanTitle.isNotEmpty ? cleanTitle : rawName;
                                      return FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          displayTitle,
                                          style: TextStyle(
                                            color: isDark ? Colors.white : const Color(0xFF0C1E35),
                                            fontWeight: FontWeight.w800,
                                            fontSize: isCompact ? 13.5 : 15.0,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 2),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      currentSub.remainingClasses > 0
                                          ? '${'parent.balance'.tr()}: ${_formatSubClassesCount(currentSub.remainingClasses, context.locale.languageCode)} • ${'parent.valid_until'.tr()} ${currentSub.expiryDate != null ? DateFormat("dd.MM.yyyy").format(currentSub.expiryDate!) : "parent.unlimited".tr()}'
                                          : 'parent.active_subscription'.tr(),
                                      style: TextStyle(
                                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF334E68),
                                        fontWeight: FontWeight.w600,
                                        fontSize: isCompact ? 11.5 : 12.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: isDark ? EdgeInsets.zero : const EdgeInsets.all(5),
                              decoration: isDark
                                  ? null
                                  : BoxDecoration(
                                      color: const Color(0xFFDCEFFE),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: const Color(0xFFBAE6FD), width: 0.9),
                                    ),
                              child: Icon(
                                LucideIcons.chevronRight,
                                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                size: isDark ? (isCompact ? 18 : 20) : 15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: gapSubPillToChats),
                  ],

                  // B. Quick Action Buttons Row
                  Row(
                    children: [
                      // Quick Action 1: Chat with Coach
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            _openCoachChat(context);
                          },
                          child: Container(
                            padding: EdgeInsets.symmetric(horizontal: 14, vertical: chatPillVerticalPadding),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: isDark
                                    ? const [Color(0xFF0A2239), Color(0xFF051525)]
                                    : const [Color(0xFFFAFDFF), Color(0xFFEEF7FF), Color(0xFFE2F0FE)],
                              ),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF38BDF8).withValues(alpha: 0.28)
                                    : Colors.white,
                                width: isDark ? 1.1 : 1.5,
                              ),
                              boxShadow: [
                                if (isDark) ...[
                                  BoxShadow(
                                    color: const Color(0xFF38BDF8).withValues(alpha: 0.08),
                                    blurRadius: 16,
                                    offset: const Offset(0, 4),
                                  ),
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.45),
                                    blurRadius: 12,
                                    offset: const Offset(0, 6),
                                  ),
                                ] else ...[
                                  BoxShadow(
                                    color: const Color(0xFF0284C7).withValues(alpha: 0.14),
                                    blurRadius: 18,
                                    offset: const Offset(0, 6),
                                  ),
                                  BoxShadow(
                                    color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: iconBoxSize,
                                  height: iconBoxSize,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: isDark
                                          ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                          : const [Color(0xFF38BDF8), Color(0xFF0284C7)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(11),
                                    border: isDark
                                        ? null
                                        : Border.all(
                                            color: Colors.white.withValues(alpha: 0.55),
                                            width: 1.0,
                                          ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.35 : 0.26),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2.5),
                                      ),
                                    ],
                                  ),
                                  child: Center(
                                    child: Icon(
                                      LucideIcons.userCheck,
                                      color: Colors.white,
                                      size: iconSize,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'parent.chat'.tr(),
                                        style: TextStyle(
                                          color: isDark ? Colors.white : const Color(0xFF0C1E35),
                                          fontWeight: FontWeight.w800,
                                          fontSize: isCompact ? 13.0 : 14.5,
                                        ),
                                      ),
                                      Text(
                                        'parent.chat_with_coach'.tr(),
                                        style: TextStyle(
                                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF334E68),
                                          fontWeight: isDark ? FontWeight.w500 : FontWeight.w600,
                                          fontSize: isCompact ? 11.0 : 12.0,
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
                      const SizedBox(width: 12),

                      // Quick Action 2: Chat with school / support
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            if (user != null) {
                              final supportDialogId = ref.read(
                                resolvedClientSupportDialogIdProvider(user.id),
                              );
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ParentChatScreen(
                                    dialogId: supportDialogId,
                                    recipientId: 'admin',
                                    recipientName: 'chat.cityswim_support'.tr(),
                                    clientId: user.id,
                                    clientName: user.name,
                                    type: 'support',
                                    title: 'chat.cityswim_support'.tr(),
                                    subtitle: 'parent.school_admin'.tr(),
                                  ),
                                ),
                              );
                            }
                          },
                          child: Container(
                            padding: EdgeInsets.symmetric(horizontal: 14, vertical: chatPillVerticalPadding),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: isDark
                                    ? const [Color(0xFF0A2239), Color(0xFF051525)]
                                    : const [Color(0xFFFAFDFF), Color(0xFFEEF7FF), Color(0xFFE2F0FE)],
                              ),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF38BDF8).withValues(alpha: 0.28)
                                    : Colors.white,
                                width: isDark ? 1.1 : 1.5,
                              ),
                              boxShadow: [
                                if (isDark) ...[
                                  BoxShadow(
                                    color: const Color(0xFF38BDF8).withValues(alpha: 0.08),
                                    blurRadius: 16,
                                    offset: const Offset(0, 4),
                                  ),
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.45),
                                    blurRadius: 12,
                                    offset: const Offset(0, 6),
                                  ),
                                ] else ...[
                                  BoxShadow(
                                    color: const Color(0xFF0284C7).withValues(alpha: 0.14),
                                    blurRadius: 18,
                                    offset: const Offset(0, 6),
                                  ),
                                  BoxShadow(
                                    color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: iconBoxSize,
                                  height: iconBoxSize,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: isDark
                                          ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                          : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(11),
                                    border: isDark
                                        ? null
                                        : Border.all(
                                            color: Colors.white.withValues(alpha: 0.55),
                                            width: 1.0,
                                          ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.35 : 0.26),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2.5),
                                      ),
                                    ],
                                  ),
                                  child: Center(
                                    child: Icon(
                                      LucideIcons.messageCircle,
                                      color: Colors.white,
                                      size: iconSize,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'parent.chat'.tr(),
                                        style: TextStyle(
                                          color: isDark ? Colors.white : const Color(0xFF0C1E35),
                                          fontWeight: FontWeight.w800,
                                          fontSize: isCompact ? 13.0 : 14.5,
                                        ),
                                      ),
                                      Text(
                                        'parent.chat_with_school'.tr(),
                                        style: TextStyle(
                                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF334E68),
                                          fontWeight: isDark ? FontWeight.w500 : FontWeight.w600,
                                          fontSize: isCompact ? 11.0 : 12.0,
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
                    ],
                  ),
                ],
              ),
            ),
          ),
          
          const SizedBox(height: 8),
        ],
      ),
    );
      },
    );
  }

  Widget _buildNextClassCard(
    BuildContext context,
    bool isDark,
    Color accentColor,
    Color textColor,
    Color textSubColor,
    GroupClass nextClass,
    AppUser? user,
    List<Child> children, [
    Family? family,
  ]) {
    final partnerId = (user != null && family != null) ? family.getOtherParentId(user.id) : null;
    final partnerName = (user != null && family != null && partnerId != null)
        ? (family.getOtherParentName(user.id) ?? family.parentNames[partnerId] ?? 'parent.partner'.tr())
        : null;

    final familyIds = {
      if (user != null) user.id,
      if (family != null) ...family.parentIds,
      ...children.map((ch) => ch.id),
    };

    final enrolledMembers = nextClass.enrolledChildIds
        .where((id) => familyIds.contains(id))
        .map((id) {
      if (user != null && id == user.id) {
        return (id: user.id, name: user.name, isParent: true);
      }
      final child = children.where((ch) => ch.id == id).firstOrNull;
      if (child != null) {
        return (id: child.id, name: child.name, isParent: false);
      }
      if (family != null && family.parentNames.containsKey(id) && family.parentNames[id]!.trim().isNotEmpty) {
        return (id: id, name: family.parentNames[id]!.trim(), isParent: true);
      }
      if (partnerId != null && id == partnerId && partnerName != null && partnerName.isNotEmpty) {
        return (id: id, name: partnerName, isParent: true);
      }
      if (family != null && family.parentIds.contains(id)) {
        final name = family.getOtherParentName(user?.id ?? '') ?? partnerName ?? 'parent.partner'.tr();
        return (id: id, name: name, isParent: true);
      }
      return (id: id, name: user?.name ?? 'parent.me_short'.tr(), isParent: true);
    }).toList();

    final bool isMultiple = enrolledMembers.length > 1;
    final String personName = enrolledMembers.isNotEmpty
        ? enrolledMembers.map((m) => m.name).join(' + ')
        : 'parent.sign_up_btn'.tr();
    final bool isParent = enrolledMembers.any((m) => m.isParent);
    final iconData = isMultiple ? LucideIcons.users : (isParent ? LucideIcons.user : LucideIcons.baby);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? const [
                          Color(0xFF0A2239),
                          Color(0xFF051525),
                        ]
                      : const [
                          Color(0xFFFAFDFF),
                          Color(0xFFEEF7FF),
                          Color(0xFFE2F0FE),
                        ],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.32) : Colors.white,
                  width: isDark ? 1.1 : 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isDark
                        ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                        : const Color(0xFF0284C7).withValues(alpha: 0.15),
                    blurRadius: 22,
                    offset: const Offset(0, 7),
                  ),
                  if (isDark)
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.50),
                      blurRadius: 16,
                      offset: const Offset(0, 8),
                    )
                  else
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                ],
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isDark
                                  ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                  : const [Color(0xFF38BDF8), Color(0xFF0284C7)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: isDark
                                ? null
                                : Border.all(
                                    color: Colors.white.withValues(alpha: 0.55),
                                    width: 1.0,
                                  ),
                            boxShadow: [
                              BoxShadow(
                                color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.30 : 0.28),
                                blurRadius: 8,
                                offset: const Offset(0, 2.5),
                              ),
                            ],
                          ),
                          child: const Icon(
                            LucideIcons.waves,
                            color: Colors.white,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? const Color(0xFF38BDF8).withValues(alpha: 0.16)
                                            : const Color(0xFFE0F2FE),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: isDark
                                              ? const Color(0xFF38BDF8).withValues(alpha: 0.40)
                                              : const Color(0xFFBAE6FD),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(iconData, size: 11, color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                personName.toUpperCase(),
                                                maxLines: 1,
                                                style: TextStyle(
                                                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: 0.5,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        LucideIcons.clock,
                                        size: 13,
                                        color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${DateFormat('HH:mm').format(nextClass.branchStartTime)} – ${DateFormat('HH:mm').format(nextClass.branchEndTime)}',
                                        style: TextStyle(
                                          color: textColor,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              Text(
                                nextClass.localizedTitle(context.locale.languageCode),
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 12,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        LucideIcons.mapPin,
                                        size: 12,
                                        color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                      ),
                                      const SizedBox(width: 4),
                                      Builder(
                                        builder: (context) {
                                          final poolLabel = BranchConfig.forBranch(nextClass.branchId)
                                                  .locations
                                                  .firstOrNull
                                                  ?.pools
                                                  .firstOrNull
                                                  ?.getLocalizedName(context.locale.languageCode) ??
                                              'HappyLand';
                                          final localizedLane = BranchConfig.localizeLaneName(nextClass.lane, context.locale.languageCode);
                                          return Text(
                                            nextClass.lane.isNotEmpty && nextClass.lane != 'Будь-яка'
                                                ? '$poolLabel · $localizedLane'
                                                : poolLabel,
                                            style: TextStyle(
                                              color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF475569),
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                  if (nextClass.coachName.isNotEmpty)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          (nextClass.coachName == 'Тренер не призначений' || nextClass.coachName.toLowerCase().contains('не призначен'))
                                              ? LucideIcons.user
                                              : LucideIcons.userCheck,
                                          size: 12,
                                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          (nextClass.coachName == 'Тренер не призначений' || nextClass.coachName.toLowerCase().contains('не призначен'))
                                              ? 'parent.trainer_assigning'.tr()
                                              : (nextClass.coachName.trim() == 'Тренер'
                                                  ? 'common.coach_fallback'.tr()
                                                  : nextClass.coachName),
                                          style: TextStyle(
                                            color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF475569),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.05) : const Color(0xFFDCEFFE).withValues(alpha: 0.72),
                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
                      border: Border(
                        top: BorderSide(
                          color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.22) : const Color(0xFFBAE6FD),
                          width: 1.0,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (nextClass.coachName.isNotEmpty &&
                            nextClass.coachName != 'Тренер не призначений' &&
                            !nextClass.coachName.toLowerCase().contains('не призначен') &&
                            nextClass.coachId.isNotEmpty &&
                            user != null)
                          GestureDetector(
                            onTap: () {
                              final childEnrolled = enrolledMembers.firstWhereOrNull((m) => !m.isParent);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ParentChatScreen(
                                    dialogId: 'coach_${nextClass.coachId}_client_${user.id}',
                                    recipientId: nextClass.coachId,
                                    recipientName: nextClass.coachName,
                                    coachId: nextClass.coachId,
                                    coachName: nextClass.coachName,
                                    clientId: user.id,
                                    clientName: user.name,
                                    childName: childEnrolled?.name,
                                    type: 'coach_client',
                                    title: nextClass.coachName,
                                    subtitle: '${'common.coach_fallback'.tr()} • ${nextClass.title}',
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: isDark
                                      ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                      : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: [
                                  BoxShadow(
                                    color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.26 : 0.22),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.messageCircle, color: Colors.white, size: 13),
                                  const SizedBox(width: 5),
                                  Text(
                                    'parent.write_to_coach'.tr(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.08)
                                  : const Color(0xFFE0F2FE),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                                    : const Color(0xFFBAE6FD),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.calendarCheck2,
                                  size: 11,
                                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                ),
                                const SizedBox(width: 4.5),
                                Text(
                                  'parent.scheduled'.tr(),
                                  style: TextStyle(
                                    color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        GestureDetector(
                          onTap: () {
                            ref.read(parentTabProvider.notifier).setTab(1); // Schedule
                          },
                          child: Container(
                            padding: isDark
                                ? EdgeInsets.zero
                                : const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: isDark
                                ? null
                                : BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: const Color(0xFFBAE6FD),
                                      width: 0.9,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF0284C7).withValues(alpha: 0.08),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'parent.to_schedule'.tr(),
                                  style: TextStyle(
                                    color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  LucideIcons.arrowRight,
                                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                  size: 14,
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
          ),
    ).animate().slideY(begin: 0.1, end: 0, duration: 500.ms).fadeIn();
  }

  Widget _buildEmptyStateCard(BuildContext context, WidgetRef ref, bool isDark, Color accentColor, Color textColor) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? const [
                          Color(0xFF0A2239),
                          Color(0xFF051525),
                        ]
                      : const [
                          Color(0xFFFAFDFF),
                          Color(0xFFEEF7FF),
                          Color(0xFFE2F0FE),
                        ],
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.32) : Colors.white,
                  width: isDark ? 1.1 : 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isDark
                        ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                        : const Color(0xFF0284C7).withValues(alpha: 0.15),
                    blurRadius: 22,
                    offset: const Offset(0, 7),
                  ),
                  if (isDark)
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.50),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    )
                  else
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                ],
              ),
              child: Column(
                children: [
                  if (isDark)
                    const Icon(LucideIcons.calendarX2, color: Color(0xFF38BDF8), size: 28)
                  else
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.75),
                          width: 1.4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0284C7).withValues(alpha: 0.28),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(LucideIcons.calendarX2, color: Colors.white, size: 21),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    'parent.no_planned_classes'.tr(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isDark ? const Color(0xFFF1F5F9) : textColor,
                      fontSize: 13.5,
                      fontWeight: isDark ? FontWeight.w600 : FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: () => ref.read(parentTabProvider.notifier).setTab(1),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isDark
                              ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                              : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: isDark ? 0.35 : 0.55),
                          width: isDark ? 0.8 : 1.1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.26 : 0.28),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          'parent.open_calendar_btn'.tr(),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    ).animate().fadeIn();
  }
}
