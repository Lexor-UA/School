import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/router/app_router.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/parent_notifications_controller.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_main.dart';
import 'package:swimming_school_app/features/parent/presentation/widgets/parent_family_access_section.dart';
import 'package:swimming_school_app/features/parent/presentation/widgets/parent_notifications_sheet.dart';
import 'package:swimming_school_app/features/parent/presentation/widgets/parent_settings_sheets.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/shared/widgets/avatar_picker.dart';
import 'package:swimming_school_app/shared/widgets/legal_documents_sheet.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';

export 'package:swimming_school_app/features/parent/presentation/widgets/parent_family_access_section.dart'
    show ProfileStyleVariant, currentProfileVariant, ProfileStyleConfig;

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
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'parent.my_profile'.tr(),
            style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 21),
          ),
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
                        ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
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
                  icon: Icon(
                    LucideIcons.bell,
                    color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                    size: 18,
                  ),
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
                  )
                      .animate(onPlay: (c) => c.repeat(reverse: true))
                      .scale(
                        begin: const Offset(1, 1),
                        end: const Offset(1.15, 1.15),
                        duration: 1.seconds,
                      ),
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
          final bool isCompact = constraints.maxHeight < 800;
          const double navBarDockHeight = 56.0;
          const double navBarBottomMargin = 12.0;
          const double desiredClearanceAboveBar = 40.0;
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
                      ParentFamilyAccessSection(
                        children: childrenList,
                        isDark: isDark,
                        textColor: textColor,
                        subColor: textSubColor,
                        accentColor: accentColor,
                        isCompact: isCompact,
                      ),
                      SizedBox(height: isCompact ? 9 : 13),

                      // 3. VisionOS Grouped Settings Card
                      ParentGroupedSettingsCard(
                        user: user,
                        isDark: isDark,
                        textColor: textColor,
                        subColor: textSubColor,
                        isCompact: isCompact,
                      ),
                    ],
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: isCompact ? 10 : 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildLogoutFooter(
                          context,
                          ref,
                          isDark,
                          isCompact: isCompact,
                        ),
                        const SizedBox(height: 10),
                        _buildAccountDeletionAndLegalFooter(
                          context,
                          ref,
                          isDark,
                          textSubColor,
                        ),
                      ],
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
        ? DisplayFormatters.formatPhoneDisplay(user.phone!)
        : (fbUser?.email != null && fbUser!.email!.isNotEmpty)
            ? fbUser.email!
            : (user?.loginId != null && user!.loginId!.isNotEmpty)
                ? user.loginId!
                : null;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 16 : 18, vertical: isCompact ? 12 : 16),
      decoration: ProfileStyleConfig.cardDecoration(isDark, radius: 22),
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
                        ? [accentColor, Colors.blueAccent, const Color(0xFF38BDF8)]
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
                                  color: ProfileStyleConfig.subtitleColor(isDark, subColor),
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
                                      color: ProfileStyleConfig.subtitleColor(isDark, subColor),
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
                    decoration: ProfileStyleConfig.statusBadgeDecoration(isDark, accentColor),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.shieldCheck,
                          size: isCompact ? 12.5 : 13.5,
                          color: ProfileStyleConfig.statusBadgeTextColor(isDark, accentColor),
                        ),
                        const SizedBox(width: 4.5),
                        Text(
                          hasChildren ? 'parent.parent_account'.tr() : 'parent.client_account'.tr(),
                          style: TextStyle(
                            color: ProfileStyleConfig.statusBadgeTextColor(isDark, accentColor),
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
            Container(
              margin: EdgeInsets.symmetric(vertical: isCompact ? 1 : 2),
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    const Color(0xFF38BDF8).withValues(alpha: 0.20),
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
                        const Color(0xFF38BDF8).withValues(alpha: 0.25),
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
                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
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
                            Icon(
                              LucideIcons.droplets,
                              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFFE0F2FE),
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'parent.stable_water_temp'.tr(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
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
                            color: ProfileStyleConfig.statsUnitColor(isDark, color),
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
                  color: ProfileStyleConfig.subtitleColor(isDark, subColor),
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

  // Luminous Velvet Ruby Logout Button (Dark) / Ice-Pearl Glass + Coral-Ruby Accent (Light)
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
          : ProfileStyleConfig.cardDecoration(false, radius: radius),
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

  Widget _buildAccountDeletionAndLegalFooter(
    BuildContext context,
    WidgetRef ref,
    bool isDark,
    Color subColor,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton.icon(
          onPressed: () {
            HapticFeedback.lightImpact();
            _confirmDeleteAccount(context, ref, isDark);
          },
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            minimumSize: const Size(0, 34),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: Icon(
            LucideIcons.trash2,
            size: 14,
            color: isDark
                ? const Color(0xFFFB7185).withValues(alpha: 0.85)
                : const Color(0xFFE11D48).withValues(alpha: 0.85),
          ),
          label: Text(
            'parent.delete_account_btn'.tr(),
            style: TextStyle(
              color: isDark
                  ? const Color(0xFFFB7185).withValues(alpha: 0.90)
                  : const Color(0xFFE11D48).withValues(alpha: 0.90),
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 2),
        LegalLinksFooter(
          textColor: subColor.withValues(alpha: 0.85),
          dotColor: subColor.withValues(alpha: 0.60),
          fontSize: 11.5,
          showUnderline: true,
        ),
      ],
    );
  }

  void _confirmDeleteAccount(
    BuildContext context,
    WidgetRef ref,
    bool isDark,
  ) {
    bool isDeleting = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          backgroundColor: isDark ? const Color(0xFF0F1E32) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: isDark
                  ? const Color(0xFFF43F5E).withValues(alpha: 0.35)
                  : const Color(0xFFFECDD3),
            ),
          ),
          title: Row(
            children: [
              const Icon(
                LucideIcons.triangleAlert,
                color: Color(0xFFE11D48),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'parent.delete_account_title'.tr(),
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'parent.delete_account_message'.tr(),
            style: TextStyle(
              color: isDark ? Colors.white70 : const Color(0xFF475569),
              fontSize: 13.5,
              height: 1.4,
            ),
          ),
          actions: [
            TextButton(
              onPressed: isDeleting ? null : () => Navigator.pop(dialogCtx),
              child: Text(
                'parent.cancel'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE11D48),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: isDeleting
                  ? null
                  : () async {
                      setDialogState(() => isDeleting = true);
                      final tabNotifier = ref.read(parentTabProvider.notifier);
                      final router = ref.read(goRouterProvider);
                      final authNotifier =
                          ref.read(authControllerProvider.notifier);
                      final messenger = ScaffoldMessenger.of(context);
                      final langCode = context.locale.languageCode;
                      try {
                        await authNotifier.deleteOwnAccount();
                        if (dialogCtx.mounted) {
                          Navigator.pop(dialogCtx);
                        }
                        tabNotifier.setTab(0);
                        router.go('/?skipSplash=true');
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text('parent.delete_account_success'.tr()),
                            backgroundColor: const Color(0xFF10B981),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      } catch (e) {
                        if (dialogCtx.mounted) {
                          setDialogState(() => isDeleting = false);
                        }
                        final cleanErr = AuthErrorLocalizer.localize(
                          e,
                          languageCode: langCode,
                        );
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              'parent.delete_account_error'.tr(
                                namedArgs: {'error': cleanErr},
                              ),
                            ),
                            backgroundColor: Colors.redAccent,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
              child: isDeleting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text('parent.delete_account_confirm_btn'.tr()),
            ),
          ],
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
}
