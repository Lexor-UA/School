import 'package:collection/collection.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/parent/models/family.dart';
import 'package:swimming_school_app/features/parent/presentation/graduate_child_sheet.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_main.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_subscription_tab.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';
import 'package:swimming_school_app/shared/utils/app_snack_bar.dart';

String formatParentSlotsCount(int count, [String? langCode]) {
  if (langCode == 'de') {
    return '$count ${count == 1 ? "Platz" : "Plätze"}';
  } else if (langCode == 'en') {
    return '$count ${count == 1 ? "spot" : "spots"}';
  } else if (langCode == 'ru') {
    return '$count ${count == 1 ? "место" : (count >= 2 && count <= 4 ? "места" : "мест")}';
  }
  return '$count ${count == 1 ? "місце" : (count >= 2 && count <= 4 ? "місця" : "місць")}';
}

String getParentLocalizedClassTitle(String title, [String? langCode]) {
  if (title == 'Плавання для дорослих') return 'parent.class_adult_swimming'.tr();
  if (title == 'Дитяча група' || title == 'Дитяче плавання') return 'parent.class_kids_group'.tr();
  if (title == 'Спліт-тренування (2 особи)' || title.startsWith('Спліт-тренування')) {
    return 'parent.class_split_training'.tr();
  }
  if (title == 'Індивідуальні тренування для дорослих') return 'parent.service_individual_adult'.tr();
  if (title == 'Індивідуальні тренування для дітей') return 'parent.service_individual_child'.tr();
  if (langCode != null) {
    return SubscriptionPackageCatalog.localizeServiceName(title, langCode);
  }
  return title;
}

class ParentPastClassCard extends StatelessWidget {
  final GroupClass classItem;
  final AppThemeConfig currentTheme;

