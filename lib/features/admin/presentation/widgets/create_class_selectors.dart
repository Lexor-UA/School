import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';

class CreateClassCoachDropdown extends StatelessWidget {
  final AppUser? value;
  final List<AppUser> items;
  final ValueChanged<AppUser?> onChanged;
  final bool isDark;

  const CreateClassCoachDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    AppUser? effectiveValue;
    if (value != null) {
      effectiveValue = items.firstWhere(
        (i) => i.id == value!.id || (i.name.isNotEmpty && i.name.toLowerCase() == value!.name.toLowerCase()),
        orElse: () => items.first,
      );
    } else if (items.isNotEmpty) {
      effectiveValue = items.first;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.25) : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF003B73).withValues(alpha: 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 1.5),
                ),
              ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<AppUser>(
          value: effectiveValue,
          isExpanded: true,
          borderRadius: BorderRadius.circular(18),
          menuMaxHeight: 320,
          elevation: 12,
          dropdownColor: isDark ? const Color(0xFF0F1E32) : Colors.white,
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          icon: Icon(
            LucideIcons.chevronDown,
            color: isDark ? Colors.white70 : const Color(0xFF64748B),
            size: 18,
          ),
          selectedItemBuilder: (context) {
            return items.map((i) {
              final isUnassigned = i.id == 'unassigned';
              final displayName = isUnassigned ? 'admin.unassigned_coach_short'.tr() : i.name;
              return Align(
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isUnassigned) ...[
                      const Icon(LucideIcons.alertCircle, size: 15, color: Color(0xFFD97706)),
                      const SizedBox(width: 6),
                    ] else ...[
                      Icon(LucideIcons.user, size: 14, color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          displayName,
                          style: TextStyle(
                            color: isUnassigned
                                ? const Color(0xFFD97706)
                                : (isDark ? Colors.white : const Color(0xFF0F172A)),
                            fontWeight: isUnassigned ? FontWeight.w700 : FontWeight.w600,
                            fontSize: 13.5,
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList();
          },
          items: items.map((i) {
            final isUnassigned = i.id == 'unassigned';
            return DropdownMenuItem<AppUser>(
              value: i,
              child: Row(
                children: [
                  if (isUnassigned) ...[
                    const Icon(LucideIcons.alertCircle, size: 16, color: Color(0xFFD97706)),
                    const SizedBox(width: 8),
                  ] else ...[
                    Icon(LucideIcons.user, size: 15, color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        isUnassigned ? 'admin.unassigned_coach_full'.tr() : i.name,
                        style: TextStyle(
                          color: isUnassigned
                              ? const Color(0xFFD97706)
                              : (isDark ? Colors.white : const Color(0xFF0F172A)),
                          fontWeight: isUnassigned ? FontWeight.w700 : FontWeight.w600,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
          onChanged: (v) {
            HapticFeedback.selectionClick();
            onChanged(v);
          },
        ),
      ),
    );
  }
}

class CreateClassModeSelector extends StatelessWidget {
  final bool isRecurring;
  final bool isDark;
  final ValueChanged<bool> onModeChanged;

  const CreateClassModeSelector({
    super.key,
    required this.isRecurring,
    required this.isDark,
    required this.onModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0A1625) : const Color(0xFFE2E8F0).withValues(alpha: 0.60),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.16) : const Color(0xFFCBD5E1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                onModeChanged(true);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  gradient: isRecurring
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: isDark
                              ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                              : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                        )
                      : null,
                  borderRadius: BorderRadius.circular(12),
                  border: isRecurring
                      ? Border.all(
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF38BDF8),
                          width: 1.3,
                        )
                      : Border.all(color: Colors.transparent, width: 1.3),
                  boxShadow: isRecurring
                      ? [
                          BoxShadow(
                            color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                .withValues(alpha: isDark ? 0.28 : 0.22),
                            blurRadius: 10,
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.users,
                      size: 15,
                      color: isRecurring
                          ? (isDark ? const Color(0xFF38BDF8) : Colors.white)
                          : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF64748B)),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'admin.mode_regular_group'.tr(),
                      style: TextStyle(
                        color: isRecurring
                            ? Colors.white
                            : (isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B)),
                        fontSize: 13,
                        fontWeight: isRecurring ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                onModeChanged(false);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  gradient: !isRecurring
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: isDark
                              ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                              : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                        )
                      : null,
                  borderRadius: BorderRadius.circular(12),
                  border: !isRecurring
                      ? Border.all(
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF38BDF8),
                          width: 1.3,
                        )
                      : Border.all(color: Colors.transparent, width: 1.3),
                  boxShadow: !isRecurring
                      ? [
                          BoxShadow(
                            color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                .withValues(alpha: isDark ? 0.28 : 0.22),
                            blurRadius: 10,
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.calendar,
                      size: 15,
                      color: !isRecurring
                          ? (isDark ? const Color(0xFF38BDF8) : Colors.white)
                          : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF64748B)),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'admin.mode_single_class'.tr(),
                      style: TextStyle(
                        color: !isRecurring
                            ? Colors.white
                            : (isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B)),
                        fontSize: 13,
                        fontWeight: !isRecurring ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CreateClassWeekdaysSelector extends StatelessWidget {
  final Set<int> selectedWeekdays;
  final bool isDark;
  final ValueChanged<int> onToggleWeekday;

  const CreateClassWeekdaysSelector({
    super.key,
    required this.selectedWeekdays,
    required this.isDark,
    required this.onToggleWeekday,
  });

  @override
  Widget build(BuildContext context) {
    final days = [
      {'id': 1, 'label': 'admin.wd_mon'.tr()},
      {'id': 2, 'label': 'admin.wd_tue'.tr()},
      {'id': 3, 'label': 'admin.wd_wed'.tr()},
      {'id': 4, 'label': 'admin.wd_thu'.tr()},
      {'id': 5, 'label': 'admin.wd_fri'.tr()},
      {'id': 6, 'label': 'admin.wd_sat'.tr()},
      {'id': 7, 'label': 'admin.wd_sun'.tr()},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 7.0, left: 2),
              child: Text(
                'admin.weekdays_for_group'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white.withValues(alpha: 0.90) : const Color(0xFF0F172A),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            Text(
              '${'admin.selected_label'.tr()}: ${selectedWeekdays.length}',
              style: TextStyle(
                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: days.map((d) {
            final id = d['id'] as int;
            final label = d['label'] as String;
            final isSelected = selectedWeekdays.contains(id);

            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2.5),
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onToggleWeekday(id);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      gradient: isSelected
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: isDark
                                  ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                                  : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                            )
                          : null,
                      color: isSelected ? null : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF1F5F9)),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF38BDF8))
                            : (isDark ? Colors.white.withValues(alpha: 0.16) : const Color(0xFFCBD5E1)),
                        width: isSelected ? 1.3 : 1,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                    .withValues(alpha: isDark ? 0.28 : 0.22),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Center(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : (isDark ? const Color(0xFFB0D4EC) : const Color(0xFF334155)),
                          fontSize: 13.5,
                          fontWeight: isSelected ? FontWeight.w800 : FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class CreateClassDurationSelector extends StatelessWidget {
  final int durationWeeks;
  final bool isDark;
  final ValueChanged<int> onSelectDuration;

  const CreateClassDurationSelector({
    super.key,
    required this.durationWeeks,
    required this.isDark,
    required this.onSelectDuration,
  });

  @override
  Widget build(BuildContext context) {
    final durations = [
      {'weeks': 52, 'title': 'admin.period_year'.tr(), 'sub': 'admin.period_52_weeks'.tr()},
      {'weeks': 26, 'title': 'admin.period_half_year'.tr(), 'sub': 'admin.period_26_weeks'.tr()},
      {'weeks': 13, 'title': 'admin.period_3_months'.tr(), 'sub': 'admin.period_13_weeks'.tr()},
      {'weeks': 4, 'title': 'admin.period_1_month'.tr(), 'sub': 'admin.period_4_weeks'.tr()},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 7.0, left: 2),
          child: Text(
            'admin.schedule_period'.tr(),
            style: TextStyle(
              color: isDark ? Colors.white.withValues(alpha: 0.90) : const Color(0xFF0F172A),
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: durations.map((dur) {
            final w = dur['weeks'] as int;
            final title = dur['title'] as String;
            final sub = dur['sub'] as String;
            final isSelected = durationWeeks == w;

            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelectDuration(w);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
                    decoration: BoxDecoration(
                      gradient: isSelected
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: isDark
                                  ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                                  : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                            )
                          : null,
                      color: isSelected ? null : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF1F5F9)),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF38BDF8))
                            : (isDark ? Colors.white.withValues(alpha: 0.16) : const Color(0xFFCBD5E1)),
                        width: isSelected ? 1.3 : 1,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                    .withValues(alpha: isDark ? 0.28 : 0.22),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            title,
                            style: TextStyle(
                              color: isSelected
                                  ? Colors.white
                                  : (isDark ? Colors.white : const Color(0xFF0F172A)),
                              fontSize: 12.5,
                              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          sub,
                          style: TextStyle(
                            color: isSelected
                                ? (isDark ? const Color(0xFF38BDF8) : Colors.white.withValues(alpha: 0.90))
                                : (isDark ? const Color(0xFFB0D4EC) : const Color(0xFF475569)),
                            fontSize: 10,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class CreateClassRecurringBanner extends StatelessWidget {
  final String countFormatted;
  final String weekdaysSummary;
  final String timeStr;
  final String selectedLane;
  final String durationPeriodSummary;
  final bool isDark;

  const CreateClassRecurringBanner({
    super.key,
    required this.countFormatted,
    required this.weekdaysSummary,
    required this.timeStr,
    required this.selectedLane,
    required this.durationPeriodSummary,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: 0.14),
                  const Color(0xFF38BDF8).withValues(alpha: 0.15),
                  const Color(0xFF0284C7).withValues(alpha: 0.20),
                ]
              : [
                  const Color(0xFFE0F2FE),
                  const Color(0xFFF0F9FF),
                  Colors.white,
                ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.50)
              : const Color(0xFF38BDF8).withValues(alpha: 0.60),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF38BDF8).withValues(alpha: isDark ? 0.18 : 0.10),
            blurRadius: 16,
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [Color(0xFF38BDF8), Color(0xFF0077B6)]
                    : const [Color(0xFF0284C7), Color(0xFF0369A1)],
              ),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                      .withValues(alpha: isDark ? 0.40 : 0.22),
                  blurRadius: 8,
                ),
              ],
            ),
            child: const Icon(LucideIcons.users, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        'admin.recurring_schedule_title'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.22)
                            : const Color(0xFFBAE6FD).withValues(alpha: 0.50),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.5)
                              : const Color(0xFF0284C7).withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        countFormatted,
                        style: TextStyle(
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                if (timeStr.trim().isNotEmpty || weekdaysSummary.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (timeStr.trim().isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.16)
                                : const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.40)
                                  : const Color(0xFF7DD3FC),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.clock,
                                size: 11.5,
                                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                timeStr,
                                style: TextStyle(
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (weekdaysSummary.trim().isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.18)
                                  : const Color(0xFFCBD5E1),
                            ),
                          ),
                          child: Text(
                            weekdaysSummary,
                            style: TextStyle(
                              color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 5),
                Text(
                  'admin.recurring_banner_desc'.tr(namedArgs: {
                    'weekdays': weekdaysSummary,
                    'time': timeStr,
                    'lane': BranchConfig.translatePoolOrLane(
                      selectedLane,
                      context.locale.languageCode,
                    ),
                    'count': countFormatted,
                    'period': durationPeriodSummary,
                  }),
                  style: TextStyle(
                    color: isDark ? const Color(0xFFB0D4EC) : const Color(0xFF334155),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

