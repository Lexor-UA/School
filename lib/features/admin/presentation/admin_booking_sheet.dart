import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/shared/widgets/premium_shimmer_skeleton.dart';

enum ClassAudienceFilter { all, adults, kids, split }

class AdminBookingSheet extends ConsumerStatefulWidget {
  final String clientId;
  final String clientName;
  final List<String> availableIds;
  final List<String> availableNames;
  final List<String> familyParentIds;

  const AdminBookingSheet({
    super.key,
    required this.clientId,
    required this.clientName,
    required this.availableIds,
    required this.availableNames,
    this.familyParentIds = const [],
  });

  @override
  ConsumerState<AdminBookingSheet> createState() => _AdminBookingSheetState();
}

class _AdminBookingSheetState extends ConsumerState<AdminBookingSheet> {
  DateTime _selectedDate = DateTime.now();
  String? _selectedClassId;
  GroupClass? _selectedClassObj;
  String? _selectedChildId;
  String? _selectedSecondChildId;
  bool _isBooking = false;
  ClassAudienceFilter _audienceFilter = ClassAudienceFilter.all;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _classesStream;
  String? _cachedClassesScopeKey;

  List<String> get _effectiveParentIds => widget.familyParentIds.isNotEmpty
      ? widget.familyParentIds.toSet().toList()
      : <String>[widget.clientId];

  Stream<QuerySnapshot<Map<String, dynamic>>> _getClassesStream(
    bool isAllLocations,
    String? activeBranchId,
  ) {
    final scopeKey = isAllLocations ? '__all__' : (activeBranchId ?? '__none__');
    if (_classesStream == null || _cachedClassesScopeKey != scopeKey) {
      _cachedClassesScopeKey = scopeKey;
      Query<Map<String, dynamic>> query = FirebaseFirestore.instance.collection('classes');
      if (!isAllLocations && activeBranchId != null && activeBranchId.isNotEmpty) {
        query = query.where('branchId', isEqualTo: activeBranchId);
      }
      _classesStream = query.snapshots();
    }
    return _classesStream!;
  }

  bool get _isCurrentSelectionAdult =>
      _selectedChildId != null && _effectiveParentIds.contains(_selectedChildId);

  void _updateAudienceFilterForSelection() {
    if (_isCurrentSelectionAdult) {
      _audienceFilter = ClassAudienceFilter.adults;
    } else {
      _audienceFilter = ClassAudienceFilter.kids;
    }
  }

