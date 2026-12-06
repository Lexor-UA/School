import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/class_activity.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';

class CoachChangesBanner extends ConsumerStatefulWidget {
  const CoachChangesBanner({super.key});

  @override
  ConsumerState<CoachChangesBanner> createState() => _CoachChangesBannerState();
}

class _CoachChangesBannerState extends ConsumerState<CoachChangesBanner> {
  bool _isExpanded = false;

  String _formatTimeAgo(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inMinutes < 1) {
      return 'coach.just_now'.tr();
    } else if (diff.inMinutes < 60) {
      return 'coach.minutes_ago_fmt'.tr(args: ['${diff.inMinutes}']);
    } else if (diff.inHours < 24 && dt.day == now.day) {
      return 'coach.today_at_fmt'.tr(args: [DateFormat("HH:mm").format(dt)]);
    } else if (diff.inDays < 2) {
      return 'coach.yesterday_at_fmt'.tr(args: [DateFormat("HH:mm").format(dt)]);
    } else {
      return DateFormat('d MMM, HH:mm', context.locale.languageCode).format(dt);
    }
  }

  void _showAllActivitiesModal(BuildContext context, List<ClassActivity> activities, AppThemeConfig themeConfig) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: themeConfig.isDark
                ? const Color(0xFF111827)
                : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            border: Border.all(
              color: themeConfig.isDark
                  ? const Color(0xFF334155)
                  : const Color(0xFFE2E8F0),
              width: 1.2,
            ),
          ),
          child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                  child: Column(
                    children: [
                      Center(
                        child: Container(
                          width: 44,
                          height: 4,
                          decoration: BoxDecoration(
                            color: themeConfig.isDark ? Colors.white24 : const Color(0xFF94A3B8),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7.5),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.55),
                                    width: 1.1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFFF59E0B).withValues(alpha: themeConfig.isDark ? 0.35 : 0.28),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  LucideIcons.bellRing,
                                  color: Colors.white,
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'coach.changes_history_upper'.tr(),
                                style: TextStyle(
                                  color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ],
                          ),
                          IconButton(
                            icon: Icon(
                              LucideIcons.x,
                              color: themeConfig.isDark ? Colors.white70 : themeConfig.textMuted,
                              size: 20,
                            ),
                            onPressed: () => Navigator.pop(ctx),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Expanded(
                        child: activities.isEmpty
                            ? Center(
                                child: Text(
                                  'coach.no_recent_changes'.tr(),
                                  style: TextStyle(color: themeConfig.textMuted),
                                ),
                              )
                            : ListView.separated(
                                physics: const BouncingScrollPhysics(),
                                itemCount: activities.length,
                                separatorBuilder: (context, index) => const SizedBox(height: 10),
                                itemBuilder: (context, index) => _buildActivityItem(activities[index], themeConfig),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider);
    final themeConfig = ref.watch(appThemeControllerProvider);
    final activitiesAsync = ref.watch(classActivitiesStreamProvider);

    return activitiesAsync.when(
      data: (allActivities) {
        // Filter by coach
        final activities = allActivities.where((act) {
          if (user?.id == 'mock_coach') return true;
          final matchesId = act.coachId == user?.id;
          final matchesName = user != null &&
              user.name.isNotEmpty &&
              act.coachName.toLowerCase().contains(user.name.toLowerCase());
          return matchesId || matchesName || act.coachId.isEmpty;
        }).toList();

        final now = DateTime.now();
        final todayStart = DateTime(now.year, now.month, now.day);
        final todayCount = activities.where((a) => a.timestamp.isAfter(todayStart)).length;

        if (activities.isEmpty) {
          return const SizedBox.shrink();
        }

        final topActivities = _isExpanded ? activities.take(5).toList() : activities.take(2).toList();

        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: themeConfig.isDark
                  ? [
                      const Color(0xFF1E2638),
                      const Color(0xFF111827),
                    ]
                  : [
                      Colors.white,
                      const Color(0xFFF8FAFC),
                    ],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: themeConfig.isDark
                  ? const Color(0xFF334155).withValues(alpha: 0.70)
                  : const Color(0xFFE2E8F0),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: themeConfig.isDark
                    ? Colors.black.withValues(alpha: 0.40)
                    : const Color(0xFF003B73).withValues(alpha: 0.08),
                blurRadius: 20,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header row
                    GestureDetector(
                      onTap: () => setState(() => _isExpanded = !_isExpanded),
                      behavior: HitTestBehavior.opaque,
                      child: Row(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7.5),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.55),
                                    width: 1.1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFFF59E0B).withValues(alpha: themeConfig.isDark ? 0.35 : 0.30),
                                      blurRadius: 10,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Icon(LucideIcons.bellRing, color: Colors.white, size: 16),
                              ),
                              if (todayCount > 0)
                                Positioned(
                                  top: -2,
                                  right: -2,
                                  child: Container(
                                    width: 9,
                                    height: 9,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEF4444),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white, width: 1.5),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFFEF4444).withValues(alpha: 0.60),
                                          blurRadius: 4,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'coach.recent_class_changes_upper'.tr(),
                                  style: TextStyle(
                                    color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  'coach.changes_banner_sub'.tr(),
                                  style: TextStyle(
                                    color: themeConfig.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (todayCount > 0) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                              ),
                              child: Text(
                                'coach.plus_today_count_fmt'.tr(args: ['$todayCount']),
                                style: TextStyle(
                                  color: themeConfig.isDark ? const Color(0xFF10B981) : const Color(0xFF047857),
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: themeConfig.isDark
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                                  : const Color(0xFF0284C7).withValues(alpha: 0.10),
                              border: Border.all(
                                color: themeConfig.isDark
                                    ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                                    : const Color(0xFF0284C7).withValues(alpha: 0.25),
                              ),
                            ),
                            child: Center(
                              child: AnimatedRotation(
                                turns: _isExpanded ? 0.5 : 0.0,
                                duration: const Duration(milliseconds: 250),
                                child: Icon(
                                  LucideIcons.chevronDown,
                                  color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                  size: 16,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Activities list
                    ...topActivities.map((act) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _buildActivityItem(act, themeConfig),
                        )),

                    // Bottom actions
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => setState(() => _isExpanded = !_isExpanded),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                              decoration: BoxDecoration(
                                color: themeConfig.isDark
                                    ? const Color(0xFF0F172A)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: themeConfig.isDark
                                      ? const Color(0xFF334155)
                                      : const Color(0xFFE2E8F0),
                                  width: 1.0,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF0284C7).withValues(alpha: themeConfig.isDark ? 0.0 : 0.05),
                                    blurRadius: 6,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _isExpanded ? 'coach.collapse'.tr() : 'coach.show_more_count'.tr(args: ['${activities.length}']),
                                    style: TextStyle(
                                      color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    _isExpanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                                    size: 13,
                                    color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _showAllActivitiesModal(context, activities, themeConfig),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                              decoration: BoxDecoration(
                                color: themeConfig.isDark
                                    ? const Color(0xFF38BDF8).withValues(alpha: 0.10)
                                    : const Color(0xFFE0F2FE).withValues(alpha: 0.75),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: themeConfig.isDark
                                      ? const Color(0xFF38BDF8).withValues(alpha: 0.32)
                                      : const Color(0xFF0284C7).withValues(alpha: 0.35),
                                  width: 1.0,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF0284C7).withValues(alpha: themeConfig.isDark ? 0.0 : 0.05),
                                    blurRadius: 6,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'coach.full_history'.tr(),
                                    style: TextStyle(
                                      color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    LucideIcons.arrowRight,
                                    size: 12,
                                    color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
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
              ).animate().fadeIn(duration: 350.ms);
      },
      loading: () => const SizedBox.shrink(),
      error: (e, st) => const SizedBox.shrink(),
    );
  }

  Widget _buildActivityItem(ClassActivity act, AppThemeConfig themeConfig) {
    Color iconColor;
    Color badgeTextColor;
    Color badgeBgColor;
    IconData iconData;
    String badgeText;

    switch (act.type) {
      case ClassActivityType.booking:
        iconColor = const Color(0xFF10B981);
        badgeTextColor = themeConfig.isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
        badgeBgColor = const Color(0xFF10B981).withValues(alpha: themeConfig.isDark ? 0.22 : 0.15);
        iconData = LucideIcons.userPlus;
        badgeText = 'coach.act_badge_booking'.tr();
        break;
      case ClassActivityType.cancellation:
        iconColor = const Color(0xFFF43F5E);
        badgeTextColor = themeConfig.isDark ? const Color(0xFFFDA4AF) : const Color(0xFFBE123C);
        badgeBgColor = const Color(0xFFF43F5E).withValues(alpha: themeConfig.isDark ? 0.22 : 0.15);
        iconData = LucideIcons.userMinus;
        badgeText = 'coach.act_badge_cancellation'.tr();
        break;
      case ClassActivityType.rescheduled:
        iconColor = const Color(0xFFF59E0B);
        badgeTextColor = themeConfig.isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309);
        badgeBgColor = const Color(0xFFF59E0B).withValues(alpha: themeConfig.isDark ? 0.22 : 0.15);
        iconData = LucideIcons.calendarClock;
        badgeText = 'coach.act_badge_schedule'.tr();
        break;
      case ClassActivityType.classCancelled:
        iconColor = const Color(0xFFF43F5E);
        badgeTextColor = themeConfig.isDark ? const Color(0xFFFDA4AF) : const Color(0xFFBE123C);
        badgeBgColor = const Color(0xFFF43F5E).withValues(alpha: themeConfig.isDark ? 0.22 : 0.15);
        iconData = LucideIcons.alertTriangle;
        badgeText = 'coach.act_badge_class_cancelled'.tr();
        break;
      default:
        iconColor = themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
        badgeTextColor = themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
        badgeBgColor = (themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
            .withValues(alpha: themeConfig.isDark ? 0.22 : 0.12);
        iconData = LucideIcons.info;
        badgeText = 'coach.act_badge_change'.tr();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: themeConfig.isDark
            ? const Color(0xFF161F30)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: themeConfig.isDark
              ? const Color(0xFF334155).withValues(alpha: 0.80)
              : const Color(0xFFE2E8F0),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: themeConfig.isDark
                ? Colors.black.withValues(alpha: 0.35)
                : const Color(0xFF0284C7).withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: themeConfig.isDark ? 0.18 : 0.14),
              shape: BoxShape.circle,
              border: Border.all(color: iconColor.withValues(alpha: 0.40)),
              boxShadow: [
                BoxShadow(
                  color: iconColor.withValues(alpha: themeConfig.isDark ? 0.28 : 0.16),
                  blurRadius: 10,
                ),
              ],
            ),
            child: Icon(iconData, color: badgeTextColor, size: 14),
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
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: badgeBgColor,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: iconColor.withValues(alpha: 0.45)),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            badgeText,
                            maxLines: 1,
                            style: TextStyle(
                              color: badgeTextColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatTimeAgo(act.timestamp),
                      style: TextStyle(
                        color: themeConfig.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  act.localizedMessage,
                  style: TextStyle(
                    color: themeConfig.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
                if (act.parentPhone != null && act.parentPhone!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(LucideIcons.phone, size: 11, color: themeConfig.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        DisplayFormatters.formatPhoneDisplay(act.parentPhone),
                        style: TextStyle(color: themeConfig.textMuted, fontSize: 11),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
