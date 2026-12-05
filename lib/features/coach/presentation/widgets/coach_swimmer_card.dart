import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';
import 'package:swimming_school_app/features/coach/presentation/coach_class_attendees_sheet.dart';
import 'package:swimming_school_app/features/coach/presentation/coach_dashboard.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';

class CoachGroupCatalogCard extends StatelessWidget {
  static final RegExp _kidsLaneRegex =
      RegExp(r'\u0434\u0438\u0442\u044f\u0447|kid', caseSensitive: false);

  final GroupClass group;
  final int index;
  final bool isLight;
  final AppThemeConfig themeConfig;

  const CoachGroupCatalogCard({
    super.key,
    required this.group,
    required this.index,
    required this.isLight,
    required this.themeConfig,
  });

  @override
  Widget build(BuildContext context) {
    final isAdult = group.isAdultOnly;
    final enrolledCount = group.enrolledChildIds.length;
    final capacity = group.maxCapacity > 0 ? group.maxCapacity : 10;
    final fillRatio = (enrolledCount / capacity).clamp(0.0, 1.0);
    final accentColor = isAdult
        ? (isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8))
        : (isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF));

    return RepaintBoundary(
      child: Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isLight
              ? [
                  Colors.white.withValues(alpha: 0.96),
                  const Color(0xFFF8FAFC),
                ]
              : [
                  const Color(0xFF0F2744),
                  const Color(0xFF0A1B30),
                ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isLight
              ? const Color(0xFFBAE6FD).withValues(alpha: 0.85)
              : const Color(0xFF1E4570),
          width: 1.1,
        ),
        boxShadow: isLight
            ? [
                BoxShadow(
                  color: const Color(0xFF0369A1).withValues(alpha: 0.09),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.80),
                  blurRadius: 1,
                  offset: const Offset(0, -1),
                ),
              ]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.title,
                      style: TextStyle(
                        color: themeConfig.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          _kidsLaneRegex.hasMatch(group.lane)
                              ? LucideIcons.baby
                              : LucideIcons.waves,
                          size: 13,
                          color: isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          group.lane.isNotEmpty ? group.lane : 'coach.sports_pool_fallback'.tr(),
                          style: TextStyle(
                            color: isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isLight ? 0.10 : 0.18),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: accentColor.withValues(alpha: isLight ? 0.35 : 0.50),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accentColor.withValues(alpha: isLight ? 0.10 : 0.22),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isAdult ? LucideIcons.user : LucideIcons.users,
                      size: 11,
                      color: accentColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isAdult ? 'coach.adults_caps'.tr() : 'coach.kids_caps'.tr(),
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: isLight ? const Color(0xFFF0F9FF) : const Color(0xFF081628),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isLight ? const Color(0xFFBAE6FD) : const Color(0xFF1E3E66),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.userCheck,
                        size: 13,
                        color: isLight ? const Color(0xFF0284C7) : Colors.white70,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          group.coachName.isNotEmpty ? group.coachName : 'coach.school_coach_fallback'.tr(),
                          style: TextStyle(
                            color: themeConfig.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Icon(
                      LucideIcons.clock3,
                      size: 13,
                      color: isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${DateFormat('HH:mm').format(group.branchStartTime)} \u2013 ${DateFormat('HH:mm').format(group.branchEndTime)}',
                      style: TextStyle(
                        color: isLight ? const Color(0xFF0F172A) : Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'coach.occupancy_count_of_max'.tr(args: ['$enrolledCount', '$capacity']),
                style: TextStyle(
                  color: themeConfig.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${(fillRatio * 100).toInt()}%',
                style: TextStyle(
                  color: fillRatio >= 1.0
                      ? const Color(0xFFF43F5E)
                      : (isLight ? const Color(0xFF059669) : const Color(0xFF10B981)),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: Stack(
              children: [
                Container(
                  height: 8,
                  color: isLight ? const Color(0xFFE0F2FE) : const Color(0xFF0F172A),
                ),
                FractionallySizedBox(
                  widthFactor: fillRatio,
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: fillRatio >= 1.0
                            ? [const Color(0xFFF43F5E), const Color(0xFFFB7185)]
                            : (isLight
                                ? [const Color(0xFF0284C7), const Color(0xFF10B981)]
                                : [const Color(0xFF00E5FF), const Color(0xFF10B981)]),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (fillRatio >= 1.0
                                  ? const Color(0xFFF43F5E)
                                  : (isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF)))
                              .withValues(alpha: isLight ? 0.25 : 0.45),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: () => showCoachClassAttendeesSheet(context, group),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isLight
                      ? const [Color(0xFF0284C7), Color(0xFF0369A1)]
                      : const [Color(0xFF00E5FF), Color(0xFF0284C7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.45),
                  width: 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF))
                        .withValues(alpha: isLight ? 0.24 : 0.45),
                    blurRadius: 14,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(LucideIcons.users, size: 15, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    'coach.group_roster_count'.tr(args: ['$enrolledCount']),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: ((index < 6 ? index : 0) * 35).ms),
    );
  }
}

class CoachAdultSwimmerCard extends StatelessWidget {
  final String name;
  final int? age;
  final int index;
  final String userId;
  final List<GroupClass>? assignedClasses;
  final String? branchId;
  final bool isMyStudent;
  final bool isLight;
  final AppThemeConfig themeConfig;
  final void Function({
    required String targetClientId,
    required String targetClientName,
    String? childName,
  }) onOpenChat;

  const CoachAdultSwimmerCard({
    super.key,
    required this.name,
    required this.age,
    required this.index,
    required this.userId,
    this.assignedClasses,
    this.branchId,
    this.isMyStudent = false,
    required this.isLight,
    required this.themeConfig,
    required this.onOpenChat,
  });

  @override
  Widget build(BuildContext context) {
    final adultChild = Child(
      id: userId,
      name: name,
      age: age ?? 0,
      parentId: 'adult_swimmer',
      branchId: branchId ?? '',
    );

    return RepaintBoundary(
      child: Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isLight
              ? [
                  Colors.white.withValues(alpha: 0.96),
                  const Color(0xFFF8FAFC),
                ]
              : [
                  const Color(0xFF0F2744),
                  const Color(0xFF0A1B30),
                ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isLight
              ? const Color(0xFFBAE6FD).withValues(alpha: 0.85)
              : const Color(0xFF1E4570),
          width: 1.1,
        ),
        boxShadow: isLight
            ? [
                BoxShadow(
                  color: const Color(0xFF0369A1).withValues(alpha: 0.09),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.80),
                  blurRadius: 1,
                  offset: const Offset(0, -1),
                ),
              ]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => showSwimmerDetailsSheet(context, adultChild, isMyStudent: isMyStudent),
          splashColor: const Color(0xFF00E5FF).withValues(alpha: 0.15),
          highlightColor: const Color(0xFF00E5FF).withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.45),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0284C7).withValues(alpha: 0.40),
                            blurRadius: 12,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          name.isNotEmpty ? name[0].toUpperCase() : '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 19,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isLight ? const Color(0xFFE0F2FE) : const Color(0xFF0F172A),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isLight ? const Color(0xFF7DD3FC) : const Color(0xFF334155),
                                    width: 1.0,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.user,
                                      size: 11,
                                      color: isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      (age != null && age! > 0)
                                          ? DisplayFormatters.formatAgeLocalized(
                                              age!,
                                              context.locale.languageCode,
                                            )
                                          : 'coach.adult_swimmer'.tr(),
                                      style: TextStyle(
                                        color: isLight ? const Color(0xFF0369A1) : const Color(0xFF38BDF8),
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.1,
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
                    if (isMyStudent && userId.isNotEmpty)
                      GestureDetector(
                        onTap: () => onOpenChat(
                          targetClientId: userId,
                          targetClientName: name,
                        ),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: isLight
                                  ? const [Color(0xFF0284C7), Color(0xFF0369A1)]
                                  : const [Color(0xFF00E5FF), Color(0xFF0284C7)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: (isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF))
                                    .withValues(alpha: isLight ? 0.24 : 0.35),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Icon(
                              LucideIcons.messageCircle,
                              color: Colors.white,
                              size: 17,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (assignedClasses != null && assignedClasses!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: {
                      for (final cls in assignedClasses!) cls.title: cls,
                    }.values.take(3).map((cls) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isLight ? const Color(0xFFE0F2FE) : const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isLight ? const Color(0xFFBAE6FD) : const Color(0xFF334155),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.waves,
                              size: 11,
                              color: isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                cls.title,
                                style: TextStyle(
                                  color: isLight ? const Color(0xFF0369A1) : const Color(0xFF38BDF8),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 14),
                GestureDetector(
                  onTap: () => showSwimmerDetailsSheet(context, adultChild, isMyStudent: isMyStudent),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isLight ? const Color(0xFFF0F9FF) : const Color(0xFF081628),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isLight ? const Color(0xFFBAE6FD) : const Color(0xFF1E3E66),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.user,
                          color: isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF),
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'coach.details_btn'.tr(),
                          style: TextStyle(
                            color: isLight ? const Color(0xFF0284C7) : Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).animate().fadeIn(delay: ((index < 6 ? index : 0) * 35).ms),
    );
  }
}

class CoachSwimmerDirectoryCard extends StatelessWidget {
  final Child child;
  final int index;
  final List<GroupClass>? assignedClasses;
  final bool isMyStudent;
  final bool isLight;
  final AppThemeConfig themeConfig;
  final void Function({
    required String targetClientId,
    required String targetClientName,
    String? childName,
  }) onOpenChat;

  const CoachSwimmerDirectoryCard({
    super.key,
    required this.child,
    required this.index,
    this.assignedClasses,
    this.isMyStudent = false,
    required this.isLight,
    required this.themeConfig,
    required this.onOpenChat,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isLight
              ? [
                  Colors.white.withValues(alpha: 0.96),
                  const Color(0xFFF8FAFC),
                ]
              : [
                  const Color(0xFF0F2744),
                  const Color(0xFF0A1B30),
                ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isLight
              ? const Color(0xFFBAE6FD).withValues(alpha: 0.85)
              : const Color(0xFF1E4570),
          width: 1.1,
        ),
        boxShadow: isLight
            ? [
                BoxShadow(
                  color: const Color(0xFF0369A1).withValues(alpha: 0.09),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.80),
                  blurRadius: 1,
                  offset: const Offset(0, -1),
                ),
              ]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => showSwimmerDetailsSheet(context, child, isMyStudent: isMyStudent),
          splashColor: const Color(0xFF00E5FF).withValues(alpha: 0.15),
          highlightColor: const Color(0xFF00E5FF).withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: isLight
                              ? const [Color(0xFF0284C7), Color(0xFF0369A1)]
                              : const [Color(0xFF00E5FF), Color(0xFF0077B6)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.45),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF))
                                .withValues(alpha: isLight ? 0.24 : 0.40),
                            blurRadius: 12,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          child.name.isNotEmpty ? child.name[0].toUpperCase() : '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 19,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            child.name,
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isLight ? const Color(0xFFE0F2FE) : const Color(0xFF0F172A),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isLight ? const Color(0xFF7DD3FC) : const Color(0xFF334155),
                                    width: 1.0,
                                  ),
                                ),
                                child: Text(
                                  (child.currentAge ?? child.age ?? 0) > 0
                                      ? DisplayFormatters.formatAgeLocalized(
                                          (child.currentAge ?? child.age)!,
                                          context.locale.languageCode,
                                        )
                                      : 'coach.student_fallback'.tr(),
                                  style: TextStyle(
                                    color: isLight ? const Color(0xFF0369A1) : const Color(0xFF38BDF8),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.1,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (isMyStudent && child.parentId.isNotEmpty)
                      GestureDetector(
                        onTap: () => onOpenChat(
                          targetClientId: child.parentId,
                          targetClientName: 'coach.parents_of_child'.tr(args: [child.name]),
                          childName: child.name,
                        ),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: isLight
                                  ? const [Color(0xFF0284C7), Color(0xFF0369A1)]
                                  : const [Color(0xFF00E5FF), Color(0xFF0284C7)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: (isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF))
                                    .withValues(alpha: isLight ? 0.24 : 0.35),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Icon(
                              LucideIcons.messageCircle,
                              color: Colors.white,
                              size: 17,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (assignedClasses != null && assignedClasses!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: {
                      for (final cls in assignedClasses!) cls.title: cls,
                    }.values.take(3).map((cls) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isLight ? const Color(0xFFE0F2FE) : const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isLight ? const Color(0xFFBAE6FD) : const Color(0xFF334155),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.waves,
                              size: 11,
                              color: isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                cls.title,
                                style: TextStyle(
                                  color: isLight ? const Color(0xFF0369A1) : const Color(0xFF38BDF8),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 14),
                GestureDetector(
                  onTap: () => showSwimmerDetailsSheet(context, child, isMyStudent: isMyStudent),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isLight ? const Color(0xFFF0F9FF) : const Color(0xFF081628),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isLight ? const Color(0xFFBAE6FD) : const Color(0xFF1E3E66),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.user,
                          color: isLight ? const Color(0xFF0284C7) : const Color(0xFF00E5FF),
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'coach.details_btn'.tr(),
                          style: TextStyle(
                            color: isLight ? const Color(0xFF0284C7) : Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).animate().fadeIn(delay: ((index < 6 ? index : 0) * 35).ms),
    );
  }
}

