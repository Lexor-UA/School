import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/owner/controllers/owner_analytics_controller.dart';
import 'package:swimming_school_app/features/owner/presentation/owner_add_staff_sheet.dart';
import 'package:swimming_school_app/features/owner/presentation/owner_edit_salary_sheet.dart';
import 'package:swimming_school_app/features/owner/presentation/widgets/owner_staff_item_card.dart';
import 'package:swimming_school_app/features/owner/services/owner_payroll_calculator.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/shared/widgets/animated_water_background.dart';
import 'package:swimming_school_app/shared/widgets/water_particles.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/shared/utils/password_security_helper.dart';
import 'package:go_router/go_router.dart';

class OwnerStaffScreen extends ConsumerStatefulWidget {
  final bool isEmbedded;
  const OwnerStaffScreen({super.key, this.isEmbedded = false});

  @override
  ConsumerState<OwnerStaffScreen> createState() => _OwnerStaffScreenState();
}

class _OwnerStaffScreenState extends ConsumerState<OwnerStaffScreen> {
  int _selectedFilter = 0; // 0: Всі, 1: Тренери, 2: Адміністратори
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  bool _isSearchVisible = false;

  @override
  void initState() {
    super.initState();
    ensureOwnerInFirestore();
    ensureAdminInFirestore();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatNumber(int number) {
    return number.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]} ',
    );
  }

  String _formatMoney(int amount, String currencySymbol) {
    final formatted = _formatNumber(amount);
    final sym = currencySymbol.trim().isEmpty ? '₴' : currencySymbol.trim();
    if (sym == '€' || sym == r'$' || sym == '£') {
      return '$sym $formatted';
    }
    return '$formatted $sym';
  }

  String _formatLessonsCount(int count) {
    final lang = context.locale.languageCode.toLowerCase();
    if (lang == 'en' || lang == 'de') {
      return count == 1
          ? 'coach.profile.lessons_one'.tr(namedArgs: {'count': '$count'})
          : 'coach.profile.lessons_many'.tr(namedArgs: {'count': '$count'});
    }
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod100 >= 11 && mod100 <= 19) {
      return 'coach.profile.lessons_many'.tr(namedArgs: {'count': '$count'});
    }
    if (mod10 == 1) {
      return 'coach.profile.lessons_one'.tr(namedArgs: {'count': '$count'});
    }
    if (mod10 >= 2 && mod10 <= 4) {
      return 'coach.profile.lessons_few'.tr(namedArgs: {'count': '$count'});
    }
    return 'coach.profile.lessons_many'.tr(namedArgs: {'count': '$count'});
  }

  String _getMonthOnly(DateTime dt) {
    return 'common.month_${dt.month}'.tr();
  }

  void _openEditSalarySheet({
    required String staffId,
    required String name,
    required String role,
    required String phone,
    required String loginId,
    String password = '1',
    required int rateGroup,
    required int rateIndividual,
    required int rateSplit,
    required int adminSalary,
    String currencySymbol = '₴',
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => OwnerEditSalarySheet(
        staffId: staffId,
        name: name,
        role: role,
        phone: phone,
        loginId: loginId,
        initialPassword: password,
        initialRateGroup: rateGroup,
        initialRateIndividual: rateIndividual,
        initialRateSplit: rateSplit,
        initialAdminSalary: adminSalary,
        currencySymbol: currencySymbol,
      ),
    );
  }

  void _openAddStaffSheet(String? activeBranchId) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => OwnerAddStaffSheet(
        initialBranchId: (activeBranchId != null && activeBranchId.isNotEmpty)
            ? activeBranchId
            : 'kyiv',
      ),
    );
  }

  void _openOwnerCredentialsSheet() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const OwnerSelfCredentialsSheet(),
    );
  }

  void _copyStaffCredentials({
    required String name,
    required String role,
    required String loginId,
    required String password,
  }) {
    final roleLabel = role == 'coach' ? 'owner.role_coach'.tr() : 'owner.role_admin_full'.tr();
    final localizedName = AuthErrorLocalizer.localizeStaffOrRoleName(
      name,
      role: role,
      languageCode: context.locale.languageCode,
    );
    final trimmedPass = password.trim();
    final isMasked = trimmedPass.isEmpty ||
        trimmedPass == PasswordSecurityHelper.maskedPlaceholder ||
        PasswordSecurityHelper.isHashed(trimmedPass);
    final displayPass = isMasked
        ? 'owner.staff.password_hidden_copy_hint'.tr()
        : trimmedPass;
    final copyText = '${'owner.staff.copy_staff_header'.tr()}\n'
        '👤 $localizedName ($roleLabel)\n'
        '${'owner.staff.copy_login_line'.tr(namedArgs: {'login': loginId})}\n'
        '${'owner.staff.copy_password_line'.tr(namedArgs: {'secret': displayPass})}';
    Clipboard.setData(ClipboardData(text: copyText));
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(LucideIcons.copyCheck, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text('owner.staff.credentials_copied'.tr(namedArgs: {'name': localizedName})),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  String _branchShortLabel(Branch b) {
    if (b.id == 'kyiv') return 'branches.city_kyiv'.tr();
    if (b.id == 'vienna') return 'branches.city_vienna'.tr();
    return b.city.isNotEmpty ? b.city : b.name;
  }

  Widget _buildSegmentedBranchSwitcher(TenancyState tenancyState, AppThemeConfig themeConfig) {
    final isDark = themeConfig.isDark;
    final branches = tenancyState.availableBranches.isNotEmpty
        ? tenancyState.availableBranches
        : Branch.defaultBranches;

    final tabs = <Map<String, String>>[
      {'id': 'all', 'label': 'owner.all_network'.tr(), 'flag': '🌐'},
      for (final b in branches)
        {'id': b.id, 'label': _branchShortLabel(b), 'flag': b.flagEmoji},
    ];
    final isScrollable = tabs.length > 3;

    Widget buildTabButton(Map<String, String> tab) {
      final tabId = tab['id']!;
      final isSelected = (tabId == 'all' && tenancyState.isAllLocations) ||
          (!tenancyState.isAllLocations && tenancyState.activeBranch?.id == tabId);

      final LinearGradient selectedGradient = tabId == 'all'
          ? const LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)])
          : (tabId == 'kyiv'
              ? LinearGradient(
                  colors: isDark
                      ? const [Color(0xFF00E5FF), Color(0xFF0284C7)]
                      : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                )
              : (tabId == 'vienna'
                  ? const LinearGradient(colors: [Color(0xFFA855F7), Color(0xFF7C3AED)])
                  : const LinearGradient(colors: [Color(0xFF10B981), Color(0xFF059669)])));
      final Color glowColor = tabId == 'all'
          ? const Color(0xFF6366F1)
          : (tabId == 'kyiv'
              ? (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
              : (tabId == 'vienna' ? const Color(0xFFA855F7) : const Color(0xFF10B981)));

      return GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          ref.read(tenancyControllerProvider.notifier).switchBranch(tabId);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(vertical: 9, horizontal: isScrollable ? 14 : 6),
          decoration: BoxDecoration(
            gradient: isSelected ? selectedGradient : null,
            borderRadius: BorderRadius.circular(14),
            border: isSelected
                ? Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1)
                : Border.all(color: Colors.transparent),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: glowColor.withValues(alpha: isDark ? 0.38 : 0.24),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (tabId == 'all')
                Icon(
                  LucideIcons.globe,
                  size: 15,
                  color: isSelected
                      ? Colors.white
                      : (isDark ? const Color(0xFF67E8F9) : const Color(0xFF0284C7)),
                )
              else
                Text(tab['flag']!, style: const TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tab['label']!,
                    style: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569)),
                      fontSize: 12.5,
                      fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF07182C).withValues(alpha: 0.85) : Colors.white.withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.25) : const Color(0xFFBAE6FD),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark ? Colors.black.withValues(alpha: 0.40) : const Color(0xFF0F172A).withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: isScrollable
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      for (int i = 0; i < tabs.length; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        buildTabButton(tabs[i]),
                      ],
                    ],
                  ),
                )
              : Row(
                  children: tabs
                      .map((tab) => Expanded(child: buildTabButton(tab)))
                      .toList(),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final themeConfig = ref.watch(appThemeControllerProvider);
    final tenancyState = ref.watch(tenancyControllerProvider);
    final activeBranchId = tenancyState.activeBranchId;
    final isAllLocations = tenancyState.isAllLocations;
    final currencySymbol = tenancyState.activeBranch?.currencySymbol ?? '₴';
    final staffAsync = ref.watch(ownerStaffStreamProvider);
    final allNetworkClasses = ref.watch(ownerClassesProvider);

    final allClasses = (isAllLocations || activeBranchId == null)
        ? allNetworkClasses
        : allNetworkClasses
            .where((c) => c.branchId.toLowerCase() == activeBranchId.toLowerCase())
            .toList();

    final availableBranches = tenancyState.availableBranches.isNotEmpty
        ? tenancyState.availableBranches
        : Branch.defaultBranches;

    return Scaffold(
      backgroundColor: widget.isEmbedded ? Colors.transparent : themeConfig.scaffoldBg,
      body: Stack(
        children: [
          if (!widget.isEmbedded) ...[
            const AnimatedWaterBackground(),
            const Positioned.fill(child: WaterParticles()),
          ],
          SafeArea(
            child: Column(
              children: [
                _buildHeader(context, themeConfig),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20.0, 0, 20.0, 10.0),
                  child: _buildSegmentedBranchSwitcher(tenancyState, themeConfig),
                ),
                if (_isSearchVisible) _buildSearchBar(themeConfig),
                Expanded(
                  child: staffAsync.isLoading && !staffAsync.hasValue
                      ? const Center(child: CircularProgressIndicator(color: Colors.cyanAccent))
                      : Builder(
                          builder: (context) {
                            final staffDocs = staffAsync.value ?? const <StaffRawDoc>[];
                            final Map<String, int> payrollByCurrency = {};
                            final Map<String, int> scheduledByCurrency = {};
                            final Map<String, String> flagByCurrency = {
                              for (final b in availableBranches) b.currencySymbol: b.flagEmoji,
                            };
                            final preferredCurrencies = [
                              for (final b in availableBranches) b.currencySymbol,
                            ];

                            int totalConductedClasses = 0;
                            int coachCount = 0;
                            int adminCount = 0;
                            final List<Map<String, dynamic>> staffList = [];

                            for (final doc in staffDocs) {
                              final data = doc.data;
                              if (data['aliasOf'] != null) continue;
                              final String staffBranchId =
                                  ((data['branchId'] as String?) ?? 'kyiv').toLowerCase();
                              final List<String> staffBranchIds = (data['branchIds'] as List<dynamic>?)
                                      ?.map((e) => e.toString().toLowerCase())
                                      .toList() ??
                                  [staffBranchId];

                              if (!isAllLocations && activeBranchId != null) {
                                final target = activeBranchId.toLowerCase();
                                final matchesBranch =
                                    staffBranchId == target || staffBranchIds.contains(target);
                                if (!matchesBranch) continue;
                              }

                              final matchedBranch = availableBranches
                                  .where((b) => b.id.toLowerCase() == staffBranchId)
                                  .firstOrNull;
                              final staffCurrency = (data['currency'] as String?)?.trim().isNotEmpty == true
                                  ? (data['currency'] as String).trim()
                                  : (matchedBranch?.currencySymbol ??
                                      OwnerPayrollCalculator.defaultCurrencyForBranch(
                                        staffBranchId,
                                        const {},
                                      ));
                              final defaults = OwnerPayrollCalculator.defaultRatesForCurrency(
                                staffBranchId == 'vienna' ? '€' : staffCurrency,
                              );

                              final roleRaw = (data['role'] as String?)?.toLowerCase() ?? '';
                              final rawLoginId = (data['loginId'] as String?)?.trim() ?? '';
                              final bool isAdmin = roleRaw == 'admin' ||
                                  roleRaw == 'administrator' ||
                                  rawLoginId.toLowerCase() == 'admin';
                              final role = isAdmin ? 'admin' : 'coach';
                              final loginId = rawLoginId.isNotEmpty
                                  ? rawLoginId
                                  : (isAdmin ? 'admin_$staffBranchId' : 'coach');
                              final name = (data['name'] as String?) ??
                                  (isAdmin ? 'auth.default_admin'.tr() : 'owner.staff.no_name'.tr());
                              final phone = (data['phone'] as String?) ?? '';
                              final avatarUrl = (data['avatarUrl'] as String?) ??
                                  (isAdmin
                                      ? 'https://ui-avatars.com/api/?name=Admin&background=8b5cf6&color=ffffff'
                                      : 'https://ui-avatars.com/api/?name=${Uri.encodeComponent(name)}&background=0284c7&color=ffffff');

                              final rateGroup =
                                  (data['rateGroup'] as num?)?.toInt() ?? defaults.rateGroup;
                              final rateIndividual =
                                  (data['rateIndividual'] as num?)?.toInt() ?? defaults.rateIndividual;
                              final rateSplit =
                                  (data['rateSplit'] as num?)?.toInt() ?? defaults.rateSplit;
                              final adminSalary =
                                  (data['adminSalary'] as num?)?.toInt() ?? defaults.adminSalary;

                              if (role == 'admin') {
                                adminCount++;
                                payrollByCurrency[staffCurrency] =
                                    (payrollByCurrency[staffCurrency] ?? 0) + adminSalary;
                                staffList.add({
                                  'id': doc.id,
                                  'name': name,
                                  'role': role,
                                  'phone': phone,
                                  'loginId': loginId,
                                  'avatarUrl': avatarUrl,
                                  'branchId': staffBranchId,
                                  'currency': staffCurrency,
                                  'adminSalary': adminSalary,
                                  'earnedSum': adminSalary,
                                  'scheduledSum': 0,
                                  'conductedTotal': 0,
                                  'rateGroup': rateGroup,
                                  'rateIndividual': rateIndividual,
                                  'rateSplit': rateSplit,
                                });
                              } else {
                                coachCount++;
                                final coachClasses = allClasses
                                    .where((c) {
                                      final cBranch =
                                          (c.branchId.isEmpty ? 'kyiv' : c.branchId).toLowerCase();
                                      if (cBranch != staffBranchId) return false;
                                      final matchesId = c.coachId == doc.id;
                                      final matchesName = c.coachId.isEmpty &&
                                          c.coachName.isNotEmpty &&
                                          (c.coachName.toLowerCase().contains(name.toLowerCase()) ||
                                              name.toLowerCase().contains(c.coachName.toLowerCase()));
                                      return matchesId || matchesName;
                                    })
                                    .where((c) =>
                                        c.branchStartTime.year == now.year &&
                                        c.branchStartTime.month == now.month)
                                    .toList();

                                int conductedG = 0, conductedI = 0, conductedS = 0;
                                int scheduledG = 0, scheduledI = 0, scheduledS = 0;

                                for (final c in coachClasses) {
                                  final isConducted = c.attendedChildIds.isNotEmpty;
                                  final isSplit = OwnerPayrollCalculator.isSplitClass(c);
                                  final isIndividual = !isSplit && OwnerPayrollCalculator.isIndividualClass(c);

                                  if (isConducted) {
                                    if (isSplit) {
                                      conductedS++;
                                    } else if (isIndividual) {
                                      conductedI++;
                                    } else {
                                      conductedG++;
                                    }
                                  } else {
                                    if (isSplit) {
                                      scheduledS++;
                                    } else if (isIndividual) {
                                      scheduledI++;
                                    } else {
                                      scheduledG++;
                                    }
                                  }
                                }

                                final conductedTotal = conductedG + conductedI + conductedS;
                                final scheduledTotal = scheduledG + scheduledI + scheduledS;
                                final earnedSum = (conductedG * rateGroup) +
                                    (conductedI * rateIndividual) +
                                    (conductedS * rateSplit);
                                final scheduledSum = (scheduledG * rateGroup) +
                                    (scheduledI * rateIndividual) +
                                    (scheduledS * rateSplit);

                                totalConductedClasses += conductedTotal;
                                payrollByCurrency[staffCurrency] =
                                    (payrollByCurrency[staffCurrency] ?? 0) + earnedSum;
                                scheduledByCurrency[staffCurrency] =
                                    (scheduledByCurrency[staffCurrency] ?? 0) + scheduledSum;

                                staffList.add({
                                  'id': doc.id,
                                  'name': name,
                                  'role': role,
                                  'phone': phone,
                                  'loginId': loginId,
                                  'avatarUrl': avatarUrl,
                                  'branchId': staffBranchId,
                                  'currency': staffCurrency,
                                  'rateGroup': rateGroup,
                                  'rateIndividual': rateIndividual,
                                  'rateSplit': rateSplit,
                                  'adminSalary': adminSalary,
                                  'earnedSum': earnedSum,
                                  'scheduledSum': scheduledSum,
                                  'conductedTotal': conductedTotal,
                                  'scheduledTotal': scheduledTotal,
                                  'conductedG': conductedG,
                                  'conductedI': conductedI,
                                  'conductedS': conductedS,
                                });
                              }
                            }

                            var filteredList = staffList.where((item) {
                              if (_selectedFilter == 1) return item['role'] == 'coach';
                              if (_selectedFilter == 2) return item['role'] == 'admin';
                              return true;
                            }).toList();

                            if (_searchQuery.trim().isNotEmpty) {
                              final q = _searchQuery.trim().toLowerCase();
                              filteredList = filteredList.where((item) {
                                final n = (item['name'] as String).toLowerCase();
                                final p = (item['phone'] as String).toLowerCase();
                                final l = (item['loginId'] as String).toLowerCase();
                                return n.contains(q) || p.contains(q) || l.contains(q);
                              }).toList();
                            }

                            return ListView(
                              physics: const BouncingScrollPhysics(),
                              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
                              children: [
                                _buildPayrollTelemetryCard(
                                  payrollByCurrency: payrollByCurrency,
                                  scheduledByCurrency: scheduledByCurrency,
                                  preferredCurrencies: preferredCurrencies,
                                  flagByCurrency: flagByCurrency,
                                  isAllLocations: isAllLocations,
                                  totalConductedClasses: totalConductedClasses,
                                  coachCount: coachCount,
                                  adminCount: adminCount,
                                  currencySymbol: currencySymbol,
                                  now: now,
                                  themeConfig: themeConfig,
                                ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.08),

                                const SizedBox(height: 14),

                                _buildOwnerStaffActionsRow(activeBranchId, themeConfig),

                                const SizedBox(height: 16),

                                _buildFilterBar(coachCount, adminCount, staffList.length, themeConfig),

                                const SizedBox(height: 18),

                                if (filteredList.isEmpty)
                                  _buildEmptyState(themeConfig)
                                else
                                  ...filteredList.map((staff) {
                                    final staffCur = staff['currency'] as String? ?? currencySymbol;
                                    return OwnerStaffItemCard(
                                      staff: staff,
                                      currencySymbol: staffCur,
                                      availableBranches: availableBranches,
                                      themeConfig: themeConfig,
                                      branchShortLabel: _branchShortLabel,
                                      formatMoney: _formatMoney,
                                      formatLessonsCount: _formatLessonsCount,
                                      onEditSalary: ({
                                        required String staffId,
                                        required String name,
                                        required String role,
                                        required String phone,
                                        required String loginId,
                                        required String password,
                                        required int rateGroup,
                                        required int rateIndividual,
                                        required int rateSplit,
                                        required int adminSalary,
                                        required String currencySymbol,
                                      }) =>
                                          _openEditSalarySheet(
                                        staffId: staffId,
                                        name: name,
                                        role: role,
                                        phone: phone,
                                        loginId: loginId,
                                        password: password,
                                        rateGroup: rateGroup,
                                        rateIndividual: rateIndividual,
                                        rateSplit: rateSplit,
                                        adminSalary: adminSalary,
                                        currencySymbol: currencySymbol,
                                      ),
                                      onCopyCredentials: _copyStaffCredentials,
                                    );
                                  }),

                                SizedBox(height: widget.isEmbedded ? 180 : 48),
                              ],
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, AppThemeConfig themeConfig) {
    final isDark = themeConfig.isDark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20.0, 14.0, 20.0, 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                if (!widget.isEmbedded) ...[
                  GestureDetector(
                    onTap: () => context.pop(),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: themeConfig.glassCardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: themeConfig.cardBorder),
                      ),
                      child: Icon(LucideIcons.arrowLeft, color: themeConfig.textPrimary, size: 20),
                    ),
                  ),
                  const SizedBox(width: 14),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF10B981), Color(0xFF059669)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.35 : 0.20),
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(LucideIcons.users, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'owner.staff.header_subtitle_upper'.tr(),
                        style: TextStyle(
                          color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                        ),
                        maxLines: 1,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'owner.staff.header_title'.tr(),
                        style: TextStyle(
                          color: themeConfig.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  setState(() {
                    _isSearchVisible = !_isSearchVisible;
                    if (!_isSearchVisible) {
                      _searchQuery = '';
                      _searchController.clear();
                    }
                  });
                },
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: _isSearchVisible
                        ? (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.25 : 0.12)
                        : (isDark ? const Color(0xFF0C2442) : Colors.white),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _isSearchVisible
                          ? (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
                          : (isDark ? Colors.white.withValues(alpha: 0.15) : const Color(0xFFBAE6FD)),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isDark ? Colors.black.withValues(alpha: 0.25) : const Color(0xFF0F172A).withValues(alpha: 0.05),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Icon(
                      _isSearchVisible ? LucideIcons.x : LucideIcons.search,
                      color: _isSearchVisible
                          ? (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
                          : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                      size: 18,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const ThemeHeaderButton(size: 38),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(AppThemeConfig themeConfig) {
    final isDark = themeConfig.isDark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF081C30).withValues(alpha: 0.85) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.35) : const Color(0xFFBAE6FD),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black.withValues(alpha: 0.3) : const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          autofocus: true,
          style: TextStyle(color: themeConfig.textPrimary, fontSize: 14),
          onChanged: (val) => setState(() => _searchQuery = val),
          decoration: InputDecoration(
            hintText: 'owner.staff.search_hint'.tr(),
            hintStyle: TextStyle(
              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
              fontSize: 13,
            ),
            prefixIcon: Icon(LucideIcons.search, color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7), size: 18),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(LucideIcons.x, color: isDark ? Colors.white54 : Colors.black45, size: 16),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          ),
        ),
      ).animate().fadeIn(duration: 200.ms).slideY(begin: -0.08),
    );
  }

  Widget _buildPayrollTelemetryCard({
    required Map<String, int> payrollByCurrency,
    required Map<String, int> scheduledByCurrency,
    required List<String> preferredCurrencies,
    required Map<String, String> flagByCurrency,
    required bool isAllLocations,
    required int totalConductedClasses,
    required int coachCount,
    required int adminCount,
    required String currencySymbol,
    required DateTime now,
    required AppThemeConfig themeConfig,
  }) {
    final isDark = themeConfig.isDark;
    final orderedCurrencies = <String>[
      for (final c in preferredCurrencies)
        if (c.trim().isNotEmpty) c.trim(),
    ];
    for (final c in payrollByCurrency.keys) {
      if (!orderedCurrencies.contains(c)) orderedCurrencies.add(c);
    }
    final uniqueCurrencies = orderedCurrencies.toSet().toList();
    final hasScheduledAny = scheduledByCurrency.values.any((v) => v > 0);
    final singleBranchPayroll = payrollByCurrency[currencySymbol] ?? 0;
    final singleBranchScheduled = scheduledByCurrency[currencySymbol] ?? 0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF081C30).withValues(alpha: 0.85) : Colors.white,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.25) : const Color(0xFFBAE6FD),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark ? Colors.black.withValues(alpha: 0.35) : const Color(0xFF0F172A).withValues(alpha: 0.05),
                blurRadius: 18,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.16 : 0.10),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(LucideIcons.wallet, color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7), size: 18),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'owner.staff.payroll_fund_upper'.tr(),
                            style: TextStyle(
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFCBD5E1),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: Color(0xFF10B981),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _getMonthOnly(now),
                          style: TextStyle(
                            color: themeConfig.textPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (isAllLocations) ...[
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    for (int i = 0; i < uniqueCurrencies.length; i++) ...[
                      if (i > 0)
                        Text('•', style: TextStyle(color: themeConfig.textSecondary, fontSize: 18)),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text('${flagByCurrency[uniqueCurrencies[i]] ?? '🌐'} ', style: const TextStyle(fontSize: 15)),
                          Text(
                            _formatMoney(payrollByCurrency[uniqueCurrencies[i]] ?? 0, uniqueCurrencies[i]),
                            style: TextStyle(
                              color: i == 0
                                  ? themeConfig.textPrimary
                                  : (isDark ? const Color(0xFF38BDF8) : themeConfig.textPrimary),
                              fontSize: uniqueCurrencies.length > 2 ? 21 : 24,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: (isDark ? const Color(0xFF10B981) : const Color(0xFF059669)).withValues(alpha: isDark ? 0.20 : 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'owner.staff.fact_short'.tr(),
                        style: TextStyle(color: isDark ? const Color(0xFF10B981) : const Color(0xFF047857), fontSize: 10.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                if (hasScheduledAny) ...[
                  const SizedBox(height: 4),
                  Text(
                    'owner.staff.scheduled_end_of_month'.tr(namedArgs: {
                      'amount': OwnerPayrollCalculator.formatMultiCurrencyMap(
                        scheduledByCurrency,
                        preferredCurrencies: uniqueCurrencies,
                      ),
                    }),
                    style: TextStyle(color: themeConfig.textSecondary, fontSize: 12),
                  ),
                ],
              ] else ...[
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    Text(
                      _formatMoney(singleBranchPayroll, currencySymbol),
                      style: TextStyle(
                        color: themeConfig.textPrimary,
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: (isDark ? const Color(0xFF10B981) : const Color(0xFF059669)).withValues(alpha: isDark ? 0.20 : 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'owner.staff.fact_full'.tr(),
                        style: TextStyle(color: isDark ? const Color(0xFF10B981) : const Color(0xFF047857), fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                if (singleBranchScheduled > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'owner.staff.scheduled_end_of_month'.tr(namedArgs: {
                      'amount': _formatMoney(singleBranchScheduled, currencySymbol),
                    }),
                    style: TextStyle(color: themeConfig.textSecondary, fontSize: 12),
                  ),
                ],
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? Colors.black.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildTelemetryStatItem(
                        icon: LucideIcons.waves,
                        value: '$coachCount',
                        label: 'owner.staff.coaches'.tr(),
                        sub: _formatLessonsCount(totalConductedClasses),
                        color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                        themeConfig: themeConfig,
                      ),
                    ),
                    Container(width: 1, height: 32, color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                    Expanded(
                      child: _buildTelemetryStatItem(
                        icon: LucideIcons.shieldCheck,
                        value: '$adminCount',
                        label: 'owner.staff.admins'.tr(),
                        sub: 'owner.staff.fixed_rate'.tr(),
                        color: const Color(0xFFA855F7),
                        themeConfig: themeConfig,
                      ),
                    ),
                    Container(width: 1, height: 32, color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                    Expanded(
                      child: _buildTelemetryStatItem(
                        icon: LucideIcons.users,
                        value: '${coachCount + adminCount}',
                        label: 'owner.staff.total_staff'.tr(),
                        sub: 'owner.staff.active_status'.tr(),
                        color: const Color(0xFF10B981),
                        themeConfig: themeConfig,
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

  Widget _buildTelemetryStatItem({
    required IconData icon,
    required String value,
    required String label,
    required String sub,
    required Color color,
    required AppThemeConfig themeConfig,
  }) {
    final isDark = themeConfig.isDark;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 14),
            const SizedBox(width: 5),
            Text(value, style: TextStyle(color: themeConfig.textPrimary, fontSize: 16, fontWeight: FontWeight.w900)),
          ],
        ),
        const SizedBox(height: 2),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: TextStyle(color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(sub, style: TextStyle(color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8), fontSize: 10, fontWeight: FontWeight.w500)),
          ),
        ),
      ],
    );
  }

  Widget _buildOwnerStaffActionsRow(String? activeBranchId, AppThemeConfig themeConfig) {
    final isDark = themeConfig.isDark;

    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: _openOwnerCredentialsSheet,
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFFFFB300).withValues(alpha: 0.14)
                    : const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFFFFB300).withValues(alpha: isDark ? 0.45 : 0.65),
                  width: 1.1,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    LucideIcons.crown,
                    size: 16,
                    color: isDark ? const Color(0xFFFFB300) : const Color(0xFFB45309),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'owner.staff.my_owner_credentials_btn'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.white : const Color(0xFF78350F),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            onTap: () => _openAddStaffSheet(activeBranchId),
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? const [Color(0xFF00E5FF), Color(0xFF0284C7)]
                      : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.30 : 0.22),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(LucideIcons.userPlus, size: 16, color: Colors.white),
                  const SizedBox(width: 7),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'owner.staff.add_staff_btn'.tr(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                        ),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterBar(int coachCount, int adminCount, int totalCount, AppThemeConfig themeConfig) {
    final isDark = themeConfig.isDark;

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF07182C).withValues(alpha: 0.85) : Colors.white.withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.25) : const Color(0xFFBAE6FD),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark ? Colors.black.withValues(alpha: 0.35) : const Color(0xFF0F172A).withValues(alpha: 0.05),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: _buildFilterSegment(0, 'owner.staff.filter_all'.tr(namedArgs: {'count': '$totalCount'}), LucideIcons.layoutGrid, themeConfig),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _buildFilterSegment(1, 'owner.staff.filter_coaches'.tr(namedArgs: {'count': '$coachCount'}), LucideIcons.waves, themeConfig),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _buildFilterSegment(2, 'owner.staff.filter_admins'.tr(namedArgs: {'count': '$adminCount'}), LucideIcons.shieldCheck, themeConfig),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterSegment(int index, String label, IconData icon, AppThemeConfig themeConfig) {
    final isSelected = _selectedFilter == index;
    final isDark = themeConfig.isDark;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedFilter = index);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 5),
        decoration: BoxDecoration(
          gradient: isSelected
              ? (index == 0
                  ? const LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)])
                  : (index == 1
                      ? LinearGradient(
                          colors: isDark
                              ? const [Color(0xFF00E5FF), Color(0xFF0284C7)]
                              : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                        )
                      : const LinearGradient(colors: [Color(0xFFA855F7), Color(0xFF7C3AED)])))
              : null,
          borderRadius: BorderRadius.circular(14),
          border: isSelected
              ? Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1)
              : Border.all(color: Colors.transparent),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: (index == 0
                            ? const Color(0xFF6366F1)
                            : (index == 1
                                ? (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
                                : const Color(0xFFA855F7)))
                        .withValues(alpha: isDark ? 0.38 : 0.24),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 13,
              color: isSelected ? Colors.white : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    color: isSelected ? Colors.white : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569)),
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  ),
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(AppThemeConfig themeConfig) {
    final isDark = themeConfig.isDark;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Icon(
                LucideIcons.usersRound,
                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'owner.staff.empty_title'.tr(),
              style: TextStyle(
                color: themeConfig.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'owner.staff.empty_subtitle'.tr(),
              style: TextStyle(
                color: themeConfig.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