  void _book() async {
    if (_selectedClassId == null || _selectedChildId == null) return;
    
    setState(() => _isBooking = true);
    
    String? targetName;
    if (_selectedChildId != null) {
      final idx = widget.availableIds.indexOf(_selectedChildId!);
      if (idx != -1 && idx < widget.availableNames.length) {
        targetName = widget.availableNames[idx];
      }
    }

    final effectiveTargetUserId = _isCurrentSelectionAdult
        ? _selectedChildId!
        : widget.clientId;
    final bool needsSplitPartner = _selectedClassObj != null &&
        _selectedClassObj!.isSplit &&
        _selectedClassObj!.enrolledChildIds.isEmpty &&
        widget.availableIds.length > 1;
    final String? secondId = needsSplitPartner &&
            _selectedSecondChildId != null &&
            _selectedSecondChildId != _selectedChildId
        ? _selectedSecondChildId
        : null;

    try {
      final result = await ref.read(scheduleControllerProvider.notifier).bookClass(
        _selectedClassId!, 
        _selectedChildId!,
        targetUserId: effectiveTargetUserId,
        targetOwnerName: targetName,
        secondParticipantId: secondId,
      ).timeout(
        const Duration(seconds: 15),
        onTimeout: () => BookingResult(
          isSuccess: false,
          message: 'admin.booking_timeout_error'.tr(),
          status: BookingStatus.error,
        ),
      );
      
      if (mounted) {
        if (result.isSuccess) {
          ref.invalidate(subscriptionControllerProvider);
          ref.invalidate(scheduleControllerProvider);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result.message),
              backgroundColor: const Color(0xFF10B981),
            ),
          );
          Navigator.pop(context);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result.message),
              backgroundColor: const Color(0xFFEF4444),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'common.error'.tr()}: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBooking = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.availableIds.isNotEmpty) {
      _selectedChildId = widget.availableIds.first;
      if (widget.availableIds.length > 1) {
        _selectedSecondChildId = widget.availableIds[1];
      }
      _updateAudienceFilterForSelection();
    }
  }

  Widget _badgeContainer({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudienceBadge(GroupClass c) {
    if (c.isSplit) {
      return _badgeContainer(
        icon: LucideIcons.users,
        label: 'admin.booking_badge_split'.tr(),
        color: const Color(0xFF38BDF8),
      );
    }
    if (c.isAdultOnly) {
      return _badgeContainer(
        icon: LucideIcons.user,
        label: 'admin.booking_badge_adult'.tr(),
        color: const Color(0xFFA5B4FC),
      );
    }
    if (c.isChildOnly) {
      final range = c.ageRange;
      final rangeStr = range != null ? ' (${range.$1}-${range.$2} ${'common.years_short'.tr()})' : '';
      return _badgeContainer(
        icon: LucideIcons.baby,
        label: '${'admin.booking_badge_child'.tr()}$rangeStr',
        color: const Color(0xFF34D399),
      );
    }
    return _badgeContainer(
      icon: LucideIcons.waves,
      label: 'admin.booking_badge_general'.tr(),
      color: const Color(0xFF2DD4BF),
    );
  }

  bool _isClassIncompatible(GroupClass c) {
    if (c.isSplit) return false;
    if (_isCurrentSelectionAdult && c.isChildOnly) return true;
    if (!_isCurrentSelectionAdult && c.isAdultOnly) return true;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ref.watch(appThemeControllerProvider).isDark;
    final accentColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? Colors.white70 : const Color(0xFF475569);
    final textMuted = isDark ? Colors.white54 : const Color(0xFF64748B);
    final allSubs = ref.watch(subscriptionControllerProvider);
    final selectedIdx = _selectedChildId != null
        ? widget.availableIds.indexOf(_selectedChildId!)
        : -1;
    final selectedOwnerName = (selectedIdx >= 0 && selectedIdx < widget.availableNames.length)
        ? widget.availableNames[selectedIdx].trim().toLowerCase()
        : null;
    final familyActiveSubs = allSubs
        .where((s) =>
            _effectiveParentIds.contains(s.userId) &&
            s.isActive &&
            !s.pendingApproval &&
            s.remainingClasses > 0)
        .toList();
    final clientSubs = selectedOwnerName == null
        ? familyActiveSubs
        : familyActiveSubs
            .where((s) =>
                s.isSplitSubscription ||
                (s.ownerName ?? '').trim().toLowerCase() == selectedOwnerName)
            .toList();
    final otherParticipantIndices = <int>[
      for (int i = 0; i < widget.availableIds.length; i++)
        if (widget.availableIds[i] != _selectedChildId) i,
    ];
    final showSplitPartnerSelector = _selectedClassObj != null &&
        _selectedClassObj!.isSplit &&
        _selectedClassObj!.enrolledChildIds.isEmpty &&
        otherParticipantIndices.isNotEmpty;

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [Color(0xFF0F1E32), Color(0xFF070E1A)]
              : const [Colors.white, Color(0xFFF0F9FF)],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.16) : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 44,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.25) : const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'admin.book_class'.tr(),
                  style: TextStyle(color: textPrimary, fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                icon: Icon(LucideIcons.x, color: textMuted, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Date Selector
          Text('admin.select_date'.tr(), style: TextStyle(color: textSecondary, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          ShaderMask(
            shaderCallback: (Rect bounds) => const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Colors.white, Colors.white, Colors.transparent],
              stops: [0.0, 0.90, 1.0],
            ).createShader(bounds),
            blendMode: BlendMode.dstIn,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 16),
              child: Row(
              children: List.generate(7, (index) {
                final date = DateTime.now().add(Duration(days: index));
                final isSelected = date.day == _selectedDate.day && date.month == _selectedDate.month && date.year == _selectedDate.year;
                
                return GestureDetector(
                  onTap: () => setState(() {
                    _selectedDate = date;
                    _selectedClassId = null;
                    _selectedClassObj = null;
                  }),
                  child: Container(
                    margin: const EdgeInsets.only(right: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? accentColor.withValues(alpha: isDark ? 0.20 : 0.14)
                          : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? accentColor
                            : (isDark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFCBD5E1)),
                        width: isSelected ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          DateFormat('E', context.locale.languageCode).format(date).toUpperCase(),
                          style: TextStyle(
                            color: isSelected ? accentColor : textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${date.day}',
                          style: TextStyle(
                            color: isSelected ? accentColor : textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
          ),
          
          const SizedBox(height: 16),
          // Participant Dropdown
          Text('admin.select_client_child'.tr(), style: TextStyle(color: textSecondary, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFBAE6FD),
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                value: _selectedChildId,
                isExpanded: true,
                icon: Icon(LucideIcons.chevronDown, color: accentColor, size: 18),
                items: List.generate(widget.availableIds.length, (index) {
                  final isAdult = _effectiveParentIds.contains(widget.availableIds[index]);
                  final roleColor = isAdult
                      ? (isDark ? const Color(0xFFA5B4FC) : const Color(0xFF4F46E5))
                      : (isDark ? const Color(0xFF34D399) : const Color(0xFF059669));
                  return DropdownMenuItem(
                    value: widget.availableIds[index],
                    child: Row(
                      children: [
                        Icon(
                          isAdult ? LucideIcons.user : LucideIcons.baby,
                          size: 16,
                          color: roleColor,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            widget.availableNames[index],
                            style: TextStyle(color: textPrimary, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isAdult ? '(${'admin.role_adult_label'.tr()})' : '(${'admin.role_child_label'.tr()})',
                          style: TextStyle(
                            color: roleColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _selectedChildId = val;
                      if (_selectedSecondChildId == val) {
                        _selectedSecondChildId = widget.availableIds
                            .where((id) => id != val)
                            .firstOrNull;
                      }
                      _selectedClassId = null;
                      _selectedClassObj = null;
                      _updateAudienceFilterForSelection();
                    });
                  }
                },
              ),
            ),
          ),

          if (showSplitPartnerSelector) ...[
            const SizedBox(height: 10),
            Text(
              'admin.second_swimmer_split_label'.tr(),
              style: TextStyle(color: textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: accentColor.withValues(alpha: 0.45),
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                  value: otherParticipantIndices.any(
                    (i) => widget.availableIds[i] == _selectedSecondChildId,
                  )
                      ? _selectedSecondChildId
                      : widget.availableIds[otherParticipantIndices.first],
                  isExpanded: true,
                  icon: Icon(LucideIcons.users, color: accentColor, size: 17),
                  items: otherParticipantIndices.map((index) {
                    final id = widget.availableIds[index];
                    final isAdult = _effectiveParentIds.contains(id);
                    return DropdownMenuItem<String>(
                      value: id,
                      child: Row(
                        children: [
                          Icon(
                            isAdult ? LucideIcons.user : LucideIcons.baby,
                            size: 15,
                            color: accentColor,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              widget.availableNames[index],
                              style: TextStyle(color: textPrimary, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    setState(() => _selectedSecondChildId = val);
                  },
                ),
              ),
            ),
          ],

          const SizedBox(height: 8),

          // Subscription status badge
          if (clientSubs.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.creditCard, size: 14, color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'admin.booking_sub_status_active'.tr(args: [
                        clientSubs.first.serviceName ?? 'admin.sub_status_active'.tr(),
                        clientSubs.first.remainingClasses.toString(),
                      ]),
                      style: TextStyle(
                        color: isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: isDark ? 0.12 : 0.16),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.triangleAlert, size: 14, color: isDark ? Colors.amber : const Color(0xFFB45309)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'admin.booking_sub_status_none'.tr(),
                      style: TextStyle(
                        color: isDark ? Colors.amber : const Color(0xFFB45309),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          
          const SizedBox(height: 14),

          // Audience Filter Chips
          Row(
            children: [
              _buildFilterChip('common.all'.tr(), ClassAudienceFilter.all, isDark: isDark),
              const SizedBox(width: 6),
              _buildFilterChip('👤 ${'admin.filter_adults'.tr()}', ClassAudienceFilter.adults, isDark: isDark),
              const SizedBox(width: 6),
              _buildFilterChip('🧒 ${'admin.filter_kids'.tr()}', ClassAudienceFilter.kids, isDark: isDark),
              const SizedBox(width: 6),
              _buildFilterChip('👥 ${'admin.filter_split'.tr()}', ClassAudienceFilter.split, isDark: isDark),
            ],
          ),

          const SizedBox(height: 10),
          
          // Available Classes List
          Expanded(
            child: Builder(
              builder: (context) {
                final tenancyState = ref.watch(tenancyControllerProvider);
                final activeBranchId = tenancyState.activeBranchId;
                final isAllLocations = tenancyState.isAllLocationsSelected;

                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _getClassesStream(isAllLocations, activeBranchId),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return PremiumListSkeleton(
                        isDark: isDark,
                        variant: SkeletonCardVariant.schedule,
                      );
                    }

                    final allClasses = <GroupClass>[];
                    for (final d in snapshot.data!.docs) {
                      try {
                        final data = Map<String, dynamic>.from(d.data());
                        data['id'] = d.id;
                        final gc = GroupClass.fromJson(data);
                        if (isAllLocations || activeBranchId == null || gc.branchId == activeBranchId) {
                          allClasses.add(gc);
                        }
                      } catch (e) {
                        debugPrint('Skipping malformed class doc ${d.id}: $e');
                      }
                    }

                    final dayClasses = allClasses.where((c) {
                      final d1 = c.branchStartTime;
                      final d2 = _selectedDate;
                      return d1.year == d2.year && d1.month == d2.month && d1.day == d2.day;
                    }).toList();

                    dayClasses.sort((a, b) => a.branchStartTime.compareTo(b.branchStartTime));

                    final filteredClasses = dayClasses.where((c) {
                  switch (_audienceFilter) {
                    case ClassAudienceFilter.all:
                      return true;
                    case ClassAudienceFilter.adults:
                      return c.isAdultOnly || c.isUniversal;
                    case ClassAudienceFilter.kids:
                      return c.isChildOnly || c.isUniversal;
                    case ClassAudienceFilter.split:
                      return c.isSplit;
                  }
                }).toList();
                
                if (filteredClasses.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(LucideIcons.calendarX, size: 36, color: textMuted.withValues(alpha: 0.5)),
                        const SizedBox(height: 8),
                        Text('admin.no_classes_day'.tr(), style: TextStyle(color: textMuted, fontSize: 13)),
                      ],
                    ),
                  );
                }
                
                return ListView.builder(
                  itemCount: filteredClasses.length,
                  itemBuilder: (context, index) {
                    final c = filteredClasses[index];
                    final isFull = c.enrolledChildIds.length >= c.maxCapacity;
                    final isSelected = _selectedClassId == c.id;
                    final isIncompatible = _isClassIncompatible(c);
                    
                    final displayTitle = c.title.trim().isNotEmpty ? c.title : c.category;
                    final localizedLane = c.lane.isNotEmpty
                        ? BranchConfig.translatePoolOrLane(c.lane, context.locale.languageCode)
                        : 'admin.main_pool'.tr();

                    return GestureDetector(
                      onTap: isFull
                          ? null
                          : isIncompatible
                              ? () {
                                  final msg = _isCurrentSelectionAdult
                                      ? 'admin.booking_incompatible_child_only'.tr()
                                      : 'admin.booking_incompatible_adult_only'.tr();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(msg), backgroundColor: Colors.amber.shade900),
                                  );
                                }
                              : () => setState(() {
                                    _selectedClassId = c.id;
                                    _selectedClassObj = c;
                                    if (c.isSplit &&
                                        c.enrolledChildIds.isEmpty &&
                                        otherParticipantIndices.isNotEmpty &&
                                        (_selectedSecondChildId == null ||
                                            _selectedSecondChildId == _selectedChildId)) {
                                      _selectedSecondChildId =
                                          widget.availableIds[otherParticipantIndices.first];
                                    }
                                  }),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isIncompatible
                              ? (isDark ? Colors.white.withValues(alpha: 0.02) : const Color(0xFFF8FAFC))
                              : (isSelected
                                  ? accentColor.withValues(alpha: isDark ? 0.14 : 0.10)
                                  : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white)),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSelected
                                ? accentColor
                                : (isIncompatible
                                    ? Colors.amber.withValues(alpha: 0.35)
                                    : (isFull
                                        ? Colors.redAccent.withValues(alpha: 0.30)
                                        : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)))),
                            width: isSelected ? 1.5 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        '${c.branchStartTime.hour.toString().padLeft(2, '0')}:${c.branchStartTime.minute.toString().padLeft(2, '0')}',
                                        style: TextStyle(
                                          color: isSelected ? accentColor : textPrimary,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      _buildAudienceBadge(c),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: (isFull ? Colors.redAccent : const Color(0xFF10B981)).withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${c.enrolledChildIds.length} / ${c.maxCapacity}',
                                    style: TextStyle(
                                      color: isFull
                                          ? Colors.redAccent
                                          : (isDark ? const Color(0xFF34D399) : const Color(0xFF059669)),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              displayTitle,
                              style: TextStyle(
                                color: isIncompatible ? textMuted : textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(LucideIcons.mapPin, size: 12, color: textMuted),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        localizedLane,
                                        style: TextStyle(color: textMuted, fontSize: 12),
                                      ),
                                    ),
                                  ],
                                ),
                                if (c.coachName.isNotEmpty)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.userCheck, size: 12, color: textMuted),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          c.coachName,
                                          style: TextStyle(color: textMuted, fontSize: 12),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                            if (isIncompatible) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.amber.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(LucideIcons.triangleAlert, size: 12, color: isDark ? Colors.amber : const Color(0xFFB45309)),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        _isCurrentSelectionAdult ? 'admin.booking_only_kids_badge'.tr() : 'admin.booking_only_adults_badge'.tr(),
                                        style: TextStyle(
                                          color: isDark ? Colors.amber : const Color(0xFFB45309),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                );
                  },
                );
              },
            ),
          ),
          
          const SizedBox(height: 12),

          // Booking button
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: _selectedClassId != null && _selectedChildId != null && !_isBooking ? _book : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark ? const Color(0xFF0EA5E9) : const Color(0xFF0284C7),
                disabledBackgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : const Color(0xFFE2E8F0),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 0,
              ),
              child: _isBooking
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : Text(
                      'admin.book_btn'.tr(),
                      style: TextStyle(
                        color: _selectedClassId != null
                            ? Colors.white
                            : textMuted,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, ClassAudienceFilter filter, {required bool isDark}) {
    final isSelected = _audienceFilter == filter;
    final accentColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _audienceFilter = filter;
          _selectedClassId = null;
          _selectedClassObj = null;
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? accentColor.withValues(alpha: isDark ? 0.20 : 0.14)
                : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? accentColor
                  : (isDark ? Colors.transparent : const Color(0xFFE2E8F0)),
              width: 1,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: isSelected
                    ? accentColor
                    : (isDark ? Colors.white70 : const Color(0xFF475569)),
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
