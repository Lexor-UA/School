import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/coach/presentation/coach_dashboard.dart';
import 'package:swimming_school_app/features/coach/presentation/qr_scanner_screen.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';
import 'package:swimming_school_app/features/tenancy/utils/branch_timezone_helper.dart';

class CoachJournalTab extends ConsumerStatefulWidget {
  const CoachJournalTab({super.key});

  @override
  ConsumerState<CoachJournalTab> createState() => _CoachJournalTabState();
}

class _CoachJournalTabState extends ConsumerState<CoachJournalTab> {
  List<Child> _enrolledChildren = [];
  bool _isLoadingChildren = false;
  late DateTime _selectedDate;
  bool _onlyMyClasses = true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _formatDateShort(DateTime date) {
    final months = [
      '',
      'months.short_jan'.tr(),
      'months.short_feb'.tr(),
      'months.short_mar'.tr(),
      'months.short_apr'.tr(),
      'months.short_may'.tr(),
      'months.short_jun'.tr(),
      'months.short_jul'.tr(),
      'months.short_aug'.tr(),
      'months.short_sep'.tr(),
      'months.short_oct'.tr(),
      'months.short_nov'.tr(),
      'months.short_dec'.tr(),
    ];
    return '${date.day} ${months[date.month]}';
  }

