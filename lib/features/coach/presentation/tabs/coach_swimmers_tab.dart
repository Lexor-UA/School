import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_chat_screen.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import '../../controllers/coach_portal_providers.dart';
import '../coach_dashboard.dart';
import '../widgets/coach_swimmer_card.dart';
import 'package:swimming_school_app/shared/widgets/premium_shimmer_skeleton.dart';

class CoachSwimmersTab extends ConsumerStatefulWidget {
  const CoachSwimmersTab({super.key});

  @override
  ConsumerState<CoachSwimmersTab> createState() => _CoachSwimmersTabState();
}

class _CoachSwimmersTabState extends ConsumerState<CoachSwimmersTab> {
  int _selectedSegment = 0; // 0: Мої учні, 1: Групи школи, 2: Всі плавці
  int _categoryFilter = 0;  // 0: Всі, 1: Діти, 2: Дорослі
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  late AppThemeConfig _themeConfig;
  late bool _isLight;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openCoachChatWithClient({
    required String targetClientId,
    required String targetClientName,
    String? childName,
  }) {
    if (targetClientId.isEmpty) return;
    final coach = ref.read(authControllerProvider);
    final dialogId = 'coach_${coach?.id}_client_$targetClientId';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ParentChatScreen(
          dialogId: dialogId,
          recipientId: targetClientId,
          recipientName: targetClientName,
          coachId: coach?.id,
          coachName: coach?.name,
          coachAvatar: coach?.avatarUrl,
          clientId: targetClientId,
          clientName: targetClientName,
          childName: childName,
          type: 'coach_client',
          title: targetClientName,
          subtitle: childName != null
              ? 'coach.swimmer_parents_sub'.tr(args: [childName])
              : 'coach.client_online_sub'.tr(),
        ),
      ),
    );
  }

  Widget _buildSegmentItem(int index, String label, IconData icon) {
    final isSelected = _selectedSegment == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedSegment = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(
                    colors: _isLight
                        ? const [Color(0xFF0284C7), Color(0xFF0369A1)]
                        : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: isSelected
                ? null
                : (_isLight ? Colors.transparent : Colors.transparent),
            borderRadius: BorderRadius.circular(14),
            border: isSelected
                ? Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1.1)
                : null,
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: (_isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8))
                          .withValues(alpha: _isLight ? 0.24 : 0.28),
                      blurRadius: 14,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: isSelected
                    ? Colors.white
                    : (_isLight ? const Color(0xFF475569) : const Color(0xFFCBD5E1)),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : (_isLight ? const Color(0xFF475569) : const Color(0xFFCBD5E1)),
                      fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                      fontSize: 12,
                      letterSpacing: 0.1,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, int index) {
    final isSelected = _categoryFilter == index;
    return GestureDetector(
      onTap: () => setState(() => _categoryFilter = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(
                  colors: _isLight
                      ? const [Color(0xFF0284C7), Color(0xFF0369A1)]
                      : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected
              ? null
              : (_isLight ? Colors.white.withValues(alpha: 0.82) : const Color(0xFF081628)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? Colors.white.withValues(alpha: 0.45)
                : (_isLight ? Colors.white.withValues(alpha: 0.95) : const Color(0xFF1E3E66)),
            width: 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: (_isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8))
                        .withValues(alpha: _isLight ? 0.24 : 0.28),
                    blurRadius: 12,
                    offset: const Offset(0, 2),
                  ),
                ]
              : (_isLight
                  ? [
                      BoxShadow(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.06),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? Colors.white
                : (_isLight ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
            fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
            fontSize: 12.5,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _themeConfig = ref.watch(appThemeControllerProvider);
    _isLight = !_themeConfig.isDark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Row
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: _isLight
                                ? const [Color(0xFF0284C7), Color(0xFF0369A1)]
                                : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 1.1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (_isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8))
                                  .withValues(alpha: _isLight ? 0.24 : 0.28),
                              blurRadius: 14,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(LucideIcons.users, color: Colors.white, size: 22),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'coach.groups_and_swimmers'.tr(),
                              style: TextStyle(
                                color: _themeConfig.textPrimary,
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'coach.groups_and_swimmers_subtitle'.tr(),
                              style: TextStyle(
                                color: _themeConfig.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Segmented Switcher
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: _isLight ? Colors.white.withValues(alpha: 0.78) : const Color(0xFF0A1B30),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _isLight
                            ? Colors.white.withValues(alpha: 0.95)
                            : const Color(0xFF1E4570),
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _isLight
                              ? const Color(0xFF0284C7).withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.35),
                          blurRadius: 14,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        _buildSegmentItem(0, 'coach.segment_my_swimmers'.tr(), LucideIcons.userCheck),
                        const SizedBox(width: 4),
                        _buildSegmentItem(1, 'coach.segment_groups'.tr(), LucideIcons.layers),
                        const SizedBox(width: 4),
                        _buildSegmentItem(2, 'coach.segment_all_swimmers'.tr(), LucideIcons.users),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Search Bar
                  Container(
                    decoration: BoxDecoration(
                      color: _isLight ? Colors.white.withValues(alpha: 0.85) : const Color(0xFF081628),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _isLight ? Colors.white : const Color(0xFF1E3E66),
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _isLight
                              ? const Color(0xFF0284C7).withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: TextStyle(color: _themeConfig.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w500),
                      onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
                      decoration: InputDecoration(
                        hintText: _selectedSegment == 0
                            ? 'coach.search_my_students_hint'.tr()
                            : _selectedSegment == 1
                                ? 'coach.search_group_or_coach_hint'.tr()
                                : 'coach.search_swimmer_by_name_hint'.tr(),
                        hintStyle: TextStyle(
                          color: _isLight ? const Color(0xFF94A3B8) : Colors.white38,
                          fontSize: 13.5,
                        ),
                        isDense: true,
                        prefixIcon: Icon(
                          LucideIcons.search,
                          color: _isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8),
                          size: 18,
                        ),
                        prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: Icon(
                                  LucideIcons.x,
                                  color: _isLight ? const Color(0xFF64748B) : const Color(0xFF38BDF8),
                                  size: 16,
                                ),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Category Filter Chips
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildFilterChip('common.all'.tr(), 0),
                      _buildFilterChip('🧒 ${'coach.filter_kids'.tr()}', 1),
                      _buildFilterChip('👤 ${'coach.filter_adults'.tr()}', 2),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Content body based on segment
          if (_selectedSegment == 0)
            _buildMySwimmersSliver()
          else if (_selectedSegment == 1)
            _buildGroupsSliver()
          else
            _buildSwimmersSliver(),
        ],
      ),
    );
  }

  String _formatClassesCount(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod100 >= 11 && mod100 <= 14) return 'coach.classes_count_many'.tr(args: ['$count']);
    if (mod10 == 1) return 'coach.classes_count_one'.tr(args: ['$count']);
    if (mod10 >= 2 && mod10 <= 4) return 'coach.classes_count_few'.tr(args: ['$count']);
    return 'coach.classes_count_many'.tr(args: ['$count']);
  }

  // ==========================================
  // TAB 0: MY SWIMMERS (COACH'S ASSIGNED STUDENTS)
  // ==========================================
  Widget _buildMySwimmersSliver() {
    final coach = ref.watch(authControllerProvider);

    final scheduleAsync = ref.watch(scheduleControllerProvider);
    final allClasses = scheduleAsync.value ?? ScheduleController.cachedClasses ?? [];

    if (scheduleAsync.isLoading && allClasses.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: PremiumListSkeleton(
          isDark: !_isLight,
          itemCount: 4,
          scrollable: false,
          variant: SkeletonCardVariant.directory,
        ),
      );
    }

    final coachBranch = coach?.branchId ?? 'kyiv';
    final coachBranches = coach?.branchIds ?? [coachBranch];

    // Filter classes where this coach is assigned
    final coachClasses = allClasses.where((c) {
      final matchesBranch = c.branchId == coachBranch || coachBranches.contains(c.branchId);
      if (!matchesBranch) return false;
      return isClassForCoach(c, coach);
    }).toList();

    // Map student ID to their assigned classes with this coach
    final Map<String, List<GroupClass>> studentClassesMap = {};
    for (final c in coachClasses) {
      for (final id in c.enrolledChildIds) {
        studentClassesMap.putIfAbsent(id, () => []).add(c);
      }
    }

    final enrolledIds = studentClassesMap.keys.toSet();

    // If the coach has no classes in schedule at all
    if (coachClasses.isEmpty) {
      return _buildMySwimmersEmptyState(
        icon: LucideIcons.calendarX,
        title: 'coach.no_assigned_classes_title'.tr(),
        description: 'coach.no_assigned_classes_desc'.tr(),
        showScheduleButton: true,
      );
    }

    // If the coach has classes, but 0 enrolled students
    if (enrolledIds.isEmpty) {
      return _buildMySwimmersEmptyState(
        icon: LucideIcons.userX,
        title: 'coach.no_enrolled_in_my_groups_title'.tr(),
        description: 'coach.no_enrolled_in_my_groups_desc'.tr(args: [_formatClassesCount(coachClasses.length)]),
        showScheduleButton: true,
      );
    }

    final directory = ref.watch(coachSwimmerDirectoryProvider);
    if (directory.isLoading && directory.allSwimmers.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: PremiumListSkeleton(
          isDark: !_isLight,
          itemCount: 4,
          scrollable: false,
          variant: SkeletonCardVariant.directory,
        ),
      );
    }

    // directory.allSwimmers is already pre-parsed and sorted alphabetically
    final filtered = <CoachSwimmerEntry>[];
    for (final entry in directory.allSwimmers) {
      if (!enrolledIds.contains(entry.id)) continue;
      if (_categoryFilter == 1 && entry.isAdult) continue;
      if (_categoryFilter == 2 && !entry.isAdult) continue;
      if (_searchQuery.isNotEmpty) {
        final classes = studentClassesMap[entry.id] ?? const <GroupClass>[];
        final matchesClass = classes.any(
          (c) => c.title.toLowerCase().contains(_searchQuery),
        );
        if (!entry.nameLower.contains(_searchQuery) && !matchesClass) {
          continue;
        }
      }
      filtered.add(entry);
    }

    if (filtered.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: EdgeInsets.fromLTRB(32, 24, 32, MediaQuery.paddingOf(context).bottom + 120),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.userX,
                  color: _isLight ? const Color(0xFF94A3B8) : Colors.white30,
                  size: 40,
                ),
                const SizedBox(height: 12),
                Text(
                  'coach.no_my_students_found'.tr(),
                  style: TextStyle(
                    color: _themeConfig.textSecondary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 260),
      sliver: SliverList.builder(
        itemCount: filtered.length,
        itemBuilder: (context, index) {
          final entry = filtered[index];
          final classes = studentClassesMap[entry.id];
          if (!entry.isAdult && entry.child != null) {
            return CoachSwimmerDirectoryCard(
              child: entry.child!,
              index: index,
              assignedClasses: classes,
              isMyStudent: true,
              isLight: _isLight,
              themeConfig: _themeConfig,
              onOpenChat: _openCoachChatWithClient,
            );
          }
          return CoachAdultSwimmerCard(
            name: entry.name,
            age: entry.age,
            index: index,
            userId: entry.id,
            assignedClasses: classes,
            branchId: entry.branchId,
            isMyStudent: true,
            isLight: _isLight,
            themeConfig: _themeConfig,
            onOpenChat: _openCoachChatWithClient,
          );
        },
      ),
    );
  }

  Widget _buildMySwimmersEmptyState({
    required IconData icon,
    required String title,
    required String description,
    required bool showScheduleButton,
  }) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final dockClearance = bottomInset + 120.0;

    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(24, 0, 24, dockClearance),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [

                    // Glowing Icon Badge
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: _isLight
                              ? const [Color(0xFF0284C7), Color(0xFF0369A1)]
                              : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.50),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (_isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8))
                                .withValues(alpha: _isLight ? 0.24 : 0.28),
                            blurRadius: 22,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Icon(icon, color: Colors.white, size: 32),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Title
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _themeConfig.textPrimary,
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Description
                    Text(
                      description,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _themeConfig.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        height: 1.45,
                      ),
                    ),

                    if (showScheduleButton) ...[
                      const SizedBox(height: 18),
                      InkWell(
                        onTap: () => ref.read(coachTabProvider.notifier).setTab(0),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: _isLight
                                  ? const [Color(0xFF0284C7), Color(0xFF0369A1)]
                                  : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.50),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: (_isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8))
                                    .withValues(alpha: _isLight ? 0.24 : 0.28),
                                blurRadius: 16,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.calendarDays, color: Colors.white, size: 16),
                              const SizedBox(width: 8),
                              Text(
                                'coach.view_my_schedule'.tr(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Helpful context tip
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
                      decoration: BoxDecoration(
                        color: _isLight
                            ? Colors.white.withValues(alpha: 0.94)
                            : const Color(0xFF0C243E).withValues(alpha: 0.70),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _isLight
                              ? const Color(0xFFBAE6FD)
                              : const Color(0xFF38BDF8).withValues(alpha: 0.28),
                          width: 1.1,
                        ),
                        boxShadow: _isLight
                            ? [
                                BoxShadow(
                                  color: const Color(0xFF0284C7).withValues(alpha: 0.08),
                                  blurRadius: 12,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.info,
                            size: 15,
                            color: _isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'coach.my_swimmers_empty_tip'.tr(),
                              style: TextStyle(
                                color: _isLight ? const Color(0xFF0369A1) : const Color(0xFF7DD3FC),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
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
    );
  }

  // ==========================================
  // TAB 1: GROUPS CATALOG
  // ==========================================
  Widget _buildGroupsSliver() {
    final scheduleAsync = ref.watch(scheduleControllerProvider);
    final allClasses = scheduleAsync.value ?? ScheduleController.cachedClasses ?? [];

    if (scheduleAsync.isLoading && allClasses.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: PremiumListSkeleton(
          isDark: !_isLight,
          itemCount: 4,
          scrollable: false,
          variant: SkeletonCardVariant.directory,
        ),
      );
    }

    final coach = ref.watch(authControllerProvider);
    final coachBranch = coach?.branchId ?? 'kyiv';
    final coachBranches = coach?.branchIds ?? [coachBranch];
    final branchClasses = coach != null
        ? allClasses.where((c) => c.branchId == coachBranch || coachBranches.contains(c.branchId)).toList()
        : allClasses;

    // Extract unique school groups (by title and lane)
    final Map<String, GroupClass> uniqueGroupsMap = {};
    for (final c in branchClasses) {
      final key = '${c.title.trim().toLowerCase()}_${c.lane.trim().toLowerCase()}';
      if (!uniqueGroupsMap.containsKey(key)) {
        uniqueGroupsMap[key] = c;
      } else {
        final existing = uniqueGroupsMap[key]!;
        final combinedEnrolled = {...existing.enrolledChildIds, ...c.enrolledChildIds}.toList();
        uniqueGroupsMap[key] = existing.copyWith(
          enrolledChildIds: combinedEnrolled,
          maxCapacity: c.maxCapacity > existing.maxCapacity ? c.maxCapacity : existing.maxCapacity,
        );
      }
    }

    var groups = uniqueGroupsMap.values.toList();

    // Category filter: 0: All, 1: Kids, 2: Adults
    groups = groups.where((g) {
      final isAdult = g.isAdultOnly;
      if (_categoryFilter == 1 && isAdult) return false;
      if (_categoryFilter == 2 && !isAdult) return false;
      if (_searchQuery.isNotEmpty) {
        final matchesTitle = g.title.toLowerCase().contains(_searchQuery);
        final matchesLane = g.lane.toLowerCase().contains(_searchQuery);
        final matchesCoach = g.coachName.toLowerCase().contains(_searchQuery);
        if (!matchesTitle && !matchesLane && !matchesCoach) return false;
      }
      return true;
    }).toList();

    // Sort alphabetically by title
    groups.sort((a, b) => a.title.compareTo(b.title));

    if (groups.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: EdgeInsets.fromLTRB(32, 24, 32, MediaQuery.paddingOf(context).bottom + 120),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.layers,
                  color: _isLight ? const Color(0xFF94A3B8) : Colors.white30,
                  size: 42,
                ),
                const SizedBox(height: 12),
                Text(
                  'coach.no_groups_found'.tr(),
                  style: TextStyle(
                    color: _themeConfig.textSecondary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 260),
      sliver: SliverList.builder(
        itemCount: groups.length,
        itemBuilder: (context, index) {
          return CoachGroupCatalogCard(
            group: groups[index],
            index: index,
            isLight: _isLight,
            themeConfig: _themeConfig,
          );
        },
      ),
    );
  }

  // ==========================================
  // TAB 2: ALL SWIMMERS & ADULT CLIENTS
  // ==========================================
  Widget _buildSwimmersSliver() {
    final directory = ref.watch(coachSwimmerDirectoryProvider);
    if (directory.isLoading && directory.allSwimmers.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: PremiumListSkeleton(
          isDark: !_isLight,
          itemCount: 4,
          scrollable: false,
          variant: SkeletonCardVariant.directory,
        ),
      );
    }

    final coach = ref.watch(authControllerProvider);
    final scheduleAsync = ref.watch(scheduleControllerProvider);
    final allClasses = scheduleAsync.value ?? ScheduleController.cachedClasses ?? [];

    final Set<String> myEnrolledIds = <String>{};
    for (final c in allClasses) {
      if (isClassForCoach(c, coach)) {
        myEnrolledIds.addAll(c.enrolledChildIds);
      }
    }

    // directory.allSwimmers is already branch-scoped, parsed, and sorted alphabetically
    final filtered = <CoachSwimmerEntry>[];
    for (final entry in directory.allSwimmers) {
      if (_categoryFilter == 1 && entry.isAdult) continue;
      if (_categoryFilter == 2 && !entry.isAdult) continue;
      if (_searchQuery.isNotEmpty && !entry.nameLower.contains(_searchQuery)) {
        continue;
      }
      filtered.add(entry);
    }

    if (filtered.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: EdgeInsets.fromLTRB(32, 24, 32, MediaQuery.paddingOf(context).bottom + 120),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.userX,
                  color: _isLight ? const Color(0xFF94A3B8) : Colors.white30,
                  size: 40,
                ),
                const SizedBox(height: 12),
                Text(
                  'coach.no_swimmers_found'.tr(),
                  style: TextStyle(
                    color: _themeConfig.textSecondary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 260),
      sliver: SliverList.builder(
        itemCount: filtered.length,
        itemBuilder: (context, index) {
          final entry = filtered[index];
          final isMyStudent = myEnrolledIds.contains(entry.id);
          if (!entry.isAdult && entry.child != null) {
            return CoachSwimmerDirectoryCard(
              child: entry.child!,
              index: index,
              isMyStudent: isMyStudent,
              isLight: _isLight,
              themeConfig: _themeConfig,
              onOpenChat: _openCoachChatWithClient,
            );
          }
          return CoachAdultSwimmerCard(
            name: entry.name,
            age: entry.age,
            index: index,
            userId: entry.id,
            branchId: entry.branchId,
            isMyStudent: isMyStudent,
            isLight: _isLight,
            themeConfig: _themeConfig,
            onOpenChat: _openCoachChatWithClient,
          );
        },
      ),
    );
  }
}

