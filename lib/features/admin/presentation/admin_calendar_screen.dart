import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/shared/widgets/animated_water_background.dart';
import 'package:swimming_school_app/shared/widgets/water_particles.dart';
import 'package:swimming_school_app/features/admin/presentation/create_class_sheet.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_calendar_class_card.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';

class AdminCalendarScreen extends ConsumerStatefulWidget {
  final String? initialCoachId;
  final String? initialCoachName;

  const AdminCalendarScreen({
    super.key,
    this.initialCoachId,
    this.initialCoachName,
  });

  @override
  ConsumerState<AdminCalendarScreen> createState() => _AdminCalendarScreenState();
}

class _AdminCalendarScreenState extends ConsumerState<AdminCalendarScreen> {
  DateTime _selectedDate = DateTime.now();
  String? _selectedCoachId;
  String? _selectedCoachName;


  static bool _didRunSessionDuplicateCleanup = false;

  @override
  void initState() {
    super.initState();
    _selectedCoachId = widget.initialCoachId;
    _selectedCoachName = widget.initialCoachName;

    // Automatically check and clean up any duplicate ghost classes once per session after transition settles
    if (!_didRunSessionDuplicateCleanup) {
      _didRunSessionDuplicateCleanup = true;
      Future.delayed(const Duration(milliseconds: 1800), () {
        if (mounted) {
          ref.read(scheduleControllerProvider.notifier).cleanupDuplicateClasses();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final scheduleAsync = ref.watch(scheduleControllerProvider);
    final allClasses = scheduleAsync.value ?? [];

    final tenancyState = ref.watch(tenancyControllerProvider);
    final activeBranchId = tenancyState.activeBranchId;
    final isAllLocations = tenancyState.isAllLocationsSelected;

    final branchClasses = isAllLocations
        ? allClasses
        : allClasses.where((c) => c.branchId == activeBranchId).toList();

    final Map<String, GroupClass> uniqueDayClasses = {};
    for (final c in branchClasses) {
      final bStart = c.branchStartTime;
      final matchesDate = bStart.year == _selectedDate.year && 
        bStart.month == _selectedDate.month && 
        bStart.day == _selectedDate.day;
      if (!matchesDate) continue;

      if (_selectedCoachId != null && _selectedCoachId!.isNotEmpty) {
        final matchesId = c.coachId == _selectedCoachId;
        final matchesName = _selectedCoachName != null && c.coachName.isNotEmpty &&
            (c.coachName.toLowerCase().contains(_selectedCoachName!.toLowerCase()) ||
             _selectedCoachName!.toLowerCase().contains(c.coachName.toLowerCase()));
        if (!matchesId && !matchesName) continue;
      }
      uniqueDayClasses[c.id] = c;
    }
    final dayClasses = uniqueDayClasses.values.toList()
      ..sort((a, b) => a.branchStartTime.compareTo(b.branchStartTime));

    return Scaffold(
      backgroundColor: currentTheme.scaffoldBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: Center(
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: currentTheme.isDark
                  ? const Color(0xFF0C2238).withValues(alpha: 0.85)
                  : Colors.white.withValues(alpha: 0.90),
              border: Border.all(
                color: currentTheme.isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                    : const Color(0xFFBAE6FD),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                      .withValues(alpha: currentTheme.isDark ? 0.20 : 0.10),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(context);
                },
                child: Center(
                  child: Icon(LucideIcons.chevronLeft, color: currentTheme.textPrimary, size: 20),
                ),
              ),
            ),
          ),
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'admin.cal_title'.tr(),
            style: TextStyle(
              color: currentTheme.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 19,
              letterSpacing: 0.3,
            ),
          ),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 14),
            child: ThemeHeaderButton(size: 38),
          ),
        ],
      ),
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          // 1. Full-fidelity animated water ripples
          const Positioned.fill(
            child: RepaintBoundary(child: AnimatedWaterBackground()),
          ),

          // 2. Fluid aquatic gradient overlay
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: currentTheme.bgGradient,
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),
          ),

          // 3. Theme-tailored 3D animated water bubbles
          const Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(child: WaterParticles()),
            ),
          ),

          // 4. Virtualized CustomScrollView content
          SafeArea(
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                  sliver: SliverToBoxAdapter(
                    child: _buildCalendarCard(branchClasses, currentTheme),
                  ),
                ),
                SliverToBoxAdapter(
                  child: _buildCoachFilterBar(currentTheme),
                ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: 10),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: _buildDayScheduleSliver(dayClasses, currentTheme),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 32),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarCard(List<GroupClass> allClasses, AppThemeConfig currentTheme) {
    final monthName = DateFormat('LLLL yyyy', context.locale.languageCode).format(_selectedDate);
    final capitalizedMonth = monthName[0].toUpperCase() + monthName.substring(1);
    final now = DateTime.now();
    final isCurrentDateSelected = _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;

    final daysInMonth = DateUtils.getDaysInMonth(_selectedDate.year, _selectedDate.month);
    final firstDayOffset = DateTime(_selectedDate.year, _selectedDate.month, 1).weekday - 1;
    final totalCells = ((daysInMonth + firstDayOffset) / 7).ceil() * 7;
    final selectedYear = _selectedDate.year;
    final selectedMonth = _selectedDate.month;
    final daysWithClasses = <int>{};
    for (final c in allClasses) {
      final bStart = c.branchStartTime;
      if (bStart.year == selectedYear && bStart.month == selectedMonth) {
        daysWithClasses.add(bStart.day);
      }
    }
    final daysOfWeek = [
      'admin.wd_mon'.tr(),
      'admin.wd_tue'.tr(),
      'admin.wd_wed'.tr(),
      'admin.wd_thu'.tr(),
      'admin.wd_fri'.tr(),
      'admin.wd_sat'.tr(),
      'admin.wd_sun'.tr(),
    ];

    return RepaintBoundary(
      child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: currentTheme.isDark
                  ? [
                      const Color(0xFF0C2238).withValues(alpha: 0.90),
                      const Color(0xFF061424).withValues(alpha: 0.95),
                    ]
                  : [
                      Colors.white,
                      const Color(0xFFF0F9FF),
                    ],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: currentTheme.isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                  : const Color(0xFFBAE6FD),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: currentTheme.isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                    : const Color(0xFF0284C7).withValues(alpha: 0.08),
                blurRadius: 26,
                offset: const Offset(0, 8),
              ),
              if (currentTheme.isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.40),
                  blurRadius: 20,
                  offset: const Offset(0, 4),
                ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Month Switcher
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: currentTheme.isDark
                                    ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                    : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.45),
                                width: 1.1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                      .withValues(alpha: currentTheme.isDark ? 0.35 : 0.22),
                                  blurRadius: 10,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Center(
                              child: Icon(LucideIcons.calendar, color: Colors.white, size: 16),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                capitalizedMonth,
                                style: TextStyle(
                                  color: currentTheme.textPrimary,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!isCurrentDateSelected) ...[
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () {
                                HapticFeedback.lightImpact();
                                setState(() => _selectedDate = DateTime.now());
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                decoration: BoxDecoration(
                                  color: currentTheme.isDark
                                      ? const Color(0xFF38BDF8).withValues(alpha: 0.16)
                                      : const Color(0xFFE0F2FE),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: currentTheme.isDark
                                        ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
                                        : const Color(0xFFBAE6FD),
                                    width: 1.1,
                                  ),
                                  boxShadow: currentTheme.isDark
                                      ? [
                                          BoxShadow(
                                            color: const Color(0xFF38BDF8).withValues(alpha: 0.20),
                                            blurRadius: 8,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.calendarDays,
                                      size: 11.5,
                                      color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'admin.today'.tr(),
                                      style: TextStyle(
                                        color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        _buildMonthNavButton(
                          icon: LucideIcons.chevronLeft,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedDate = DateTime(_selectedDate.year, _selectedDate.month - 1, 1));
                          },
                          currentTheme: currentTheme,
                        ),
                        const SizedBox(width: 6),
                        _buildMonthNavButton(
                          icon: LucideIcons.chevronRight,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedDate = DateTime(_selectedDate.year, _selectedDate.month + 1, 1));
                          },
                          currentTheme: currentTheme,
                        ),
                      ],
                    ),
                  ],
                ),
              const SizedBox(height: 14),

              // Days of week header
              Row(
                children: daysOfWeek.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final d = entry.value;
                  final isWeekend = idx == 5 || idx == 6;
                  return Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: TextStyle(
                          color: isWeekend
                              ? (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                              : (currentTheme.isDark ? const Color(0xFFBAE6FD) : const Color(0xFF64748B)),
                          fontSize: 12.5,
                          fontWeight: isWeekend ? FontWeight.w800 : FontWeight.w700,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),

              // Lightweight Grid of days (zero shrinkWrap SliverGrid / AnimatedContainer overhead)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(totalCells ~/ 7, (weekIndex) {
                  return Row(
                    children: List.generate(7, (dayOfWeekIndex) {
                      final index = weekIndex * 7 + dayOfWeekIndex;
                      if (index < firstDayOffset || index >= firstDayOffset + daysInMonth) {
                        return const Expanded(
                          child: AspectRatio(
                            aspectRatio: 1.15,
                            child: SizedBox.shrink(),
                          ),
                        );
                      }

                      final day = index - firstDayOffset + 1;
                      final isSelected = selectedYear == _selectedDate.year &&
                          selectedMonth == _selectedDate.month &&
                          day == _selectedDate.day;
                      final isToday = selectedYear == now.year &&
                          selectedMonth == now.month &&
                          day == now.day;
                      final hasClasses = daysWithClasses.contains(day);

                      return Expanded(
                        child: AspectRatio(
                          aspectRatio: 1.15,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              if (isSelected) return;
                              HapticFeedback.selectionClick();
                              setState(() {
                                _selectedDate = DateTime(selectedYear, selectedMonth, day);
                              });
                            },
                            child: Container(
                              margin: const EdgeInsets.all(2.5),
                              decoration: (isSelected || isToday)
                                  ? BoxDecoration(
                                      gradient: isSelected
                                          ? LinearGradient(
                                              colors: currentTheme.isDark
                                                  ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                                  : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            )
                                          : LinearGradient(
                                              colors: currentTheme.isDark
                                                  ? [
                                                      const Color(0xFF0B2138).withValues(alpha: 0.85),
                                                      const Color(0xFF061424).withValues(alpha: 0.85),
                                                    ]
                                                  : const [
                                                      Color(0xFFE0F2FE),
                                                      Colors.white,
                                                    ],
                                            ),
                                      borderRadius: BorderRadius.circular(13),
                                      border: Border.all(
                                        color: isSelected
                                            ? Colors.white.withValues(alpha: 0.55)
                                            : (currentTheme.isDark
                                                    ? const Color(0xFF38BDF8)
                                                    : const Color(0xFF0284C7))
                                                .withValues(alpha: currentTheme.isDark ? 0.65 : 0.45),
                                        width: isSelected ? 1.4 : 1.1,
                                      ),
                                      boxShadow: isSelected
                                          ? [
                                              BoxShadow(
                                                color: (currentTheme.isDark
                                                        ? const Color(0xFF38BDF8)
                                                        : const Color(0xFF0284C7))
                                                    .withValues(alpha: currentTheme.isDark ? 0.45 : 0.25),
                                                blurRadius: 12,
                                                offset: const Offset(0, 2),
                                              ),
                                            ]
                                          : null,
                                    )
                                  : null,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '$day',
                                    style: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : (isToday
                                              ? (currentTheme.isDark
                                                  ? const Color(0xFF38BDF8)
                                                  : const Color(0xFF0284C7))
                                              : (currentTheme.isDark
                                                  ? Colors.white.withValues(alpha: 0.92)
                                                  : currentTheme.textPrimary)),
                                      fontWeight: (isSelected || isToday) ? FontWeight.w800 : FontWeight.w600,
                                      fontSize: 13.5,
                                      height: 1.1,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Container(
                                    width: isSelected ? 5 : 4.5,
                                    height: isSelected ? 5 : 4.5,
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? Colors.white
                                          : (hasClasses ? const Color(0xFF10B981) : Colors.transparent),
                                      shape: BoxShape.circle,
                                      boxShadow: isSelected
                                          ? const [
                                              BoxShadow(
                                                color: Colors.white,
                                                blurRadius: 4,
                                              ),
                                            ]
                                          : (hasClasses
                                              ? const [
                                                  BoxShadow(
                                                    color: Color(0xFF10B981),
                                                    blurRadius: 6,
                                                    spreadRadius: 0.8,
                                                  ),
                                                ]
                                              : null),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMonthNavButton({required IconData icon, required VoidCallback onTap, required AppThemeConfig currentTheme}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: currentTheme.isDark
                ? const Color(0xFF0B2138).withValues(alpha: 0.85)
                : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: currentTheme.isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                  : const Color(0xFFBAE6FD),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                    .withValues(alpha: currentTheme.isDark ? 0.15 : 0.08),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: Icon(
              icon,
              color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
              size: 15,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCoachFilterBar(AppThemeConfig currentTheme) {
    final coaches = ref.watch(coachesProvider).value ?? [];
    if (coaches.isEmpty) {
      return const SizedBox.shrink();
    }

    final tenancyState = ref.watch(tenancyControllerProvider);
    final activeBranchId = tenancyState.activeBranchId;
    final isAllLocations = tenancyState.isAllLocationsSelected;

    final coachDocs = isAllLocations
        ? coaches
        : coaches.where((c) {
            final bId = c.branchId;
            final bIds = c.branchIds.isNotEmpty ? c.branchIds : [bId];
            return bId == activeBranchId || bIds.contains(activeBranchId);
          }).toList();

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          // All coaches chip
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _selectedCoachId = null;
                _selectedCoachName = null;
              });
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                gradient: _selectedCoachId == null
                    ? LinearGradient(
                        colors: currentTheme.isDark
                            ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                            : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                color: _selectedCoachId == null
                    ? null
                    : (currentTheme.isDark ? const Color(0xFF0C2238).withValues(alpha: 0.85) : Colors.white),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _selectedCoachId == null
                      ? Colors.white.withValues(alpha: 0.50)
                      : (currentTheme.isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.25) : const Color(0xFFBAE6FD)),
                  width: 1.1,
                ),
                boxShadow: _selectedCoachId == null
                    ? [
                        BoxShadow(
                          color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                              .withValues(alpha: currentTheme.isDark ? 0.40 : 0.22),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF003B73))
                              .withValues(alpha: currentTheme.isDark ? 0.08 : 0.04),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.users,
                    size: 13.5,
                    color: _selectedCoachId == null
                        ? Colors.white
                        : (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'admin.all_coaches'.tr(),
                    style: TextStyle(
                      color: _selectedCoachId == null
                          ? Colors.white
                          : (currentTheme.isDark ? const Color(0xFFCBD5E1) : const Color(0xFF0F172A)),
                      fontSize: 12,
                      fontWeight: _selectedCoachId == null ? FontWeight.w800 : FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Individual coach chips
          ...coachDocs.map((coach) {
            final cId = coach.id;
            final cName = coach.name.isNotEmpty ? coach.name : 'common.coach_default'.tr();
            final isSelected = _selectedCoachId == cId ||
                (_selectedCoachName != null && _selectedCoachName!.toLowerCase() == cName.toLowerCase());

            return GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  if (isSelected) {
                    _selectedCoachId = null;
                    _selectedCoachName = null;
                  } else {
                    _selectedCoachId = cId;
                    _selectedCoachName = cName;
                  }
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  gradient: isSelected
                      ? LinearGradient(
                          colors: currentTheme.isDark
                              ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                              : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                  color: isSelected
                      ? null
                      : (currentTheme.isDark ? const Color(0xFF0C2238).withValues(alpha: 0.85) : Colors.white),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.50)
                        : (currentTheme.isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.25) : const Color(0xFFBAE6FD)),
                    width: 1.1,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                .withValues(alpha: currentTheme.isDark ? 0.40 : 0.22),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : [
                          BoxShadow(
                            color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF003B73))
                                .withValues(alpha: currentTheme.isDark ? 0.08 : 0.04),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.waves,
                      size: 13.5,
                      color: isSelected
                          ? Colors.white
                          : (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      cName,
                      style: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : (currentTheme.isDark ? const Color(0xFFCBD5E1) : const Color(0xFF0F172A)),
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.w800 : FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                    if (isSelected) ...[
                      const SizedBox(width: 6),
                      const Icon(LucideIcons.x, size: 12, color: Colors.white),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDayScheduleSliver(List<GroupClass> dayClasses, AppThemeConfig currentTheme) {
    final dateStr = DateFormat('d MMMM', context.locale.languageCode).format(_selectedDate);
    final conflictsMap = dayClasses.isEmpty
        ? const <String, ClassConflictPair>{}
        : computeAdminCalendarConflicts(dayClasses);

    return DecoratedSliver(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: currentTheme.isDark
              ? [
                  const Color(0xFF0C2238).withValues(alpha: 0.90),
                  const Color(0xFF061424).withValues(alpha: 0.95),
                ]
              : const [
                  Colors.white,
                  Color(0xFFF0F9FF),
                ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: currentTheme.isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
              : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: currentTheme.isDark
                ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                : const Color(0xFF0284C7).withValues(alpha: 0.08),
            blurRadius: 26,
            offset: const Offset(0, 8),
          ),
          if (currentTheme.isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.40),
              blurRadius: 20,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      sliver: SliverPadding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        sliver: SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Section Header Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: currentTheme.isDark
                                      ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                      : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.50),
                                  width: 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                        .withValues(alpha: currentTheme.isDark ? 0.45 : 0.22),
                                    blurRadius: 10,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Center(
                                child: Icon(LucideIcons.calendarClock, color: Colors.white, size: 18),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        dateStr,
                                        style: TextStyle(
                                          color: currentTheme.isDark ? Colors.white : currentTheme.textPrimary,
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.2,
                                        ),
                                        maxLines: 1,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: currentTheme.isDark
                                          ? const Color(0xFF38BDF8).withValues(alpha: 0.18)
                                          : const Color(0xFFE0F2FE),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: currentTheme.isDark
                                            ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
                                            : const Color(0xFFBAE6FD),
                                        width: 1.1,
                                      ),
                                    ),
                                    child: Text(
                                      '${dayClasses.length}',
                                      style: TextStyle(
                                        color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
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
                      // + Додати заняття Button
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (context) => CreateClassSheet(
                                initialDate: _selectedDate,
                                initialCoachId: _selectedCoachId,
                                initialCoachName: _selectedCoachName,
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(13),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: currentTheme.isDark
                                    ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                    : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.50),
                                width: 1.1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                      .withValues(alpha: currentTheme.isDark ? 0.45 : 0.25),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                                if (currentTheme.isDark)
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.25),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(LucideIcons.plus, color: Colors.white, size: 14.5),
                                const SizedBox(width: 5.5),
                                Text(
                                  'admin.cal_add_btn'.tr(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Active coach filter banner (renders below header so date never shrinks)
                  if (_selectedCoachName != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: currentTheme.isDark
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                            : const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: currentTheme.isDark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.40)
                              : const Color(0xFFBAE6FD),
                          width: 1.1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.userCheck,
                            size: 14,
                            color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'admin.cal_filter_coach_banner'.tr(namedArgs: {'coach': _selectedCoachName ?? ''}),
                              style: TextStyle(
                                color: currentTheme.isDark ? Colors.white : const Color(0xFF0F172A),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              setState(() {
                                _selectedCoachId = null;
                                _selectedCoachName = null;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: currentTheme.isDark
                                    ? Colors.white.withValues(alpha: 0.12)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: currentTheme.isDark
                                      ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                                      : const Color(0xFFCBD5E1),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'admin_chat.reset_btn'.tr(),
                                    style: TextStyle(
                                      color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    LucideIcons.x,
                                    size: 11,
                                    color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                ],
              ),
            ),
            if (dayClasses.isEmpty)
              SliverToBoxAdapter(
                child: _buildEmptyDayState(dateStr, currentTheme),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.only(bottom: 4),
                sliver: SliverList.builder(
                  addAutomaticKeepAlives: false,
                  itemCount: dayClasses.length,
                  itemBuilder: (context, index) {
                    final c = dayClasses[index];
                    return AdminCalendarClassCard(
                      classItem: c,
                      currentTheme: currentTheme,
                      conflictPair: conflictsMap[c.id],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyDayState(String dateStr, AppThemeConfig currentTheme) {
    final hasCoachFilter = _selectedCoachName != null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Concentric Water Ripples
            Stack(
              alignment: Alignment.center,
              children: [
                // Outer ring
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF38BDF8).withValues(alpha: currentTheme.isDark ? 0.05 : 0.03),
                    border: Border.all(
                      color: const Color(0xFF38BDF8).withValues(alpha: currentTheme.isDark ? 0.18 : 0.10),
                      width: 1.2,
                    ),
                  ),
                ),
                // Middle ring
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                        .withValues(alpha: currentTheme.isDark ? 0.12 : 0.08),
                    border: Border.all(
                      color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                          .withValues(alpha: currentTheme.isDark ? 0.35 : 0.22),
                      width: 1.2,
                    ),
                  ),
                ),
                // Inner Jewel Circle
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: currentTheme.isDark
                          ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                          : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.50),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                            .withValues(alpha: currentTheme.isDark ? 0.45 : 0.22),
                        blurRadius: 16,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Icon(
                      hasCoachFilter ? LucideIcons.userX : LucideIcons.calendarCheck2,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              hasCoachFilter
                  ? 'admin.cal_coach_no_classes'.tr(namedArgs: {'coach': _selectedCoachName ?? ''})
                  : 'admin.cal_no_classes'.tr(),
              style: TextStyle(
                color: currentTheme.isDark ? Colors.white : currentTheme.textPrimary,
                fontSize: 16.5,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.2,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 5),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                hasCoachFilter
                    ? 'admin.cal_coach_no_classes_desc'.tr(namedArgs: {'date': dateStr})
                    : 'admin.cal_no_classes_desc'.tr(args: [dateStr]),
                style: TextStyle(
                  color: currentTheme.isDark ? const Color(0xFF94A3B8) : currentTheme.textSecondary,
                  fontSize: 12.5,
                  height: 1.35,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            if (hasCoachFilter) ...[
              const SizedBox(height: 16),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    setState(() {
                      _selectedCoachId = null;
                      _selectedCoachName = null;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                      color: currentTheme.isDark
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.16)
                          : const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: currentTheme.isDark
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
                            : const Color(0xFFBAE6FD),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.users,
                          size: 14,
                          color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'admin.cal_show_all_day_classes'.tr(),
                          style: TextStyle(
                            color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),

            // Quick template time chips with sparkles header
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.sparkles,
                  size: 13,
                  color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    'admin.cal_quick_templates'.tr(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: currentTheme.isDark ? const Color(0xFF94A3B8) : currentTheme.textMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildQuickTimeChip(
                  icon: LucideIcons.sunrise,
                  iconColor: const Color(0xFFFBBF24),
                  label: '09:00',
                  subLabel: 'admin.cal_time_morning'.tr(),
                  time: const TimeOfDay(hour: 9, minute: 0),
                  currentTheme: currentTheme,
                ),
                _buildQuickTimeChip(
                  icon: LucideIcons.sun,
                  iconColor: const Color(0xFFF59E0B),
                  label: '14:00',
                  subLabel: 'admin.cal_time_day'.tr(),
                  time: const TimeOfDay(hour: 14, minute: 0),
                  currentTheme: currentTheme,
                ),
                _buildQuickTimeChip(
                  icon: LucideIcons.moon,
                  iconColor: const Color(0xFF818CF8),
                  label: '18:00',
                  subLabel: 'admin.cal_time_evening'.tr(),
                  time: const TimeOfDay(hour: 18, minute: 0),
                  currentTheme: currentTheme,
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Primary creation button
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  HapticFeedback.lightImpact();
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => CreateClassSheet(
                      initialDate: _selectedDate,
                      initialCoachId: _selectedCoachId,
                      initialCoachName: _selectedCoachName,
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: currentTheme.isDark
                          ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                          : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.50),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                            .withValues(alpha: currentTheme.isDark ? 0.40 : 0.24),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                      if (currentTheme.isDark)
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.plus, color: Colors.white, size: 16),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          hasCoachFilter
                              ? 'admin.cal_create_for_coach'.tr(namedArgs: {'coach': _selectedCoachName ?? ''})
                              : 'admin.cal_create_for_date'.tr(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 13.5,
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
    );
  }

  Widget _buildQuickTimeChip({
    required IconData icon,
    required Color iconColor,
    required String label,
    String? subLabel,
    required TimeOfDay time,
    required AppThemeConfig currentTheme,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          final targetDate = DateTime(
            _selectedDate.year,
            _selectedDate.month,
            _selectedDate.day,
            time.hour,
            time.minute,
          );
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (context) => CreateClassSheet(
              initialDate: targetDate,
              initialCoachId: _selectedCoachId,
              initialCoachName: _selectedCoachName,
            ),
          );
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: currentTheme.isDark
                ? const Color(0xFF0C2238).withValues(alpha: 0.85)
                : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: currentTheme.isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.28)
                  : const Color(0xFFBAE6FD),
              width: 1.1,
            ),
            boxShadow: currentTheme.isDark
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  color: currentTheme.isDark ? Colors.white : const Color(0xFF0F172A),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (subLabel != null) ...[
                const SizedBox(width: 5),
                Text(
                  subLabel,
                  style: TextStyle(
                    color: currentTheme.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
