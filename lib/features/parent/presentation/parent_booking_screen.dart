import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:collection/collection.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/theme/theme.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/presentation/widgets/class_waitlist_button.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_main.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_subscription_tab.dart';
import 'package:swimming_school_app/features/parent/presentation/graduate_child_sheet.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/shared/utils/app_snack_bar.dart';
import 'package:swimming_school_app/shared/widgets/animated_water_background.dart';
import 'package:swimming_school_app/shared/widgets/premium_shimmer_skeleton.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';

class ParentBookingScreen extends ConsumerStatefulWidget {
  final DateTime date;

  const ParentBookingScreen({super.key, required this.date});

  @override
  ConsumerState<ParentBookingScreen> createState() =>
      _ParentBookingScreenState();
}

class _ParentBookingScreenState extends ConsumerState<ParentBookingScreen> {
  GroupClass? selectedClass;
  String? selectedUserId;
  final List<String> _selectedSplitUserIds = [];
  bool isBooking = false;
  bool showSuccess = false;
  String bookedTargetName = '';

  @override
  Widget build(BuildContext context) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;

    if (showSuccess) {
      return _buildSuccessScreen(currentTheme);
    }

    final bool isSplitEmpty =
        selectedClass != null &&
        selectedClass!.isSplit &&
        selectedClass!.enrolledChildIds.isEmpty;
    final bool canConfirm = isSplitEmpty
        ? _selectedSplitUserIds.length == 2
        : (selectedClass != null && selectedUserId != null);

