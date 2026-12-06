import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';

import 'edit_client_sheet.dart';
import 'edit_coach_sheet.dart';
import 'payment_sheet.dart';
import 'admin_calendar_screen.dart';
import 'admin_clients_screen.dart';
import 'admin_coaches_screen.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';

class AdminGlobalSearchSheet extends ConsumerStatefulWidget {
  final int initialCategoryIndex;

  const AdminGlobalSearchSheet({
    super.key,
    this.initialCategoryIndex = 0,
  });

  @override
  ConsumerState<AdminGlobalSearchSheet> createState() => _AdminGlobalSearchSheetState();
}

class _AdminGlobalSearchSheetState extends ConsumerState<AdminGlobalSearchSheet> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String _query = '';
  late int _selectedCategoryIndex;

  AppThemeConfig get _theme => ref.watch(appThemeControllerProvider);
  bool get _isDark => _theme.isDark;

  List<String> get _categories => [
    'admin.cat_all'.tr(),
    'admin.cat_clients'.tr(),
    'admin.cat_subscriptions'.tr(),
    'admin.cat_groups'.tr(),
    'admin.cat_children'.tr(),
    'admin.cat_coaches'.tr(),
  ];

  String _formatClassesGenitive(int total) {
    if (total == 1) {
      return 'admin.search_classes_count_1'.tr(namedArgs: {'count': '$total'});
    }
    return 'admin.search_classes_count_many'.tr(namedArgs: {'count': '$total'});
  }

  String _getInitials(String name, [String fallback = 'К']) {
    final clean = name.trim();
    if (clean.isEmpty) return fallback;
    final parts = clean.split(RegExp(r'\s+'));
    if (parts.length > 1 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    // Check if CamelCase (e.g. CitySwim -> CS)
    final uppercaseLetters = clean.replaceAll(RegExp(r'[^A-ZА-ЯІЇЄ]'), '');
    if (uppercaseLetters.length >= 2) {
      return uppercaseLetters.substring(0, 2);
    }
    return clean.length >= 2 ? clean.substring(0, 2).toUpperCase() : clean[0].toUpperCase();
  }

  @override
  void initState() {
    super.initState();
    _selectedCategoryIndex = widget.initialCategoryIndex;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheduleAsync = ref.watch(scheduleControllerProvider);
    final allClasses = scheduleAsync.value ?? [];
    final allSubscriptions = ref.watch(subscriptionControllerProvider);

    final mediaQuery = MediaQuery.of(context);
    final maxHeight = mediaQuery.size.height * 0.90;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
          constraints: BoxConstraints(maxHeight: maxHeight),
          decoration: BoxDecoration(
            color: _isDark ? null : Colors.white,
            gradient: _isDark
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF225182),
                      Color(0xFF143456),
                    ],
                  )
                : null,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: _isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
                  : _theme.cardBorder,
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: _isDark ? 0.50 : 0.08),
                blurRadius: 36,
                offset: const Offset(0, -8),
              ),
              if (_isDark) ...[
                BoxShadow(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.14),
                  blurRadius: 24,
                  spreadRadius: 0,
                ),
              ],
            ],
          ),
          child: Builder(
            builder: (context) {
              final allUsers = ref.watch(adminAllUsersDocsProvider).value ??
                  const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
              final allChildren = ref.watch(adminAllChildrenProvider).value ??
                  const <Map<String, dynamic>>[];

              final currentUser = ref.watch(authControllerProvider);
              final tenancyState = ref.watch(tenancyControllerProvider);
              final effectiveBranch = ref.watch(effectiveBranchProvider);
              final isOwnerOrSuper = currentUser?.role == UserRole.owner ||
                  currentUser?.role == UserRole.superAdmin;
              final isAllLocations = isOwnerOrSuper && tenancyState.isAllLocationsSelected;
              final activeBranchId = isAllLocations ? tenancyState.activeBranchId : effectiveBranch.id;

              // Categorize users with branch isolation
              final clients = allUsers.where((u) {
                final data = u.data();
                if ((data['role'] ?? '') != 'parent') return false;
                if (isAllLocations) return true;
                return (data['branchId'] as String? ?? 'kyiv') == activeBranchId;
              }).toList();

              final coaches = allUsers.where((u) {
                final data = u.data();
                if ((data['role'] ?? '') != 'coach') return false;
                if (isAllLocations) return true;
                final bId = data['branchId'] as String? ?? 'kyiv';
                final bIds = (data['branchIds'] as List<dynamic>?)
                        ?.map((e) => e.toString())
                        .toList() ??
                    [bId];
                return bId == activeBranchId || bIds.contains(activeBranchId);
              }).toList();

              final children = isAllLocations
                  ? allChildren
                  : allChildren.where((data) {
                      return (data['branchId'] as String? ?? 'kyiv') == activeBranchId;
                    }).toList();

              final branchClasses = isAllLocations
                  ? allClasses
                  : allClasses.where((cl) => cl.branchId == activeBranchId).toList();

              final branchSubscriptions = isAllLocations
                  ? allSubscriptions
                  : allSubscriptions.where((s) => s.branchId == activeBranchId).toList();

              // Filter results based on search query
              final q = _query.toLowerCase().trim();

              final matchingClients = clients.where((c) {
                if (_selectedCategoryIndex != 0 && _selectedCategoryIndex != 1) return false;
                if (q.isEmpty) return true;
                final d = c.data();
                final name = (d['name'] ?? '').toString().toLowerCase();
                final phone = (d['phone'] ?? '').toString().toLowerCase();
                final login = (d['loginId'] ?? '').toString().toLowerCase();
                return name.contains(q) || phone.contains(q) || login.contains(q);
              }).toList();

              final matchingChildren = children.where((d) {
                if (_selectedCategoryIndex != 0 && _selectedCategoryIndex != 4) return false;
                if (q.isEmpty) return true;
                final name = (d['name'] ?? '').toString().toLowerCase();
                return name.contains(q);
              }).toList();

              final matchingCoaches = coaches.where((co) {
                if (_selectedCategoryIndex != 0 && _selectedCategoryIndex != 5) return false;
                if (q.isEmpty) return true;
                final d = co.data();
                final name = (d['name'] ?? '').toString().toLowerCase();
                final phone = (d['phone'] ?? '').toString().toLowerCase();
                final login = (d['loginId'] ?? '').toString().toLowerCase();
                return name.contains(q) || phone.contains(q) || login.contains(q);
              }).toList();

              final matchingClasses = branchClasses.where((cl) {
                if (_selectedCategoryIndex != 0 && _selectedCategoryIndex != 3) return false;
                if (q.isEmpty) return true;
                final title = cl.title.toLowerCase();
                final coach = cl.coachName.toLowerCase();
                final lane = cl.lane.toLowerCase();
                final cat = cl.category.toLowerCase();
                return title.contains(q) || coach.contains(q) || lane.contains(q) || cat.contains(q);
              }).toList();

              final matchingSubs = branchSubscriptions.where((s) {
                if (_selectedCategoryIndex != 0 && _selectedCategoryIndex != 2) return false;
                if (q.isEmpty) return true;
                final sName = (s.serviceName ?? '').toLowerCase();
                final oName = (s.ownerName ?? '').toLowerCase();
                final uId = s.userId.toLowerCase();
                return sName.contains(q) || oName.contains(q) || uId.contains(q);
              }).toList();

              final totalResults = matchingClients.length +
                  matchingSubs.length +
                  matchingClasses.length +
                  matchingChildren.length +
                  matchingCoaches.length;

              return Column(
                children: [
                  _buildHeader(context),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    child: _buildSearchInputField(),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: _buildCategoryChips(),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: (q.isEmpty && _selectedCategoryIndex == 0)
                        ? _buildEmptyOrSuggestionsView(
                            recentClients: clients.take(4).toList(),
                            upcomingClasses: branchClasses.take(3).toList(),
                          )
                        : _buildResultsList(
                            totalResults: totalResults,
                            matchingClients: matchingClients,
                            matchingChildren: matchingChildren,
                            matchingCoaches: matchingCoaches,
                            matchingClasses: matchingClasses,
                            matchingSubs: matchingSubs,
                            allUsersMap: {for (final u in allUsers) u.id: u.data()},
                          ),
                  ),
                ],
              );
            },
          ),
        ),
    );
  }

  // ==========================================
  // 1. HEADER
  // ==========================================
  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
      child: Column(
        children: [
          // Drag Handle
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: _isDark
                    ? Colors.white.withValues(alpha: 0.35)
                    : const Color(0xFF94A3B8),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _theme.accentGradient,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.45),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _theme.accentPrimary.withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(LucideIcons.search, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'admin.smart_search_title'.tr(),
                      style: TextStyle(
                        color: _isDark ? Colors.white : _theme.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.2,
                      ),
                    ),
                    Text(
                      'admin.smart_search_subtitle'.tr(),
                      style: TextStyle(
                        color: _isDark ? const Color(0xFFBAE6FD) : _theme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _isDark ? Colors.white.withValues(alpha: 0.14) : const Color(0xFFF1F5F9),
                  shape: BoxShape.circle,
                  border: _isDark
                      ? Border.all(color: Colors.white.withValues(alpha: 0.20))
                      : null,
                ),
                child: IconButton(
                  padding: EdgeInsets.zero,
                  icon: Icon(LucideIcons.x, color: _isDark ? Colors.white : _theme.textSecondary, size: 18),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.pop(context);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _getSearchHint() {
    switch (_selectedCategoryIndex) {
      case 1:
        return 'admin.search_hint_clients'.tr();
      case 2:
        return 'admin.search_hint_subs'.tr();
      case 3:
        return 'admin.search_hint_groups'.tr();
      case 4:
        return 'admin.search_hint_children'.tr();
      case 5:
        return 'admin.search_hint_coaches'.tr();
      default:
        return 'admin.smart_search_hint'.tr();
    }
  }

  // ==========================================
  // 2. SEARCH INPUT FIELD
  // ==========================================
  Widget _buildSearchInputField() {
    return Container(
      decoration: BoxDecoration(
        gradient: _isDark
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.18),
                  Colors.white.withValues(alpha: 0.09),
                ],
              )
            : null,
        color: _isDark ? null : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
              : const Color(0xFFBAE6FD),
          width: 1.4,
        ),
        boxShadow: _isDark
            ? [
                BoxShadow(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.14),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.20),
                  blurRadius: 10,
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF003B73).withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: TextField(
        controller: _searchController,
        focusNode: _focusNode,
        style: TextStyle(
          color: _isDark ? Colors.white : _theme.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          hintText: _getSearchHint(),
          hintStyle: TextStyle(
            color: _isDark ? const Color(0xFFB0D4EC).withValues(alpha: 0.70) : const Color(0xFF475569),
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
          prefixIcon: Icon(
            LucideIcons.search,
            color: _isDark ? const Color(0xFF38BDF8) : _theme.accentPrimary,
            size: 20,
          ),
          suffixIcon: _query.isNotEmpty
              ? IconButton(
                  icon: Icon(LucideIcons.x, color: _isDark ? Colors.white : _theme.textSecondary, size: 17),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        onChanged: (val) => setState(() => _query = val),
      ),
    );
  }

  // ==========================================
  // 3. CATEGORY CHIPS
  // ==========================================
  Widget _buildCategoryChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: List.generate(_categories.length, (idx) {
          final isSelected = _selectedCategoryIndex == idx;
          final activeIconColor = _isDark ? const Color(0xFF38BDF8) : Colors.white;
          final inactiveIconColor = _isDark ? const Color(0xFFB0D4EC) : _theme.textSecondary;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedCategoryIndex = idx);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7.5),
                decoration: BoxDecoration(
                  gradient: isSelected
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: _isDark
                              ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                              : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                        )
                      : null,
                  color: isSelected
                      ? null
                      : (_isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF1F5F9)),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected
                        ? (_isDark ? const Color(0xFF38BDF8) : const Color(0xFF38BDF8))
                        : (_isDark ? Colors.white.withValues(alpha: 0.16) : _theme.cardBorder),
                    width: isSelected ? 1.3 : 1.0,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: (_isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: _isDark ? 0.24 : 0.20),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (idx == 1) Icon(LucideIcons.user, size: 13, color: isSelected ? activeIconColor : inactiveIconColor),
                    if (idx == 2) Icon(LucideIcons.creditCard, size: 13, color: isSelected ? activeIconColor : inactiveIconColor),
                    if (idx == 3) Icon(LucideIcons.users, size: 13, color: isSelected ? activeIconColor : inactiveIconColor),
                    if (idx == 4) Icon(LucideIcons.waves, size: 13, color: isSelected ? activeIconColor : inactiveIconColor),
                    if (idx == 5) Icon(LucideIcons.award, size: 13, color: isSelected ? activeIconColor : inactiveIconColor),
                    if (idx > 0) const SizedBox(width: 5),
                    Text(
                      _categories[idx],
                      style: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : (_isDark ? const Color(0xFFB0D4EC) : _theme.textSecondary),
                        fontSize: 12.5,
                        fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ==========================================
  // 4. EMPTY OR SUGGESTIONS VIEW
  // ==========================================
  Widget _buildEmptyOrSuggestionsView({
    required List<QueryDocumentSnapshot> recentClients,
    required List<GroupClass> upcomingClasses,
  }) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(20, 10, 20, math.max(bottomInset, 16) + 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section: Швидкі розділи
          Text(
            'admin.search_quick_nav_title'.tr(),
            style: TextStyle(color: _theme.textPrimary, fontSize: 13.5, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: _buildQuickNavButton(
                  icon: LucideIcons.users,
                  title: 'admin.search_quick_all_clients'.tr(),
                  subtitle: 'admin.search_quick_all_clients_sub'.tr(),
                  color: const Color(0xFF0EA5E9),
                  gradientColors: const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminClientsScreen()));
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildQuickNavButton(
                  icon: LucideIcons.award,
                  title: 'admin.search_quick_coaches_nav'.tr(),
                  subtitle: 'admin.search_quick_coaches_nav_sub'.tr(),
                  color: const Color(0xFFA855F7),
                  gradientColors: const [Color(0xFFA855F7), Color(0xFF7C3AED)],
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminCoachesScreen()));
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildQuickNavButton(
                  icon: LucideIcons.creditCard,
                  title: 'admin.cat_subscriptions'.tr(),
                  subtitle: 'admin.search_quick_subs_nav_sub'.tr(),
                  color: const Color(0xFF10B981),
                  gradientColors: const [Color(0xFF10B981), Color(0xFF059669)],
                  onTap: () {
                    Navigator.pop(context);
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => const PaymentSheet(),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildQuickNavButton(
                  icon: LucideIcons.calendar,
                  title: 'admin.search_quick_schedule_nav'.tr(),
                  subtitle: 'admin.search_quick_schedule_nav_sub'.tr(),
                  color: const Color(0xFF06B6D4),
                  gradientColors: const [Color(0xFF06B6D4), Color(0xFF0284C7)],
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminCalendarScreen()));
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Section: Останні клієнти
          if (recentClients.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'admin.recent_added_clients'.tr(),
                  style: TextStyle(
                    color: _isDark ? Colors.white : _theme.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminClientsScreen()));
                  },
                  child: Text(
                    'admin.all'.tr(),
                    style: TextStyle(
                      color: _isDark ? const Color(0xFF38BDF8) : _theme.accentPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...recentClients.map((c) {
              final d = c.data() as Map<String, dynamic>;
              return _buildClientResultRow(
                clientId: c.id,
                name: d['name'] ?? 'admin.client_default_name'.tr(),
                phone: d['phone'] ?? '',
                loginId: d['loginId'] ?? '',
                password: '••••••',
                branchId: d['branchId'] as String?,
                age: (d['age'] as num?)?.toInt(),
              );
            }),
          ],

          const SizedBox(height: 18),

          // Section: Найближчі заняття
          if (upcomingClasses.isNotEmpty) ...[
            Text(
              'admin.search_upcoming_trainings'.tr(),
              style: TextStyle(
                color: _isDark ? Colors.white : _theme.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            ...upcomingClasses.map((cl) => _buildClassResultRow(cl)),
          ],
        ],
      ),
    );
  }

  Widget _buildQuickNavButton({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required List<Color> gradientColors,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          decoration: BoxDecoration(
            gradient: _isDark
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      gradientColors[0].withValues(alpha: 0.36),
                      gradientColors[1].withValues(alpha: 0.22),
                    ],
                  )
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      gradientColors[0].withValues(alpha: 0.12),
                      gradientColors[1].withValues(alpha: 0.05),
                    ],
                  ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _isDark
                  ? gradientColors[0].withValues(alpha: 0.60)
                  : gradientColors[0].withValues(alpha: 0.35),
              width: 1.3,
            ),
            boxShadow: [
              BoxShadow(
                color: gradientColors[0].withValues(alpha: _isDark ? 0.30 : 0.12),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: gradientColors,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.45),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: gradientColors[0].withValues(alpha: 0.45),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 19),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        maxLines: 1,
                        style: TextStyle(
                          color: _isDark ? Colors.white : _theme.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: _isDark ? const Color(0xFFB0D4EC) : _theme.textSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        height: 1.25,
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
  // 5. RESULTS LIST
  // ==========================================
  Widget _buildResultsList({
    required int totalResults,
    required List<QueryDocumentSnapshot> matchingClients,
    required List<Map<String, dynamic>> matchingChildren,
    required List<QueryDocumentSnapshot> matchingCoaches,
    required List<GroupClass> matchingClasses,
    required List<Subscription> matchingSubs,
    required Map<String, Map<String, dynamic>> allUsersMap,
  }) {
    if (totalResults == 0) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(LucideIcons.searchX, size: 48, color: _isDark ? Colors.white.withValues(alpha: 0.30) : _theme.textMuted),
              const SizedBox(height: 14),
              Text(
                'admin.search_nothing_found_query'.tr(namedArgs: {'query': _query}),
                textAlign: TextAlign.center,
                style: TextStyle(color: _theme.textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'admin.search_try_changing_query'.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(color: _theme.textSecondary, fontSize: 12.5),
              ),
            ],
          ),
        ),
      );
    }

    final showClients = (_selectedCategoryIndex == 0 || _selectedCategoryIndex == 1) && matchingClients.isNotEmpty;
    final showSubs = (_selectedCategoryIndex == 0 || _selectedCategoryIndex == 2) && matchingSubs.isNotEmpty;
    final showClasses = (_selectedCategoryIndex == 0 || _selectedCategoryIndex == 3) && matchingClasses.isNotEmpty;
    final showChildren = (_selectedCategoryIndex == 0 || _selectedCategoryIndex == 4) && matchingChildren.isNotEmpty;
    final showCoaches = (_selectedCategoryIndex == 0 || _selectedCategoryIndex == 5) && matchingCoaches.isNotEmpty;

    final bottomInset = MediaQuery.of(context).padding.bottom;
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(20, 6, 20, math.max(bottomInset, 16) + 16),
      children: [
        // Counter badge
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _query.trim().isEmpty
                    ? 'admin.search_total_count'.tr(namedArgs: {'count': '$totalResults'})
                    : 'admin.search_found_count'.tr(namedArgs: {'count': '$totalResults'}),
                style: TextStyle(
                  color: _theme.accentPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
              if (_selectedCategoryIndex != 0)
                GestureDetector(
                  onTap: () => setState(() => _selectedCategoryIndex = 0),
                  child: Text(
                    'admin.show_all_categories'.tr(),
                    style: TextStyle(
                      color: _isDark ? const Color(0xFF38BDF8) : _theme.accentPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),

        // 1. Клієнти
        if (showClients) ...[
          _buildResultSectionHeader('admin.search_section_clients'.tr(), LucideIcons.users, const Color(0xFF00B4D8), matchingClients.length),
          ...matchingClients.map((c) {
            final d = c.data() as Map<String, dynamic>;
            return _buildClientResultRow(
              clientId: c.id,
              name: d['name'] ?? 'admin.client_default_name'.tr(),
              phone: d['phone'] ?? '',
              loginId: d['loginId'] ?? '',
              password: '••••••',
              branchId: d['branchId'] as String?,
              age: (d['age'] as num?)?.toInt(),
            );
          }),
          const SizedBox(height: 14),
        ],

        // 2. Абонементи
        if (showSubs) ...[
          _buildResultSectionHeader('admin.cat_subscriptions'.tr(), LucideIcons.creditCard, const Color(0xFFF59E0B), matchingSubs.length),
          ...matchingSubs.map((s) => _buildSubResultRow(s)),
          const SizedBox(height: 14),
        ],

        // 3. Групи та розклад
        if (showClasses) ...[
          _buildResultSectionHeader('admin.search_section_schedule'.tr(), LucideIcons.users, const Color(0xFF10B981), matchingClasses.length),
          ...matchingClasses.map((cl) => _buildClassResultRow(cl)),
          const SizedBox(height: 14),
        ],

        // 4. Діти
        if (showChildren) ...[
          _buildResultSectionHeader('admin.search_section_children'.tr(), LucideIcons.waves, const Color(0xFF38BDF8), matchingChildren.length),
          ...matchingChildren.map((d) {
            final parentId = d['parentId'] as String?;
            final parentName = parentId != null ? (allUsersMap[parentId]?['name'] ?? 'admin.parents_label'.tr()) : 'admin.unknown_label'.tr();
            return _buildChildResultRow(
              childName: d['name'] ?? 'admin.swimmer_default_name'.tr(),
              age: (d['age'] as num?)?.toInt(),
              parentName: parentName,
            );
          }),
          const SizedBox(height: 14),
        ],

        // 5. Тренери
        if (showCoaches) ...[
          _buildResultSectionHeader('admin.search_quick_coaches_nav'.tr(), LucideIcons.award, const Color(0xFF8B5CF6), matchingCoaches.length),
          ...matchingCoaches.map((co) {
            final d = co.data() as Map<String, dynamic>;
            return _buildCoachResultRow(
              coachId: co.id,
              name: d['name'] ?? 'admin.coach_default_name'.tr(),
              phone: d['phone'] ?? '',
              loginId: d['loginId'] ?? '',
            );
          }),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _buildResultSectionHeader(String title, IconData icon, Color color, int count) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Row(
        children: [
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 8),
          Text(
            title.toUpperCase(),
            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.8),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: color.withValues(alpha: _isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: color.withValues(alpha: _isDark ? 0.40 : 0.25),
              ),
            ),
            child: Text(
              '$count',
              style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // RESULT ROWS
  // ==========================================
  Widget _buildClientResultRow({
    required String clientId,
    required String name,
    required String phone,
    required String loginId,
    String password = '1',
    String? branchId,
    int? age,
  }) {
    final langCode = context.locale.languageCode;
    final isLatinLang = langCode == 'en' || langCode == 'de';
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        gradient: _isDark
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.18),
                  Colors.white.withValues(alpha: 0.09),
                ],
              )
            : null,
        color: _isDark ? null : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _isDark ? Colors.white.withValues(alpha: 0.28) : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
        boxShadow: _isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
                BoxShadow(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.08),
                  blurRadius: 8,
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF003B73).withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _theme.actionCardGradients[name.hashCode.abs() % _theme.actionCardGradients.length],
            ),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.50),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: _theme.actionCardGradients[name.hashCode.abs() % _theme.actionCardGradients.length].first
                    .withValues(alpha: 0.40),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            _getInitials(name, isLatinLang ? 'C' : 'К'),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 14,
              letterSpacing: 0.4,
            ),
          ),
        ),
        title: Text(
          name,
          style: TextStyle(
            color: _isDark ? Colors.white : _theme.textPrimary,
            fontSize: 14.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text.rich(
          TextSpan(
            children: [
              if (phone.isNotEmpty)
                TextSpan(
                  text: phone,
                  style: TextStyle(
                    color: _isDark ? const Color(0xFFB0D4EC) : _theme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              if (phone.isNotEmpty && loginId.isNotEmpty)
                TextSpan(
                  text: ' • ',
                  style: TextStyle(
                    color: _isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.6) : _theme.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              if (loginId.isNotEmpty) ...[
                TextSpan(
                  text: 'admin.search_login_prefix'.tr(),
                  style: TextStyle(
                    color: _isDark ? const Color(0xFFB0D4EC).withValues(alpha: 0.70) : const Color(0xFF64748B),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                TextSpan(
                  text: loginId,
                  style: TextStyle(
                    color: _isDark ? const Color(0xFFE0F2FE) : const Color(0xFF0F172A),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ],
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFFF59E0B),
                    Color(0xFFD97706),
                  ],
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.45),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(LucideIcons.creditCard, color: Colors.white, size: 17),
                tooltip: 'admin.tooltip_client_subs'.tr(),
                onPressed: () {
                  Navigator.pop(context);
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => PaymentSheet(initialSearchQuery: name),
                  );
                },
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFF38BDF8),
                    Color(0xFF0284C7),
                  ],
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.45),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.45),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(LucideIcons.pencil, color: Colors.white, size: 17),
                tooltip: 'admin.edit'.tr(),
                onPressed: () {
                  Navigator.pop(context);
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => EditClientSheet(
                      clientId: clientId,
                      initialName: name,
                      initialPhone: phone,
                      initialAge: age,
                      initialLoginId: loginId,
                      initialPassword: password,
                      initialBranchId: branchId,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChildResultRow({
    required String childName,
    int? age,
    required String parentName,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: _isDark
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.18),
                  Colors.white.withValues(alpha: 0.09),
                ],
              )
            : null,
        color: _isDark ? null : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _isDark ? Colors.white.withValues(alpha: 0.28) : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
        boxShadow: _isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
                BoxShadow(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.08),
                  blurRadius: 8,
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF003B73).withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF38BDF8),
                  Color(0xFF0284C7),
                ],
              ),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.45),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.40),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(LucideIcons.waves, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  childName,
                  style: TextStyle(
                    color: _isDark ? Colors.white : _theme.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'admin.search_parents_prefix'.tr(namedArgs: {'name': parentName}),
                  style: TextStyle(
                    color: _isDark ? const Color(0xFFB0D4EC) : _theme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (age != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: _isDark
                      ? const [
                          Color(0xFF0EA5E9),
                          Color(0xFF0284C7),
                        ]
                      : const [
                          Color(0xFF0284C7),
                          Color(0xFF0369A1),
                        ],
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.40),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (_isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: _isDark ? 0.35 : 0.22),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                '${'common.age'.tr()}: $age',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCoachResultRow({
    required String coachId,
    required String name,
    required String phone,
    required String loginId,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        gradient: _isDark
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.18),
                  Colors.white.withValues(alpha: 0.09),
                ],
              )
            : null,
        color: _isDark ? null : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _isDark ? Colors.white.withValues(alpha: 0.28) : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
        boxShadow: _isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
                BoxShadow(
                  color: const Color(0xFFA855F7).withValues(alpha: 0.08),
                  blurRadius: 8,
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF003B73).withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF10B981),
                Color(0xFF0284C7),
              ],
            ),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.50),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF10B981).withValues(alpha: 0.40),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            _getInitials(
              name,
              (context.locale.languageCode == 'en' ||
                      context.locale.languageCode == 'de')
                  ? 'T'
                  : 'Т',
            ),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 14,
              letterSpacing: 0.4,
            ),
          ),
        ),
        title: Text(
          name,
          style: TextStyle(
            color: _isDark ? Colors.white : _theme.textPrimary,
            fontSize: 14.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text.rich(
          TextSpan(
            children: [
              if (phone.isNotEmpty)
                TextSpan(
                  text: phone,
                  style: TextStyle(
                    color: _isDark ? const Color(0xFFB0D4EC) : _theme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              if (phone.isNotEmpty && loginId.isNotEmpty)
                TextSpan(
                  text: ' • ',
                  style: TextStyle(
                    color: _isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.6) : _theme.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              if (loginId.isNotEmpty) ...[
                TextSpan(
                  text: 'admin.search_login_prefix'.tr(),
                  style: TextStyle(
                    color: _isDark ? const Color(0xFFB0D4EC).withValues(alpha: 0.70) : const Color(0xFF64748B),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                TextSpan(
                  text: loginId,
                  style: TextStyle(
                    color: _isDark ? const Color(0xFFE0F2FE) : const Color(0xFF0F172A),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ],
          ),
        ),
        trailing: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                Color(0xFF38BDF8),
                Color(0xFF0284C7),
              ],
            ),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.45),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF38BDF8).withValues(alpha: 0.45),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: IconButton(
            padding: EdgeInsets.zero,
            icon: const Icon(LucideIcons.pencil, color: Colors.white, size: 17),
            tooltip: 'admin.tooltip_edit_coach'.tr(),
            onPressed: () {
              Navigator.pop(context);
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => EditCoachSheet(
                  coachId: coachId,
                  initialName: name,
                  initialPhone: phone,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildClassResultRow(GroupClass cl) {
    final timeFormat = DateFormat('dd.MM HH:mm');
    final timeStr = timeFormat.format(cl.branchStartTime);
    final localizedLane = BranchConfig.translatePoolOrLane(
      cl.lane,
      context.locale.languageCode,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: _isDark
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.18),
                  Colors.white.withValues(alpha: 0.09),
                ],
              )
            : null,
        color: _isDark ? null : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _isDark ? Colors.white.withValues(alpha: 0.28) : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
        boxShadow: _isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
                BoxShadow(
                  color: const Color(0xFF10B981).withValues(alpha: 0.08),
                  blurRadius: 8,
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF003B73).withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF10B981),
                  Color(0xFF059669),
                ],
              ),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.40),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF10B981).withValues(alpha: 0.40),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              timeStr,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cl.title,
                  style: TextStyle(
                    color: _isDark ? Colors.white : _theme.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'admin.search_coach_lane_row'.tr(namedArgs: {'coach': cl.coachName, 'lane': localizedLane}),
                  style: TextStyle(
                    color: _isDark ? const Color(0xFFB0D4EC) : _theme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _isDark ? Colors.white.withValues(alpha: 0.16) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _isDark ? Colors.white.withValues(alpha: 0.25) : _theme.cardBorder,
              ),
            ),
            child: Text(
              '${cl.enrolledChildIds.length}/${cl.maxCapacity}',
              style: TextStyle(
                color: _isDark ? Colors.white : _theme.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubResultRow(Subscription s) {
    final expiryStr = s.expiryDate != null ? DateFormat('dd.MM.yyyy').format(s.expiryDate!) : 'admin.unlimited'.tr();

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: _isDark
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.18),
                  Colors.white.withValues(alpha: 0.09),
                ],
              )
            : null,
        color: _isDark ? null : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _isDark ? Colors.white.withValues(alpha: 0.28) : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
        boxShadow: _isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
                BoxShadow(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.08),
                  blurRadius: 8,
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF003B73).withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFFF59E0B),
                  Color(0xFFD97706),
                ],
              ),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.45),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.40),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(LucideIcons.creditCard, color: Colors.white, size: 17),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.serviceName ?? 'admin.sub_default_name'.tr(),
                  style: TextStyle(
                    color: _isDark ? Colors.white : _theme.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'admin.search_sub_owner_expiry_row'.tr(namedArgs: {'owner': '${s.ownerName}', 'expiry': expiryStr}),
                  style: TextStyle(
                    color: _isDark ? const Color(0xFFB0D4EC) : _theme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: s.remainingClasses > 0
                    ? const [Color(0xFF10B981), Color(0xFF059669)]
                    : const [Color(0xFFF43F5E), Color(0xFFE11D48)],
              ),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.40),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: (s.remainingClasses > 0 ? const Color(0xFF10B981) : const Color(0xFFF43F5E)).withValues(alpha: 0.40),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              '${s.remainingClasses} ${'admin.of_prep'.tr()} ${_formatClassesGenitive(s.totalClasses)}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
