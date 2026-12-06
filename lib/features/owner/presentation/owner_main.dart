import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_nav_bar/google_nav_bar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/admin/presentation/payment_sheet.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/owner/controllers/owner_analytics_controller.dart';
import 'package:swimming_school_app/features/owner/presentation/owner_payouts_screen.dart';
import 'package:swimming_school_app/features/owner/presentation/owner_staff_screen.dart';
import 'package:swimming_school_app/features/owner/presentation/widgets/owner_branch_pulse_section.dart';
import 'package:swimming_school_app/features/owner/presentation/widgets/owner_revenue_chart_section.dart';
import 'package:swimming_school_app/features/owner/presentation/widgets/owner_tariffs_sheet.dart';
import 'package:swimming_school_app/features/payment/presentation/widgets/edit_branch_requisites_sheet.dart';
import 'package:swimming_school_app/features/subscription/controllers/tariff_catalog_controller.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/shared/widgets/animated_water_background.dart';
import 'package:swimming_school_app/shared/widgets/avatar_picker.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';
import 'package:swimming_school_app/shared/widgets/water_particles.dart';

export 'package:swimming_school_app/features/owner/presentation/widgets/owner_revenue_chart_section.dart'
    show OwnerChartPoint, SplineChartPainter;

/// Головний екран Власника (CitySwim CEO)
/// Виконано за стандартом Apple VisionOS Deep Sapphire Glass:
/// - 4 роздільні вкладки: Пульс, Фінанси, Команда, Виплати
/// - Плаваючий навігаційний бар з сапфіровим неоновим підсвічуванням
/// - Швидкий сегментований перемикач філій (Вся мережа / Київ / Відень)
/// - Фінансовий пульс мережі з ізоляцією валют (₴ та €)
/// - Операційні метрики здоров'я клубів + Швидкий перехід до боржників
class OwnerMain extends ConsumerStatefulWidget {
  const OwnerMain({super.key});

  @override
  ConsumerState<OwnerMain> createState() => _OwnerMainState();
}

class _OwnerMainState extends ConsumerState<OwnerMain> {
  int _selectedTabIndex = 0;
  String _selectedTimeframe = 'month';
  int? _selectedChartPointIndex;