  const ParentPastClassCard({
    super.key,
    required this.classItem,
    required this.currentTheme,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = currentTheme.isDark;
    final timeFormatted = classItem.formatBranchTimeRange();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const [
                      Color(0xFF071828),
                      Color(0xFF05121F),
                    ]
                  : const [
                      Colors.white,
                      Color(0xFFF8FAFC),
                    ],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.18) : const Color(0xFFE2E8F0),
              width: 1.0,
            ),
            boxShadow: isDark
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFE2E8F0),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.clock,
                          size: 12,
                          color: isDark ? Colors.white60 : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          timeFormatted,
                          style: TextStyle(
                            color: isDark ? Colors.white70 : const Color(0xFF475569),
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF475569).withValues(alpha: 0.20)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF64748B).withValues(alpha: 0.35)
                            : const Color(0xFFCBD5E1),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.history,
                          size: 11,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'parent.status_completed'.tr(),
                          style: TextStyle(
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                getParentLocalizedClassTitle(classItem.title, context.locale.languageCode),
                style: TextStyle(
                  color: isDark ? Colors.white70 : currentTheme.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  if (classItem.coachName.isNotEmpty) ...[
                    Icon(
                      (classItem.coachName == 'Тренер не призначений' ||
                              classItem.coachName == 'schedule.coach_unassigned'.tr() ||
                              classItem.coachName.toLowerCase().contains('не призначен'))
                          ? LucideIcons.clock
                          : LucideIcons.user,
                      size: 13,
                      color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      (classItem.coachName == 'Тренер не призначений' ||
                              classItem.coachName == 'schedule.coach_unassigned'.tr() ||
                              classItem.coachName.toLowerCase().contains('не призначен'))
                          ? 'parent.coach_assigning'.tr()
                          : 'parent.coach_prefix'.tr(namedArgs: {'name': classItem.coachName}),
                      style: TextStyle(
                        color: isDark ? Colors.white54 : const Color(0xFF64748B),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  if (classItem.lane.isNotEmpty && classItem.lane != 'Будь-яка') ...[
                    Icon(
                      LucideIcons.waves,
                      size: 13,
                      color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      BranchConfig.localizeLaneName(classItem.lane, context.locale.languageCode),
                      style: TextStyle(
                        color: isDark ? Colors.white54 : const Color(0xFF64748B),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void showChildPickerForQuickBooking(
  BuildContext context,
  WidgetRef ref,
  GroupClass c,
  AppUser? user,
  List<Child> children, [
  Family? family,
]) {
  if (c.isSplit && c.enrolledChildIds.isEmpty) {
    showSplitBookingSheet(context, ref, c, user, children, family);
    return;
  }
  final isDark = ref.read(appThemeControllerProvider).isDark;
  final currentTheme = ref.read(appThemeControllerProvider);

  final partnerId = user != null ? family?.getOtherParentId(user.id) : null;
  final partnerName = user != null
      ? (family?.getOtherParentName(user.id) ??
          (partnerId != null ? family?.parentNames[partnerId] : null) ??
          'parent.partner'.tr())
      : null;

  final includeParent = user != null && !c.enrolledChildIds.contains(user.id) && !c.isChildOnly;
  final includePartner = partnerId != null &&
      partnerName != null &&
      !c.enrolledChildIds.contains(partnerId) &&
      !c.isChildOnly;
  final includeChildren = !c.isAdultOnly;
  final meSuffix = ' (${'parent.me_short'.tr()})';

  final availableMembers = [
    if (includeParent)
      (
        id: user.id,
        name: '${user.name}$meSuffix',
        rawName: user.name,
        isParent: true,
        color: currentTheme.accentPrimary,
      ),
    if (includePartner)
      (
        id: partnerId,
        name: partnerName,
        rawName: partnerName,
        isParent: true,
        color: currentTheme.adaptColorForTheme(const Color(0xFFA78BFA)),
      ),
    if (includeChildren)
      ...children
          .where((ch) => !c.enrolledChildIds.contains(ch.id))
          .where((ch) => c.isAgeCompatible(ch.ageAt(c.startTime)))
          .map((ch) {
        final age = ch.ageAt(c.startTime) ?? ch.currentAge;
        return (
          id: ch.id,
          name: age != null ? '${ch.name} ($age ${'parent.years_short'.tr()})' : ch.name,
          rawName: ch.name,
          isParent: false,
          color: currentTheme.adaptColorForTheme(Color(int.tryParse(ch.colorHex) ?? 0xFF10B981)),
        );
      }),
  ];

  if (availableMembers.isEmpty) {
    final adultAgeChild = children.firstWhereOrNull(
      (ch) => ch.isAdultAge || (ch.ageAt(c.startTime) ?? ch.currentAge ?? 0) >= 16,
    );
    if (adultAgeChild != null) {
      GraduateChildSheet.show(context, adultAgeChild);
      return;
    }
    final hasUnder6Only = children.isNotEmpty && children.every((ch) => (ch.currentAge ?? 0) <= 5);
    final msg = hasUnder6Only && (c.isGroup || c.isSplit)
        ? 'parent.under6_individual_only'.tr()
        : (c.ageRange != null
            ? 'parent.children_age_mismatch'.tr(namedArgs: {
                'min': '${c.ageRange!.$1}',
                'max': '${c.ageRange!.$2}',
              })
            : (c.isChildOnly
                ? 'parent.child_only_class_warn'.tr()
                : (c.isAdultOnly
                    ? 'parent.adult_only_class_warn'.tr()
                    : 'parent.all_family_already_enrolled'.tr())));
    AppSnackBar.showWarning(context, msg);
    return;
  }

  if (availableMembers.length == 1) {
    final m = availableMembers.first;
    if (!m.isParent) {
      final matchedChild = children.firstWhereOrNull((ch) => ch.id == m.id);
      if (matchedChild != null &&
          (matchedChild.isAdultAge || (matchedChild.ageAt(c.startTime) ?? matchedChild.currentAge ?? 0) >= 16)) {
        GraduateChildSheet.show(context, matchedChild);
        return;
      }
    }
    ref.read(scheduleControllerProvider.notifier).bookClass(c.id, m.id).then((res) {
      if (!context.mounted) return;
      final msg = '${res.message} (${m.name})';
      if (res.isSuccess) {
        AppSnackBar.showSuccess(context, msg);
      } else {
        AppSnackBar.showError(
          context,
          msg,
          action: res.status == BookingStatus.noSubscription
              ? SnackBarAction(
                  label: 'parent.buy_action'.tr(),
                  textColor: Colors.white,
                  onPressed: () {
                    ref.read(selectedSubscriptionOwnerProvider.notifier).setSelectedOwner(m.rawName);
                    ref.read(parentTabProvider.notifier).setTab(2);
                  },
                )
              : null,
        );
      }
    });
    return;
  }

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [
                    Color(0xFF0B2238),
                    Color(0xFF07192C),
                    Color(0xFF04101D),
                  ]
                : const [
                    Colors.white,
                    Color(0xFFF0F9FF),
                  ],
          ),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(
            color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.35) : const Color(0xFFBAE6FD),
            width: 1.2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'parent.book_for_whom_title'.tr(),
              style: TextStyle(
                color: currentTheme.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              getParentLocalizedClassTitle(c.title, context.locale.languageCode),
              style: TextStyle(
                color: isDark ? const Color(0xFF38BDF8) : currentTheme.accentPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            ...availableMembers.map((m) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () async {
                        Navigator.pop(ctx);
                        if (!m.isParent) {
                          final matchedChild = children.firstWhereOrNull((ch) => ch.id == m.id);
                          if (matchedChild != null &&
                              (matchedChild.isAdultAge ||
                                  (matchedChild.ageAt(c.startTime) ?? matchedChild.currentAge ?? 0) >= 16)) {
                            GraduateChildSheet.show(context, matchedChild);
                            return;
                          }
                        }
                        final res = await ref.read(scheduleControllerProvider.notifier).bookClass(c.id, m.id);
                        if (!context.mounted) return;
                        final msg = '${res.message} (${m.name})';
                        if (res.isSuccess) {
                          AppSnackBar.showSuccess(context, msg);
                        } else {
                          AppSnackBar.showError(
                            context,
                            msg,
                            action: res.status == BookingStatus.noSubscription
                                ? SnackBarAction(
                                    label: 'parent.buy_action'.tr(),
                                    textColor: Colors.white,
                                    onPressed: () {
                                      ref.read(selectedSubscriptionOwnerProvider.notifier).setSelectedOwner(m.rawName);
                                      ref.read(parentTabProvider.notifier).setTab(2);
                                    },
                                  )
                                : null,
                          );
                        }
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF0F9FF),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: m.color.withValues(alpha: 0.35),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: m.color.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                m.isParent ? LucideIcons.user : LucideIcons.baby,
                                color: m.color,
                                size: 16,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              m.name,
                              style: TextStyle(
                                color: currentTheme.textPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            Icon(
                              LucideIcons.chevronRight,
                              color: isDark ? Colors.white38 : Colors.black26,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )),
          ],
        ),
      ),
    ),
  );
}

void showSplitBookingSheet(
  BuildContext context,
  WidgetRef ref,
  GroupClass c,
  AppUser? user,
  List<Child> children,
  Family? family, {
  String? initialParticipantId,
}) {
  final isDark = ref.read(appThemeControllerProvider).isDark;
  final currentTheme = ref.read(appThemeControllerProvider);
  final partnerId = user != null ? family?.getOtherParentId(user.id) : null;
  final partnerName = user != null
      ? (family?.getOtherParentName(user.id) ??
          (partnerId != null ? family?.parentNames[partnerId] : null) ??
          'parent.partner'.tr())
      : null;
  final meSuffix = ' (${'parent.me_short'.tr()})';

  final availableMembers = [
    if (user != null)
      (
        id: user.id,
        name: '${user.name}$meSuffix',
        isParent: true,
        color: currentTheme.accentPrimary,
      ),
    if (partnerId != null && partnerName != null)
      (
        id: partnerId,
        name: partnerName,
        isParent: true,
        color: currentTheme.adaptColorForTheme(const Color(0xFFA78BFA)),
      ),
    ...children.where((ch) => c.isAgeCompatible(ch.ageAt(c.startTime))).map((ch) {
      final age = ch.ageAt(c.startTime) ?? ch.currentAge;
      return (
        id: ch.id,
        name: age != null ? '${ch.name} ($age ${'parent.years_short'.tr()})' : ch.name,
        isParent: false,
        color: currentTheme.adaptColorForTheme(Color(int.tryParse(ch.colorHex) ?? 0xFF10B981)),
      );
    }),
  ];

  if (availableMembers.length < 2) {
    AppSnackBar.showWarning(
      context,
      'parent.split_min_2_members_warn'.tr(),
    );
    return;
  }

  final List<String> selectedIds = [];
  if (initialParticipantId != null && availableMembers.any((m) => m.id == initialParticipantId)) {
    selectedIds.add(initialParticipantId);
  } else if (user != null) {
    selectedIds.add(user.id);
  }

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (BuildContext sheetCtx, StateSetter setSheetState) {
          String? getMemberDisplayName(String id) {
            final m = availableMembers.where((m) => m.id == id).firstOrNull;
            return m?.name.replaceAll(meSuffix, '');
          }

          final isReady = selectedIds.length == 2;
          final buttonText = isReady
              ? 'parent.book_split_btn'.tr(namedArgs: {
                  'p1': getMemberDisplayName(selectedIds[0]) ?? '',
                  'p2': getMemberDisplayName(selectedIds[1]) ?? '',
                })
              : (selectedIds.isEmpty
                  ? 'parent.select_2_participants'.tr()
                  : 'parent.select_2nd_participant'.tr());

          return ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: Container(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isDark
                      ? const [
                          Color(0xFF0B2238),
                          Color(0xFF07192C),
                          Color(0xFF04101D),
                        ]
                      : const [
                          Colors.white,
                          Color(0xFFF0F9FF),
                        ],
                ),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.all(
                  color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.35) : const Color(0xFFBAE6FD),
                  width: 1.2,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.black12,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.18)
                              : const Color(0xFF0284C7).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          LucideIcons.users,
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'parent.split_booking_sheet_title'.tr(),
                              style: TextStyle(
                                color: isDark ? Colors.white : Colors.black87,
                                fontSize: 17.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              getParentLocalizedClassTitle(c.title, context.locale.languageCode),
                              style: TextStyle(
                                color: isDark ? const Color(0xFF38BDF8) : currentTheme.accentPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0284C7).withValues(alpha: 0.15)
                          : const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.3)
                            : const Color(0xFF38BDF8),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.info,
                          size: 17,
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'parent.split_booking_sheet_info'.tr(),
                            style: TextStyle(
                              color: isDark ? Colors.white70 : const Color(0xFF0C4A6E),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'parent.select_2_participants_ratio'.tr(namedArgs: {'count': '${selectedIds.length}'}),
                    style: TextStyle(
                      color: currentTheme.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: availableMembers.map((m) {
                          final isSelected = selectedIds.contains(m.id);
                          final index = isSelected ? selectedIds.indexOf(m.id) : -1;
                          final badgeText = index == 0
                              ? 'parent.participant_1'.tr()
                              : (index == 1 ? 'parent.participant_2'.tr() : '');

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () {
                                  setSheetState(() {
                                    if (isSelected) {
                                      selectedIds.remove(m.id);
                                    } else {
                                      if (selectedIds.length < 2) {
                                        selectedIds.add(m.id);
                                      } else {
                                        selectedIds[1] = m.id;
                                      }
                                    }
                                  });
                                },
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? m.color.withValues(alpha: isDark ? 0.22 : 0.12)
                                        : (isDark
                                            ? Colors.white.withValues(alpha: 0.04)
                                            : Colors.black.withValues(alpha: 0.02)),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: isSelected
                                          ? (isDark ? const Color(0xFF38BDF8) : m.color)
                                          : (isDark ? Colors.white12 : Colors.black12),
                                      width: isSelected ? 1.8 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: m.color.withValues(alpha: 0.2),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Center(
                                          child: m.isParent
                                              ? Icon(LucideIcons.user, color: m.color, size: 20)
                                              : Text(
                                                  m.name.isNotEmpty ? m.name[0].toUpperCase() : '?',
                                                  style: TextStyle(
                                                    color: m.color,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              m.name,
                                              style: TextStyle(
                                                color: currentTheme.textPrimary,
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              m.isParent ? 'parent.adult_label'.tr() : 'parent.child_label'.tr(),
                                              style: TextStyle(
                                                color: m.isParent
                                                    ? (isDark ? const Color(0xFFA5B4FC) : const Color(0xFF6366F1))
                                                    : (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF059669)),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isSelected)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: (index == 0
                                                    ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                                    : (isDark ? const Color(0xFF10B981) : const Color(0xFF059669)))
                                                .withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(
                                              color: index == 0
                                                  ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                                  : (isDark ? const Color(0xFF10B981) : const Color(0xFF059669)),
                                              width: 1,
                                            ),
                                          ),
                                          child: Text(
                                            badgeText,
                                            style: TextStyle(
                                              color: index == 0
                                                  ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                                  : (isDark ? const Color(0xFF10B981) : const Color(0xFF059669)),
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        )
                                      else
                                        Container(
                                          width: 22,
                                          height: 22,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: isDark ? Colors.white30 : Colors.black26,
                                              width: 1.5,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: !isReady
                          ? null
                          : () async {
                              Navigator.pop(sheetCtx);
                              final p1 = selectedIds[0];
                              final p2 = selectedIds[1];
                              final res = await ref.read(scheduleControllerProvider.notifier).bookClass(
                                    c.id,
                                    p1,
                                    secondParticipantId: p2,
                                  );
                              if (!context.mounted) return;
                              if (res.isSuccess) {
                                AppSnackBar.showSuccess(context, res.message);
                              } else {
                                AppSnackBar.showError(
                                  context,
                                  res.message,
                                  action: res.status == BookingStatus.noSubscription
                                      ? SnackBarAction(
                                          label: 'parent.buy_action'.tr(),
                                          textColor: Colors.white,
                                          onPressed: () {
                                            ref.read(parentTabProvider.notifier).setTab(2);
                                          },
                                        )
                                      : null,
                                );
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isReady
                            ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                            : (isDark ? Colors.white10 : Colors.black12),
                        foregroundColor: isReady
                            ? (isDark ? const Color(0xFF0F172A) : Colors.white)
                            : (isDark ? Colors.white38 : Colors.black38),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: isReady ? 4 : 0,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          buttonText,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