  Future<void> _fetchChildren(List<String> childIds, [String? classId]) async {
    if (childIds.isEmpty) {
      if (mounted) setState(() => _enrolledChildren = []);
      return;
    }

    setState(() => _isLoadingChildren = true);
    try {
      final uniqueIds = childIds.toSet().toList();
      final List<Child> children = [];
      final Set<String> foundIds = {};

      for (var i = 0; i < uniqueIds.length; i += 30) {
        final chunk = uniqueIds.sublist(
          i,
          i + 30 > uniqueIds.length ? uniqueIds.length : i + 30,
        );
        final snapshot = await FirebaseFirestore.instance
            .collection('children')
            .where(FieldPath.documentId, whereIn: chunk)
            .get();

        for (final doc in snapshot.docs) {
          final child = Child.fromJson({'id': doc.id, ...doc.data()});
          children.add(child);
          foundIds.add(child.id);
        }
      }

      final missingIds = uniqueIds
          .where((id) => !foundIds.contains(id))
          .toList();

      if (missingIds.isNotEmpty) {
        for (var i = 0; i < missingIds.length; i += 30) {
          final chunk = missingIds.sublist(
            i,
            i + 30 > missingIds.length ? missingIds.length : i + 30,
          );
          final userSnapshot = await FirebaseFirestore.instance
              .collection('users')
              .where(FieldPath.documentId, whereIn: chunk)
              .get();

          for (final doc in userSnapshot.docs) {
            final data = doc.data();
            final rawBirth = data['birthDate'];
            DateTime? birthDate;
            if (rawBirth is Timestamp) {
              birthDate = rawBirth.toDate();
            } else if (rawBirth is String) {
              birthDate = DateTime.tryParse(rawBirth);
            }
            children.add(
              Child(
                id: doc.id,
                parentId: '',
                name: (data['name'] as String?)?.trim().isNotEmpty == true
                    ? (data['name'] as String).trim()
                    : 'admin.client_fallback'.tr(),
                age: (data['age'] as num?)?.toInt(),
                birthDate: birthDate,
                colorHex: '0xFF00E5FF',
              ),
            );
            foundIds.add(doc.id);
          }
        }
      }

      for (final orphanId in uniqueIds) {
        if (!foundIds.contains(orphanId)) {
          children.add(
            Child(
              id: orphanId,
              parentId: '',
              name: 'coach.student_role'.tr(),
              colorHex: '0xFF94A3B8',
            ),
          );
        }
      }

      if (mounted) {
        setState(() {
          _enrolledChildren = children;
          _isLoadingChildren = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching children: $e');
      if (mounted) setState(() => _isLoadingChildren = false);
    }
  }

  Future<void> _toggleAttendance(GroupClass gClass, String childId) async {
    final user = ref.read(authControllerProvider);
    final isMyClass =
        user != null &&
        (user.id == gClass.coachId ||
            user.name.trim().toLowerCase() ==
                gClass.coachName.trim().toLowerCase() ||
            user.role == UserRole.admin ||
            user.role == UserRole.owner ||
            user.role == UserRole.superAdmin);

    if (user != null && user.role == UserRole.coach) {
      final coachBranch = user.branchId;
      final coachBranches = user.branchIds;
      final hasBranchAccess =
          coachBranch.isEmpty ||
          gClass.branchId.isEmpty ||
          coachBranch == gClass.branchId ||
          coachBranches.contains(gClass.branchId);
      final classHasAssignedCoach =
          gClass.coachId.trim().isNotEmpty &&
          gClass.coachId.trim().toLowerCase() != 'unassigned';
      final hasAccess =
          hasBranchAccess && (!classHasAssignedCoach || isMyClass);
      if (!hasAccess) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('coach.no_access_other_branch'.tr()),
              backgroundColor: Colors.redAccent,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      final nowInBranch = BranchTimezoneHelper.toBranchLocalTime(
        DateTime.now().toUtc(),
        gClass.timezone.isNotEmpty ? gClass.timezone : gClass.branchId,
      );
      final classLocal = gClass.branchStartTime;
      final classDateOnly = DateTime(
        classLocal.year,
        classLocal.month,
        classLocal.day,
      );
      final todayDateOnly = DateTime(
        nowInBranch.year,
        nowInBranch.month,
        nowInBranch.day,
      );
      if (classDateOnly.isAfter(todayDateOnly)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('coach.future_attendance_forbidden'.tr()),
              backgroundColor: Colors.orangeAccent,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }
    }

    HapticFeedback.selectionClick();
    final isAttended = gClass.attendedChildIds.contains(childId);
    final newAttended = isAttended
        ? (List<String>.from(gClass.attendedChildIds)..remove(childId))
        : (List<String>.from(gClass.attendedChildIds)..add(childId));

    try {
      final classDocRef = FirebaseFirestore.instance
          .collection('classes')
          .doc(gClass.id);
      final docSnap = await classDocRef.get();
      if (docSnap.exists) {
        await classDocRef.update({
          'attendedChildIds': isAttended
              ? FieldValue.arrayRemove([childId])
              : FieldValue.arrayUnion([childId]),
        });
      } else if (!gClass.id.startsWith('seed_') &&
          !gClass.enrolledChildIds.contains('demo_child_1')) {
        final classData = {
          'id': gClass.id,
          'title': gClass.title,
          'category': gClass.category,
          'startTime': gClass.startTime.toIso8601String(),
          'endTime': gClass.endTime.toIso8601String(),
          'coachId': gClass.coachId,
          'coachName': gClass.coachName,
          'lane': gClass.lane,
          'maxCapacity': gClass.maxCapacity,
          'enrolledChildIds': gClass.enrolledChildIds,
          'attendedChildIds': newAttended,
          'branchId': gClass.branchId,
          'organizationId': gClass.organizationId,
          'timezone': gClass.timezone,
          'locationId': gClass.locationId,
          'poolId': gClass.poolId,
        };
        await classDocRef.set(classData, SetOptions(merge: true));
      }

      if (ScheduleController.cachedClasses != null) {
        ScheduleController.cachedClasses = ScheduleController.cachedClasses!
            .map((c) {
              if (c.id == gClass.id) {
                return c.copyWith(attendedChildIds: newAttended);
              }
              return c;
            })
            .toList();
      }
      ref.invalidate(scheduleControllerProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAttended
                  ? 'coach.attendance_unmarked'.tr()
                  : 'coach.attendance_marked'.tr(),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            backgroundColor: isAttended
                ? const Color(0xFF334155)
                : const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error toggling attendance: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'coach.attendance_save_error'.tr(
                namedArgs: {'error': 'common.retry'.tr()},
              ),
            ),
            backgroundColor: const Color(0xFFE11D48),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _buildDatePill(
    String label,
    DateTime targetDate,
    bool isSelected,
    AppThemeConfig themeConfig,
  ) {
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedDate = DateTime(
            targetDate.year,
            targetDate.month,
            targetDate.day,
          );
          _enrolledChildren = [];
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(
                  colors: themeConfig.isDark
                      ? [const Color(0xFF0EA5E9), const Color(0xFF0284C7)]
                      : [const Color(0xFF0284C7), const Color(0xFF0369A1)],
                )
              : null,
          color: isSelected
              ? null
              : (themeConfig.isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? Colors.transparent
                : (themeConfig.isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : const Color(0xFFBAE6FD)),
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color:
                        (themeConfig.isDark
                                ? const Color(0xFF38BDF8)
                                : const Color(0xFF0284C7))
                            .withValues(alpha: 0.35),
                    blurRadius: 10,
                  ),
                ]
              : [
                  if (!themeConfig.isDark)
                    BoxShadow(
                      color: const Color(0xFF003B73).withValues(alpha: 0.04),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                ],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? Colors.white
                : (themeConfig.isDark
                      ? themeConfig.textPrimary
                      : const Color(0xFF475569)),
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheduleAsync = ref.watch(scheduleControllerProvider);
    final selectedClassId = ref.watch(selectedCoachClassIdProvider);
    final themeConfig = ref.watch(appThemeControllerProvider);
    final user = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: scheduleAsync.when(
        data: (allClasses) {
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final yesterday = today.subtract(const Duration(days: 1));
          final tomorrow = today.add(const Duration(days: 1));

          final coachBranch = user?.branchId ?? 'kyiv';
          final coachBranches = user?.branchIds ?? [coachBranch];
          final branchClasses = user != null
              ? allClasses
                    .where(
                      (c) =>
                          c.branchId == coachBranch ||
                          coachBranches.contains(c.branchId),
                    )
                    .toList()
              : allClasses;

          // 1. Filter by selected day
          final dayClasses =
              branchClasses.where((c) {
                final classDate = DateTime(
                  c.branchStartTime.year,
                  c.branchStartTime.month,
                  c.branchStartTime.day,
                );
                return _isSameDay(classDate, _selectedDate);
              }).toList()..sort(
                (a, b) => a.branchStartTime.compareTo(b.branchStartTime),
              );

          // 2. Filter by coach if _onlyMyClasses is active
          final myClasses = dayClasses
              .where((c) => isClassForCoach(c, user))
              .toList();

          final effectiveClasses = _onlyMyClasses ? myClasses : dayClasses;

          // Determine active class
          GroupClass? activeClass;
          if (effectiveClasses.isNotEmpty) {
            activeClass = effectiveClasses.firstWhere(
              (c) => c.id == selectedClassId,
              orElse: () => effectiveClasses.first,
            );

            if (selectedClassId != activeClass.id) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                ref
                    .read(selectedCoachClassIdProvider.notifier)
                    .setClassId(activeClass!.id);
                _fetchChildren(activeClass.enrolledChildIds, activeClass.id);
              });
            } else if (_enrolledChildren.isEmpty &&
                activeClass.enrolledChildIds.isNotEmpty &&
                !_isLoadingChildren) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _fetchChildren(activeClass!.enrolledChildIds, activeClass.id);
              });
            }
          }

          final presentCount = activeClass?.attendedChildIds.length ?? 0;
          final enrolledCount = activeClass?.enrolledChildIds.length ?? 0;

          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // Top Class Selector & Action Header
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Header Bar: Frosted back button + Live status badge + Title
                      Row(
                        children: [
                          if (Navigator.canPop(context)) ...[
                            GestureDetector(
                              onTap: () => Navigator.pop(context),
                              child: Container(
                                width: 42,
                                height: 42,
                                margin: const EdgeInsets.only(right: 14),
                                decoration: BoxDecoration(
                                  color: themeConfig.isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : Colors.white.withValues(alpha: 0.90),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: themeConfig.isDark
                                        ? const Color(
                                            0xFF38BDF8,
                                          ).withValues(alpha: 0.35)
                                        : const Color(
                                            0xFF0284C7,
                                          ).withValues(alpha: 0.25),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          (themeConfig.isDark
                                                  ? const Color(0xFF38BDF8)
                                                  : const Color(0xFF003B73))
                                              .withValues(
                                                alpha: themeConfig.isDark
                                                    ? 0.15
                                                    : 0.08,
                                              ),
                                      blurRadius: 10,
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: Icon(
                                    LucideIcons.arrowLeft,
                                    color: themeConfig.textPrimary,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF10B981),
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(
                                              0xFF10B981,
                                            ).withValues(alpha: 0.8),
                                            blurRadius: 6,
                                            spreadRadius: 1,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'coach.journal_badge'.tr(),
                                      style: TextStyle(
                                        color: themeConfig.isDark
                                            ? const Color(0xFF38BDF8)
                                            : const Color(0xFF0284C7),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'coach.journal_heading'.tr(),
                                  style: TextStyle(
                                    color: themeConfig.textPrimary,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // 2. Date Selector Bar & Filter Toggle
                      Row(
                        children: [
                          // Day Pills: Yesterday, Today, Tomorrow
                          _buildDatePill(
                            'common.yesterday'.tr(),
                            yesterday,
                            _isSameDay(_selectedDate, yesterday),
                            themeConfig,
                          ),
                          const SizedBox(width: 8),
                          _buildDatePill(
                            'common.today'.tr(),
                            today,
                            _isSameDay(_selectedDate, today),
                            themeConfig,
                          ),
                          const SizedBox(width: 8),
                          _buildDatePill(
                            'common.tomorrow'.tr(),
                            tomorrow,
                            _isSameDay(_selectedDate, tomorrow),
                            themeConfig,
                          ),
                          const SizedBox(width: 8),
                          // Calendar custom date button
                          GestureDetector(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _selectedDate,
                                firstDate: DateTime(2023),
                                lastDate: DateTime(2030),
                                builder: (context, child) {
                                  return Theme(
                                    data: Theme.of(context).copyWith(
                                      colorScheme: themeConfig.isDark
                                          ? const ColorScheme.dark(
                                              primary: Color(0xFF38BDF8),
                                              surface: Color(0xFF0B1E36),
                                            )
                                          : const ColorScheme.light(
                                              primary: Color(0xFF0284C7),
                                              surface: Colors.white,
                                            ),
                                    ),
                                    child: child!,
                                  );
                                },
                              );
                              if (picked != null) {
                                setState(() {
                                  _selectedDate = DateTime(
                                    picked.year,
                                    picked.month,
                                    picked.day,
                                  );
                                  _enrolledChildren = [];
                                });
                              }
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                gradient:
                                    (!_isSameDay(_selectedDate, yesterday) &&
                                        !_isSameDay(_selectedDate, today) &&
                                        !_isSameDay(_selectedDate, tomorrow))
                                    ? LinearGradient(
                                        colors: themeConfig.isDark
                                            ? [
                                                const Color(0xFF0EA5E9),
                                                const Color(0xFF0284C7),
                                              ]
                                            : [
                                                const Color(0xFF0284C7),
                                                const Color(0xFF0369A1),
                                              ],
                                      )
                                    : null,
                                color:
                                    (!_isSameDay(_selectedDate, yesterday) &&
                                        !_isSameDay(_selectedDate, today) &&
                                        !_isSameDay(_selectedDate, tomorrow))
                                    ? null
                                    : (themeConfig.isDark
                                          ? Colors.white.withValues(alpha: 0.08)
                                          : Colors.white),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color:
                                      (!_isSameDay(_selectedDate, yesterday) &&
                                          !_isSameDay(_selectedDate, today) &&
                                          !_isSameDay(_selectedDate, tomorrow))
                                      ? Colors.transparent
                                      : (themeConfig.isDark
                                            ? Colors.white.withValues(
                                                alpha: 0.12,
                                              )
                                            : const Color(0xFFBAE6FD)),
                                ),
                                boxShadow:
                                    (!_isSameDay(_selectedDate, yesterday) &&
                                        !_isSameDay(_selectedDate, today) &&
                                        !_isSameDay(_selectedDate, tomorrow))
                                    ? [
                                        BoxShadow(
                                          color:
                                              (themeConfig.isDark
                                                      ? const Color(0xFF38BDF8)
                                                      : const Color(0xFF0284C7))
                                                  .withValues(alpha: 0.35),
                                          blurRadius: 10,
                                        ),
                                      ]
                                    : [
                                        if (!themeConfig.isDark)
                                          BoxShadow(
                                            color: const Color(
                                              0xFF003B73,
                                            ).withValues(alpha: 0.04),
                                            blurRadius: 4,
                                            offset: const Offset(0, 1),
                                          ),
                                      ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.calendar,
                                    size: 15,
                                    color:
                                        (!_isSameDay(
                                              _selectedDate,
                                              yesterday,
                                            ) &&
                                            !_isSameDay(_selectedDate, today) &&
                                            !_isSameDay(
                                              _selectedDate,
                                              tomorrow,
                                            ))
                                        ? Colors.white
                                        : (themeConfig.isDark
                                              ? themeConfig.textPrimary
                                              : const Color(0xFF475569)),
                                  ),
                                  if (!_isSameDay(_selectedDate, yesterday) &&
                                      !_isSameDay(_selectedDate, today) &&
                                      !_isSameDay(_selectedDate, tomorrow)) ...[
                                    const SizedBox(width: 5),
                                    Text(
                                      _formatDateShort(_selectedDate),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Coach Filter Toggle
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => setState(() => _onlyMyClasses = true),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: _onlyMyClasses
                                    ? (themeConfig.isDark
                                          ? const Color(
                                              0xFF38BDF8,
                                            ).withValues(alpha: 0.20)
                                          : const Color(0xFFE0F2FE))
                                    : (themeConfig.isDark
                                          ? Colors.transparent
                                          : Colors.white),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _onlyMyClasses
                                      ? (themeConfig.isDark
                                            ? const Color(0xFF38BDF8)
                                            : const Color(0xFFBAE6FD))
                                      : (themeConfig.isDark
                                            ? Colors.white.withValues(
                                                alpha: 0.10,
                                              )
                                            : const Color(0xFFBAE6FD)),
                                ),
                              ),
                              child: Text(
                                '${'coach.filter_my_classes'.tr()} (${myClasses.length})',
                                style: TextStyle(
                                  color: _onlyMyClasses
                                      ? (themeConfig.isDark
                                            ? const Color(0xFF38BDF8)
                                            : const Color(0xFF0284C7))
                                      : (themeConfig.isDark
                                            ? themeConfig.textSecondary
                                            : const Color(0xFF64748B)),
                                  fontSize: 11.5,
                                  fontWeight: _onlyMyClasses
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => setState(() => _onlyMyClasses = false),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: !_onlyMyClasses
                                    ? (themeConfig.isDark
                                          ? const Color(
                                              0xFF38BDF8,
                                            ).withValues(alpha: 0.20)
                                          : const Color(0xFFE0F2FE))
                                    : (themeConfig.isDark
                                          ? Colors.transparent
                                          : Colors.white),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: !_onlyMyClasses
                                      ? (themeConfig.isDark
                                            ? const Color(0xFF38BDF8)
                                            : const Color(0xFFBAE6FD))
                                      : (themeConfig.isDark
                                            ? Colors.white.withValues(
                                                alpha: 0.10,
                                              )
                                            : const Color(0xFFBAE6FD)),
                                ),
                              ),
                              child: Text(
                                'coach.all_pool_classes_count'.tr(
                                  args: ['${dayClasses.length}'],
                                ),
                                style: TextStyle(
                                  color: !_onlyMyClasses
                                      ? (themeConfig.isDark
                                            ? const Color(0xFF38BDF8)
                                            : const Color(0xFF0284C7))
                                      : (themeConfig.isDark
                                            ? themeConfig.textSecondary
                                            : const Color(0xFF64748B)),
                                  fontSize: 11.5,
                                  fontWeight: !_onlyMyClasses
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // 3. Horizontal Class Ribbon on Selected Day
                      if (effectiveClasses.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: themeConfig.isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: themeConfig.isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : const Color(
                                      0xFF0284C7,
                                    ).withValues(alpha: 0.18),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    (themeConfig.isDark
                                            ? Colors.black
                                            : const Color(0xFF003B73))
                                        .withValues(alpha: 0.05),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              Icon(
                                LucideIcons.calendarX,
                                size: 36,
                                color: themeConfig.isDark
                                    ? const Color(0xFF38BDF8)
                                    : const Color(0xFF0284C7),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _onlyMyClasses
                                    ? 'coach.no_my_classes_on_date'.tr(
                                        args: [_formatDateShort(_selectedDate)],
                                      )
                                    : 'coach.no_pool_classes_on_date'.tr(
                                        args: [_formatDateShort(_selectedDate)],
                                      ),
                                style: TextStyle(
                                  color: themeConfig.textPrimary,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              if (_onlyMyClasses && dayClasses.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      setState(() => _onlyMyClasses = false),
                                  icon: const Icon(LucideIcons.eye, size: 15),
                                  label: Text(
                                    'coach.show_other_coaches_classes_count'.tr(
                                      args: ['${dayClasses.length}'],
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: themeConfig.isDark
                                        ? const Color(0xFF38BDF8)
                                        : const Color(0xFF0284C7),
                                    side: BorderSide(
                                      color: themeConfig.isDark
                                          ? const Color(0xFF38BDF8)
                                          : const Color(0xFF0284C7),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        )
                      else
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            children: effectiveClasses.map((c) {
                              final isSel = activeClass?.id == c.id;
                              final timeStr =
                                  '${c.branchStartTime.hour.toString().padLeft(2, '0')}:${c.branchStartTime.minute.toString().padLeft(2, '0')}';
                              final isGym =
                                  c.category.toLowerCase().contains('gym') ||
                                  c.title.toLowerCase().contains('gym') ||
                                  RegExp(
                                    r'\u0437\u0430\u043b',
                                    caseSensitive: false,
                                  ).hasMatch(c.title);
                              final sportIcon = isGym ? '🏋️' : '🏊';
                              final count = c.enrolledChildIds.length;

                              return GestureDetector(
                                onTap: () {
                                  ref
                                      .read(
                                        selectedCoachClassIdProvider.notifier,
                                      )
                                      .setClassId(c.id);
                                  _fetchChildren(c.enrolledChildIds, c.id);
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  width: effectiveClasses.length == 1
                                      ? 320
                                      : 210,
                                  margin: const EdgeInsets.only(right: 12),
                                  padding: const EdgeInsets.all(13),
                                  decoration: BoxDecoration(
                                    gradient: isSel
                                        ? LinearGradient(
                                            colors: themeConfig.isDark
                                                ? [
                                                    const Color(
                                                      0xFF38BDF8,
                                                    ).withValues(alpha: 0.32),
                                                    const Color(
                                                      0xFF0284C7,
                                                    ).withValues(alpha: 0.20),
                                                  ]
                                                : [
                                                    const Color(0xFFF0F9FF),
                                                    Colors.white,
                                                  ],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          )
                                        : null,
                                    color: isSel
                                        ? null
                                        : (themeConfig.isDark
                                              ? Colors.white.withValues(
                                                  alpha: 0.06,
                                                )
                                              : Colors.white),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: isSel
                                          ? (themeConfig.isDark
                                                ? const Color(0xFF38BDF8)
                                                : const Color(0xFF0284C7))
                                          : (themeConfig.isDark
                                                ? Colors.white.withValues(
                                                    alpha: 0.12,
                                                  )
                                                : const Color(0xFFBAE6FD)),
                                      width: isSel ? 1.8 : 1.0,
                                    ),
                                    boxShadow: isSel
                                        ? [
                                            BoxShadow(
                                              color:
                                                  (themeConfig.isDark
                                                          ? const Color(
                                                              0xFF38BDF8,
                                                            )
                                                          : const Color(
                                                              0xFF0284C7,
                                                            ))
                                                      .withValues(
                                                        alpha:
                                                            themeConfig.isDark
                                                            ? 0.30
                                                            : 0.18,
                                                      ),
                                              blurRadius: 14,
                                              offset: const Offset(0, 4),
                                            ),
                                          ]
                                        : [
                                            if (!themeConfig.isDark)
                                              BoxShadow(
                                                color: const Color(
                                                  0xFF003B73,
                                                ).withValues(alpha: 0.05),
                                                blurRadius: 8,
                                                offset: const Offset(0, 2),
                                              ),
                                          ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // Top row: Sport icon + Time + Active beacon
                                      Row(
                                        children: [
                                          Text(
                                            sportIcon,
                                            style: const TextStyle(
                                              fontSize: 16,
                                            ),
                                          ),
                                          const SizedBox(width: 7),
                                          Text(
                                            timeStr,
                                            style: TextStyle(
                                              color: isSel
                                                  ? (themeConfig.isDark
                                                        ? const Color(
                                                            0xFF38BDF8,
                                                          )
                                                        : const Color(
                                                            0xFF0284C7,
                                                          ))
                                                  : themeConfig.textPrimary,
                                              fontWeight: FontWeight.w900,
                                              fontSize: 14.5,
                                              letterSpacing: 0.3,
                                            ),
                                          ),
                                          const Spacer(),
                                          if (isSel)
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: BoxDecoration(
                                                color: themeConfig.isDark
                                                    ? const Color(0xFF38BDF8)
                                                    : const Color(0xFF0284C7),
                                                shape: BoxShape.circle,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color:
                                                        (themeConfig.isDark
                                                                ? const Color(
                                                                    0xFF38BDF8,
                                                                  )
                                                                : const Color(
                                                                    0xFF0284C7,
                                                                  ))
                                                            .withValues(
                                                              alpha: 0.9,
                                                            ),
                                                    blurRadius: 6,
                                                    spreadRadius: 1,
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      // Class title without truncation
                                      Text(
                                        c.localizedTitle(context.locale.languageCode),
                                        style: TextStyle(
                                          color: isSel
                                              ? (themeConfig.isDark
                                                    ? Colors.white
                                                    : const Color(0xFF0F172A))
                                              : themeConfig.textPrimary,
                                          fontSize: 13,
                                          fontWeight: isSel
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          height: 1.2,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      // Bottom row: Lane + Enrolled count badge
                                      Row(
                                        children: [
                                          if (c.lane.isNotEmpty) ...[
                                            Flexible(
                                              child: Text(
                                                BranchConfig.translatePoolOrLane(
                                                  c.lane,
                                                  context.locale.languageCode,
                                                ),
                                                style: TextStyle(
                                                  color: isSel
                                                      ? (themeConfig.isDark
                                                            ? Colors.white70
                                                            : const Color(
                                                                0xFF64748B,
                                                              ))
                                                      : themeConfig
                                                            .textSecondary,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                          ],
                                          const Spacer(),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isSel
                                                  ? (themeConfig.isDark
                                                        ? const Color(
                                                            0xFF38BDF8,
                                                          ).withValues(
                                                            alpha: 0.22,
                                                          )
                                                        : const Color(
                                                            0xFFE0F2FE,
                                                          ))
                                                  : (themeConfig.isDark
                                                        ? Colors.white
                                                              .withValues(
                                                                alpha: 0.08,
                                                              )
                                                        : const Color(
                                                            0xFFF1F5F9,
                                                          )),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: isSel
                                                    ? (themeConfig.isDark
                                                          ? const Color(
                                                              0xFF38BDF8,
                                                            ).withValues(
                                                              alpha: 0.35,
                                                            )
                                                          : const Color(
                                                              0xFFBAE6FD,
                                                            ))
                                                    : (themeConfig.isDark
                                                          ? Colors.white
                                                                .withValues(
                                                                  alpha: 0.08,
                                                                )
                                                          : const Color(
                                                              0xFFBAE6FD,
                                                            )),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  LucideIcons.users,
                                                  size: 11,
                                                  color: isSel
                                                      ? (themeConfig.isDark
                                                            ? const Color(
                                                                0xFF38BDF8,
                                                              )
                                                            : const Color(
                                                                0xFF0284C7,
                                                              ))
                                                      : themeConfig
                                                            .textSecondary,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  '$count',
                                                  style: TextStyle(
                                                    color: isSel
                                                        ? (themeConfig.isDark
                                                              ? const Color(
                                                                  0xFF38BDF8,
                                                                )
                                                              : const Color(
                                                                  0xFF0284C7,
                                                                ))
                                                        : themeConfig
                                                              .textSecondary,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w800,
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
                              );
                            }).toList(),
                          ),
                        ),

                      if (activeClass != null) ...[
                        const SizedBox(height: 18),

                        // 4. Cyber-Luxe Smart QR Scanner Card
                        Builder(
                          builder: (context) {
                            final selectedClass = activeClass!;
                            final isClassToday = _isSameDay(
                              selectedClass.branchStartTime,
                              DateTime.now(),
                            );
                            return GestureDetector(
                              onTap: () async {
                                if (!isClassToday) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Row(
                                        children: [
                                          const Icon(
                                            LucideIcons.calendarClock,
                                            color: Colors.white,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              'coach.scan_only_on_class_day_msg'
                                                  .tr(
                                                    args: [
                                                      _formatDateShort(
                                                        selectedClass
                                                            .branchStartTime,
                                                      ),
                                                    ],
                                                  ),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      backgroundColor: const Color(0xFFF59E0B),
                                      behavior: SnackBarBehavior.floating,
                                      duration: const Duration(seconds: 3),
                                    ),
                                  );
                                  return;
                                }

                                final updated = await Navigator.push<bool>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => QrScannerScreen(
                                      targetClass: selectedClass,
                                    ),
                                  ),
                                );

                                if (updated == true && mounted) {
                                  final doc = await FirebaseFirestore.instance
                                      .collection('classes')
                                      .doc(selectedClass.id)
                                      .get();
                                  if (doc.exists && mounted) {
                                    final updatedClass = GroupClass.fromJson({
                                      'id': doc.id,
                                      ...doc.data()!,
                                    });
                                    _fetchChildren(
                                      updatedClass.enrolledChildIds,
                                      updatedClass.id,
                                    );
                                  }
                                }
                              },
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: !isClassToday
                                        ? [
                                            (themeConfig.isDark
                                                    ? const Color(0xFF1E293B)
                                                    : const Color(0xFF64748B))
                                                .withValues(alpha: 0.9),
                                            (themeConfig.isDark
                                                    ? const Color(0xFF0F172A)
                                                    : const Color(0xFF475569))
                                                .withValues(alpha: 0.9),
                                          ]
                                        : (themeConfig.isDark
                                              ? const [
                                                  Color(0xFF0EA5E9),
                                                  Color(0xFF0284C7),
                                                ]
                                              : const [
                                                  Color(0xFF0284C7),
                                                  Color(0xFF0369A1),
                                                ]),
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          (!isClassToday
                                                  ? Colors.black
                                                  : (themeConfig.isDark
                                                        ? const Color(
                                                            0xFF38BDF8,
                                                          )
                                                        : const Color(
                                                            0xFF0284C7,
                                                          )))
                                              .withValues(
                                                alpha: themeConfig.isDark
                                                    ? 0.26
                                                    : 0.30,
                                              ),
                                      blurRadius: 18,
                                      offset: const Offset(0, 5),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 46,
                                      height: 46,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.22,
                                        ),
                                        borderRadius: BorderRadius.circular(15),
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: 0.4,
                                          ),
                                          width: 1.4,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: 0.12,
                                            ),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Center(
                                        child: Icon(
                                          !isClassToday
                                              ? LucideIcons.calendarClock
                                              : Icons.qr_code_scanner_rounded,
                                          color: Colors.white,
                                          size: 26,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            !isClassToday
                                                ? 'coach.scan_closed_caps'.tr()
                                                : 'coach.scan_pass_caps'.tr(),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w900,
                                              fontSize: 14.5,
                                              letterSpacing: 1.1,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            !isClassToday
                                                ? 'coach.available_on_class_day_short'
                                                      .tr(
                                                        args: [
                                                          _formatDateShort(
                                                            selectedClass
                                                                .branchStartTime,
                                                          ),
                                                        ],
                                                      )
                                                : 'coach.instant_poolside_checkin_sub'
                                                      .tr(),
                                            style: TextStyle(
                                              color: Colors.white.withValues(
                                                alpha: 0.85,
                                              ),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.18,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Center(
                                        child: Icon(
                                          !isClassToday
                                              ? LucideIcons.lock
                                              : LucideIcons.chevronRight,
                                          color: Colors.white,
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 18),

                        // 5. Attendance count header
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'coach.swimmers_list_count_caps'.tr(
                                args: ['${_enrolledChildren.length}'],
                              ),
                              style: TextStyle(
                                color: themeConfig.isDark
                                    ? Colors.white70
                                    : const Color(0xFF0369A1),
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.4,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: themeConfig.isDark
                                    ? const Color(
                                        0xFF10B981,
                                      ).withValues(alpha: 0.15)
                                    : Colors.white.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFF10B981).withValues(
                                    alpha: themeConfig.isDark ? 0.40 : 0.50,
                                  ),
                                  width: 1.0,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        (themeConfig.isDark
                                                ? const Color(0xFF10B981)
                                                : const Color(0xFF0284C7))
                                            .withValues(
                                              alpha: themeConfig.isDark
                                                  ? 0.12
                                                  : 0.08,
                                            ),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.check,
                                    size: 13,
                                    color: themeConfig.isDark
                                        ? const Color(0xFF10B981)
                                        : const Color(0xFF047857),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'coach.present_of_total'.tr(
                                      args: ['$presentCount', '$enrolledCount'],
                                    ),
                                    style: TextStyle(
                                      color: themeConfig.isDark
                                          ? const Color(0xFF10B981)
                                          : const Color(0xFF047857),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Enrolled Students List
              if (activeClass == null)
                const SliverToBoxAdapter(child: SizedBox(height: 60))
              else if (_isLoadingChildren)
                SliverToBoxAdapter(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(40),
                      child: CircularProgressIndicator(
                        color: themeConfig.accentPrimary,
                      ),
                    ),
                  ),
                )
              else if (_enrolledChildren.isEmpty)
                SliverToBoxAdapter(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 60),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 32,
                        ),
                        decoration: BoxDecoration(
                          color: themeConfig.isDark
                              ? Colors.white.withValues(alpha: 0.04)
                              : null,
                          gradient: themeConfig.isDark
                              ? null
                              : LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.white.withValues(alpha: 0.96),
                                    const Color(
                                      0xFFF0F9FF,
                                    ).withValues(alpha: 0.92),
                                  ],
                                ),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: themeConfig.isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : const Color(0xFFBAE6FD),
                            width: 1.1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  (themeConfig.isDark
                                          ? Colors.black
                                          : const Color(0xFF0284C7))
                                      .withValues(
                                        alpha: themeConfig.isDark ? 0.05 : 0.08,
                                      ),
                              blurRadius: 14,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 60,
                              height: 60,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color:
                                    (themeConfig.isDark
                                            ? const Color(0xFF38BDF8)
                                            : const Color(0xFF0284C7))
                                        .withValues(
                                          alpha: themeConfig.isDark
                                              ? 0.12
                                              : 0.10,
                                        ),
                                border: Border.all(
                                  color:
                                      (themeConfig.isDark
                                              ? const Color(0xFF38BDF8)
                                              : const Color(0xFF0284C7))
                                          .withValues(
                                            alpha: themeConfig.isDark
                                                ? 0.35
                                                : 0.40,
                                          ),
                                ),
                              ),
                              child: Center(
                                child: Icon(
                                  LucideIcons.users,
                                  color: themeConfig.isDark
                                      ? const Color(0xFF38BDF8)
                                      : const Color(0xFF0284C7),
                                  size: 28,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'coach.no_enrolled_students_for_class'.tr(),
                              style: TextStyle(
                                color: themeConfig.isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'coach.students_will_appear_after_booking_or_qr'
                                  .tr(),
                              style: TextStyle(
                                color: themeConfig.isDark
                                    ? Colors.white60
                                    : const Color(0xFF475569),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 260),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final child = _enrolledChildren[index];
                      final isPresent = activeClass!.attendedChildIds.contains(
                        child.id,
                      );
                      return _buildSwimmerCard(
                        child,
                        isPresent,
                        activeClass,
                        index,
                        themeConfig,
                      );
                    }, childCount: _enrolledChildren.length),
                  ),
                ),
            ],
          );
        },
        loading: () => Center(
          child: CircularProgressIndicator(color: themeConfig.accentPrimary),
        ),
        error: (_, _) => Center(
          child: Text(
            'coach.load_error'.tr(args: ['common.retry'.tr()]),
            style: TextStyle(color: themeConfig.textPrimary),
          ),
        ),
      ),
    );
  }

  Widget _buildSwimmerCard(
    Child child,
    bool isPresent,
    GroupClass gClass,
    int index,
    AppThemeConfig themeConfig,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isPresent
            ? (themeConfig.isDark
                  ? const Color(0xFF064E3B).withValues(alpha: 0.4)
                  : const Color(0xFFF0FDF4))
            : (themeConfig.isDark ? const Color(0xFF1E2638) : Colors.white),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isPresent
              ? const Color(0xFF10B981)
              : (themeConfig.isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFBAE6FD)),
          width: 1.1,
        ),
        boxShadow: isPresent
            ? [
                BoxShadow(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  blurRadius: 14,
                  spreadRadius: -1,
                ),
              ]
            : [
                if (!themeConfig.isDark)
                  BoxShadow(
                    color: const Color(0xFF003B73).withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
              ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            // Glowing swimmer avatar
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: isPresent
                      ? [const Color(0xFF10B981), const Color(0xFF047857)]
                      : (themeConfig.isDark
                            ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                            : const [Color(0xFF0284C7), Color(0xFF0369A1)]),
                ),
                boxShadow: [
                  BoxShadow(
                    color:
                        (isPresent
                                ? const Color(0xFF10B981)
                                : (themeConfig.isDark
                                      ? const Color(0xFF38BDF8)
                                      : const Color(0xFF0284C7)))
                            .withValues(alpha: 0.3),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  child.name.isNotEmpty ? child.name[0].toUpperCase() : '?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),

            const SizedBox(width: 14),

            // Name, level & XP
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    child.name,
                    style: TextStyle(
                      color: themeConfig.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if ((child.currentAge ?? child.age ?? 0) > 0) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: themeConfig.isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: themeConfig.isDark
                                  ? Colors.transparent
                                  : const Color(0xFFBAE6FD),
                            ),
                          ),
                          child: Text(
                            '${child.currentAge ?? child.age} ${'common.years_short'.tr()}',
                            style: TextStyle(
                              color: themeConfig.isDark
                                  ? const Color(0xFF38BDF8)
                                  : const Color(0xFF0284C7),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            // One-tap attendance check
            GestureDetector(
              onTap: () => _toggleAttendance(gClass, child.id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isPresent
                      ? const Color(0xFF10B981)
                      : (themeConfig.isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF0F9FF)),
                  shape: BoxShape.circle,
                  border: isPresent
                      ? null
                      : Border.all(
                          color: themeConfig.isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFBAE6FD),
                        ),
                  boxShadow: isPresent
                      ? [
                          const BoxShadow(
                            color: Color(0xFF10B981),
                            blurRadius: 10,
                            spreadRadius: 1,
                          ),
                        ]
                      : [],
                ),
                child: Icon(
                  isPresent ? LucideIcons.check : LucideIcons.userCheck,
                  color: isPresent
                      ? Colors.white
                      : (themeConfig.isDark
                            ? Colors.white70
                            : const Color(0xFF0284C7)),
                  size: 20,
                ),
              ),
            ),
          ],
        ),
      ),
    ).animate().fadeIn(delay: (index * 60).ms).slideX(begin: 0.05, end: 0);
  }
}
