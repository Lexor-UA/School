import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/admin/presentation/create_class_sheet.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/coach/presentation/coach_class_attendees_sheet.dart';
import 'package:swimming_school_app/features/schedule/controllers/class_waitlist_controller.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';

class ClassConflictPair {
  static final RegExp coachPrefixRegex = RegExp(r'^Тренер\s+', caseSensitive: false);

  final GroupClass? conflictingLaneClass;
  final GroupClass? conflictingCoachClass;

  const ClassConflictPair({
    this.conflictingLaneClass,
    this.conflictingCoachClass,
  });

  bool get hasConflict => conflictingLaneClass != null || conflictingCoachClass != null;
}

Map<String, ClassConflictPair> computeAdminCalendarConflicts(List<GroupClass> classes) {
  if (classes.length < 2) return const {};
  final map = <String, ClassConflictPair>{};
  for (int i = 0; i < classes.length; i++) {
    final a = classes[i];
    final isUnassignedA = a.coachId == 'unassigned' ||
        a.coachId.isEmpty ||
        a.coachName.isEmpty ||
        a.coachName == 'Тренер не призначений' ||
        a.coachName.toLowerCase().contains('не призначен');

    GroupClass? conflictingLane;
    GroupClass? conflictingCoach;
    final aStart = a.branchStartTime;
    final aEnd = a.branchEndTime;

    bool isAnyLaneLabel(String lane) {
      final l = lane.trim().toLowerCase();
      return l.isEmpty ||
          l == 'будь-яка' ||
          l == 'beliebig' ||
          l == 'any' ||
          l == 'любая';
    }

    bool isWholePoolLabel(String lane) {
      final l = lane.trim().toLowerCase();
      return l == 'весь басейн' ||
          l == 'gesamtes becken' ||
          l == 'whole pool' ||
          l == 'весь бассейн';
    }

    for (int j = 0; j < classes.length; j++) {
      if (i == j) continue;
      final b = classes[j];
      final sameBranch = a.branchId == b.branchId;
      final bStart = b.branchStartTime;
      final bEnd = b.branchEndTime;
      final overlapsInBranch = sameBranch
          ? (bStart.isBefore(aEnd) && bEnd.isAfter(aStart))
          : (b.startTime.isBefore(a.endTime) && b.endTime.isAfter(a.startTime));
      if (!overlapsInBranch) continue;

      if (conflictingLane == null &&
          sameBranch &&
          a.poolId == b.poolId &&
          !isAnyLaneLabel(a.lane) &&
          !isAnyLaneLabel(b.lane)) {
        final isSameLane = a.lane.trim().toLowerCase() == b.lane.trim().toLowerCase();
        final wholePoolConflict = isWholePoolLabel(a.lane) || isWholePoolLabel(b.lane);
        if (isSameLane || wholePoolConflict) {
          conflictingLane = b;
        }
      }

      if (conflictingCoach == null &&
          !isUnassignedA &&
          a.coachId.isNotEmpty &&
          b.coachId.isNotEmpty &&
          a.coachId == b.coachId) {
        conflictingCoach = b;
      }

      if (conflictingLane != null && conflictingCoach != null) break;
    }

    if (conflictingLane != null || conflictingCoach != null) {
      map[a.id] = ClassConflictPair(
        conflictingLaneClass: conflictingLane,
        conflictingCoachClass: conflictingCoach,
      );
    }
  }
  return map;
}

class AdminCalendarClassCard extends ConsumerWidget {
  final GroupClass classItem;
  final AppThemeConfig currentTheme;
  final ClassConflictPair? conflictPair;

