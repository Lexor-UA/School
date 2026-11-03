import 'dart:ui';
import 'dart:math' as math;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/shared/widgets/avatar_picker.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_main.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/parent/controllers/parent_notifications_controller.dart';
import 'package:swimming_school_app/features/parent/presentation/widgets/parent_notifications_sheet.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/parent/presentation/family_management_sheet.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';
import 'package:swimming_school_app/features/parent/presentation/edit_child_sheet.dart';
import 'package:swimming_school_app/features/parent/presentation/graduate_child_sheet.dart';
import 'package:swimming_school_app/features/chat/providers/chat_providers.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:swimming_school_app/features/parent/presentation/widgets/client_dialogs_sheet.dart';
import 'package:swimming_school_app/core/router/app_router.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';

/// Варіанти стилізації карток та елементів екрана профілю для порівняння та тестування
enum ProfileStyleVariant {
  deepSapphireGlass, // Варіант 1: «Deep Sapphire Glass» (Преміальне сапфірове скло, 85-90% непрозорість, перловий текст #E2E8F0, смарагдовий акцент)
  solidOceanicCards, // Варіант 2: «Solid Oceanic Cards» (Солідні океанічні плашки 96-98%, максимальний контраст #F1F5F9, неоновий контур #00E5FF)
  originalClassic,   // Оригінал (Повний відкат до попереднього стану: білий frost 10-12%, підписи #B0D4EC)
}

/// Поточний активний стиль профілю (для легкого перемикання між варіантами або повернення як було)
const ProfileStyleVariant currentProfileVariant = ProfileStyleVariant.solidOceanicCards;

class _ProfileStyleConfig {
  static BoxDecoration cardDecoration(bool isDark, {double radius = 22}) {
    if (!isDark) {
      return BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFAFDFF),
            Color(0xFFEEF7FF),
            Color(0xFFE2F0FE),
          ],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: Colors.white,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0284C7).withValues(alpha: 0.15),
            blurRadius: 24,
            offset: const Offset(0, 7),
          ),
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      );
    }

    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF0E2847).withValues(alpha: 0.85),
              const Color(0xFF071B30).withValues(alpha: 0.90),
            ],
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.18),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF021020).withValues(alpha: 0.55),
              blurRadius: 20,
              offset: const Offset(0, 4),
            ),
          ],
        );

      case ProfileStyleVariant.solidOceanicCards:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF0A2239).withValues(alpha: 0.96),
              const Color(0xFF051525).withValues(alpha: 0.98),
            ],
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: const Color(0xFF00E5FF).withValues(alpha: 0.28),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF010A14).withValues(alpha: 0.70),
              blurRadius: 22,
              offset: const Offset(0, 6),
            ),
          ],
        );

      case ProfileStyleVariant.originalClassic:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.12),
              Colors.white.withValues(alpha: 0.04),
            ],
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.18),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF00E5FF).withValues(alpha: 0.12),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
          ],
        );
    }
  }

  static Color subtitleColor(bool isDark, Color fallbackSubColor) {
    if (!isDark) return fallbackSubColor;
    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
        return const Color(0xFFE2E8F0);
      case ProfileStyleVariant.solidOceanicCards:
        return const Color(0xFFF1F5F9);
      case ProfileStyleVariant.originalClassic:
        return const Color(0xFFB0D4EC);
    }
  }

  static Color statsUnitColor(bool isDark, Color fallbackAccent) {
    if (!isDark) return fallbackAccent;
    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
        return const Color(0xFF38BDF8);
      case ProfileStyleVariant.solidOceanicCards:
        return const Color(0xFF00E5FF);
      case ProfileStyleVariant.originalClassic:
        return fallbackAccent;
    }
  }

  static BoxDecoration statusBadgeDecoration(bool isDark, Color accentColor) {
    if (!isDark) {
      return BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFFE0F2FE),
            Color(0xFFBAE6FD),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: const Color(0xFF7DD3FC),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0284C7).withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      );
    }

    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
        return BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF00E5FF).withValues(alpha: 0.22),
              const Color(0xFF0284C7).withValues(alpha: 0.10),
            ],
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: const Color(0xFF00E5FF).withValues(alpha: 0.65),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF00E5FF).withValues(alpha: 0.18),
              blurRadius: 8,
            ),
          ],
        );
      case ProfileStyleVariant.solidOceanicCards:
        return BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF0284C7).withValues(alpha: 0.30),
              const Color(0xFF0369A1).withValues(alpha: 0.18),
            ],
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: const Color(0xFF38BDF8).withValues(alpha: 0.75),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0284C7).withValues(alpha: 0.25),
              blurRadius: 10,
            ),
          ],
        );
      case ProfileStyleVariant.originalClassic:
        return BoxDecoration(
          gradient: LinearGradient(
            colors: [
              accentColor.withValues(alpha: 0.22),
              accentColor.withValues(alpha: 0.08),
            ],
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: accentColor.withValues(alpha: 0.45),
            width: 0.9,
          ),
        );
    }
  }

  static Color statusBadgeTextColor(bool isDark, Color accentColor) {
    if (!isDark) return const Color(0xFF0284C7);
    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
        return const Color(0xFFE0F7FA);
      case ProfileStyleVariant.solidOceanicCards:
        return Colors.white;
      case ProfileStyleVariant.originalClassic:
        return accentColor;
    }
  }

  static BoxDecoration addChildButtonDecoration(bool isDark) {
    if (!isDark) {
      return BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF10B981), Color(0xFF059669)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: const Color(0xFF34D399).withValues(alpha: 0.60),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF10B981).withValues(alpha: 0.32),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      );
    }

    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
        return BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF10B981), Color(0xFF059669)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: const Color(0xFF34D399).withValues(alpha: 0.8),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF10B981).withValues(alpha: 0.35),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        );
      case ProfileStyleVariant.solidOceanicCards:
        return BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF059669), Color(0xFF047857)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: const Color(0xFF10B981),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF059669).withValues(alpha: 0.45),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        );
      case ProfileStyleVariant.originalClassic:
        return BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF10B981).withValues(alpha: isDark ? 0.25 : 0.14),
              const Color(0xFF059669).withValues(alpha: isDark ? 0.15 : 0.06),
            ],
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: isDark
                ? const Color(0xFF10B981).withValues(alpha: 0.5)
                : const Color(0xFF059669).withValues(alpha: 0.45),
            width: 0.9,
          ),
        );
    }
  }

  static Color addChildTextColor(bool isDark) {
    if (!isDark) return Colors.white;
    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
      case ProfileStyleVariant.solidOceanicCards:
        return Colors.white;
      case ProfileStyleVariant.originalClassic:
        return isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
    }
  }
}

