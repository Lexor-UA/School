import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/shared/widgets/animated_water_background.dart';
import 'package:swimming_school_app/shared/widgets/water_particles.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/branch_selector_pill.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/owner/controllers/owner_analytics_controller.dart';
import 'package:go_router/go_router.dart';

class OwnerReportsScreen extends ConsumerStatefulWidget {
  const OwnerReportsScreen({super.key});

  @override
  ConsumerState<OwnerReportsScreen> createState() => _OwnerReportsScreenState();
}

class _OwnerReportsScreenState extends ConsumerState<OwnerReportsScreen> {
  String _selectedTimeframe = 'month';

  @override
  Widget build(BuildContext context) {
    final themeConfig = ref.watch(appThemeControllerProvider);
    final tenancyState = ref.watch(tenancyControllerProvider);
    final analytics = ref.watch(ownerAnalyticsControllerProvider);
    final isDark = themeConfig.isDark;

    return Scaffold(
      backgroundColor: themeConfig.scaffoldBg,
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
          SafeArea(
            child: Column(
              children: [
                _buildHeader(context, themeConfig),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildTotalRevenueCard(themeConfig, tenancyState, analytics)
                            .animate()
                            .fadeIn()
                            .slideY(begin: 0.1),
                        const SizedBox(height: 24),
                        _buildTimeframeSelector(themeConfig, analytics).animate().fadeIn(delay: 100.ms),
                        const SizedBox(height: 24),
                        Text(
                          'owner.reports.revenue_structure_upper'.tr(),
                          style: TextStyle(
                            color: isDark ? Colors.white70 : themeConfig.textSecondary,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                        ).animate().fadeIn(delay: 200.ms),
                        const SizedBox(height: 16),
                        _buildRevenueBreakdown(themeConfig, analytics).animate().fadeIn(delay: 300.ms).slideY(begin: 0.1),
                        const SizedBox(height: 32),
                        Text(
                          'owner.reports.key_metrics_upper'.tr(),
                          style: TextStyle(
                            color: isDark ? Colors.white70 : themeConfig.textSecondary,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                        ).animate().fadeIn(delay: 400.ms),
                        const SizedBox(height: 16),
                        _buildMetricRow(
                          LucideIcons.users,
                          'owner.reports.client_base'.tr(),
                          tenancyState.isAllLocations
                              ? '${analytics.totalClients}'
                              : '${analytics.currentBranchSummary.clientCount}',
                          _formatGrowthBadge(
                            tenancyState.isAllLocations
                                ? analytics.averageRevenueGrowth
                                : analytics.currentBranchSummary.revenueGrowth,
                          ),
                          const Color(0xFF38BDF8),
                          LucideIcons.userMinus,
                          'owner.reports.churn_label'.tr(),
                          tenancyState.isAllLocations
                              ? analytics.branchSummaries.map((s) => '${s.churnPercent}%').join(' / ')
                              : '${analytics.currentBranchSummary.churnPercent}%',
                          tenancyState.isAllLocations
                              ? '${analytics.averageOccupancy}% occ.'
                              : '${analytics.currentBranchSummary.occupancyPercent}% occ.',
                          Colors.greenAccent,
                          themeConfig,
                        ).animate().fadeIn(delay: 500.ms).slideX(begin: 0.1),
                        const SizedBox(height: 16),
                        _buildMetricRow(
                          LucideIcons.trendingUp,
                          'owner.reports.client_ltv'.tr(),
                          tenancyState.isAllLocations
                              ? analytics.branchSummaries.map((s) => s.formatLtv()).join(' / ')
                              : analytics.currentBranchSummary.formatLtv(),
                          _formatGrowthBadge(
                            tenancyState.isAllLocations
                                ? analytics.averageRevenueGrowth
                                : analytics.currentBranchSummary.revenueGrowth,
                          ),
                          Colors.orangeAccent,
                          LucideIcons.shoppingCart,
                          'owner.reports.new_subscriptions'.tr(),
                          tenancyState.isAllLocations
                              ? '${analytics.totalNewSubscriptions}'
                              : '${analytics.currentBranchSummary.newSubscriptions}',
                          tenancyState.isAllLocations
                              ? analytics.branchSummaries.map((s) => '${s.newSubscriptions}').join(' / ')
                              : analytics.currentBranchSummary.formatMoney(analytics.currentBranchSummary.averageCheck),
                          Colors.purpleAccent,
                          themeConfig,
                        ).animate().fadeIn(delay: 600.ms).slideX(begin: 0.1),
                        const SizedBox(height: 40),
                      ],
                    ),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 16.0, 20.0, 8.0),
      child: Row(
        children: [
          IconButton(
            icon: Icon(LucideIcons.arrowLeft, color: themeConfig.textPrimary),
            onPressed: () => context.pop(),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'owner.reports.title'.tr(),
              style: TextStyle(
                color: themeConfig.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
          const BranchSelectorPill(),
        ],
      ),
    );
  }

  String _formatGrowthBadge(double val) {
    final sign = val >= 0 ? '+' : '';
    return '$sign${val.toStringAsFixed(1)}%';
  }

  Widget _buildTotalRevenueCard(
    AppThemeConfig themeConfig,
    TenancyState tenancyState,
    OwnerAnalyticsState analytics,
  ) {
    final isDark = themeConfig.isDark;
    final summaries = analytics.branchSummaries;

    // Режим "Всі локації": окремі показники для кожної філії без змішування валют (ТЗ п. 26)
    if (tenancyState.isAllLocations) {
      final avgGrowth = analytics.averageRevenueGrowth;
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: isDark ? const Color(0xFF818CF8).withValues(alpha: 0.35) : themeConfig.cardBorder,
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark ? const Color(0xFF6366F1).withValues(alpha: 0.1) : const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 20,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  'owner.reports.net_profit_by_branch_upper'.tr(),
                  style: const TextStyle(
                    color: Color(0xFF818CF8),
                    fontSize: 12,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (avgGrowth >= 0 ? const Color(0xFF10B981) : const Color(0xFFF43F5E)).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'owner.reports.growth_total_badge'.tr(namedArgs: {'percent': avgGrowth.toStringAsFixed(1)}),
                    style: TextStyle(
                      color: avgGrowth >= 0 ? const Color(0xFF10B981) : const Color(0xFFF43F5E),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (summaries.length <= 2)
              Row(
                children: [
                  for (int i = 0; i < summaries.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(child: _buildBranchProfitBox(summaries[i], isDark, themeConfig)),
                  ],
                ],
              )
            else
              Column(
                children: [
                  for (int i = 0; i < summaries.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _buildBranchProfitBox(summaries[i], isDark, themeConfig),
                  ],
                ],
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  LucideIcons.info,
                  size: 13,
                  color: isDark ? Colors.white38 : themeConfig.textSecondary.withValues(alpha: 0.6),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'owner.reports.multicurrency_info_note'.tr(),
                    style: TextStyle(
                      color: isDark ? Colors.white38 : themeConfig.textSecondary.withValues(alpha: 0.7),
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // Режим однієї філії (Київ або Відень)
    final summary = analytics.currentBranchSummary;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: isDark ? Colors.blueAccent.withValues(alpha: 0.3) : themeConfig.cardBorder,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.blueAccent.withValues(alpha: 0.1) : const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 20,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    'owner.reports.net_profit_upper'.tr(),
                    style: TextStyle(
                      color: isDark ? Colors.white70 : themeConfig.textSecondary,
                      fontSize: 12,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${summary.flagEmoji} ${summary.branchName}',
                      style: TextStyle(
                        color: themeConfig.textPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (summary.revenueGrowth >= 0
                          ? (isDark ? Colors.greenAccent : const Color(0xFF059669))
                          : const Color(0xFFF43F5E))
                      .withValues(alpha: isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _formatGrowthBadge(summary.revenueGrowth),
                  style: TextStyle(
                    color: summary.revenueGrowth >= 0
                        ? (isDark ? Colors.greenAccent : const Color(0xFF047857))
                        : const Color(0xFFF43F5E),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              summary.formatNetProfit(),
              style: TextStyle(
                color: themeConfig.textPrimary,
                fontSize: 44,
                fontWeight: FontWeight.bold,
                letterSpacing: -1,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'owner.reports.expenses_with_amount'.tr(namedArgs: {'amount': summary.formatExpenses()}),
            style: TextStyle(color: isDark ? Colors.pinkAccent : const Color(0xFFE11D48), fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeframeSelector(AppThemeConfig themeConfig, OwnerAnalyticsState analytics) {
    final activePeriod = analytics.selectedTimeframe.isNotEmpty ? analytics.selectedTimeframe : _selectedTimeframe;
    final periods = [
      {'id': 'week', 'label': 'owner.week'.tr()},
      {'id': 'month', 'label': 'owner.month'.tr()},
      {'id': 'quarter', 'label': 'owner.reports.quarter'.tr()},
      {'id': 'year', 'label': 'owner.reports.year'.tr()},
    ];
    return Row(
      children: periods.map((item) {
        final period = item['id']!;
        final label = item['label']!;
        final isSelected = activePeriod == period;
        return Expanded(
          child: GestureDetector(
            onTap: () {
              setState(() => _selectedTimeframe = period);
              ref.read(ownerAnalyticsControllerProvider.notifier).setTimeframe(period);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected
                    ? themeConfig.accentPrimary.withValues(alpha: 0.2)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected
                      ? themeConfig.accentPrimary
                      : (themeConfig.isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black12),
                ),
              ),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: isSelected
                          ? themeConfig.accentPrimary
                          : (themeConfig.isDark ? Colors.white54 : themeConfig.textSecondary),
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildBranchProfitBox(
    BranchFinancialSummary summary,
    bool isDark,
    AppThemeConfig themeConfig,
  ) {
    final borderAccent = summary.branchId == 'kyiv'
        ? const Color(0xFF38BDF8).withValues(alpha: 0.22)
        : (summary.branchId == 'vienna'
            ? const Color(0xFF818CF8).withValues(alpha: 0.3)
            : const Color(0xFF10B981).withValues(alpha: 0.3));
    final cityLabel = summary.branchId == 'kyiv'
        ? 'branches.city_kyiv'.tr()
        : (summary.branchId == 'vienna' ? 'branches.city_vienna'.tr() : summary.branchName);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? borderAccent : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(summary.flagEmoji, style: const TextStyle(fontSize: 18)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  cityLabel,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              summary.formatNetProfit(),
              style: TextStyle(
                color: themeConfig.textPrimary,
                fontSize: 24,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'owner.reports.expenses_with_amount'.tr(namedArgs: {'amount': summary.formatExpenses()}),
            style: TextStyle(color: isDark ? Colors.pinkAccent : const Color(0xFFE11D48), fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildRevenueBreakdown(AppThemeConfig themeConfig, OwnerAnalyticsState analytics) {
    final isDark = themeConfig.isDark;
    final shares = analytics.revenueCategoryShares;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.05) : themeConfig.cardBorder,
        ),
      ),
      child: Column(
        children: [
          _buildBreakdownItem('owner.reports.group_trainings'.tr(), shares.groupPercent, const Color(0xFF38BDF8), themeConfig),
          const SizedBox(height: 16),
          _buildBreakdownItem('owner.reports.indiv_trainings'.tr(), shares.individualPercent, Colors.purpleAccent, themeConfig),
          const SizedBox(height: 16),
          _buildBreakdownItem('owner.reports.single_visits'.tr(), shares.singleVisitPercent, Colors.orangeAccent, themeConfig),
        ],
      ),
    );
  }

  Widget _buildBreakdownItem(String label, int percentage, Color color, AppThemeConfig themeConfig) {
    final effectiveColor = themeConfig.adaptColorForTheme(color);
    return Row(
      children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: effectiveColor, shape: BoxShape.circle)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: themeConfig.textPrimary,
              fontSize: 14,
            ),
          ),
        ),
        Text('$percentage%', style: TextStyle(color: effectiveColor, fontWeight: FontWeight.bold)),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: percentage / 100,
              backgroundColor: themeConfig.isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.05),
              valueColor: AlwaysStoppedAnimation<Color>(effectiveColor),
              minHeight: 8,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetricRow(
    IconData icon1,
    String label1,
    String val1,
    String change1,
    Color color1,
    IconData icon2,
    String label2,
    String val2,
    String change2,
    Color color2,
    AppThemeConfig themeConfig,
  ) {
    return Row(
      children: [
        Expanded(child: _buildSmallMetricCard(icon1, label1, val1, change1, color1, themeConfig)),
        const SizedBox(width: 16),
        Expanded(child: _buildSmallMetricCard(icon2, label2, val2, change2, color2, themeConfig)),
      ],
    );
  }

  Widget _buildSmallMetricCard(
    IconData icon,
    String label,
    String value,
    String change,
    Color color,
    AppThemeConfig themeConfig,
  ) {
    final isPositive = change.startsWith('+');
    final isDark = themeConfig.isDark;
    final effectiveColor = themeConfig.adaptColorForTheme(color);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.05) : themeConfig.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: effectiveColor, size: 20),
              Text(
                change,
                style: TextStyle(
                  color: isPositive
                      ? (isDark ? Colors.greenAccent : const Color(0xFF059669))
                      : (isDark ? Colors.pinkAccent : const Color(0xFFE11D48)),
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            value,
            style: TextStyle(
              color: themeConfig.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: isDark ? Colors.white54 : themeConfig.textSecondary,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
