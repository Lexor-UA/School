import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';
import 'package:swimming_school_app/shared/widgets/avatar_picker.dart';
import 'package:swimming_school_app/features/coach/presentation/qr_scanner_screen.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';
import '../coach_journal_screen.dart';
import '../coach_changes_banner.dart';
import '../coach_class_attendees_sheet.dart';
import '../coach_dashboard.dart';

String _coachTr(String key, String fallback, {List<String>? args}) => coachTr(key, fallback, args: args);
void _confirmCoachLogout(BuildContext context, WidgetRef ref) => confirmCoachLogout(context, ref);

class CoachScheduleTab extends ConsumerStatefulWidget {
  const CoachScheduleTab({super.key});

  @override
  ConsumerState<CoachScheduleTab> createState() => _CoachScheduleTabState();
}

class _CoachScheduleTabState extends ConsumerState<CoachScheduleTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ensureDefaultClassesForCoachInFirestore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider);
    final scheduleAsync = ref.watch(scheduleControllerProvider);
    final themeConfig = ref.watch(appThemeControllerProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // Top Bar Header
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Coach Identity & Live Beacon
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: themeConfig.isDark
                                ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                  .withValues(alpha: themeConfig.isDark ? 0.28 : 0.22),
                              blurRadius: 16,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: const AvatarPicker(
                          heroTag: 'hero_avatar_Тренерам_schedule',
                          radius: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'coach.greeting'.tr(
                                  args: [
                                    AuthErrorLocalizer.localizeStaffOrRoleName(
                                      user?.name,
                                      role: 'coach',
                                      languageCode: context.locale.languageCode,
                                    ),
                                  ],
                                ),
                                style: TextStyle(
                                  color: themeConfig.textPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                  decoration: BoxDecoration(
                                    color: themeConfig.isDark
                                        ? const Color(0xFF10B981).withValues(alpha: 0.16)
                                        : const Color(0xFFD1FAE5).withValues(alpha: 0.80),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: const Color(0xFF10B981).withValues(alpha: themeConfig.isDark ? 0.45 : 0.60),
                                      width: 1.0,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF10B981).withValues(alpha: themeConfig.isDark ? 0.20 : 0.10),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF10B981),
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: Color(0xFF10B981),
                                              blurRadius: 6,
                                              spreadRadius: 1.2,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 5.5),
                                      Text(
                                        'coach.on_shift'.tr(),
                                        style: TextStyle(
                                          color: themeConfig.isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Theme Switcher Button
                      const ThemeHeaderButton(size: 42),
                      const SizedBox(width: 8),
                      // Quick QR Scanner Action Button (VisionOS cyan cyber-lens)
                      Tooltip(
                        message: _coachTr('coach.scan_qr_pass', 'coach.scan_qr_pass'.tr()),
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const QrScannerScreen()),
                            );
                          },
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: themeConfig.isDark
                                  ? const LinearGradient(
                                      colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    )
                                  : LinearGradient(
                                      colors: [
                                        Colors.white.withValues(alpha: 0.95),
                                        const Color(0xFFE0F2FE).withValues(alpha: 0.85),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: themeConfig.isDark ? 0.45 : 0.70),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: (themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: themeConfig.isDark ? 0.30 : 0.18),
                                  blurRadius: 14,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Icon(
                                Icons.qr_code_scanner_rounded,
                                color: themeConfig.isDark ? Colors.white : const Color(0xFF0284C7),
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Quick Logout button (Luxury frosted ruby crystal orb)
                      Tooltip(
                        message: 'common.logout'.tr(),
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            _confirmCoachLogout(context, ref);
                          },
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: themeConfig.isDark
                                  ? LinearGradient(
                                      colors: [
                                        const Color(0xFFE11D48).withValues(alpha: 0.75),
                                        const Color(0xFF881337).withValues(alpha: 0.90),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    )
                                  : LinearGradient(
                                      colors: [
                                        Colors.white.withValues(alpha: 0.95),
                                        const Color(0xFFFFF1F2).withValues(alpha: 0.85),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                              border: Border.all(
                                color: const Color(0xFFFDA4AF).withValues(alpha: themeConfig.isDark ? 0.60 : 0.45),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFE11D48).withValues(alpha: themeConfig.isDark ? 0.40 : 0.15),
                                  blurRadius: 14,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Icon(
                                LucideIcons.logOut,
                                color: themeConfig.isDark ? Colors.white : const Color(0xFFE11D48),
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ).animate().fadeIn(duration: 400.ms).slideY(begin: -0.1, end: 0),

                  const SizedBox(height: 12),

                  // Shift telemetry card
                  RepaintBoundary(
                    child: _buildShiftTelemetryCard(themeConfig),
                  ),

                  const SizedBox(height: 12),

                  // Section title & Today Date Badge (Розклад на сьогодні)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: themeConfig.isDark ? const Color(0xFF38BDF8) : themeConfig.accentPrimary,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: (themeConfig.isDark ? const Color(0xFF38BDF8) : themeConfig.accentPrimary).withValues(alpha: 0.5),
                                    blurRadius: 8,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'coach.schedule_today'.tr(),
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: themeConfig.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'coach.open_month_year_calendar_tooltip'.tr(),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              ref.read(coachTabProvider.notifier).setTab(1);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
                              decoration: BoxDecoration(
                                color: themeConfig.isDark
                                    ? const Color(0xFF0B2138).withValues(alpha: 0.85)
                                    : Colors.white.withValues(alpha: 0.90),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: themeConfig.isDark
                                      ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                                      : const Color(0xFFBAE6FD),
                                  width: 1.1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: (themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                        .withValues(alpha: themeConfig.isDark ? 0.15 : 0.08),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.calendar,
                                    size: 13,
                                    color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    DateFormat('d MMMM', context.locale.languageCode).format(DateTime.now()),
                                    style: TextStyle(
                                      color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    LucideIcons.chevronRight,
                                    size: 13,
                                    color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                  ),
                                ],
                              ),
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

          // 1. Schedule list content (Розклад першим - миттєво без спінера завантаження)
          Builder(
            builder: (context) {
              final allClasses = scheduleAsync.value ??
                  ScheduleController.cachedClasses ??
                  ScheduleController.getImmediateSeedClasses(user?.branchId ?? 'kyiv');

              final now = DateTime.now();
              final today = DateTime(now.year, now.month, now.day);

              final coachBranch = user?.branchId ?? 'kyiv';
              final coachBranches = user?.branchIds ?? [coachBranch];

              // Filter strictly by TODAY and coach's branch
              final dateFiltered = allClasses.where((c) {
                if (user != null && c.branchId != coachBranch && !coachBranches.contains(c.branchId)) {
                  return false;
                }
                final classDate = DateTime(c.branchStartTime.year, c.branchStartTime.month, c.branchStartTime.day);
                return classDate.isAtSameMomentAs(today);
              }).toList();

              // Filter strictly by this coach (NO fallback to other coaches)
              final coachClasses = dateFiltered.where((c) => isClassForCoach(c, user)).toList()
                ..sort((a, b) => a.branchStartTime.compareTo(b.branchStartTime));
              final displayClasses = coachClasses;

              if (displayClasses.isEmpty) {
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                    child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: themeConfig.isDark
                                  ? [
                                      const Color(0xFF0C2238).withValues(alpha: 0.90),
                                      const Color(0xFF061424).withValues(alpha: 0.95),
                                    ]
                                  : [
                                      Colors.white.withValues(alpha: 0.95),
                                      const Color(0xFFF0F9FF).withValues(alpha: 0.90),
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: themeConfig.isDark
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                                  : const Color(0xFF0284C7).withValues(alpha: 0.22),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: themeConfig.isDark
                                    ? const Color(0xFF38BDF8).withValues(alpha: 0.10)
                                    : const Color(0xFF003B73).withValues(alpha: 0.08),
                                blurRadius: 26,
                                offset: const Offset(0, 8),
                              ),
                              if (themeConfig.isDark)
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  blurRadius: 20,
                                  offset: const Offset(0, 4),
                                ),
                            ],
                          ),
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 80,
                                  height: 80,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: themeConfig.isDark
                                        ? const Color(0xFF38BDF8).withValues(alpha: 0.10)
                                        : const Color(0xFF0284C7).withValues(alpha: 0.06),
                                    border: Border.all(
                                      color: themeConfig.isDark
                                          ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                                          : const Color(0xFF0284C7).withValues(alpha: 0.20),
                                      width: 1.2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: (themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: themeConfig.isDark ? 0.32 : 0.12),
                                        blurRadius: 24,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                  child: Center(
                                    child: Container(
                                      width: 60,
                                      height: 60,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: RadialGradient(
                                          colors: themeConfig.isDark
                                              ? [
                                                  const Color(0xFF38BDF8).withValues(alpha: 0.40),
                                                  const Color(0xFF082B4A).withValues(alpha: 0.95),
                                                ]
                                              : [
                                                  const Color(0xFFBAE6FD).withValues(alpha: 0.70),
                                                  const Color(0xFFE0F2FE).withValues(alpha: 0.35),
                                                ],
                                        ),
                                        border: Border.all(
                                          color: themeConfig.isDark
                                              ? const Color(0xFF38BDF8).withValues(alpha: 0.70)
                                              : const Color(0xFF38BDF8).withValues(alpha: 0.50),
                                          width: 1.4,
                                        ),
                                        boxShadow: themeConfig.isDark
                                            ? [
                                                BoxShadow(
                                                  color: const Color(0xFF38BDF8).withValues(alpha: 0.40),
                                                  blurRadius: 16,
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: Center(
                                        child: Icon(
                                          LucideIcons.calendarCheck2,
                                          color: themeConfig.isDark ? Colors.white : const Color(0xFF0284C7),
                                          size: 28,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  'coach.no_classes_today_title'.tr(),
                                  style: TextStyle(
                                    color: themeConfig.textPrimary,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'coach.no_classes_today_desc'.tr(),
                                  style: TextStyle(
                                    color: themeConfig.textSecondary,
                                    fontSize: 13,
                                    height: 1.45,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 18),
                                Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      ref.read(coachTabProvider.notifier).setTab(1);
                                    },
                                    borderRadius: BorderRadius.circular(18),
                                    child: Ink(
                                      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12.5),
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: themeConfig.isDark
                                              ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                              : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.45),
                                          width: 1.1,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: (themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                                .withValues(alpha: themeConfig.isDark ? 0.48 : 0.24),
                                            blurRadius: 18,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(LucideIcons.calendarDays, color: Colors.white, size: 16),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                'coach.open_calendar'.tr(),
                                                maxLines: 1,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 13.5,
                                                  letterSpacing: 0.3,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                );
              }

              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      return _buildClassCard(displayClasses[index], index, themeConfig);
                    },
                    childCount: displayClasses.length,
                  ),
                ),
              );
            },
          ),

          // 2. Потім зміни. Потім журнал відвідування.
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.paddingOf(context).bottom + 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Changes & Activity Feed Banner ("Потім зміни")
                  const RepaintBoundary(child: CoachChangesBanner()),

                  const SizedBox(height: 10),

                  // Quick Attendance Journal Action Button ("Потім журнал відвідування")
                  Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: themeConfig.isDark
                                ? [
                                    const Color(0xFF0C2238).withValues(alpha: 0.90),
                                    const Color(0xFF061424).withValues(alpha: 0.95),
                                  ]
                                : [
                                    Colors.white.withValues(alpha: 0.95),
                                    const Color(0xFFF0F9FF).withValues(alpha: 0.90),
                                  ],
                          ),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: themeConfig.isDark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                                : const Color(0xFF0284C7).withValues(alpha: 0.22),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: themeConfig.isDark
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.10)
                                  : const Color(0xFF003B73).withValues(alpha: 0.08),
                              blurRadius: 22,
                              offset: const Offset(0, 6),
                            ),
                            if (themeConfig.isDark)
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.40),
                                blurRadius: 18,
                                offset: const Offset(0, 4),
                              ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const CoachJournalScreen()),
                              );
                            },
                            borderRadius: BorderRadius.circular(22),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: themeConfig.isDark
                                            ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                            : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.55),
                                        width: 1.2,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: (themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                              .withValues(alpha: themeConfig.isDark ? 0.48 : 0.24),
                                          blurRadius: 16,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: const Center(
                                      child: Icon(LucideIcons.clipboardCheck, color: Colors.white, size: 20),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'coach.quick_attendance'.tr(),
                                          style: TextStyle(
                                            color: themeConfig.textPrimary,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15.5,
                                            letterSpacing: 0.2,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          'coach.quick_attendance_sub'.tr(),
                                          style: TextStyle(
                                            color: themeConfig.textSecondary,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: themeConfig.isDark
                                          ? const Color(0xFF38BDF8).withValues(alpha: 0.16)
                                          : const Color(0xFFE0F2FE).withValues(alpha: 0.85),
                                      border: Border.all(
                                        color: themeConfig.isDark
                                            ? const Color(0xFF38BDF8).withValues(alpha: 0.50)
                                            : const Color(0xFF38BDF8).withValues(alpha: 0.50),
                                        width: 1.2,
                                      ),
                                      boxShadow: themeConfig.isDark
                                          ? [
                                              BoxShadow(
                                                color: const Color(0xFF38BDF8).withValues(alpha: 0.30),
                                                blurRadius: 12,
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Center(
                                      child: Icon(
                                        LucideIcons.chevronRight,
                                        color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                        size: 16,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
  }

  Widget _buildShiftTelemetryCard(AppThemeConfig themeConfig) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: themeConfig.isDark
                  ? [
                      const Color(0xFF0C2238).withValues(alpha: 0.90),
                      const Color(0xFF061424).withValues(alpha: 0.95),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.95),
                      const Color(0xFFF0F9FF).withValues(alpha: 0.90),
                    ],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: themeConfig.isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                  : const Color(0xFF0284C7).withValues(alpha: 0.22),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: themeConfig.isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                    : const Color(0xFF0284C7).withValues(alpha: 0.08),
                blurRadius: 26,
                offset: const Offset(0, 8),
              ),
              if (themeConfig.isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.40),
                  blurRadius: 20,
                  offset: const Offset(0, 4),
                ),
            ],
          ),
          child: Row(
            children: [
              _buildTelemetryMetric(
                icon: LucideIcons.waves,
                iconColor: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                gradientColors: themeConfig.isDark
                    ? [const Color(0xFF38BDF8).withValues(alpha: 0.35), const Color(0xFF0284C7).withValues(alpha: 0.20)]
                    : const [Color(0xFF06B6D4), Color(0xFF0284C7)],
                label: 'coach.telemetry_water_temp'.tr(),
                value: '+28°C',
                themeConfig: themeConfig,
              ),
              Container(
                width: 1.2,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      themeConfig.isDark
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                          : const Color(0xFF0284C7).withValues(alpha: 0.25),
                      Colors.transparent,
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
              _buildTelemetryMetric(
                icon: LucideIcons.clock3,
                iconColor: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF2563EB),
                gradientColors: themeConfig.isDark
                    ? [const Color(0xFF38BDF8).withValues(alpha: 0.35), const Color(0xFF0284C7).withValues(alpha: 0.20)]
                    : const [Color(0xFF38BDF8), Color(0xFF2563EB)],
                label: 'coach.telemetry_duty'.tr(),
                value: '08:00 – 20:00',
                themeConfig: themeConfig,
              ),
              Container(
                width: 1.2,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      themeConfig.isDark
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                          : const Color(0xFF0284C7).withValues(alpha: 0.25),
                      Colors.transparent,
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
              _buildTelemetryMetric(
                icon: LucideIcons.shieldCheck,
                iconColor: themeConfig.isDark ? const Color(0xFF10B981) : const Color(0xFF059669),
                gradientColors: themeConfig.isDark
                    ? [const Color(0xFF10B981).withValues(alpha: 0.35), const Color(0xFF047857).withValues(alpha: 0.20)]
                    : const [Color(0xFF10B981), Color(0xFF059669)],
                label: 'coach.telemetry_shift_status'.tr(),
                value: 'coach.status_active'.tr(),
                valueColor: themeConfig.isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                isLiveBeacon: true,
                themeConfig: themeConfig,
              ),
            ],
          ),
        );
  }

  Widget _buildTelemetryMetric({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required AppThemeConfig themeConfig,
    List<Color>? gradientColors,
    Color? valueColor,
    bool isLiveBeacon = false,
  }) {
    final colors = gradientColors ??
        (themeConfig.isDark
            ? [
                iconColor.withValues(alpha: 0.35),
                iconColor.withValues(alpha: 0.15),
              ]
            : [
                iconColor,
                iconColor.withValues(alpha: 0.85),
              ]);

    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: colors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(
                color: themeConfig.isDark
                    ? iconColor.withValues(alpha: 0.60)
                    : Colors.white.withValues(alpha: 0.85),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: (themeConfig.isDark ? iconColor : colors.last)
                      .withValues(alpha: themeConfig.isDark ? 0.38 : 0.25),
                  blurRadius: themeConfig.isDark ? 14 : 10,
                  offset: themeConfig.isDark ? Offset.zero : const Offset(0, 3),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                icon,
                color: Colors.white,
                size: 17,
                shadows: themeConfig.isDark
                    ? [
                        Shadow(
                          color: iconColor,
                          blurRadius: 10,
                        ),
                      ]
                    : [
                        Shadow(
                          color: Colors.black.withValues(alpha: 0.20),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isLiveBeacon) ...[
                  Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.only(right: 5),
                    decoration: BoxDecoration(
                      color: valueColor ?? const Color(0xFF10B981),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: (valueColor ?? const Color(0xFF10B981)).withValues(alpha: 0.8),
                          blurRadius: 8,
                          spreadRadius: 1.5,
                        ),
                      ],
                    ),
                  ),
                ],
                Text(
                  value,
                  style: TextStyle(
                    color: valueColor ?? themeConfig.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                color: themeConfig.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.2,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildClassCard(GroupClass gClass, int index, AppThemeConfig themeConfig) {
    final startTimeStr = '${gClass.branchStartTime.hour.toString().padLeft(2, '0')}:${gClass.branchStartTime.minute.toString().padLeft(2, '0')}';
    final endTimeStr = '${gClass.branchEndTime.hour.toString().padLeft(2, '0')}:${gClass.branchEndTime.minute.toString().padLeft(2, '0')}';
    final enrolledCount = gClass.enrolledChildIds.length;
    final attendedCount = gClass.attendedChildIds.length;
    final maxCap = gClass.maxCapacity > 0 ? gClass.maxCapacity : 8;
    final freeSlots = (maxCap - enrolledCount).clamp(0, maxCap);
    final fillFraction = (enrolledCount / maxCap).clamp(0.0, 1.0);

    return RepaintBoundary(
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: themeConfig.isDark
                  ? [
                      const Color(0xFF0C2238).withValues(alpha: 0.90),
                      const Color(0xFF061424).withValues(alpha: 0.95),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.95),
                      const Color(0xFFF8FAFC).withValues(alpha: 0.90),
                    ],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: themeConfig.isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.32)
                  : const Color(0xFF0284C7).withValues(alpha: 0.22),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: themeConfig.isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: 0.10)
                    : const Color(0xFF003B73).withValues(alpha: 0.08),
                blurRadius: 26,
                offset: const Offset(0, 8),
              ),
              if (themeConfig.isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 22,
                  offset: const Offset(0, 4),
                ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Category pill, Lane Badge & Free Spots & Time
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: themeConfig.isDark
                                ? const Color(0xFF0B2138)
                                : const Color(0xFF0284C7).withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: themeConfig.isDark
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.50)
                                  : const Color(0xFF0284C7).withValues(alpha: 0.35),
                              width: 1.1,
                            ),
                          ),
                          child: Text(
                            gClass.category.isNotEmpty
                                ? gClass.localizedCategory(context.locale.languageCode)
                                : 'parent.swimming'.tr(),
                            style: TextStyle(
                              color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        if (gClass.lane.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: themeConfig.isDark ? const Color(0xFF0A1828) : Colors.white.withValues(alpha: 0.8),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: themeConfig.isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.25) : const Color(0xFFE2E8F0),
                                width: 1.1,
                              ),
                            ),
                            child: Text(
                              BranchConfig.translatePoolOrLane(
                                gClass.lane,
                                context.locale.languageCode,
                              ),
                              style: TextStyle(
                                color: themeConfig.isDark ? const Color(0xFFBAE6FD) : themeConfig.textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        // Free slots indicator
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            gradient: freeSlots == 0
                                ? const LinearGradient(
                                    colors: [Color(0xFFF43F5E), Color(0xFFBE123C)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  )
                                : (freeSlots <= 2
                                    ? const LinearGradient(
                                        colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      )
                                    : const LinearGradient(
                                        colors: [Color(0xFF10B981), Color(0xFF059669)],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      )),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: freeSlots == 0
                                  ? const Color(0xFFFDA4AF).withValues(alpha: 0.75)
                                  : (freeSlots <= 2
                                      ? const Color(0xFFFDE68A).withValues(alpha: 0.75)
                                      : const Color(0xFFA7F3D0).withValues(alpha: 0.75)),
                              width: 1.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: freeSlots == 0
                                    ? const Color(0xFFE11D48).withValues(alpha: 0.45)
                                    : (freeSlots <= 2
                                        ? const Color(0xFFF59E0B).withValues(alpha: 0.40)
                                        : const Color(0xFF10B981).withValues(alpha: 0.35)),
                                blurRadius: 10,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                freeSlots == 0 ? LucideIcons.alertCircle : LucideIcons.checkCircle2,
                                size: 11.5,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4.5),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    freeSlots == 0 ? 'coach.class_full'.tr() : 'coach.free_slots_short'.tr(args: ['$freeSlots']),
                                    maxLines: 1,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Time indicator (Solid badge)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: themeConfig.isDark ? const Color(0xFF0A1828) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: themeConfig.isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.28) : const Color(0xFFE2E8F0),
                        width: 1.1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.clock,
                          color: themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          size: 12.5,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '$startTimeStr – $endTimeStr',
                          style: TextStyle(
                            color: themeConfig.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Class Title & Coach
              Text(
                gClass.localizedTitle(context.locale.languageCode),
                style: TextStyle(
                  color: themeConfig.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    LucideIcons.user,
                    color: themeConfig.isDark ? const Color(0xFF38BDF8) : themeConfig.textMuted,
                    size: 13,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'coach.assigned_coach'.tr(args: [
                        gClass.coachName.isNotEmpty && gClass.coachName.trim() != 'Тренер'
                            ? gClass.coachName
                            : 'common.coach_fallback'.tr(),
                      ]),
                      style: TextStyle(color: themeConfig.textMuted, fontSize: 12, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 11),

              // Capacity & Attendance Progress Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'coach.enrolled_and_present_fmt'.tr(args: ['$enrolledCount', '$maxCap', '$attendedCount']),
                      style: TextStyle(color: themeConfig.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: (fillFraction > 0.85
                              ? const Color(0xFFF59E0B)
                              : (themeConfig.isDark ? const Color(0xFF10B981) : const Color(0xFF059669)))
                          .withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${(fillFraction * 100).toInt()}%',
                      style: TextStyle(
                        color: fillFraction > 0.85
                            ? const Color(0xFFF59E0B)
                            : (themeConfig.isDark ? const Color(0xFF34D399) : const Color(0xFF059669)),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              // Custom gradient progress bar with glow
              LayoutBuilder(
                builder: (context, constraints) {
                  final totalWidth = constraints.maxWidth;
                  final fillWidth = totalWidth * fillFraction;
                  final isNearFull = fillFraction > 0.85;

                  return Stack(
                    children: [
                      Container(
                        width: totalWidth,
                        height: 7,
                        decoration: BoxDecoration(
                          color: themeConfig.isDark ? const Color(0xFF081827) : const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(
                            color: themeConfig.isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.15) : Colors.transparent,
                            width: 0.8,
                          ),
                        ),
                      ),
                      if (fillWidth > 0)
                        Container(
                          width: fillWidth,
                          height: 7,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isNearFull
                                  ? const [Color(0xFFF59E0B), Color(0xFFEF4444)]
                                  : (themeConfig.isDark
                                      ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                      : const [Color(0xFF06B6D4), Color(0xFF0284C7)]),
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                            ),
                            borderRadius: BorderRadius.circular(7),
                            boxShadow: [
                              BoxShadow(
                                color: isNearFull
                                    ? const Color(0xFFF59E0B).withValues(alpha: 0.5)
                                    : (themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: themeConfig.isDark ? 0.35 : 0.28),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),

              const SizedBox(height: 12),

              // Action Button: Attendee Roster
              GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  showCoachClassAttendeesSheet(context, gClass);
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: themeConfig.isDark
                          ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                          : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.45),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (themeConfig.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                            .withValues(alpha: themeConfig.isDark ? 0.28 : 0.24),
                        blurRadius: 14,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(LucideIcons.users, color: Colors.white, size: 17),
                      const SizedBox(width: 8),
                      Text(
                        'coach.group_roster_count'.tr(args: ['$enrolledCount']),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }
}