  const AdminCalendarClassCard({
    super.key,
    required this.classItem,
    required this.currentTheme,
    this.conflictPair,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = classItem;
    final localStart = c.branchStartTime;
    final localEnd = c.branchEndTime;
    final timeStr = '${localStart.hour.toString().padLeft(2, '0')}:${localStart.minute.toString().padLeft(2, '0')}';
    final endTimeStr = '${localEnd.hour.toString().padLeft(2, '0')}:${localEnd.minute.toString().padLeft(2, '0')}';
    final enrolledCount = c.enrolledChildIds.length;
    final progress = c.maxCapacity > 0 ? (enrolledCount / c.maxCapacity).clamp(0.0, 1.0) : 0.0;
    final spotsLeft = (c.maxCapacity - enrolledCount).clamp(0, c.maxCapacity);
    final isUnassigned = c.coachId == 'unassigned' ||
        c.coachId.isEmpty ||
        c.coachName.isEmpty ||
        c.coachName == 'Тренер не призначений' ||
        c.coachName.toLowerCase().contains('не призначен');

    final conflictingLaneClass = conflictPair?.conflictingLaneClass;
    final conflictingCoachClass = conflictPair?.conflictingCoachClass;
    final hasConflict = conflictPair?.hasConflict ?? false;
    final waitlistCount = ref.watch(
      adminBranchWaitlistCountsProvider.select((m) => m.value?[c.id] ?? 0),
    );

    return RepaintBoundary(
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: currentTheme.isDark
            ? null
            : (hasConflict
                ? null
                : const LinearGradient(
                    colors: [Colors.white, Color(0xFFF8FAFC)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )),
        color: currentTheme.isDark
            ? (hasConflict
                ? const Color(0xFF1E1424).withValues(alpha: 0.95)
                : const Color(0xFF0F2642).withValues(alpha: 0.85))
            : (hasConflict ? const Color(0xFFFFFBEB) : null),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: hasConflict
              ? const Color(0xFFF59E0B)
              : (currentTheme.isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                  : const Color(0xFFBAE6FD)),
          width: hasConflict ? 1.6 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: hasConflict
                ? const Color(0xFFF59E0B).withValues(alpha: currentTheme.isDark ? 0.30 : 0.15)
                : (currentTheme.isDark
                    ? Colors.black.withValues(alpha: 0.35)
                    : const Color(0xFF0284C7).withValues(alpha: 0.07)),
            blurRadius: hasConflict ? 14 : 12,
            offset: const Offset(0, 3),
          ),
          if (currentTheme.isDark && !hasConflict)
            BoxShadow(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.08),
              blurRadius: 16,
            ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            HapticFeedback.lightImpact();
            showCoachClassAttendeesSheet(context, c);
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: currentTheme.isDark
                                    ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                    : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.40),
                                width: 0.9,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                      .withValues(alpha: currentTheme.isDark ? 0.35 : 0.20),
                                  blurRadius: 6,
                                  offset: const Offset(0, 1.5),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(LucideIcons.clock, size: 11.5, color: Colors.white),
                                const SizedBox(width: 4.5),
                                Text(
                                  '$timeStr - $endTimeStr',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (c.lane.isNotEmpty && c.lane != 'Будь-яка')
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3.5),
                              decoration: BoxDecoration(
                                color: conflictingLaneClass != null
                                    ? const Color(0xFFEF4444).withValues(alpha: currentTheme.isDark ? 0.25 : 0.12)
                                    : (currentTheme.isDark
                                        ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                                        : const Color(0xFFE0F2FE)),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: conflictingLaneClass != null
                                      ? const Color(0xFFEF4444).withValues(alpha: currentTheme.isDark ? 0.60 : 0.45)
                                      : (currentTheme.isDark
                                          ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                                          : const Color(0xFFBAE6FD)),
                                  width: 1.1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    conflictingLaneClass != null ? LucideIcons.triangleAlert : LucideIcons.waves,
                                    color: conflictingLaneClass != null
                                        ? const Color(0xFFEF4444)
                                        : (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                                    size: 11,
                                  ),
                                  const SizedBox(width: 4.5),
                                  Flexible(
                                    child: Text(
                                      conflictingLaneClass != null
                                          ? '${BranchConfig.translatePoolOrLane(c.lane, context.locale.languageCode)} (${'admin.cal_duplicate_badge'.tr()})'
                                          : BranchConfig.translatePoolOrLane(c.lane, context.locale.languageCode),
                                      style: TextStyle(
                                        color: conflictingLaneClass != null
                                            ? const Color(0xFFEF4444)
                                            : (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (conflictingCoachClass != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B).withValues(alpha: currentTheme.isDark ? 0.25 : 0.12),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: const Color(0xFFF59E0B).withValues(alpha: currentTheme.isDark ? 0.60 : 0.45),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.triangleAlert, color: Color(0xFFF59E0B), size: 11),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      'admin.cal_duplicate_coach_badge'.tr(),
                                      style: const TextStyle(
                                        color: Color(0xFFF59E0B),
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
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
                    PopupMenuButton<String>(
                      icon: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: currentTheme.isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : const Color(0xFFF0F9FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: currentTheme.isDark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                                : const Color(0xFFBAE6FD),
                            width: 1,
                          ),
                        ),
                        child: Icon(
                          LucideIcons.moreHorizontal,
                          color: currentTheme.isDark ? const Color(0xFFB0D4EC) : const Color(0xFF0284C7),
                          size: 16,
                        ),
                      ),
                      color: currentTheme.isDark ? const Color(0xFF0C2238) : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: currentTheme.isDark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                              : const Color(0xFFBAE6FD),
                          width: 1.1,
                        ),
                      ),
                      onSelected: (value) async {
                        HapticFeedback.lightImpact();
                        if (value == 'attendees') {
                          showCoachClassAttendeesSheet(context, c);
                        } else if (value == 'edit') {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (context) => CreateClassSheet(
                              classToEdit: c,
                            ),
                          );
                        } else if (value == 'delete') {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              backgroundColor: currentTheme.isDark ? const Color(0xFF0C2238) : Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                                side: BorderSide(
                                  color: currentTheme.isDark
                                      ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                              title: Text(
                                'admin.cal_delete_title'.tr(),
                                style: TextStyle(color: currentTheme.textPrimary, fontWeight: FontWeight.bold),
                              ),
                              content: Text(
                                'admin.cal_delete_confirm'.tr(args: [c.localizedTitle(context.locale.languageCode)]),
                                style: TextStyle(color: currentTheme.textSecondary),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context, false),
                                  child: Text('admin.no'.tr(), style: TextStyle(color: currentTheme.textMuted)),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFF43F5E),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  onPressed: () => Navigator.pop(context, true),
                                  child: Text(
                                    'admin.yes_delete'.tr(),
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          );

                          if (confirm == true) {
                            final success = await ref.read(scheduleControllerProvider.notifier).deleteClass(c.id);
                            if (success) {
                              final admin = ref.read(authControllerProvider);
                              if (admin != null) {
                                await logAdminAction(
                                  'admin.cal_log_class_cancelled'.tr(namedArgs: {
                                    'title': c.title,
                                    'date': '${c.startTime.day}.${c.startTime.month}',
                                  }),
                                  admin.id,
                                );
                              }
                            }
                          }
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'attendees',
                          child: Row(
                            children: [
                              Icon(LucideIcons.users, size: 16, color: currentTheme.accentPrimary),
                              const SizedBox(width: 8),
                              Text(
                                'admin.cal_attendees_list'.tr(),
                                style: TextStyle(
                                  color: currentTheme.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              Icon(LucideIcons.pencil, size: 16, color: currentTheme.accentPrimary),
                              const SizedBox(width: 8),
                              Text(
                                'admin.cal_edit_class'.tr(),
                                style: TextStyle(
                                  color: currentTheme.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              const Icon(LucideIcons.trash2, size: 16, color: Color(0xFFFF3B30)),
                              const SizedBox(width: 8),
                              Text(
                                'admin.cal_cancel_class'.tr(),
                                style: const TextStyle(color: Color(0xFFFF3B30), fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  c.localizedTitle(context.locale.languageCode),
                  style: TextStyle(
                    color: currentTheme.isDark ? Colors.white : currentTheme.textPrimary,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.2,
                  ),
                ),
                if (hasConflict) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: currentTheme.isDark ? 0.16 : 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFEF4444).withValues(alpha: currentTheme.isDark ? 0.45 : 0.30),
                        width: 1.1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 1.5),
                              child: Icon(LucideIcons.triangleAlert, color: Color(0xFFEF4444), size: 15),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                conflictingLaneClass != null
                                    ? 'admin.cal_conflict_lane_msg'.tr(namedArgs: {
                                        'lane': BranchConfig.translatePoolOrLane(c.lane, context.locale.languageCode),
                                        'title': conflictingLaneClass.localizedTitle(context.locale.languageCode),
                                        'coach': conflictingLaneClass.coachName.isNotEmpty
                                            ? conflictingLaneClass.coachName
                                            : 'admin.coach_unassigned'.tr(),
                                      })
                                    : 'admin.cal_conflict_coach_msg'.tr(namedArgs: {
                                        'coach': c.coachName,
                                        'title': conflictingCoachClass != null
                                            ? conflictingCoachClass.localizedTitle(context.locale.languageCode)
                                            : '',
                                      }),
                                style: TextStyle(
                                  color: currentTheme.isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    backgroundColor: currentTheme.isDark ? const Color(0xFF0F1E32) : Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                    title: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: const Icon(LucideIcons.trash2, color: Color(0xFFEF4444), size: 20),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'admin.cal_delete_duplicate_title'.tr(),
                                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                      ],
                                    ),
                                    content: Text(
                                      'admin.cal_delete_duplicate_confirm'.tr(namedArgs: {
                                        'title': c.localizedTitle(context.locale.languageCode),
                                        'coach': c.coachName.isNotEmpty ? c.coachName : 'admin.coach_unassigned'.tr(),
                                        'lane': BranchConfig.translatePoolOrLane(c.lane, context.locale.languageCode),
                                      }),
                                      style: TextStyle(fontSize: 14, color: currentTheme.textSecondary),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(ctx, false),
                                        child: Text('admin.cancel'.tr(), style: TextStyle(color: currentTheme.textSecondary)),
                                      ),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFFEF4444),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                        ),
                                        onPressed: () => Navigator.pop(ctx, true),
                                        child: Text(
                                          'common.delete'.tr(),
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  final success = await ref.read(scheduleControllerProvider.notifier).deleteClass(c.id);
                                  if (success) {
                                    final admin = ref.read(authControllerProvider);
                                    if (admin != null) {
                                      await logAdminAction(
                                        'admin.cal_log_duplicate_deleted'.tr(namedArgs: {
                                          'title': c.title,
                                          'lane': c.lane,
                                        }),
                                        admin.id,
                                      );
                                    }
                                  }
                                }
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEF4444).withValues(alpha: currentTheme.isDark ? 0.30 : 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(0xFFEF4444).withValues(alpha: 0.55),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(LucideIcons.trash2, color: Color(0xFFEF4444), size: 13),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        'admin.cal_delete_this_duplicate_btn'.tr(),
                                        style: const TextStyle(
                                          color: Color(0xFFEF4444),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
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
                ],
                const SizedBox(height: 9),

                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (isUnassigned)
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              HapticFeedback.lightImpact();
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.transparent,
                                builder: (context) => CreateClassSheet(
                                  classToEdit: c,
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFD97706).withValues(alpha: currentTheme.isDark ? 0.22 : 0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: const Color(0xFFF59E0B).withValues(alpha: currentTheme.isDark ? 0.55 : 0.35),
                                  width: 1.1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.userX, color: Color(0xFFF59E0B), size: 12),
                                  const SizedBox(width: 4.5),
                                  Flexible(
                                    child: Text(
                                      'admin.no_coach_edit'.tr(),
                                      style: const TextStyle(
                                        color: Color(0xFFF59E0B),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      else if (c.coachName.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: currentTheme.isDark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.14)
                                : const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: currentTheme.isDark
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                                  : const Color(0xFFBAE6FD),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.award,
                                color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                size: 12,
                              ),
                              const SizedBox(width: 5),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: MediaQuery.sizeOf(context).width * 0.45,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    c.coachName.replaceFirst(ClassConflictPair.coachPrefixRegex, ''),
                                    style: TextStyle(
                                      color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    maxLines: 1,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.users,
                            color: currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                            size: 13,
                          ),
                          const SizedBox(width: 4.5),
                          Flexible(
                            child: Text(
                              '$enrolledCount/${c.maxCapacity} • ${spotsLeft > 0 ? 'admin.cal_spots_free_inline'.tr(namedArgs: {'count': '$spotsLeft'}) : 'admin.cal_spots_full_inline'.tr()}',
                              style: TextStyle(
                                color: spotsLeft == 0
                                    ? const Color(0xFFF43F5E)
                                    : (currentTheme.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A)),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (waitlistCount > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B).withValues(
                              alpha: currentTheme.isDark ? 0.18 : 0.12,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
                              width: 0.9,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.bellRing,
                                size: 11.5,
                                color: currentTheme.isDark
                                    ? const Color(0xFFFBBF24)
                                    : const Color(0xFFD97706),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'waitlist.admin_badge'.tr(
                                  namedArgs: {'count': '$waitlistCount'},
                                ),
                                style: TextStyle(
                                  color: currentTheme.isDark
                                      ? const Color(0xFFFDE68A)
                                      : const Color(0xFF92400E),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: Stack(
                    children: [
                      Container(
                        height: 5,
                        width: double.infinity,
                        color: currentTheme.isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : const Color(0xFFE0F2FE),
                      ),
                      FractionallySizedBox(
                        widthFactor: progress,
                        child: Container(
                          height: 5,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            gradient: LinearGradient(
                              colors: progress >= 1.0
                                  ? const [Color(0xFFF43F5E), Color(0xFFE11D48)]
                                  : progress >= 0.75
                                      ? const [Color(0xFFF59E0B), Color(0xFFD97706)]
                                      : (currentTheme.isDark
                                          ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                          : const [Color(0xFF0284C7), Color(0xFF0369A1)]),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: (progress >= 1.0
                                        ? const Color(0xFFF43F5E)
                                        : (progress >= 0.75
                                            ? const Color(0xFFF59E0B)
                                            : (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))))
                                    .withValues(alpha: currentTheme.isDark ? 0.45 : 0.22),
                                blurRadius: 4,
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
      ),
    ),
    );
  }
}