    return Scaffold(
      backgroundColor: currentTheme.scaffoldBg,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'parent.class_booking'.tr(),
            style: TextStyle(
              color: currentTheme.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        leading: IconButton(
          icon: Icon(
            LucideIcons.chevronLeft,
            color: currentTheme.textPrimary,
          ),
          onPressed: () => context.pop(),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 14),
            child: ThemeHeaderButton(size: 38),
          ),
        ],
      ),
      body: Stack(
        children: [
          const Positioned.fill(
            child: RepaintBoundary(child: AnimatedWaterBackground()),
          ),
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      if (selectedClass == null) ...[
                        Text(
                          'parent.available_classes_for'.tr(
                            args: [_formatDate(widget.date)],
                          ),
                          style: TextStyle(
                            color: currentTheme.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildAvailableClasses(isDark),
                      ] else ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'parent.selected_class'.tr(),
                                style: TextStyle(
                                  color: currentTheme.textSecondary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => setState(() {
                                selectedClass = null;
                                selectedUserId = null;
                                _selectedSplitUserIds.clear();
                              }),
                              child: Text(
                                'parent.change'.tr(),
                                style: TextStyle(
                                  color: currentTheme.accentPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        _buildSelectedClassCard(selectedClass!, isDark),
                        const SizedBox(height: 32),

                        // Step 2: Select Child / Participants
                        Text(
                          isSplitEmpty
                              ? 'parent.select_2_participants'.tr()
                              : 'parent.for_whom'.tr(),
                          style: TextStyle(
                            color: currentTheme.textSecondary,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildChildSelectionList(isDark),
                      ],
                    ],
                  ),
                ),

                // Step 3: Confirm Button
                if (selectedClass != null && (isSplitEmpty || selectedUserId != null))
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 10, 24, 20),
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: (isBooking || !canConfirm)
                              ? null
                              : _confirmBooking,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: canConfirm
                                ? (isDark
                                      ? const Color(0xFF0EA5E9)
                                      : const Color(0xFF0284C7))
                                : (isDark ? Colors.white12 : Colors.black12),
                            foregroundColor: canConfirm
                                ? Colors.white
                                : currentTheme.textMuted,
                            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: isBooking
                              ? const SizedBox(
                                  height: 24,
                                  width: 24,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 3,
                                  ),
                                )
                              : FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    isSplitEmpty
                                        ? (_selectedSplitUserIds.length == 2
                                              ? 'parent.confirm_record'.tr()
                                              : (_selectedSplitUserIds.isEmpty
                                                    ? 'parent.select_2_participants'.tr()
                                                    : 'parent.select_2nd_participant'
                                                          .tr()))
                                        : 'parent.confirm_record'.tr(),
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                        ),
                      ).animate().slideY(begin: 0.2, end: 0).fadeIn(),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvailableClasses(bool isDark) {
    return ref
        .watch(scheduleControllerProvider)
        .when(
          data: (classes) {
            final now = DateTime.now();
            final available = classes.where((c) {
              final bStart = c.branchStartTime;
              final isSameDay =
                  bStart.year == widget.date.year &&
                  bStart.month == widget.date.month &&
                  bStart.day == widget.date.day;
              return isSameDay && bStart.isAfter(now);
            }).toList();

            if (available.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: Column(
                    children: [
                      Icon(
                        LucideIcons.calendarOff,
                        size: 48,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'parent.no_classes_this_day'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return Column(
              children: available
                  .map((c) => _buildClassOptionCard(c, isDark))
                  .toList(),
            );
          },
          loading: () => PremiumListSkeleton(
            isDark: isDark,
            itemCount: 3,
            scrollable: false,
            padding: const EdgeInsets.only(top: 12),
            variant: SkeletonCardVariant.schedule,
          ),
          error: (e, st) => Center(
            child: Text(
              'common.error'.tr(),
              style: const TextStyle(color: Color(0xFFE11D48)),
            ),
          ),
        );
  }

  Widget _buildClassOptionCard(GroupClass c, bool isDark) {
    final bool isFull = c.enrolledChildIds.length >= c.maxCapacity;
    final bool canWaitlist = isFull && !c.isIndividual && c.maxCapacity > 1;
    final user = ref.watch(authControllerProvider);
    final children = ref.watch(childrenControllerProvider).value ?? const <Child>[];
    final family = ref.watch(familyStreamProvider).value;
    final langCode = context.locale.languageCode;
    final localizedTitle = SubscriptionPackageCatalog.localizeServiceName(
      c.title,
      langCode,
    );
    final localizedLane = c.lane.isNotEmpty
        ? BranchConfig.localizeLaneName(c.lane, langCode)
        : 'parent.main_pool'.tr();

    return GestureDetector(
      onTap: isFull
          ? null
          : () => setState(() {
              selectedClass = c;
              selectedUserId = null;
              _selectedSplitUserIds.clear();
            }),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : Colors.black.withValues(alpha: 0.05),
          ),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                spreadRadius: 1,
              ),
          ],
        ),
        child: Opacity(
          opacity: (isFull && !canWaitlist) ? 0.5 : 1.0,
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                      : const Color(0xFF0284C7).withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  '${c.branchStartTime.hour.toString().padLeft(2, '0')}:${c.branchStartTime.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFF38BDF8)
                        : AppTheme.primaryBlue,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      localizedTitle,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${'parent.places_left'.tr(args: [(c.maxCapacity - c.enrolledChildIds.length).toString()])} · $localizedLane',
                      style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black54,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              if (canWaitlist) ...[
                const SizedBox(width: 8),
                ClassWaitlistButton(
                  groupClass: c,
                  targetChildId: 'all',
                  user: user,
                  children: children,
                  family: family,
                ),
              ] else if (isFull)
                Text(
                  'parent.full'.tr(),
                  style: const TextStyle(
                    color: Color(0xFFE11D48),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                )
              else
                Icon(
                  LucideIcons.chevronRight,
                  color: isDark
                      ? const Color(0xFF38BDF8)
                      : AppTheme.primaryBlue,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedClassCard(GroupClass c, bool isDark) {
    final langCode = context.locale.languageCode;
    final localizedTitle = SubscriptionPackageCatalog.localizeServiceName(
      c.title,
      langCode,
    );
    final localizedLane = c.lane.isNotEmpty
        ? BranchConfig.localizeLaneName(c.lane, langCode)
        : 'parent.main_pool'.tr();

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF38BDF8).withValues(alpha: 0.08)
            : const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.28)
              : const Color(0xFFBAE6FD),
          width: 2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.checkCircle2,
                color: isDark ? const Color(0xFF38BDF8) : AppTheme.primaryBlue,
                size: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${c.branchStartTime.hour.toString().padLeft(2, '0')}:${c.branchStartTime.minute.toString().padLeft(2, '0')} · $localizedTitle',
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                LucideIcons.user,
                color: isDark ? Colors.white54 : Colors.black54,
                size: 16,
              ),
              const SizedBox(width: 8),
              Text(
                'parent.coach_prefix'.tr(namedArgs: {'name': c.coachName}),
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                LucideIcons.mapPin,
                color: isDark ? Colors.white54 : Colors.black54,
                size: 16,
              ),
              const SizedBox(width: 8),
              Text(
                localizedLane,
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ],
          ),
        ],
      ),
    ).animate().scale(duration: 300.ms, curve: Curves.easeOut);
  }

  Widget _buildChildSelectionList(bool isDark) {
    final user = ref.watch(authControllerProvider);
    final family = ref.watch(familyStreamProvider).value;
    final isChildClass = selectedClass?.isChildOnly ?? false;
    final isAdultClass = selectedClass?.isAdultOnly ?? false;
    final isSplitEmpty =
        selectedClass != null &&
        selectedClass!.isSplit &&
        selectedClass!.enrolledChildIds.isEmpty;

    return ref
        .watch(childrenControllerProvider)
        .when(
          data: (children) {
            final partnerId = user != null
                ? family?.getOtherParentId(user.id)
                : null;
            final partnerName = user != null
                ? (family?.getOtherParentName(user.id) ??
                      (partnerId != null
                          ? family?.parentNames[partnerId]
                          : null) ??
                      'parent.partner'.tr())
                : null;

            final showParent = user != null && !isChildClass;
            final showPartner =
                partnerId != null && partnerName != null && !isChildClass;
            final eligibleChildren = isAdultClass
                ? <Child>[]
                : children
                      .where(
                        (ch) =>
                            selectedClass?.isAgeCompatible(
                              selectedClass != null
                                  ? ch.ageAt(selectedClass!.startTime)
                                  : ch.currentAge,
                            ) ??
                            true,
                      )
                      .toList();

            if (!showParent && !showPartner && eligibleChildren.isEmpty) {
              final hasUnder6 = children.any((c) => (c.currentAge ?? 0) <= 5);
              final under6Msg =
                  (hasUnder6 &&
                      (selectedClass?.isGroup == true ||
                          selectedClass?.isSplit == true))
                  ? 'parent.under6_individual_only'.tr()
                  : null;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  under6Msg ??
                      (selectedClass?.ageRange != null
                          ? 'parent.children_age_mismatch'.tr(
                              namedArgs: {
                                'min': selectedClass!.ageRange!.$1.toString(),
                                'max': selectedClass!.ageRange!.$2.toString(),
                              },
                            )
                          : (isChildClass
                                ? 'parent.no_children_added_for_class'.tr()
                                : 'parent.no_available_participants'.tr())),
                  style: const TextStyle(
                    color: Colors.orangeAccent,
                    fontSize: 14,
                  ),
                  textAlign: TextAlign.center,
                ),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isSplitEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0284C7).withValues(alpha: 0.16)
                          : const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                            : const Color(0xFF38BDF8),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                                : const Color(
                                    0xFF0284C7,
                                  ).withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            LucideIcons.users,
                            color: isDark
                                ? const Color(0xFF38BDF8)
                                : const Color(0xFF0284C7),
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'parent.split_training_2_participants'.tr(),
                                style: TextStyle(
                                  color: isDark ? Colors.white : Colors.black87,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _selectedSplitUserIds.length == 2
                                    ? 'parent.split_2_of_2_selected'.tr()
                                    : 'parent.split_select_2_hint'.tr(
                                        args: [
                                          _selectedSplitUserIds.length
                                              .toString(),
                                        ],
                                      ),
                                style: TextStyle(
                                  color: _selectedSplitUserIds.length == 2
                                      ? const Color(0xFF10B981)
                                      : (isDark
                                            ? Colors.white70
                                            : Colors.black54),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (showParent)
                  _buildSelectionCard(
                    user.id,
                    '${user.name} (${'parent.me_short'.tr()})',
                    Colors.blue,
                    isDark,
                    true,
                    isSplitEmpty: isSplitEmpty,
                  ),
                if (showPartner)
                  _buildSelectionCard(
                    partnerId,
                    partnerName,
                    const Color(0xFFA78BFA),
                    isDark,
                    true,
                    isSplitEmpty: isSplitEmpty,
                  ),
                ...eligibleChildren.map((child) {
                  final ageStr = child.currentAge != null
                      ? ' (${child.currentAge} ${'parent.years_short'.tr()})'
                      : '';
                  return _buildSelectionCard(
                    child.id,
                    '${child.name}$ageStr',
                    Color(int.tryParse(child.colorHex) ?? 0xFF000000),
                    isDark,
                    false,
                    isSplitEmpty: isSplitEmpty,
                  );
                }),
              ],
            );
          },
          loading: () => const CircularProgressIndicator(),
          error: (e, st) => Text(
            'common.error'.tr(),
            style: const TextStyle(color: Color(0xFFE11D48)),
          ),
        );
  }

  Widget _buildSelectionCard(
    String id,
    String name,
    Color color,
    bool isDark,
    bool isParent, {
    bool isSplitEmpty = false,
  }) {
    final bool isSelected = isSplitEmpty
        ? _selectedSplitUserIds.contains(id)
        : (selectedUserId == id);
    final int splitIndex = isSplitEmpty
        ? _selectedSplitUserIds.indexOf(id)
        : -1;
    final String splitBadge = splitIndex == 0
        ? 'parent.participant_1'.tr()
        : (splitIndex == 1 ? 'parent.participant_2'.tr() : '');

    return GestureDetector(
      onTap: () {
        setState(() {
          if (isSplitEmpty) {
            if (isSelected) {
              _selectedSplitUserIds.remove(id);
            } else {
              if (_selectedSplitUserIds.length < 2) {
                _selectedSplitUserIds.add(id);
              } else {
                _selectedSplitUserIds[1] = id;
              }
            }
          } else {
            selectedUserId = id;
          }
        });
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.2)
              : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? (isDark ? const Color(0xFF38BDF8) : color)
                : (isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.05)),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            if (!isParent) ...[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: TextStyle(
                      color: color,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ] else ...[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Icon(LucideIcons.user, color: color, size: 24),
                ),
              ),
            ],
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                name,
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (isSplitEmpty && isSelected)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color:
                      (splitIndex == 0
                              ? (isDark
                                    ? const Color(0xFF38BDF8)
                                    : const Color(0xFF0284C7))
                              : (isDark
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF059669)))
                          .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: splitIndex == 0
                        ? (isDark
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF0284C7))
                        : (isDark
                              ? const Color(0xFF10B981)
                              : const Color(0xFF059669)),
                    width: 1,
                  ),
                ),
                child: Text(
                  splitBadge,
                  style: TextStyle(
                    color: splitIndex == 0
                        ? (isDark
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF0284C7))
                        : (isDark
                              ? const Color(0xFF10B981)
                              : const Color(0xFF059669)),
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            else if (isSelected)
              Icon(LucideIcons.checkCircle2, color: color)
            else
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              ),
          ],
        ),
      ),
    ).animate().fadeIn();
  }

  Future<void> _confirmBooking() async {
    if (selectedClass == null) return;
    final isSplitEmpty =
        selectedClass!.isSplit && selectedClass!.enrolledChildIds.isEmpty;
    if (isSplitEmpty && _selectedSplitUserIds.length < 2) return;
    if (!isSplitEmpty && selectedUserId == null) return;

    final user = ref.read(authControllerProvider);
    if (user == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final childrenAsync = ref.read(childrenControllerProvider);
    final children = childrenAsync.value ?? [];
    final family = ref.read(familyStreamProvider).value;
    final familyParentIds = (family != null && family.parentIds.isNotEmpty)
        ? family.parentIds
        : <String>[user.id];

    String getMemberName(String id) {
      if (id == user.id) return user.name;
      final partnerName = family?.parentNames[id];
      if (partnerName != null && partnerName.trim().isNotEmpty) {
        return partnerName.trim();
      }
      final ch = children.where((c) => c.id == id).firstOrNull;
      if (ch != null) return ch.name;
      return id;
    }

    if (selectedClass!.branchStartTime.isBefore(DateTime.now())) {
      AppSnackBar.showError(context, 'parent.class_already_ended'.tr());
      return;
    }

    final subscriptionController = ref.read(
      subscriptionControllerProvider.notifier,
    );

    if (isSplitEmpty) {
      final id1 = _selectedSplitUserIds[0];
      final id2 = _selectedSplitUserIds[1];
      final name1 = getMemberName(id1);
      final name2 = getMemberName(id2);
      final bothNames = '$name1 ${'common.and_conjunction'.tr()} $name2';

      // Check split subscription across linked family
      final userSubs = subscriptionController.getSubscriptionsForUser(
        user.id,
        familyUserIds: familyParentIds,
      );
      final splitSub = userSubs
          .where(
            (s) => s.isActive && !s.pendingApproval && s.remainingClasses > 0,
          )
          .firstWhereOrNull((s) => s.isSplitSubscription);
      final subscription = splitSub;

      if (subscription == null || subscription.remainingClasses <= 0) {
        final hasPendingSplit = ref
            .read(subscriptionControllerProvider)
            .any(
              (s) =>
                  familyParentIds.contains(s.userId) &&
                  s.pendingApproval &&
                  s.isSplitSubscription,
            );
        if (hasPendingSplit) {
          AppSnackBar.showWarning(
            context,
            'schedule.err_sub_pending_approval'.tr(),
          );
          return;
        }
        if (mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: isDark ? Colors.white12 : const Color(0xFFBAE6FD),
                ),
              ),
              title: Text(
                'parent.no_split_subscription_title'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  fontWeight: FontWeight.w800,
                ),
              ),
              content: Text(
                'parent.no_split_subscription_desc'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'admin.cancel'.tr(),
                    style: TextStyle(
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.pop(context);
                    ref.read(parentTabProvider.notifier).setTab(2);
                  },
                  child: Text(
                    'parent.buy_subscription_btn'.tr(),
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFF38BDF8)
                          : const Color(0xFF0284C7),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return;
      }

      if (subscription.expiryDate != null) {
        final endOfExpiryDay = DateTime(
          subscription.expiryDate!.year,
          subscription.expiryDate!.month,
          subscription.expiryDate!.day,
          23,
          59,
          59,
        );
        if (selectedClass!.branchStartTime.isAfter(endOfExpiryDay)) {
          final expiryStr = DateFormat(
            'dd.MM.yyyy',
          ).format(subscription.expiryDate!);
          final dateStr = DateFormat(
            'dd.MM.yyyy',
          ).format(selectedClass!.branchStartTime);
          AppSnackBar.showError(
            context,
            'parent.split_sub_expires_before_class'.tr(
              args: [expiryStr, dateStr],
            ),
          );
          return;
        }
      }

      // Age compatibility check for child attendees
      for (final uid in [id1, id2]) {
        final isUidAdult = uid == user.id || familyParentIds.contains(uid);
        if (!isUidAdult) {
          final child = children.where((c) => c.id == uid).firstOrNull;
          final childAge =
              child?.ageAt(selectedClass!.branchStartTime) ?? child?.currentAge;
          if (childAge != null && !selectedClass!.isAgeCompatible(childAge)) {
            final range = selectedClass!.ageRange;
            final msg = childAge >= 16 && selectedClass!.isChildOnly
                ? 'parent.child_16_plus_adult_required'.tr(
                    args: [child?.name ?? '', childAge.toString()],
                  )
                : (childAge <= 5
                      ? 'parent.child_under6_individual_only_named'.tr(
                          args: [child?.name ?? '', childAge.toString()],
                        )
                      : 'parent.child_age_mismatch_named'.tr(
                          args: [
                            child?.name ?? '',
                            childAge.toString(),
                            (range?.$1 ?? 0).toString(),
                            (range?.$2 ?? 0).toString(),
                          ],
                        ));
            AppSnackBar.showWarning(context, msg);
            return;
          }
        }
      }

      setState(() => isBooking = true);
      final result = await ref
          .read(scheduleControllerProvider.notifier)
          .bookClass(selectedClass!.id, id1, secondParticipantId: id2);

      if (mounted) {
        if (result.isSuccess) {
          setState(() {
            bookedTargetName = bothNames;
            isBooking = false;
            showSuccess = true;
          });
        } else {
          setState(() => isBooking = false);
          AppSnackBar.showError(context, result.message);
        }
      }
      return;
    }

    // Standard non-split booking
    final String ownerName = getMemberName(selectedUserId!);
    final bool isAdult =
        selectedUserId == user.id || familyParentIds.contains(selectedUserId);
    final subscription = subscriptionController.getSubscriptionForOwner(
      user.id,
      ownerName,
      isAdult: isAdult,
      isSplit: false,
      isIndividual: selectedClass!.isIndividual,
      familyUserIds: familyParentIds,
    );

    if (subscription == null ||
        subscription.remainingClasses <= 0 ||
        subscription.isSplitSubscription) {
      final hasPendingOwnerSub = ref.read(subscriptionControllerProvider).any((
        s,
      ) {
        if (!familyParentIds.contains(s.userId) || !s.pendingApproval) {
          return false;
        }
        final oName = (s.ownerName ?? '').trim().toLowerCase();
        return oName == ownerName.trim().toLowerCase();
      });
      if (hasPendingOwnerSub) {
        AppSnackBar.showWarning(
          context,
          'schedule.err_sub_pending_approval'.tr(),
        );
        return;
      }

      // Check if they have an active subscription of an incompatible format (Individual vs Group)
      final anyFormatSub = subscriptionController.getSubscriptionForOwner(
        user.id,
        ownerName,
        isAdult: isAdult,
        isSplit: false,
        familyUserIds: familyParentIds,
      );
      if (anyFormatSub != null &&
          anyFormatSub.remainingClasses > 0 &&
          !anyFormatSub.isSplitSubscription) {
        final msg = selectedClass!.isIndividual
            ? 'schedule.err_group_sub_for_individual_class'.tr()
            : 'schedule.err_individual_sub_for_group_class'.tr();
        AppSnackBar.showWarning(context, msg);
        return;
      }

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: isDark ? Colors.white12 : const Color(0xFFBAE6FD),
              ),
            ),
            title: Text(
              'parent.no_subscription_title'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                fontWeight: FontWeight.w800,
              ),
            ),
            content: Text(
              isAdult
                  ? 'parent.no_adult_sub_for_owner_desc'.tr(args: [ownerName])
                  : 'parent.no_child_sub_for_owner_desc'.tr(args: [ownerName]),
              style: TextStyle(
                color: isDark ? Colors.white70 : const Color(0xFF475569),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'admin.cancel'.tr(),
                  style: TextStyle(
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.pop(context);
                  ref
                      .read(selectedSubscriptionOwnerProvider.notifier)
                      .setSelectedOwner(ownerName);
                  ref.read(parentTabProvider.notifier).setTab(2);
                },
                child: Text(
                  'parent.buy_subscription_btn'.tr(),
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFF38BDF8)
                        : const Color(0xFF0284C7),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      }
      return;
    }

    if (subscription.expiryDate != null) {
      final endOfExpiryDay = DateTime(
        subscription.expiryDate!.year,
        subscription.expiryDate!.month,
        subscription.expiryDate!.day,
        23,
        59,
        59,
      );
      if (selectedClass!.branchStartTime.isAfter(endOfExpiryDay)) {
        final expiryStr = DateFormat(
          'dd.MM.yyyy',
        ).format(subscription.expiryDate!);
        final dateStr = DateFormat(
          'dd.MM.yyyy',
        ).format(selectedClass!.branchStartTime);
        AppSnackBar.showError(
          context,
          'parent.sub_for_owner_expires_before_class'.tr(
            args: [ownerName, expiryStr, dateStr],
          ),
        );
        return;
      }
    }

    if (!isAdult) {
      final child = children.where((c) => c.id == selectedUserId).firstOrNull;
      final childAge =
          child?.ageAt(selectedClass!.branchStartTime) ?? child?.currentAge;
      if (child != null && (child.isAdultAge || (childAge ?? 0) >= 16)) {
        GraduateChildSheet.show(context, child);
        return;
      }
      if (childAge != null && !selectedClass!.isAgeCompatible(childAge)) {
        final range = selectedClass!.ageRange;
        final msg = childAge >= 16 && selectedClass!.isChildOnly
            ? 'parent.child_16_plus_adult_required'.tr(
                args: [child?.name ?? '', childAge.toString()],
              )
            : (childAge <= 5
                  ? 'parent.child_under6_individual_only_age'.tr(
                      args: [childAge.toString()],
                    )
                  : 'parent.child_age_mismatch_age'.tr(
                      namedArgs: {
                        'age': childAge.toString(),
                        'min': (range?.$1 ?? 0).toString(),
                        'max': (range?.$2 ?? 0).toString(),
                      },
                    ));
        AppSnackBar.showWarning(context, msg);
        return;
      }
    }

    setState(() => isBooking = true);
    final result = await ref
        .read(scheduleControllerProvider.notifier)
        .bookClass(
          selectedClass!.id,
          selectedUserId!,
          targetUserId: isAdult ? selectedUserId : user.id,
          targetOwnerName: ownerName,
        );

    if (mounted) {
      if (result.isSuccess) {
        setState(() {
          bookedTargetName = ownerName;
          isBooking = false;
          showSuccess = true;
        });
      } else {
        setState(() => isBooking = false);
        AppSnackBar.showError(context, result.message);
      }
    }
  }

  Widget _buildSuccessScreen(AppThemeConfig currentTheme) {
    final isDark = currentTheme.isDark;
    final successColor = isDark
        ? const Color(0xFF10B981)
        : const Color(0xFF059669);

    return Scaffold(
      backgroundColor: currentTheme.scaffoldBg,
      body: Stack(
        children: [
          const Positioned.fill(
            child: RepaintBoundary(child: AnimatedWaterBackground()),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28.0),
                child: Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: currentTheme.cardBg,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: currentTheme.cardBorder),
                    boxShadow: [
                      BoxShadow(
                        color: currentTheme.cardShadow,
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: successColor.withValues(alpha: isDark ? 0.20 : 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          LucideIcons.check,
                          color: successColor,
                          size: 64,
                        ),
                      ).animate().scale(duration: 500.ms, curve: Curves.elasticOut),
                      const SizedBox(height: 28),
                      Text(
                        'parent.done'.tr(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: currentTheme.textPrimary,
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                        ),
                      ).animate().fadeIn(delay: 200.ms),
                      const SizedBox(height: 14),
                      Builder(
                        builder: (context) {
                          final formattedTime = selectedClass != null
                              ? DateFormat(
                                  'HH:mm',
                                ).format(selectedClass!.branchStartTime)
                              : '';
                          final displayName = bookedTargetName.isNotEmpty
                              ? bookedTargetName
                              : 'parent.student_fallback'.tr();
                          return Text(
                            'parent.child_enrolled_time'.tr(
                              args: [
                                displayName,
                                _formatDate(widget.date),
                                formattedTime,
                              ],
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: currentTheme.textSecondary,
                              fontSize: 16,
                              height: 1.5,
                            ),
                          );
                        },
                      ).animate().fadeIn(delay: 400.ms),
                      const SizedBox(height: 40),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => context.pop(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isDark
                                ? const Color(0xFF0EA5E9)
                                : const Color(0xFF0284C7),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: Text(
                            'parent.ok'.tr(),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ).animate().fadeIn(delay: 600.ms),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}';
  }
}