  void _showOwnerDevSnackbar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF0284C7).withValues(alpha: 0.9),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openPaymentAttentionSheet() {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const PaymentSheet(initialTabIndex: 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeConfig = ref.watch(appThemeControllerProvider);
    ref.watch(tariffCatalogControllerProvider);
    final isDark = themeConfig.isDark;

    return Scaffold(
      backgroundColor: themeConfig.scaffoldBg,
      extendBody: true,
      body: Stack(
        children: [
          const Positioned.fill(
            child: RepaintBoundary(child: AnimatedWaterBackground()),
          ),
          if (isDark)
            const Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(child: WaterParticles()),
              ),
            ),
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: IndexedStack(
                index: _selectedTabIndex,
            children: [
              TickerMode(
                enabled: _selectedTabIndex == 0,
                child: RepaintBoundary(
                  child: Consumer(
                    builder: (context, tabRef, _) {
                      final tenancyState = tabRef.watch(tenancyControllerProvider);
                      final analytics = tabRef.watch(ownerAnalyticsControllerProvider);
                      final adminDashboard = tabRef.watch(adminDashboardProvider);
                      return _buildPulseTab(
                        context,
                        tabRef,
                        themeConfig,
                        tenancyState,
                        analytics,
                        adminDashboard,
                      );
                    },
                  ),
                ),
              ),
              TickerMode(
                enabled: _selectedTabIndex == 1,
                child: RepaintBoundary(
                  child: Consumer(
                    builder: (context, tabRef, _) {
                      final tenancyState = tabRef.watch(tenancyControllerProvider);
                      final analytics = tabRef.watch(ownerAnalyticsControllerProvider);
                      return _buildFinanceTab(
                        context,
                        tabRef,
                        themeConfig,
                        tenancyState,
                        analytics,
                      );
                    },
                  ),
                ),
              ),
              TickerMode(
                enabled: _selectedTabIndex == 2,
                child: const RepaintBoundary(
                  child: OwnerStaffScreen(isEmbedded: true),
                ),
              ),
              TickerMode(
                enabled: _selectedTabIndex == 3,
                child: const RepaintBoundary(
                  child: OwnerPayoutsScreen(isEmbedded: true),
                ),
              ),
            ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomNav(themeConfig),
    );
  }

  // ==========================================
  // TAB 0: ПУЛЬС (EXECUTIVE COCKPIT)
  // ==========================================
  Widget _buildPulseTab(
    BuildContext context,
    WidgetRef ref,
    AppThemeConfig themeConfig,
    TenancyState tenancyState,
    OwnerAnalyticsState analytics,
    AdminDashboardState adminDashboard,
  ) {
    final isDark = themeConfig.isDark;

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          _buildAppBar(context, ref, themeConfig),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20.0, 4.0, 20.0, 12.0),
              child: _buildSegmentedBranchSwitcher(tenancyState, themeConfig),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(
              horizontal: 20.0,
              vertical: 8.0,
            ),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'owner.business_overview'.tr(),
                            style: TextStyle(
                              color: isDark
                                  ? const Color(0xFF38BDF8)
                                  : const Color(0xFF0284C7),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'owner.financial_metrics'.tr(),
                              maxLines: 1,
                              style: TextStyle(
                                color: themeConfig.textPrimary,
                                fontSize: 23,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF10B981).withValues(alpha: 0.16)
                            : Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(
                            0xFF10B981,
                          ).withValues(alpha: isDark ? 0.35 : 0.45),
                          width: 1,
                        ),
                        boxShadow: [
                          if (!isDark)
                            BoxShadow(
                              color: const Color(
                                0xFF10B981,
                              ).withValues(alpha: 0.12),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFF059669),
                              shape: BoxShape.circle,
                              boxShadow: [
                                if (!isDark)
                                  BoxShadow(
                                    color: const Color(
                                      0xFF10B981,
                                    ).withValues(alpha: 0.45),
                                    blurRadius: 4,
                                    spreadRadius: 1,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'LIVE PULSE',
                            style: TextStyle(
                              color: isDark
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFF047857),
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ).animate().fadeIn(duration: 250.ms),
                const SizedBox(height: 18),
                OwnerBranchPulseSection(
                  themeConfig: themeConfig,
                  tenancyState: tenancyState,
                  analytics: analytics,
                  onSelectBranch: (branchId) => ref
                      .read(tenancyControllerProvider.notifier)
                      .switchBranch(branchId),
                ).animate().fadeIn(delay: 100.ms).slideY(begin: 0.08),
                const SizedBox(height: 22),
                _buildOperationalPulseGrid(
                  themeConfig,
                  tenancyState,
                  analytics,
                  adminDashboard,
                ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.08),
                const SizedBox(height: 180),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 1: ФІНАНСИ (ANALYTICS & DYNAMICS)
  // ==========================================
  Widget _buildFinanceTab(
    BuildContext context,
    WidgetRef ref,
    AppThemeConfig themeConfig,
    TenancyState tenancyState,
    OwnerAnalyticsState analytics,
  ) {
    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _buildFinanceHeader(context, themeConfig)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20.0, 4.0, 20.0, 12.0),
              child: _buildSegmentedBranchSwitcher(tenancyState, themeConfig),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(
              horizontal: 20.0,
              vertical: 8.0,
            ),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                OwnerRevenueChartSection(
                  themeConfig: themeConfig,
                  tenancyState: tenancyState,
                  analytics: analytics,
                  selectedTimeframe: _selectedTimeframe,
                  selectedChartPointIndex: _selectedChartPointIndex,
                  onTimeframeSelected: (periodVal) {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _selectedTimeframe = periodVal;
                      _selectedChartPointIndex = null;
                    });
                    ref
                        .read(ownerAnalyticsControllerProvider.notifier)
                        .setTimeframe(periodVal);
                  },
                  onPointSelected: (bestIdx) {
                    setState(() => _selectedChartPointIndex = bestIdx);
                  },
                ).animate().fadeIn(delay: 100.ms).slideY(begin: 0.08),
                const SizedBox(height: 18),
                _buildTariffCatalogQuickCard(context, themeConfig, tenancyState),
                const SizedBox(height: 20),
                OwnerRevenueBreakdownSection(
                  themeConfig: themeConfig,
                  tenancyState: tenancyState,
                  analytics: analytics,
                ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.08),
                const SizedBox(height: 24),
                _buildFinancialKpiGrid(
                  themeConfig,
                  tenancyState,
                  analytics,
                ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.08),
                const SizedBox(height: 24),
                OwnerLiveActivitySection(
                  themeConfig: themeConfig,
                  analytics: analytics,
                  onActivityTap: _showOwnerDevSnackbar,
                ).animate().fadeIn(delay: 400.ms),
                const SizedBox(height: 180),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFinanceHeader(BuildContext context, AppThemeConfig themeConfig) {
    final isDark = themeConfig.isDark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20.0, 14.0, 20.0, 8.0),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                          : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color:
                            (isDark
                                    ? const Color(0xFF38BDF8)
                                    : const Color(0xFF0284C7))
                                .withValues(alpha: isDark ? 0.22 : 0.16),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Icon(
                    LucideIcons.trendingUp,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'owner.finances_and_analytics_upper'.tr(),
                          maxLines: 1,
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFF38BDF8)
                                : const Color(0xFF0284C7),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'owner.network_dynamics'.tr(),
                          maxLines: 1,
                          style: TextStyle(
                            color: themeConfig.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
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
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildFinanceCircleAction(
                isDark: isDark,
                icon: LucideIcons.tags,
                tooltip: 'tariffs.manage_title'.tr(),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  final tenancy = ref.read(tenancyControllerProvider);
                  OwnerTariffsSheet.show(
                    context,
                    initialBranchId: tenancy.effectiveBranch.id,
                  );
                },
              ),
              const SizedBox(width: 8),
              _buildFinanceCircleAction(
                isDark: isDark,
                icon: LucideIcons.landmark,
                tooltip: 'owner.payment_requisites_tooltip'.tr(),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  final tenancy = ref.read(tenancyControllerProvider);
                  EditBranchRequisitesSheet.show(
                    context,
                    initialBranchId: tenancy.effectiveBranch.id,
                  );
                },
              ),
              const SizedBox(width: 8),
              const ThemeHeaderButton(size: 38),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFinanceCircleAction({
    required bool isDark,
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF0C2238).withValues(alpha: 0.85)
              : const Color(0xFFF0F9FF),
          shape: BoxShape.circle,
          border: Border.all(
            color: isDark
                ? const Color(0xFF38BDF8).withValues(alpha: 0.26)
                : const Color(0xFFBAE6FD),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0284C7).withValues(
                alpha: isDark ? 0.14 : 0.08,
              ),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: IconButton(
          tooltip: tooltip,
          icon: Icon(
            icon,
            color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
            size: 18,
          ),
          onPressed: onPressed,
          padding: EdgeInsets.zero,
        ),
      ),
    );
  }

  Widget _buildTariffCatalogQuickCard(
    BuildContext context,
    AppThemeConfig themeConfig,
    TenancyState tenancyState,
  ) {
    final isDark = themeConfig.isDark;
    final accent = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          OwnerTariffsSheet.show(
            context,
            initialBranchId: tenancyState.effectiveBranch.id,
          );
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0C2238).withValues(alpha: 0.85) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? accent.withValues(alpha: 0.28)
                  : const Color(0xFFBAE6FD),
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(LucideIcons.tags, color: accent, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'tariffs.manage_title'.tr(),
                      style: TextStyle(
                        color: themeConfig.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'tariffs.manage_subtitle'.tr(),
                      style: TextStyle(
                        color: themeConfig.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                color: themeConfig.textMuted,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 1. EXECUTIVE TOP BAR
  // ==========================================
  Widget _buildAppBar(
    BuildContext context,
    WidgetRef ref,
    AppThemeConfig themeConfig,
  ) {
    final user = ref.watch(authControllerProvider);
    final isDark = themeConfig.isDark;

    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20.0, 12.0, 20.0, 8.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color:
                              (isDark
                                      ? const Color(0xFF38BDF8)
                                      : const Color(0xFF0284C7))
                                  .withValues(alpha: isDark ? 0.35 : 0.20),
                          blurRadius: 16,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: const AvatarPicker(
                      heroTag: 'hero_avatar_Власникам',
                      radius: 23,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${'owner.hello'.tr()}, ${AuthErrorLocalizer.localizeStaffOrRoleName(user?.name, role: 'owner', languageCode: context.locale.languageCode)}',
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: isDark
                                          ? const [
                                              Color(0xFF0EA5E9),
                                              Color(0xFF0369A1),
                                            ]
                                          : const [
                                              Color(0xFF0284C7),
                                              Color(0xFF0369A1),
                                            ],
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        LucideIcons.crown,
                                        color: Colors.white,
                                        size: 10,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'CitySwim CEO',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'AquatixLab SaaS SuperAdmin',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    context.push('/superadmin');
                  },
                  icon: Icon(
                    LucideIcons.shieldCheck,
                    color: isDark
                        ? const Color(0xFF38BDF8)
                        : const Color(0xFF0284C7),
                    size: 19,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: isDark
                        ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                        : const Color(0xFFE0F2FE),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.all(8),
                    side: BorderSide(
                      color: isDark
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.28)
                          : const Color(0xFFBAE6FD),
                      width: 1,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const ThemeHeaderButton(size: 38),
                const SizedBox(width: 4),
                IconButton(
                  icon: Icon(
                    LucideIcons.logOut,
                    color: isDark
                        ? const Color(0xFFFB7185)
                        : const Color(0xFFE11D48),
                    size: 18,
                  ),
                  tooltip: 'owner.logout_tooltip'.tr(),
                  style: IconButton.styleFrom(
                    backgroundColor: isDark
                        ? const Color(0xFFF43F5E).withValues(alpha: 0.16)
                        : const Color(0xFFFFF1F2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.all(8),
                    side: BorderSide(
                      color: isDark
                          ? const Color(0xFFF43F5E).withValues(alpha: 0.35)
                          : const Color(0xFFFECDD3),
                      width: 1,
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    showDialog(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: isDark ? const Color(0xFF0F1E32) : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color: isDark
                                ? const Color(0xFFF43F5E).withValues(alpha: 0.45)
                                : const Color(0xFFFECDD3),
                          ),
                        ),
                        title: Text(
                          'parent.logout_confirm_title'.tr(),
                          style: TextStyle(
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        content: Text(
                          'parent.logout_confirm_message'.tr(),
                          style: TextStyle(
                            color: isDark ? Colors.white70 : const Color(0xFF475569),
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(
                              'parent.cancel'.tr(),
                              style: TextStyle(
                                color: isDark ? Colors.white60 : const Color(0xFF0284C7),
                              ),
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.redAccent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () async {
                              final authNotifier = ref.read(authControllerProvider.notifier);
                              final router = GoRouter.of(context);
                              Navigator.pop(ctx);
                              await authNotifier.logout();
                              if (context.mounted) {
                                router.go('/?skipSplash=true');
                              }
                            },
                            child: Text(
                              'parent.logout_short'.tr(),
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 2. SEGMENTED BRANCH SWITCHER (2..N філій)
  // ==========================================
  Widget _buildSegmentedBranchSwitcher(
    TenancyState tenancyState,
    AppThemeConfig themeConfig,
  ) {
    final isDark = themeConfig.isDark;
    final branches = tenancyState.availableBranches;

    final tabs = <Map<String, String>>[
      {
        'id': 'all',
        'label': 'owner.all_network'.tr(),
        'flag': '🌐',
        'currency': tenancyState.currencySymbol,
      },
      for (final b in branches)
        {
          'id': b.id,
          'label': b.id == 'kyiv'
              ? 'branches.city_kyiv'.tr()
              : (b.id == 'vienna' ? 'branches.city_vienna'.tr() : b.city),
          'flag': b.flagEmoji,
          'currency': b.currencySymbol,
        },
    ];

    LinearGradient gradientForTab(String tabId) {
      if (tabId == 'all') {
        return const LinearGradient(
          colors: [Color(0xFF4F46E5), Color(0xFF6366F1)],
        );
      }
      if (tabId == 'kyiv') {
        return LinearGradient(
          colors: isDark
              ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
              : const [Color(0xFF0284C7), Color(0xFF0369A1)],
        );
      }
      if (tabId == 'vienna') {
        return const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF4338CA)],
        );
      }
      return const LinearGradient(
        colors: [Color(0xFF059669), Color(0xFF047857)],
      );
    }

    Color shadowColorForTab(String tabId) {
      if (tabId == 'all') return const Color(0xFF4F46E5);
      if (tabId == 'kyiv') {
        return isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
      }
      if (tabId == 'vienna') return const Color(0xFF6366F1);
      return const Color(0xFF059669);
    }

    Widget buildTabChip(Map<String, String> tab, {required bool isScrollable}) {
      final tabId = tab['id']!;
      final isSelected =
          (tabId == 'all' && tenancyState.isAllLocations) ||
          (!tenancyState.isAllLocations &&
              tenancyState.activeBranch?.id == tabId);

      final chip = GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          ref.read(tenancyControllerProvider.notifier).switchBranch(tabId);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            vertical: 9,
            horizontal: isScrollable ? 14 : 6,
          ),
          decoration: BoxDecoration(
            gradient: isSelected ? gradientForTab(tabId) : null,
            borderRadius: BorderRadius.circular(14),
            border: isSelected
                ? Border.all(
                    color: Colors.white.withValues(alpha: 0.45),
                    width: 1,
                  )
                : Border.all(color: Colors.transparent),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: shadowColorForTab(
                        tabId,
                      ).withValues(alpha: isDark ? 0.38 : 0.24),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: isScrollable ? MainAxisSize.min : MainAxisSize.max,
            children: [
              if (tabId == 'all')
                Icon(
                  LucideIcons.globe,
                  size: 15,
                  color: isSelected
                      ? Colors.white
                      : (isDark
                            ? const Color(0xFF67E8F9)
                            : const Color(0xFF0284C7)),
                )
              else
                Text(tab['flag']!, style: const TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tab['label']!,
                    maxLines: 1,
                    style: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : (isDark
                                ? const Color(0xFFCBD5E1)
                                : const Color(0xFF475569)),
                      fontSize: 12.5,
                      fontWeight: isSelected
                          ? FontWeight.w900
                          : FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );

      if (isScrollable) {
        return Padding(padding: const EdgeInsets.only(right: 4), child: chip);
      }
      return Expanded(child: chip);
    }

    final useScroll = tabs.length > 3;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF071A2F).withValues(alpha: 0.94)
            : Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
              : const Color(0xFFBAE6FD),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.40)
                : const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: useScroll
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: tabs
                    .map((t) => buildTabChip(t, isScrollable: true))
                    .toList(),
              ),
            )
          : Row(
              children: tabs
                  .map((t) => buildTabChip(t, isScrollable: false))
                  .toList(),
            ),
    );
  }

  // ==========================================
  // 4. OPERATIONAL PULSE GRID (4 KPI Cards)
  // ==========================================
  Widget _buildOperationalPulseGrid(
    AppThemeConfig themeConfig,
    TenancyState tenancyState,
    OwnerAnalyticsState analytics,
    AdminDashboardState adminDashboard,
  ) {
    final isAll = tenancyState.isAllLocations;
    final activeBranchId = tenancyState.activeBranchId;
    final currentSummary = analytics.currentBranchSummary;
    final summaries = analytics.branchSummaries;

    final branchMetrics = adminDashboard.branchMetrics;
    final int clientsValue = isAll
        ? analytics.totalClients
        : (branchMetrics[activeBranchId]?.activeClientsCount ??
              currentSummary.clientCount);
    final int coachesValue = isAll
        ? (adminDashboard.totalCoachesCount > 0
              ? adminDashboard.totalCoachesCount
              : analytics.totalCoaches)
        : (branchMetrics[activeBranchId]?.totalCoachesCount ??
              currentSummary.coachCount);
    final int unpaidValue = isAll
        ? adminDashboard.unpaidSubscriptions
        : (branchMetrics[activeBranchId]?.unpaidSubscriptions ?? 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 12),
          child: Text(
            'owner.operational_status'.tr(),
            style: TextStyle(
              color: themeConfig.isDark
                  ? const Color(0xFF94A3B8)
                  : const Color(0xFF0F172A),
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
              shadows: themeConfig.isDark
                  ? null
                  : [
                      Shadow(
                        color: Colors.white.withValues(alpha: 0.9),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: OwnerExecutiveKpiCard(
                icon: LucideIcons.users,
                title: 'owner.clients'.tr(),
                value: '$clientsValue',
                sublabel: isAll
                    ? summaries
                          .map((s) => '${s.flagEmoji} ${s.clientCount}')
                          .join(' • ')
                    : 'owner.active_visitors'.tr(),
                accentColor: const Color(0xFF38BDF8),
                themeConfig: themeConfig,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OwnerExecutiveKpiCard(
                icon: LucideIcons.calendarCheck,
                title: 'owner.occupancy'.tr(),
                value: isAll
                    ? '${analytics.averageOccupancy}%'
                    : '${currentSummary.occupancyPercent}%',
                sublabel: isAll
                    ? summaries
                          .map((s) => '${s.flagEmoji} ${s.occupancyPercent}%')
                          .join(' • ')
                    : 'owner.occupancy_sublabel'.tr(),
                accentColor: const Color(0xFFF59E0B),
                themeConfig: themeConfig,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OwnerExecutiveKpiCard(
                icon: LucideIcons.userCheck,
                title: 'owner.coaches'.tr(),
                value: OwnerBranchPulseSection.formatCoachesCount(
                  context,
                  coachesValue,
                ),
                sublabel: isAll
                    ? '${summaries.map((s) => '${s.flagEmoji} ${branchMetrics[s.branchId]?.totalCoachesCount ?? s.coachCount}').join(' • ')} ➔'
                    : 'owner.staff_normal_arrow'.tr(),
                accentColor: const Color(0xFF10B981),
                themeConfig: themeConfig,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedTabIndex = 2);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OwnerExecutiveKpiCard(
                icon: LucideIcons.alertTriangle,
                title: 'owner.requires_attention'.tr(),
                value: 'owner.unpaid_count'.tr(
                  namedArgs: {'count': '$unpaidValue'},
                ),
                sublabel: 'owner.unpaid_arrow'.tr(),
                accentColor: const Color(0xFFF43F5E),
                themeConfig: themeConfig,
                isAttention: unpaidValue > 0,
                onTap: _openPaymentAttentionSheet,
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _timeframeSublabel(String timeframe) {
    switch (timeframe) {
      case 'day':
        return 'owner.for_period_day'.tr();
      case 'week':
        return 'owner.for_period_week'.tr();
      case 'quarter':
        return 'owner.for_period_quarter'.tr();
      case 'year':
        return 'owner.for_period_year'.tr();
      default:
        return 'owner.for_current_month'.tr();
    }
  }

  Widget _buildFinancialKpiGrid(
    AppThemeConfig themeConfig,
    TenancyState tenancyState,
    OwnerAnalyticsState analytics,
  ) {
    final isAll = tenancyState.isAllLocations;
    final summaries = analytics.branchSummaries;
    final currentSummary = analytics.currentBranchSummary;
    final periodSublabel = _timeframeSublabel(analytics.selectedTimeframe);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 12),
          child: Text(
            'owner.key_financial_metrics'.tr(),
            style: TextStyle(
              color: themeConfig.isDark
                  ? const Color(0xFF94A3B8)
                  : const Color(0xFF0F172A),
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
              shadows: themeConfig.isDark
                  ? null
                  : [
                      Shadow(
                        color: Colors.white.withValues(alpha: 0.9),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: OwnerExecutiveKpiCard(
                icon: LucideIcons.trendingUp,
                title: 'owner.client_ltv'.tr(),
                value: isAll
                    ? summaries.map((s) => s.formatLtv()).join(' / ')
                    : currentSummary.formatLtv(),
                sublabel: 'owner.avg_revenue_per_client'.tr(),
                accentColor: const Color(0xFF38BDF8),
                themeConfig: themeConfig,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OwnerExecutiveKpiCard(
                icon: LucideIcons.userMinus,
                title: 'owner.churn_title'.tr(),
                value: isAll
                    ? summaries
                          .map(
                            (s) => (s.totalRevenue == 0 && s.newSubscriptions == 0 && s.churnPercent >= 99.9)
                                ? '0.0%'
                                : '${s.churnPercent}%',
                          )
                          .join(' / ')
                    : ((currentSummary.totalRevenue == 0 &&
                              currentSummary.newSubscriptions == 0 &&
                              currentSummary.churnPercent >= 99.9)
                          ? '0.0%'
                          : '${currentSummary.churnPercent}%'),
                sublabel: periodSublabel,
                accentColor: const Color(0xFF10B981),
                themeConfig: themeConfig,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OwnerExecutiveKpiCard(
                icon: LucideIcons.shoppingCart,
                title: 'owner.new_subscriptions_title'.tr(),
                value: isAll
                    ? summaries.map((s) => '${s.newSubscriptions}').join(' / ')
                    : '${currentSummary.newSubscriptions}',
                sublabel: periodSublabel,
                accentColor: const Color(0xFF818CF8),
                themeConfig: themeConfig,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OwnerExecutiveKpiCard(
                icon: LucideIcons.receipt,
                title: 'owner.average_check_title'.tr(),
                value: isAll
                    ? summaries
                          .map((s) => s.formatMoney(s.averageCheck))
                          .join(' / ')
                    : currentSummary.formatMoney(currentSummary.averageCheck),
                sublabel: 'owner.subs_and_single_sublabel'.tr(),
                accentColor: const Color(0xFFF59E0B),
                themeConfig: themeConfig,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ==========================================
  // FLOATING APPLE VISIONOS BOTTOM NAV BAR
  // ==========================================
  Widget _buildBottomNav(AppThemeConfig themeConfig) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 20.0),
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Container(
        height: 70,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          boxShadow: themeConfig.isDark
              ? [
                  BoxShadow(
                    color: themeConfig.accentPrimary.withValues(alpha: 0.12),
                    blurRadius: 24,
                    spreadRadius: -1,
                    offset: const Offset(0, 6),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.65),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ]
              : [
                  BoxShadow(
                    color: const Color(0xFF0284C7).withValues(alpha: 0.16),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: themeConfig.isDark
                    ? const [Color(0xFF0E2C4D), Color(0xFF07192C)]
                    : const [Color(0xFFFFFFFF), Color(0xFFF8FAFC)],
              ),
              border: Border.all(
                color: themeConfig.isDark
                    ? themeConfig.accentPrimary.withValues(alpha: 0.24)
                    : const Color(0xFFBAE6FD),
                width: 1.2,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            child: GNav(
              rippleColor: themeConfig.accentPrimary.withValues(alpha: 0.1),
              hoverColor: themeConfig.accentPrimary.withValues(alpha: 0.1),
              gap: 5,
              activeColor: themeConfig.isDark
                  ? Colors.white
                  : const Color(0xFF0284C7),
              iconSize: 19,
              textStyle: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 11,
                color: themeConfig.isDark
                    ? Colors.white
                    : const Color(0xFF0284C7),
                letterSpacing: 0.1,
              ),
              tabBorderRadius: 20,
              tabActiveBorder: Border.all(
                color: themeConfig.isDark
                    ? themeConfig.accentPrimary.withValues(alpha: 0.35)
                    : const Color(0xFF38BDF8).withValues(alpha: 0.50),
                width: 1.0,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
              duration: const Duration(milliseconds: 300),
              tabBackgroundColor: themeConfig.isDark
                  ? themeConfig.accentPrimary.withValues(alpha: 0.30)
                  : const Color(0xFF0284C7).withValues(alpha: 0.12),
              color: themeConfig.isDark
                  ? Colors.white60
                  : const Color(0xFF64748B),
              tabs: [
                GButton(
                  icon: LucideIcons.layoutDashboard,
                  text: 'owner.tab_pulse'.tr(),
                ),
                GButton(
                  icon: LucideIcons.trendingUp,
                  text: 'owner.tab_finances'.tr(),
                ),
                GButton(icon: LucideIcons.users, text: 'owner.tab_team'.tr()),
                GButton(
                  icon: LucideIcons.banknote,
                  text: 'owner.tab_payouts'.tr(),
                ),
              ],
              selectedIndex: _selectedTabIndex,
              onTabChange: (i) {
                HapticFeedback.selectionClick();
                setState(() => _selectedTabIndex = i);
              },
            ),
          ),
        ),
          ),
        ),
      ),
    );
  }
}
