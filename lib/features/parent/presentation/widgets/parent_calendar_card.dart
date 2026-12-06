import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';

class ParentCalendarCard extends ConsumerWidget {
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;
  final List<GroupClass> allClasses;
  final AppThemeConfig currentTheme;
  final String targetChildId;
  final List<String> allFamilyIds;

  const ParentCalendarCard({
    super.key,
    required this.selectedDate,
    required this.onDateSelected,
    required this.allClasses,
    required this.currentTheme,
    required this.targetChildId,
    required this.allFamilyIds,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monthName = DateFormat('LLLL yyyy', context.locale.languageCode).format(selectedDate);
    final capitalizedMonth = monthName[0].toUpperCase() + monthName.substring(1);

    final daysInMonth = DateUtils.getDaysInMonth(selectedDate.year, selectedDate.month);
    final firstDayOffset = DateTime(selectedDate.year, selectedDate.month, 1).weekday - 1;
    final totalCells = ((daysInMonth + firstDayOffset) / 7).ceil() * 7;
    final daysOfWeek = [
      'parent.mon'.tr(),
      'parent.tue'.tr(),
      'parent.wed'.tr(),
      'parent.thu'.tr(),
      'parent.fri'.tr(),
      'parent.sat'.tr(),
      'parent.sun'.tr(),
    ];

    final isDark = currentTheme.isDark;

    final subscriptions = ref.watch(subscriptionControllerProvider);
    final user = ref.watch(authControllerProvider);
    final family = ref.watch(familyStreamProvider).value;
    final relevantUserIds = {
      if (user != null) user.id,
      if (family != null) ...family.parentIds,
    };
    final activeFamilySubs = subscriptions.where((s) => s.isActive && s.remainingClasses > 0 && relevantUserIds.contains(s.userId)).toList();

    DateTime? maxExpiry;
    for (final s in activeFamilySubs) {
      if (s.expiryDate != null) {
        if (maxExpiry == null || s.expiryDate!.isAfter(maxExpiry)) {
          maxExpiry = s.expiryDate;
        }
      }
    }

    final now = DateTime.now();
    final bool canGoNextMonth = true;
    final bool canGoPrevMonth = selectedDate.year > now.year || (selectedDate.year == now.year && selectedDate.month >= now.month);

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [
                    Color(0xFF0B2238),
                    Color(0xFF07192C),
                    Color(0xFF04101D),
                  ]
                : const [
                    Color(0xFFFAFDFF),
                    Color(0xFFEEF7FF),
                    Color(0xFFE2F0FE),
                  ],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isDark
                ? const Color(0xFF38BDF8).withValues(alpha: 0.32)
                : Colors.white,
            width: isDark ? 1.1 : 1.5,
          ),
          boxShadow: isDark
              ? [
                  BoxShadow(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.10),
                    blurRadius: 24,
                    offset: const Offset(0, 6),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.40),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [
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
        ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
                // Month Switcher Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7.5),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isDark
                                  ? currentTheme.accentGradient
                                  : const [Color(0xFF38BDF8), Color(0xFF0284C7)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: isDark
                                ? null
                                : Border.all(
                                    color: Colors.white.withValues(alpha: 0.55),
                                    width: 1.0,
                                  ),
                            boxShadow: [
                              BoxShadow(
                                color: currentTheme.accentPrimary.withValues(alpha: isDark ? 0.35 : 0.28),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            LucideIcons.calendar,
                            color: Colors.white,
                            size: 15,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          capitalizedMonth,
                          style: TextStyle(
                            color: currentTheme.textPrimary,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        _buildMonthNavButton(
                          icon: LucideIcons.chevronLeft,
                          onTap: canGoPrevMonth ? () { HapticFeedback.selectionClick(); onDateSelected(DateTime(selectedDate.year, selectedDate.month - 1, 1)); } : null,
                          currentTheme: currentTheme,
                          isEnabled: canGoPrevMonth,
                        ),
                        const SizedBox(width: 8),
                        _buildMonthNavButton(
                          icon: LucideIcons.chevronRight,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onDateSelected(DateTime(selectedDate.year, selectedDate.month + 1, 1));
                          },
                          currentTheme: currentTheme,
                          isEnabled: canGoNextMonth,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Days of week header
                Container(
                  padding: isDark ? EdgeInsets.zero : const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
                  decoration: isDark
                      ? null
                      : BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFE0F2FE), Color(0xFFD2ECFD)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFFBAE6FD),
                            width: 0.9,
                          ),
                        ),
                  child: Row(
                    children: daysOfWeek.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final d = entry.value;
                      return Expanded(
                        child: Center(
                          child: Text(
                            d,
                            style: TextStyle(
                              color: (idx == 5 || idx == 6)
                                  ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                  : (isDark ? const Color(0xFFB0D4EC) : const Color(0xFF1E3A5F)),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 4),

                // Days Grid
                GridView.builder(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: totalCells,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    childAspectRatio: 1.34,
                  ),
                  itemBuilder: (context, index) {
                    if (index < firstDayOffset || index >= firstDayOffset + daysInMonth) {
                      return const SizedBox();
                    }

                    final day = index - firstDayOffset + 1;
                    final cellDate = DateTime(selectedDate.year, selectedDate.month, day);
                    final isSelected = cellDate.year == selectedDate.year &&
                        cellDate.month == selectedDate.month &&
                        cellDate.day == selectedDate.day;

                    final now = DateTime.now();
                    final isToday = cellDate.year == now.year &&
                        cellDate.month == now.month &&
                        cellDate.day == now.day;

                    // Enrolled vs Available logic
                    final bool hasEnrolledClasses;
                    final bool hasAvailableClasses;

                    if (targetChildId == 'all') {
                      hasEnrolledClasses = allClasses.any((c) =>
                          c.branchStartTime.year == cellDate.year &&
                          c.branchStartTime.month == cellDate.month &&
                          c.branchStartTime.day == cellDate.day &&
                          c.enrolledChildIds.any((id) => allFamilyIds.contains(id)));

                      hasAvailableClasses = allClasses.any((c) =>
                          c.branchStartTime.year == cellDate.year &&
                          c.branchStartTime.month == cellDate.month &&
                          c.branchStartTime.day == cellDate.day &&
                          !c.enrolledChildIds.any((id) => allFamilyIds.contains(id)) &&
                          c.enrolledChildIds.length < c.maxCapacity &&
                          c.branchStartTime.isAfter(now));
                    } else {
                      hasEnrolledClasses = allClasses.any((c) =>
                          c.branchStartTime.year == cellDate.year &&
                          c.branchStartTime.month == cellDate.month &&
                          c.branchStartTime.day == cellDate.day &&
                          c.enrolledChildIds.contains(targetChildId));

                      hasAvailableClasses = allClasses.any((c) =>
                          c.branchStartTime.year == cellDate.year &&
                          c.branchStartTime.month == cellDate.month &&
                          c.branchStartTime.day == cellDate.day &&
                          !c.enrolledChildIds.contains(targetChildId) &&
                          c.enrolledChildIds.length < c.maxCapacity &&
                          c.branchStartTime.isAfter(now));
                    }

                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () { HapticFeedback.selectionClick(); onDateSelected(cellDate); },
                        borderRadius: BorderRadius.circular(10),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          margin: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            gradient: isSelected
                                ? LinearGradient(
                                    colors: isDark
                                        ? const [Color(0xFF0E2E50), Color(0xFF081C32)]
                                        : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  )
                                : null,
                            color: isSelected
                                ? null
                                : (isToday
                                    ? (isDark
                                        ? const Color(0xFF38BDF8).withValues(alpha: 0.18)
                                        : const Color(0xFFDCEFFE))
                                    : (isDark
                                        ? Colors.transparent
                                        : const Color(0xFFF2F8FF).withValues(alpha: 0.85))),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSelected
                                  ? (isDark
                                      ? const Color(0xFF38BDF8).withValues(alpha: 0.85)
                                      : Colors.white.withValues(alpha: 0.85))
                                  : (isToday
                                      ? (isDark
                                          ? const Color(0xFF38BDF8).withValues(alpha: 0.75)
                                          : const Color(0xFF7DD3FC))
                                      : (isDark
                                          ? Colors.transparent
                                          : const Color(0xFFE0F2FE))),
                              width: isSelected ? 1.4 : (isToday ? 1.2 : (isDark ? 0 : 0.9)),
                            ),
                            boxShadow: isSelected
                                ? [
                                    BoxShadow(
                                      color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0EA5E9)).withValues(alpha: isDark ? 0.35 : 0.24),
                                      blurRadius: 10,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Text(
                                '$day',
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : (isToday
                                          ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                          : (isDark ? Colors.white : currentTheme.textPrimary)),
                                  fontWeight: (isSelected || isToday) ? FontWeight.w800 : FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                              if (hasEnrolledClasses && hasAvailableClasses && !isSelected)
                                Positioned(
                                  bottom: 4,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 4.5,
                                        height: 4.5,
                                        decoration: BoxDecoration(
                                          color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: (isDark ? const Color(0xFF34D399) : const Color(0xFF059669)).withValues(alpha: 0.7),
                                              blurRadius: 3,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 3),
                                      Container(
                                        width: 4.5,
                                        height: 4.5,
                                        decoration: BoxDecoration(
                                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: 0.7),
                                              blurRadius: 3,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else if (hasEnrolledClasses || hasAvailableClasses)
                                Positioned(
                                  bottom: 4,
                                  child: Container(
                                    width: 5,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? Colors.white
                                          : (hasEnrolledClasses
                                              ? (isDark ? const Color(0xFF34D399) : const Color(0xFF059669))
                                              : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))),
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: isSelected
                                              ? Colors.white.withValues(alpha: 0.8)
                                              : (hasEnrolledClasses
                                                  ? (isDark ? const Color(0xFF34D399) : const Color(0xFF059669))
                                                  : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)))
                                                .withValues(alpha: 0.6),
                                          blurRadius: 3,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
      );
  }

  Widget _buildMonthNavButton({
    required IconData icon,
    required VoidCallback? onTap,
    required AppThemeConfig currentTheme,
    bool isEnabled = true,
  }) {
    final isDark = currentTheme.isDark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isEnabled ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: isEnabled ? 1.0 : (isDark ? 0.35 : 0.45),
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              gradient: isDark
                  ? null
                  : const LinearGradient(
                      colors: [Color(0xFFE6F4FE), Color(0xFFD2ECFD)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
              color: isDark
                  ? const Color(0xFF0B2540)
                  : null,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: isEnabled ? 0.35 : 0.15)
                    : const Color(0xFF93C5FD),
                width: 1.0,
              ),
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.10),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Center(
              child: Icon(
                icon,
                size: 16,
                color: isEnabled
                    ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                    : (isDark ? Colors.white38 : const Color(0xFF64748B)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