class ParentProfileTab extends ConsumerWidget {
  const ParentProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider);
    final childrenAsync = ref.watch(childrenControllerProvider);
    final childrenList = childrenAsync.value ?? [];
    final hasChildren = childrenList.isNotEmpty;
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;

    final textColor = themeConfig.textPrimary;
    final textSubColor = themeConfig.textSecondary;
    final accentColor = themeConfig.accentPrimary;

    final notifState = ref.watch(parentNotificationsControllerProvider);

    // Calculate real bookable classes for today
    final scheduleAsync = ref.watch(scheduleControllerProvider);
    final allClasses = scheduleAsync.value ?? [];
    final now = DateTime.now();
    final availableTodayClasses = allClasses.where((c) {
      final start = c.branchStartTime;
      final isToday = start.year == now.year &&
                      start.month == now.month &&
                      start.day == now.day;
      if (!isToday) return false;
      final isUpcoming = start.isAfter(now);
      if (!isUpcoming) return false;
      final hasFreeSlots = c.enrolledChildIds.length < c.maxCapacity;
      return hasFreeSlots;
    }).toList();
    final availableTodayCount = availableTodayClasses.length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(
          'parent.my_profile'.tr(),
          style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 21),
        ),
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: isDark
                      ? null
                      : const LinearGradient(
                          colors: [Color(0xFFFFFFFF), Color(0xFFE6F4FE)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                  color: isDark ? const Color(0xFF0E2847).withValues(alpha: 0.85) : null,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF00E5FF).withValues(alpha: 0.45)
                        : Colors.white,
                    width: isDark ? 1.1 : 1.4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? const Color(0xFF021020).withValues(alpha: 0.45)
                          : const Color(0xFF0284C7).withValues(alpha: 0.15),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: IconButton(
                  padding: EdgeInsets.zero,
                  icon: Icon(LucideIcons.bell, color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7), size: 18),
                  onPressed: () => ParentNotificationsSheet.show(context),
                ),
              ),
              if (notifState.hasUnread)
                Positioned(
                  right: 2,
                  top: 2,
                  child: Container(
                    padding: const EdgeInsets.all(3.5),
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
                    constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
                    child: Center(
                      child: Text(
                        '${notifState.unreadCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          height: 1,
                        ),
                      ),
                    ),
                  ).animate(onPlay: (c) => c.repeat(reverse: true)).scale(begin: const Offset(1, 1), end: const Offset(1.15, 1.15), duration: 1.seconds),
                ),
            ],
          ),
          const SizedBox(width: 8),
          const Padding(
            padding: EdgeInsets.only(right: 14),
            child: ThemeHeaderButton(size: 38),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final mediaQuery = MediaQuery.of(context);
          final bottomInset = mediaQuery.padding.bottom;
          // Determine if viewport is compact (like iPhone with height < 800)
          final bool isCompact = constraints.maxHeight < 800;
          // Floating nav bar dock geometry (matches parent_main.dart):
          // bar height: ~56px, bottom margin: 12px, plus 16px breathing clearance above dock
          const double navBarDockHeight = 56.0;
          const double navBarBottomMargin = 12.0;
          const double desiredClearanceAboveBar = 16.0;
          final double effectiveBottomPadding =
              bottomInset + navBarDockHeight + navBarBottomMargin + desiredClearanceAboveBar;
          final double topPadding = isCompact ? 4.0 : 6.0;
          final double minContentHeight =
              constraints.maxHeight - topPadding - effectiveBottomPadding;

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, topPadding, 16, effectiveBottomPadding),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: minContentHeight > 0 ? minContentHeight : 0,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 1. Hero Profile Card with Swimming Quick Stats
                      _buildHeroProfileWithStats(
                        context,
                        ref,
                        user,
                        hasChildren,
                        isDark,
                        textColor,
                        textSubColor,
                        accentColor,
                        availableTodayCount: availableTodayCount,
                        isCompact: isCompact,
                      ),
                      SizedBox(height: isCompact ? 9 : 13),

                      // 2. Family & Children Section
                      _buildFamilySection(
                        context,
                        ref,
                        childrenList,
                        isDark,
                        textColor,
                        textSubColor,
                        accentColor,
                        isCompact: isCompact,
                      ),
                      SizedBox(height: isCompact ? 9 : 13),

                      // 3. VisionOS Grouped Settings Card
                      _buildGroupedSettingsCard(
                        context,
                        ref,
                        user,
                        isDark,
                        textColor,
                        textSubColor,
                        isCompact: isCompact,
                      ),
                    ],
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: isCompact ? 10 : 20),
                    child: _buildLogoutFooter(
                      context,
                      ref,
                      isDark,
                      isCompact: isCompact,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // 1. Hero Profile Card with Glow Avatar and Swimming Stats Counter
  Widget _buildHeroProfileWithStats(
    BuildContext context,
    WidgetRef ref,
    AppUser? user,
    bool hasChildren,
    bool isDark,
    Color textColor,
    Color subColor,
    Color accentColor, {
    required int availableTodayCount,
    bool isCompact = false,
  }) {
    final fbUser = FirebaseAuth.instance.currentUser;
    final contactInfo = (user?.phone != null && user!.phone!.isNotEmpty)
        ? user.phone!
        : (fbUser?.email != null && fbUser!.email!.isNotEmpty)
            ? fbUser.email!
            : (user?.loginId != null && user!.loginId!.isNotEmpty)
                ? user.loginId!
                : null;

    return Container(
          padding: EdgeInsets.symmetric(horizontal: isCompact ? 16 : 18, vertical: isCompact ? 12 : 16),
          decoration: _ProfileStyleConfig.cardDecoration(isDark, radius: 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Top row: Avatar + Name + Badges
              Row(
                children: [
                  // Avatar with glowing halo
                  Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: isDark
                            ? [accentColor, Colors.blueAccent, Colors.cyanAccent]
                            : [accentColor, const Color(0xFF0369A1), const Color(0xFF38BDF8)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accentColor.withValues(alpha: isDark ? 0.38 : 0.22),
                          blurRadius: 14,
                          spreadRadius: 1.5,
                        ),
                      ],
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F1E32) : Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: AvatarPicker(heroTag: 'hero_avatar_profile', radius: isCompact ? 27.0 : 29.5),
                    ),
                  ),
                  SizedBox(width: isCompact ? 11 : 13),
                  // Name & Contact Info
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            (user?.name != null && user!.name.trim().isNotEmpty && user.name != 'New User')
                                ? user.name
                                : (fbUser?.displayName?.trim().isNotEmpty == true
                                    ? fbUser!.displayName!.trim()
                                    : 'Alex'),
                            style: TextStyle(
                              color: textColor,
                              fontSize: isCompact ? 17.5 : 18.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: -0.3,
                            ),
                            maxLines: 1,
                          ),
                        ),
                        if (contactInfo != null) ...[
                          const SizedBox(height: 2.5),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: isDark
                                ? Text(
                                    contactInfo,
                                    style: TextStyle(
                                      color: _ProfileStyleConfig.subtitleColor(isDark, subColor),
                                      fontSize: isCompact ? 12.0 : 13.0,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                  )
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        contactInfo.contains('@') ? LucideIcons.mail : LucideIcons.phone,
                                        size: isCompact ? 11.0 : 12.0,
                                        color: const Color(0xFF0284C7).withValues(alpha: 0.75),
                                      ),
                                      const SizedBox(width: 4.5),
                                      Text(
                                        contactInfo,
                                        style: TextStyle(
                                          color: _ProfileStyleConfig.subtitleColor(isDark, subColor),
                                          fontSize: isCompact ? 12.0 : 13.0,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 0.1,
                                        ),
                                        maxLines: 1,
                                      ),
                                    ],
                                  ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Status Badge
                  Flexible(
                    flex: 2,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 9 : 11,
                          vertical: isCompact ? 4.5 : 6,
                        ),
                        decoration: _ProfileStyleConfig.statusBadgeDecoration(isDark, accentColor),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.shieldCheck,
                              size: isCompact ? 12.5 : 13.5,
                              color: _ProfileStyleConfig.statusBadgeTextColor(isDark, accentColor),
                            ),
                            const SizedBox(width: 4.5),
                            Text(
                              hasChildren ? 'parent.parent_account'.tr() : 'parent.client_account'.tr(),
                              style: TextStyle(
                                color: _ProfileStyleConfig.statusBadgeTextColor(isDark, accentColor),
                                fontSize: isCompact ? 11.0 : 12.0,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              if (isDark) ...[
                SizedBox(height: isCompact ? 8 : 12),
                // Subtle Divider
                Container(
                  margin: EdgeInsets.symmetric(vertical: isCompact ? 1 : 2),
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        const Color(0xFF00E5FF).withValues(alpha: 0.20),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                SizedBox(height: isCompact ? 8 : 11),
              ] else
                SizedBox(height: isCompact ? 10 : 13),

              // Swimming Quick Stats Counters
              Row(
                children: [
                  Expanded(
                    child: _buildHeroStatItem(
                      icon: LucideIcons.calendarCheck,
                      value: '$availableTodayCount',
                      label: 'parent.available_today'.tr(),
                      color: isDark ? const Color(0xFF06B6D4) : const Color(0xFF0284C7),
                      isDark: isDark,
                      textColor: textColor,
                      subColor: subColor,
                      isCompact: isCompact,
                      onTap: () {
                        ref.read(parentTabProvider.notifier).setTab(1);
                      },
                    ),
                  ),
                  if (isDark)
                    Container(
                      width: 1,
                      height: isCompact ? 24 : 28,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            const Color(0xFF00E5FF).withValues(alpha: 0.25),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    )
                  else
                    SizedBox(width: isCompact ? 8 : 10),
                  Expanded(
                    child: _buildHeroStatItem(
                      icon: LucideIcons.thermometer,
                      value: '+28',
                      unit: '°C',
                      label: 'parent.pool_water'.tr(),
                      color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                      isDark: isDark,
                      textColor: textColor,
                      subColor: subColor,
                      isCompact: isCompact,
                      onTap: () {
                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: isDark ? const Color(0xFF0C233C) : const Color(0xFF0284C7),
                            content: Row(
                              children: [
                                Icon(LucideIcons.droplets, color: isDark ? const Color(0xFF00E5FF) : const Color(0xFFE0F2FE), size: 18),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'parent.stable_water_temp'.tr(),
                                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
  }

  Widget _buildHeroStatItem({
    required IconData icon,
    required String value,
    String? unit,
    required String label,
    required Color color,
    required bool isDark,
    required Color textColor,
    required Color subColor,
    bool isCompact = false,
    VoidCallback? onTap,
  }) {
    final Widget itemWidget = isDark
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(icon, size: isCompact ? 15.0 : 16.5, color: color),
                  const SizedBox(width: 4.5),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        value,
                        style: TextStyle(
                          color: textColor,
                          fontSize: isCompact ? 17.0 : 18.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (unit != null) ...[
                        const SizedBox(width: 2.0),
                        Text(
                          unit,
                          style: TextStyle(
                            color: _ProfileStyleConfig.statsUnitColor(isDark, color),
                            fontSize: isCompact ? 11.5 : 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              SizedBox(height: isCompact ? 2 : 3.5),
              Text(
                label,
                style: TextStyle(
                  color: _ProfileStyleConfig.subtitleColor(isDark, subColor),
                  fontSize: isCompact ? 11.5 : 12.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          )
        : Container(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 10 : 12,
              vertical: isCompact ? 8 : 9.5,
            ),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFE8F4FE), Color(0xFFD8ECFD)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFFBAE6FD),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.07),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: isCompact ? 31 : 34,
                  height: isCompact ? 31 : 34,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFFBAE6FD),
                      width: 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Icon(icon, size: isCompact ? 15.0 : 16.5, color: color),
                  ),
                ),
                SizedBox(width: isCompact ? 8 : 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            value,
                            style: TextStyle(
                              color: textColor,
                              fontSize: isCompact ? 16.5 : 18.0,
                              fontWeight: FontWeight.w800,
                              height: 1.05,
                              letterSpacing: -0.4,
                            ),
                          ),
                          if (unit != null) ...[
                            const SizedBox(width: 1.5),
                            Text(
                              unit,
                              style: TextStyle(
                                color: color,
                                fontSize: isCompact ? 11.5 : 12.5,
                                fontWeight: FontWeight.w800,
                                height: 1.05,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2.0),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          label,
                          style: TextStyle(
                            color: subColor,
                            fontSize: isCompact ? 11.0 : 11.8,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.05,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );

    if (onTap != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: itemWidget,
      );
    }
    return itemWidget;
  }

  // 2. Family & Children Section
  Widget _buildFamilySection(
    BuildContext context,
    WidgetRef ref,
    List<Child> children,
    bool isDark,
    Color textColor,
    Color subColor,
    Color accentColor, {
    bool isCompact = false,
  }) {
    final familyAsync = ref.watch(familyStreamProvider);
    final family = familyAsync.value;
    final user = ref.watch(authControllerProvider);
    final isPaired = family?.isPaired ?? false;
    final partnerName = family?.getOtherParentName(user?.id ?? '') ?? '';
    final partnerPhone = family?.getOtherParentPhone(user?.id ?? '') ?? '';
    final partnerDisplayName = partnerName.trim().isNotEmpty 
        ? partnerName.trim() 
        : (partnerPhone.isNotEmpty ? partnerPhone : 'parent.second_parent'.tr());
    final partnerInitial = partnerDisplayName.characters.isNotEmpty ? partnerDisplayName.characters.first.toUpperCase() : 'P';

    return Container(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: isCompact ? 11 : 14),
          decoration: _ProfileStyleConfig.cardDecoration(isDark, radius: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Top Row: Family header & Family Access Badge
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: isCompact ? 29 : 32,
                        height: isCompact ? 29 : 32,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF10B981), Color(0xFF059669)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(isCompact ? 8 : 9),
                          border: isDark
                              ? null
                              : Border.all(
                                  color: Colors.white.withValues(alpha: 0.55),
                                  width: 1.0,
                                ),
                          boxShadow: isDark
                              ? null
                              : [
                                  BoxShadow(
                                    color: const Color(0xFF059669).withValues(alpha: 0.28),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                        ),
                        child: Center(
                          child: Icon(
                            LucideIcons.users,
                            color: Colors.white,
                            size: isCompact ? 15 : 16,
                          ),
                        ),
                      ),
                      SizedBox(width: isCompact ? 8 : 9),
                      Text(
                        'parent.family_and_children'.tr(),
                        style: TextStyle(
                          color: textColor,
                          fontSize: isCompact ? 14.5 : 15.0,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  Flexible(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => FamilyManagementSheet.show(context),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 8.5 : 10,
                          vertical: isCompact ? 4.5 : 5.5,
                        ),
                        decoration: BoxDecoration(
                          color: isPaired
                              ? const Color(0xFF10B981).withValues(alpha: isDark ? 0.22 : 0.12)
                              : (isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.16) : const Color(0xFF0284C7).withValues(alpha: 0.10)),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isPaired
                                ? const Color(0xFF10B981).withValues(alpha: 0.45)
                                : (isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.4) : const Color(0xFF0284C7).withValues(alpha: 0.3)),
                            width: 0.9,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isPaired ? LucideIcons.heartHandshake : LucideIcons.userPlus,
                              size: isCompact ? 12.5 : 13.5,
                              color: isPaired
                                  ? const Color(0xFF10B981)
                                  : (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)),
                            ),
                            const SizedBox(width: 4.5),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  isPaired ? '${'parent.family'.tr()}: $partnerDisplayName' : 'parent.family_account'.tr(),
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: isPaired
                                        ? (isDark ? const Color(0xFF34D399) : const Color(0xFF047857))
                                        : (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)),
                                    fontSize: isCompact ? 11.0 : 11.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 3.5),
                            Icon(
                              LucideIcons.chevronRight,
                              size: isCompact ? 12 : 13,
                              color: isPaired
                                  ? const Color(0xFF10B981)
                                  : (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: isCompact ? 8 : 12),

              // Prominent Partner Tile (when paired)
              if (isPaired) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => FamilyManagementSheet.show(context),
                  child: Container(
                    margin: EdgeInsets.only(bottom: isCompact ? 8 : 11),
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: isCompact ? 8 : 10),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? [
                                const Color(0xFF10B981).withValues(alpha: 0.16),
                                Colors.white.withValues(alpha: 0.03),
                              ]
                            : [
                                const Color(0xFFECFDF5),
                                Colors.white.withValues(alpha: 0.85),
                              ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.35 : 0.28),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: isCompact ? 30 : 34,
                          height: isCompact ? 30 : 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [Color(0xFF10B981), Color(0xFF059669)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF10B981).withValues(alpha: 0.35),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Text(
                              partnerInitial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      partnerDisplayName,
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.25 : 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'parent.partner'.tr(),
                                      style: const TextStyle(
                                        color: Color(0xFF10B981),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 1.5),
                              Text(
                                partnerPhone.isNotEmpty
                                    ? '$partnerPhone • ${'parent.shared_access'.tr()}'
                                    : 'parent.shared_access_active'.tr(),
                                style: TextStyle(
                                  color: isDark ? const Color(0xFFB0D4EC) : subColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          LucideIcons.chevronRight,
                          size: 16,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              // Graduation callout banner for teens reaching 16+
              if (children.any((c) => c.isAdultAge)) ...[
                ...children.where((c) => c.isAdultAge).map((adultChild) => Container(
                  margin: const EdgeInsets.only(bottom: 11),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [
                              const Color(0xFF10B981).withValues(alpha: 0.22),
                              const Color(0xFF06B6D4).withValues(alpha: 0.12),
                            ]
                          : [
                              const Color(0xFFECFDF5),
                              const Color(0xFFF0FDF4),
                            ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.45 : 0.35),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.18 : 0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [Color(0xFF10B981), Color(0xFF059669)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: const Center(
                          child: Icon(LucideIcons.graduationCap, color: Colors.white, size: 17),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'parent.child_turned_16'.tr(args: [adultChild.name]),
                              style: TextStyle(
                                color: textColor,
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 1.5),
                            Text(
                              'parent.time_to_transfer_adult_account'.tr(),
                              style: TextStyle(
                                color: isDark ? const Color(0xFFB0D4EC) : subColor,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => GraduateChildSheet.show(context, adultChild),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF10B981), Color(0xFF059669)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF10B981).withValues(alpha: 0.35),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Text(
                            'parent.graduate'.tr(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
              ],

              // Bottom Row: Children List & Add Button
              if (!isDark && children.isEmpty)
                Container(
                  padding: EdgeInsets.fromLTRB(
                    isCompact ? 10 : 12,
                    isCompact ? 6 : 7,
                    isCompact ? 6 : 7,
                    isCompact ? 6 : 7,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFF0FDF4), Color(0xFFDCFCE7)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFA7F3D0),
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'parent.add_child_for_training'.tr(),
                            style: TextStyle(
                              color: const Color(0xFF065F46),
                              fontSize: isCompact ? 12.2 : 13.0,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                          ),
                        ),
                      ),
                      SizedBox(width: isCompact ? 7 : 9),
                      InkWell(
                        borderRadius: BorderRadius.circular(11),
                        onTap: () => _showAddChildDialog(context, ref, isDark),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: isCompact ? 10 : 12,
                            vertical: isCompact ? 5.5 : 7,
                          ),
                          decoration: _ProfileStyleConfig.addChildButtonDecoration(isDark),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.plus,
                                size: isCompact ? 13 : 14,
                                color: _ProfileStyleConfig.addChildTextColor(isDark),
                              ),
                              const SizedBox(width: 4.5),
                              Text(
                                'parent.add_btn'.tr(),
                                style: TextStyle(
                                  color: _ProfileStyleConfig.addChildTextColor(isDark),
                                  fontSize: isCompact ? 11.5 : 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Row(
                  children: [
                    if (children.isNotEmpty) ...[
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            children: children.map((child) {
                              final childColor = Color(int.tryParse(child.colorHex) ?? 0xFF06B6D4);
                              return InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _showEditChildDialog(context, ref, child, isDark),
                                child: Container(
                                  margin: const EdgeInsets.only(right: 7),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: isDark ? 0.06 : 0.40),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: childColor.withValues(alpha: isDark ? 0.35 : 0.25),
                                      width: 0.9,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 20,
                                        height: 20,
                                        decoration: BoxDecoration(
                                          color: childColor,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Center(
                                          child: Text(
                                            child.name.isNotEmpty ? child.name[0].toUpperCase() : '?',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        child.currentAge != null ? '${child.name} (${formatAgeUk(child.currentAge!)})' : child.name,
                                        style: TextStyle(
                                          color: textColor,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (child.isAdultAge) ...[
                                        const SizedBox(width: 3.5),
                                        const Text('🎓', style: TextStyle(fontSize: 11.5)),
                                      ],
                                      const SizedBox(width: 5),
                                      Icon(
                                        LucideIcons.pencil,
                                        size: 12,
                                        color: childColor.withValues(alpha: isDark ? 0.75 : 0.85),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ] else ...[
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'parent.add_child_for_training'.tr(),
                            style: TextStyle(
                              color: _ProfileStyleConfig.subtitleColor(isDark, subColor),
                              fontSize: isCompact ? 12.0 : 13.0,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                          ),
                        ),
                      ),
                    ],
                    SizedBox(width: isCompact ? 7 : 9),
                    // Add child button
                    InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: () => _showAddChildDialog(context, ref, isDark),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 10 : 12,
                          vertical: isCompact ? 5.5 : 7,
                        ),
                        decoration: _ProfileStyleConfig.addChildButtonDecoration(isDark),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.plus,
                              size: isCompact ? 13 : 14,
                              color: _ProfileStyleConfig.addChildTextColor(isDark),
                            ),
                            const SizedBox(width: 4.5),
                            Text(
                              'parent.add_btn'.tr(),
                              style: TextStyle(
                                color: _ProfileStyleConfig.addChildTextColor(isDark),
                                fontSize: isCompact ? 11.5 : 12.5,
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
        );
  }

  // 3. VisionOS Grouped Settings Card
  Widget _buildGroupedSettingsCard(
    BuildContext context,
    WidgetRef ref,
    AppUser? user,
    bool isDark,
    Color textColor,
    Color subColor, {
    bool isCompact = false,
  }) {
    final clientUnread = user != null ? ref.watch(clientUnreadBadgeProvider(user.id)) : 0;

    return Container(
          decoration: _ProfileStyleConfig.cardDecoration(isDark, radius: 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Push-сповіщення (Direct Switch Toggle)
              _buildPushNotificationRow(
                ref: ref,
                isDark: isDark,
                textColor: textColor,
                subColor: subColor,
                isCompact: isCompact,
              ),
              Padding(
                padding: const EdgeInsets.only(left: 64, right: 16),
                child: Container(
                  height: 1,
                  decoration: isDark
                      ? BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF00E5FF).withValues(alpha: 0.16),
                              Colors.transparent,
                            ],
                          ),
                        )
                      : BoxDecoration(
                          color: const Color(0xFFBAE6FD).withValues(alpha: 0.70),
                        ),
                ),
              ),
              // Row 2: Family Account Tile
              _buildGroupedItem(
                icon: LucideIcons.heartHandshake,
                gradientColors: isDark
                    ? const [Color(0xFF10B981), Color(0xFF059669)]
                    : const [Color(0xFF14B8A6), Color(0xFF0D9488)],
                title: 'parent.family_account'.tr(),
                subtitle: ref.watch(familyStreamProvider).value?.isPaired == true
                    ? 'parent.shared_access_active'.tr()
                    : 'parent.connect_spouse'.tr(),
                textColor: textColor,
                subColor: subColor,
                isDark: isDark,
                isCompact: isCompact,
                onTap: () => FamilyManagementSheet.show(context),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 64, right: 16),
                child: Container(
                  height: 1,
                  decoration: isDark
                      ? BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF00E5FF).withValues(alpha: 0.16),
                              Colors.transparent,
                            ],
                          ),
                        )
                      : BoxDecoration(
                          color: const Color(0xFFBAE6FD).withValues(alpha: 0.70),
                        ),
                ),
              ),
              // Row 3: Messages & Support Chat
              _buildGroupedItem(
                icon: LucideIcons.messageSquare,
                gradientColors: isDark
                    ? const [Color(0xFF38BDF8), Color(0xFF0284C7)]
                    : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                title: 'parent.messages_and_support'.tr(),
                subtitle: 'parent.chat_admin_coach'.tr(),
                textColor: textColor,
                subColor: subColor,
                isDark: isDark,
                isCompact: isCompact,
                trailingWidget: clientUnread > 0
                    ? Container(
                        height: isDark ? null : (isCompact ? 24 : 26),
                        constraints: isDark ? null : BoxConstraints(minWidth: isCompact ? 24 : 26),
                        padding: EdgeInsets.symmetric(horizontal: isDark ? 8 : 7, vertical: isDark ? 3 : 0),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isDark
                                ? const [Color(0xFF00E5FF), Color(0xFF0284C7)]
                                : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(isDark ? 10 : 13),
                          border: isDark
                              ? null
                              : Border.all(
                                  color: Colors.white,
                                  width: 1.2,
                                ),
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? const Color(0xFF00E5FF).withValues(alpha: 0.45)
                                  : const Color(0xFF0284C7).withValues(alpha: 0.28),
                              blurRadius: 6,
                              offset: isDark ? Offset.zero : const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Center(
                          widthFactor: 1.0,
                          child: Text(
                            '$clientUnread',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      )
                    : null,
                onTap: () => showClientDialogsSheet(context),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 64, right: 16),
                child: Container(
                  height: 1,
                  decoration: isDark
                      ? BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF00E5FF).withValues(alpha: 0.16),
                              Colors.transparent,
                            ],
                          ),
                        )
                      : BoxDecoration(
                          color: const Color(0xFFBAE6FD).withValues(alpha: 0.70),
                        ),
                ),
              ),
              // Row 4: Branch Location (Locked upon registration)
              _buildGroupedItem(
                icon: LucideIcons.mapPin,
                gradientColors: isDark
                    ? const [Color(0xFF00E5FF), Color(0xFF0284C7)]
                    : const [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
                title: 'parent.branch_and_location'.tr(),
                subtitle: user?.branchId == 'vienna' ? 'parent.branch_vienna'.tr() : 'parent.branch_kyiv'.tr(),
                textColor: textColor,
                subColor: subColor,
                isDark: isDark,
                isCompact: isCompact,
                showChevron: false,
                trailingWidget: Container(
                  padding: EdgeInsets.symmetric(horizontal: isCompact ? 8.5 : 10, vertical: isCompact ? 4 : 5),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [
                              const Color(0xFF00E5FF).withValues(alpha: 0.16),
                              const Color(0xFF0284C7).withValues(alpha: 0.10),
                            ]
                          : const [
                              Color(0xFFE0F2FE),
                              Color(0xFFBAE6FD),
                            ],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF00E5FF).withValues(alpha: currentProfileVariant == ProfileStyleVariant.originalClassic ? 0.45 : 0.65)
                          : const Color(0xFF7DD3FC),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.18 : 0.10),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: 0.20),
                        ),
                        child: Icon(
                          LucideIcons.lock,
                          size: isCompact ? 9 : 10,
                          color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                        ),
                      ),
                      const SizedBox(width: 4.5),
                      Text(
                        'parent.pinned'.tr(),
                        style: TextStyle(
                          fontSize: isCompact ? 11.0 : 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                          color: _ProfileStyleConfig.statusBadgeTextColor(isDark, const Color(0xFF00E5FF)),
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        LucideIcons.info,
                        size: isCompact ? 11 : 12,
                        color: (isDark ? (currentProfileVariant == ProfileStyleVariant.originalClassic ? const Color(0xFF00E5FF) : Colors.white) : const Color(0xFF0284C7)).withValues(alpha: 0.7),
                      ),
                    ],
                  ),
                ),
                onTap: () {
                  HapticFeedback.lightImpact();
                  _showBranchInfoSheet(context, ref, isDark, user?.branchId ?? 'kyiv');
                },
              ),
            ],
          ),
        );
  }

  void _showBranchInfoSheet(BuildContext context, WidgetRef ref, bool isDark, String branchId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final currentUser = ref.watch(authControllerProvider);
          final activeBranchId = currentUser?.branchId ?? branchId;

          return ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 16,
                  bottom: math.max(MediaQuery.of(ctx).padding.bottom, 20) + 16,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      isDark ? const Color(0xFF0F1E32).withValues(alpha: 0.97) : Colors.white.withValues(alpha: 0.97),
                      isDark ? const Color(0xFF070E1A).withValues(alpha: 0.99) : const Color(0xFFF1F5F9).withValues(alpha: 0.98),
                    ],
                  ),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.6),
                    width: 1.2,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Top drag handle with close button row
                    Row(
                      children: [
                        const SizedBox(width: 34),
                        Expanded(
                          child: Center(
                            child: Container(
                              width: 44,
                              height: 4,
                              decoration: BoxDecoration(
                                color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            LucideIcons.x,
                            color: isDark ? Colors.white54 : Colors.black45,
                            size: 20,
                          ),
                          tooltip: 'admin.close'.tr(),
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            Navigator.pop(ctx);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Header Icon Badge
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: isDark
                              ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                              : const [Color(0xFFE0F2FE), Color(0xFFBAE6FD)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border.all(
                          color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.65) : const Color(0xFF0284C7).withValues(alpha: 0.35),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.28) : const Color(0xFF0284C7).withValues(alpha: 0.12),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Icon(
                          LucideIcons.mapPin,
                          size: 26,
                          color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Title
                    Text(
                      'parent.branch_and_location'.tr(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'parent.pinned_branch_desc'.tr(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white60 : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Current Branch Card (Informational only)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0E3D64).withValues(alpha: 0.5) : const Color(0xFFE0F2FE).withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.8) : const Color(0xFF38BDF8),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.2) : const Color(0xFF0284C7).withValues(alpha: 0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Text(activeBranchId == 'vienna' ? '🇦🇹' : '🇺🇦', style: const TextStyle(fontSize: 28)),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  activeBranchId == 'vienna'
                                      ? 'CitySwim ${context.locale.languageCode == 'de' ? 'Wien' : (context.locale.languageCode == 'uk' ? 'Відень' : (context.locale.languageCode == 'ru' ? 'Вена' : 'Vienna'))}'
                                      : 'CitySwim ${context.locale.languageCode == 'de' ? 'Kiew' : (context.locale.languageCode == 'uk' ? 'Київ' : (context.locale.languageCode == 'ru' ? 'Киев' : 'Kyiv'))}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  activeBranchId == 'vienna'
                                      ? 'parent.branch_vienna_details'.tr()
                                      : 'parent.branch_kyiv_details'.tr(),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? Colors.white70 : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.2) : const Color(0xFF0284C7).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.6) : const Color(0xFF0284C7).withValues(alpha: 0.4),
                                width: 1.0,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.lock,
                                  size: 12,
                                  color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'parent.pinned'.tr(),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Info Card
                    Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0D2137).withValues(alpha: 0.65) : const Color(0xFFF0F9FF),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.18) : const Color(0xFFBAE6FD),
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF00E5FF).withValues(alpha: 0.12),
                            ),
                            child: Icon(
                              LucideIcons.shieldAlert,
                              size: 16,
                              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'parent.branch_isolation_notice'.tr(),
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.4,
                                color: isDark ? Colors.white.withValues(alpha: 0.75) : const Color(0xFF334155),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Contact Admin Button
                    ElevatedButton.icon(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        Navigator.pop(ctx);
                        showClientDialogsSheet(context);
                      },
                      icon: const Icon(
                        LucideIcons.messageSquare,
                        size: 16,
                        color: Colors.white,
                      ),
                      label: Text(
                        'parent.contact_admin_btn'.tr(),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildGroupedItem({
    required IconData icon,
    required List<Color> gradientColors,
    required String title,
    required String subtitle,
    required Color textColor,
    required Color subColor,
    required bool isDark,
    Widget? trailingWidget,
    bool showChevron = true,
    bool isCompact = false,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: isCompact ? 9.0 : 12.5),
          child: Row(
            children: [
              Container(
                width: isCompact ? 33 : 36,
                height: isCompact ? 33 : 36,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: gradientColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(isCompact ? 9 : 10),
                  border: isDark
                      ? null
                      : Border.all(
                          color: Colors.white.withValues(alpha: 0.55),
                          width: 1.2,
                        ),
                  boxShadow: [
                    BoxShadow(
                      color: gradientColors.first.withValues(alpha: isDark ? 0.35 : 0.28),
                      blurRadius: isCompact ? 6 : 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(icon, color: Colors.white, size: isCompact ? 16.5 : 18),
                ),
              ),
              SizedBox(width: isCompact ? 11 : 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: isCompact ? 14.5 : 15.5,
                          color: textColor,
                          letterSpacing: -0.1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 1.5),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: isCompact ? 11.8 : 12.5,
                          color: _ProfileStyleConfig.subtitleColor(isDark, subColor),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (trailingWidget != null) ...[
                trailingWidget,
                if (showChevron) SizedBox(width: isCompact ? 4 : 6),
              ],
              if (showChevron)
                isDark
                    ? Icon(
                        LucideIcons.chevronRight,
                        size: isCompact ? 15 : 16,
                        color: currentProfileVariant == ProfileStyleVariant.originalClassic
                            ? const Color(0xFFB0D4EC).withValues(alpha: 0.7)
                            : Colors.white.withValues(alpha: 0.7),
                      )
                    : Container(
                        width: isCompact ? 24 : 26,
                        height: isCompact ? 24 : 26,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0F2FE),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFBAE6FD),
                            width: 1.0,
                          ),
                        ),
                        child: Center(
                          child: Icon(
                            LucideIcons.chevronRight,
                            size: isCompact ? 13.5 : 14.5,
                            color: const Color(0xFF0284C7),
                          ),
                        ),
                      ),
            ],
          ),
        ),
      ),
    );
  }

  // 5. Luminous Velvet Ruby Logout Button (Dark) / Ice-Pearl Glass + Coral-Ruby Accent (Light — Variant 1)
  Widget _buildLogoutFooter(BuildContext context, WidgetRef ref, bool isDark, {bool isCompact = false}) {
    final radius = isCompact ? 16.0 : 18.0;
    return Container(
      width: double.infinity,
      height: isCompact ? 46 : 52,
      decoration: isDark
          ? BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFFFF2A55),
                  Color(0xFFC00030),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.30),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF2A55).withValues(alpha: 0.42),
                  blurRadius: isCompact ? 16 : 18,
                  offset: Offset(0, isCompact ? 4 : 5),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: isCompact ? 8 : 10,
                  offset: const Offset(0, 3),
                ),
              ],
            )
          : _ProfileStyleConfig.cardDecoration(false, radius: radius),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: () {
            HapticFeedback.mediumImpact();
            _confirmLogout(context, ref, isDark);
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isDark)
                Icon(
                  LucideIcons.logOut,
                  color: Colors.white,
                  size: isCompact ? 18 : 20,
                )
              else
                Container(
                  width: isCompact ? 27 : 29,
                  height: isCompact ? 27 : 29,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFFE4E6), Color(0xFFFECDD3)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: const Color(0xFFFDA4AF),
                      width: 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFE11D48).withValues(alpha: 0.14),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Icon(
                      LucideIcons.logOut,
                      color: const Color(0xFFE11D48),
                      size: isCompact ? 14.0 : 15.0,
                    ),
                  ),
                ),
              SizedBox(width: isCompact ? 8 : 10),
              Text(
                'parent.logout_short'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFFE11D48),
                  fontSize: isCompact ? 15.0 : 16.0,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                  shadows: isDark
                      ? const [
                          Shadow(
                            color: Colors.black26,
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmLogout(BuildContext context, WidgetRef ref, bool isDark) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF0F1E32) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('parent.logout_confirm_title'.tr()),
        content: Text('parent.logout_confirm_message'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('parent.cancel'.tr()),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              final tabNotifier = ref.read(parentTabProvider.notifier);
              final router = ref.read(goRouterProvider);
              final authNotifier = ref.read(authControllerProvider.notifier);
              Navigator.pop(ctx);
              try {
                await authNotifier.logout();
              } catch (e) {
                debugPrint('Logout error: $e');
              }
              tabNotifier.setTab(0);
              router.go('/?skipSplash=true');
            },
            child: Text('parent.logout_short'.tr()),
          ),
        ],
      ),
    );
  }

  void _showAddChildDialog(BuildContext context, WidgetRef ref, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AddChildSheet(isDark: isDark),
    );
  }

  void _showEditChildDialog(BuildContext context, WidgetRef ref, Child child, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EditChildSheet(child: child, isDark: isDark),
    );
  }

  Widget _buildPushNotificationRow({
    required WidgetRef ref,
    required bool isDark,
    required Color textColor,
    required Color subColor,
    bool isCompact = false,
  }) {
    final pushEnabled = ref.watch(pushNotificationsEnabledProvider);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: isCompact ? 8.5 : 12),
      child: Row(
        children: [
          Container(
            width: isCompact ? 33 : 36,
            height: isCompact ? 33 : 36,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [Color(0xFF10B981), Color(0xFF059669)]
                    : const [Color(0xFF38BDF8), Color(0xFF0284C7)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(isCompact ? 9 : 10),
              border: isDark
                  ? null
                  : Border.all(
                      color: Colors.white.withValues(alpha: 0.55),
                      width: 1.2,
                    ),
              boxShadow: [
                BoxShadow(
                  color: (isDark ? const Color(0xFF10B981) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.30 : 0.26),
                  blurRadius: isCompact ? 6 : 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                LucideIcons.bell,
                color: Colors.white,
                size: isCompact ? 16.5 : 18,
              ),
            ),
          ),
          SizedBox(width: isCompact ? 11 : 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'parent.push_notifications'.tr(),
                    style: TextStyle(
                      color: textColor,
                      fontSize: isCompact ? 14.5 : 15.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                const SizedBox(height: 1.5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'parent.training_reminders'.tr(),
                    style: TextStyle(
                      color: _ProfileStyleConfig.subtitleColor(isDark, subColor),
                      fontSize: isCompact ? 11.8 : 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: isCompact ? 0.85 : 0.90,
            child: Switch(
              value: pushEnabled,
              onChanged: (v) {
                ref.read(pushNotificationsEnabledProvider.notifier).toggle(v);
              },
              activeThumbColor: Colors.white,
              activeTrackColor: isDark ? const Color(0xFF0284C7) : const Color(0xFF0EA5E9),
              inactiveThumbColor: isDark ? const Color(0xFF94A3B8) : Colors.white,
              inactiveTrackColor: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
              trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
            ),
          ),
        ],
      ),
    );
  }
}

