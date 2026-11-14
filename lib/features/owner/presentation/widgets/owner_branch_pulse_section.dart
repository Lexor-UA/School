import 'dart:ui';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/owner/controllers/owner_analytics_controller.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';

class OwnerBranchPulseSection extends StatelessWidget {
  final AppThemeConfig themeConfig;
  final TenancyState tenancyState;
  final OwnerAnalyticsState analytics;
  final ValueChanged<String> onSelectBranch;

  const OwnerBranchPulseSection({
    super.key,
    required this.themeConfig,
    required this.tenancyState,
    required this.analytics,
    required this.onSelectBranch,
  });

  String _formatSignedGrowth(double growth) {
    final sign = growth >= 0 ? '+' : '';
    return '$sign${growth.toStringAsFixed(1)}%';
  }

  String _formatClientsCount(BuildContext context, int count) {
    final lang = context.locale.languageCode.toLowerCase();
    if (lang == 'en' || lang == 'de') {
      return count == 1
          ? 'owner.clients_count_one'.tr(namedArgs: {'count': '$count'})
          : 'owner.clients_count_many'.tr(namedArgs: {'count': '$count'});
    }
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod100 >= 11 && mod100 <= 19) {
      return 'owner.clients_count_many'.tr(namedArgs: {'count': '$count'});
    }
    if (mod10 == 1) {
      return 'owner.clients_count_one'.tr(namedArgs: {'count': '$count'});
    }
    if (mod10 >= 2 && mod10 <= 4) {
      return 'owner.clients_count_few'.tr(namedArgs: {'count': '$count'});
    }
    return 'owner.clients_count_many'.tr(namedArgs: {'count': '$count'});
  }

  static String formatCoachesCount(BuildContext context, int count) {
    final lang = context.locale.languageCode.toLowerCase();
    if (lang == 'en' || lang == 'de') {
      return count == 1
          ? 'owner.coaches_count_one'.tr(namedArgs: {'count': '$count'})
          : 'owner.coaches_count_many'.tr(namedArgs: {'count': '$count'});
    }
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod100 >= 11 && mod100 <= 19) {
      return 'owner.coaches_count_many'.tr(namedArgs: {'count': '$count'});
    }
    if (mod10 == 1) {
      return 'owner.coaches_count_one'.tr(namedArgs: {'count': '$count'});
    }
    if (mod10 >= 2 && mod10 <= 4) {
      return 'owner.coaches_count_few'.tr(namedArgs: {'count': '$count'});
    }
    return 'owner.coaches_count_many'.tr(namedArgs: {'count': '$count'});
  }

  @override
  Widget build(BuildContext context) {
    if (tenancyState.isAllLocations) {
      return _buildDualBranchPulseCards(context);
    }
    return _buildSingleBranchDeepCard();
  }

  Widget _buildDualBranchPulseCards(BuildContext context) {
    final isDark = themeConfig.isDark;
    final summaries = analytics.branchSummaries;

    List<Color> gradientForBranch(String branchId, int idx) {
      if (branchId == 'kyiv') {
        return isDark
            ? [const Color(0xFF0C2442), const Color(0xFF051222)]
            : [Colors.white, const Color(0xFFF0F9FF)];
      }
      if (branchId == 'vienna') {
        return isDark
            ? [const Color(0xFF1E1742), const Color(0xFF0A0C22)]
            : [Colors.white, const Color(0xFFFAF5FF)];
      }
      return isDark
          ? [const Color(0xFF0B2922), const Color(0xFF051814)]
          : [Colors.white, const Color(0xFFECFDF5)];
    }

    Color accentForBranch(String branchId, int idx) {
      if (branchId == 'kyiv') return const Color(0xFF00E5FF);
      if (branchId == 'vienna') return const Color(0xFFA855F7);
      const extraAccents = [
        Color(0xFF10B981),
        Color(0xFFF59E0B),
        Color(0xFFEC4899),
      ];
      return extraAccents[idx % extraAccents.length];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < summaries.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _buildBranchPulseCard(
            flag: summaries[i].flagEmoji,
            branchName: summaries[i].branchName,
            currencyCode:
                '${summaries[i].currencyCode} (${summaries[i].currencySymbol})',
            revenueText: summaries[i].formatRevenue(),
            profitText: summaries[i].formatNetProfit(),
            expensesText: summaries[i].formatExpenses(),
            growthText: _formatSignedGrowth(summaries[i].revenueGrowth),
            statusText:
                '🟢 ${(summaries[i].branchId == 'vienna' ? 'owner.status_active_growth' : 'owner.status_stable_operation').tr()} • ${_formatClientsCount(context, summaries[i].clientCount)} • ${formatCoachesCount(context, summaries[i].coachCount)}',
            primaryGradient: gradientForBranch(summaries[i].branchId, i),
            accentColor: accentForBranch(summaries[i].branchId, i),
            onTap: () {
              HapticFeedback.selectionClick();
              onSelectBranch(summaries[i].branchId);
            },
          ),
        ],
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0C1F38).withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.90),
            gradient: isDark
                ? null
                : const LinearGradient(
                    colors: [Colors.white, Color(0xFFF0F9FF)],
                  ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFBAE6FD),
            ),
            boxShadow: [
              if (!isDark)
                BoxShadow(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: Row(
            children: [
              Icon(
                LucideIcons.shieldCheck,
                size: 14,
                color: isDark
                    ? const Color(0xFF38BDF8)
                    : const Color(0xFF0284C7),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'owner.multicurrency_control_note'.tr(),
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF0F172A),
                    fontSize: 11,
                    fontWeight: isDark ? FontWeight.w600 : FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBranchPulseCard({
    required String flag,
    required String branchName,
    required String currencyCode,
    required String revenueText,
    required String profitText,
    required String expensesText,
    required String growthText,
    required String statusText,
    required List<Color> primaryGradient,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    final isDark = themeConfig.isDark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: primaryGradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isDark
                      ? accentColor.withValues(alpha: 0.35)
                      : const Color(0xFFBAE6FD),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: accentColor.withValues(alpha: isDark ? 0.12 : 0.06),
                    blurRadius: 20,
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
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white10
                                  : Colors.black.withValues(alpha: 0.04),
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              flag,
                              style: const TextStyle(fontSize: 18),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                branchName,
                                style: TextStyle(
                                  color: themeConfig.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.2,
                                ),
                              ),
                              Text(
                                currencyCode,
                                style: TextStyle(
                                  color: isDark
                                      ? accentColor
                                      : (accentColor == const Color(0xFF00E5FF)
                                            ? const Color(0xFF0284C7)
                                            : const Color(0xFF7C3AED)),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF10B981).withValues(alpha: 0.20)
                              : const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(
                              0xFF10B981,
                            ).withValues(alpha: isDark ? 0.40 : 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.trendingUp,
                              size: 13,
                              color: isDark
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFF047857),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              growthText,
                              style: TextStyle(
                                color: isDark
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF047857),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'owner.monthly_revenue_upper'.tr(),
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    revenueText,
                    style: TextStyle(
                      color: themeConfig.textPrimary,
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.black.withValues(alpha: 0.35)
                          : const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : const Color(0xFFBAE6FD),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 6,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.arrowUpRight,
                                  size: 14,
                                  color: isDark
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFF047857),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'owner.profit_with_amount'.tr(
                                    namedArgs: {'amount': profitText},
                                  ),
                                  style: TextStyle(
                                    color: isDark
                                        ? const Color(0xFF10B981)
                                        : const Color(0xFF047857),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 5,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              'owner.reports.expenses_with_amount'.tr(
                                namedArgs: {'amount': expensesText},
                              ),
                              style: TextStyle(
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF334155),
                                fontSize: 12,
                                fontWeight: isDark
                                    ? FontWeight.w600
                                    : FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    statusText,
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFFB0D4EC)
                          : const Color(0xFF334155),
                      fontSize: 11.5,
                      fontWeight: isDark ? FontWeight.w600 : FontWeight.w700,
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

  Widget _buildSingleBranchDeepCard() {
    final summary = analytics.currentBranchSummary;
    final isVienna = summary.branchId == 'vienna';
    final isKyiv = summary.branchId == 'kyiv';
    final isDark = themeConfig.isDark;

    final primaryAccent = isVienna
        ? const Color(0xFFA855F7)
        : (isKyiv ? const Color(0xFF00E5FF) : const Color(0xFF10B981));

    final marginRatio = summary.totalRevenue > 0
        ? (summary.netProfit / summary.totalRevenue)
        : 0.0;
    final marginPercentStr = summary.totalRevenue > 0
        ? '${(marginRatio * 100).toStringAsFixed(1)}%'
        : '0.0%';

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? (isVienna
                        ? [const Color(0xFF1C133B), const Color(0xFF0B071A)]
                        : (isKyiv
                              ? [
                                  const Color(0xFF0C2442),
                                  const Color(0xFF061426),
                                ]
                              : [
                                  const Color(0xFF0B2922),
                                  const Color(0xFF051814),
                                ]))
                  : [
                      Colors.white,
                      isVienna
                          ? const Color(0xFFFAF5FF)
                          : (isKyiv
                                ? const Color(0xFFF0F9FF)
                                : const Color(0xFFECFDF5)),
                    ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: isDark
                  ? primaryAccent.withValues(alpha: 0.38)
                  : const Color(0xFFBAE6FD),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: primaryAccent.withValues(alpha: isDark ? 0.16 : 0.08),
                blurRadius: 24,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(
                        summary.flagEmoji,
                        style: const TextStyle(fontSize: 22),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        summary.branchName,
                        style: TextStyle(
                          color: themeConfig.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(
                        0xFF10B981,
                      ).withValues(alpha: isDark ? 0.20 : 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.40),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          summary.revenueGrowth >= 0
                              ? LucideIcons.trendingUp
                              : LucideIcons.trendingDown,
                          size: 14,
                          color: summary.revenueGrowth >= 0
                              ? const Color(0xFF10B981)
                              : const Color(0xFFF43F5E),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _formatSignedGrowth(summary.revenueGrowth),
                          style: TextStyle(
                            color: summary.revenueGrowth >= 0
                                ? const Color(0xFF10B981)
                                : const Color(0xFFF43F5E),
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'owner.total_revenue'.tr().toUpperCase(),
                style: TextStyle(
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                summary.formatRevenue(),
                style: TextStyle(
                  color: themeConfig.textPrimary,
                  fontSize: 42,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'owner.business_margin'.tr(),
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'owner.net_profit_percent'.tr(
                      namedArgs: {'percent': marginPercentStr},
                    ),
                    style: const TextStyle(
                      color: Color(0xFF10B981),
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 7,
                  child: LinearProgressIndicator(
                    value: marginRatio.clamp(0.0, 1.0),
                    backgroundColor: isDark
                        ? Colors.white10
                        : const Color(0xFFE0F2FE),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF10B981),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.35)
                      : const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : const Color(0xFFBAE6FD),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'owner.net_profit_label'.tr(),
                              style: TextStyle(
                                color: isDark
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF047857),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              summary.formatNetProfit(),
                              style: TextStyle(
                                color: isDark
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF047857),
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 28,
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      color: isDark ? Colors.white12 : const Color(0xFFBAE6FD),
                    ),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'owner.school_expenses'.tr(),
                              style: TextStyle(
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF475569),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              summary.formatExpenses(),
                              style: TextStyle(
                                color: themeConfig.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 28,
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      color: isDark ? Colors.white12 : const Color(0xFFBAE6FD),
                    ),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'owner.client_ltv'.tr(),
                              style: TextStyle(
                                color: isDark
                                    ? primaryAccent
                                    : (primaryAccent == const Color(0xFF00E5FF)
                                          ? const Color(0xFF0284C7)
                                          : const Color(0xFF7C3AED)),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              summary.formatLtv(),
                              style: TextStyle(
                                color: isDark
                                    ? primaryAccent
                                    : (primaryAccent == const Color(0xFF00E5FF)
                                          ? const Color(0xFF0284C7)
                                          : const Color(0xFF7C3AED)),
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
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
    );
  }
}

class OwnerExecutiveKpiCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String sublabel;
  final Color accentColor;
  final AppThemeConfig themeConfig;
  final bool isAttention;
  final VoidCallback? onTap;

  const OwnerExecutiveKpiCard({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.sublabel,
    required this.accentColor,
    required this.themeConfig,
    this.isAttention = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = themeConfig.isDark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? (isAttention
                            ? [const Color(0xFF2D121D), const Color(0xFF14080E)]
                            : [
                                const Color(0xFF0C2038),
                                const Color(0xFF061220),
                              ])
                      : (isAttention
                            ? [const Color(0xFFFFF1F2), Colors.white]
                            : [Colors.white, const Color(0xFFF8FAFC)]),
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isAttention
                      ? const Color(
                          0xFFF43F5E,
                        ).withValues(alpha: isDark ? 0.45 : 0.35)
                      : (isDark
                            ? accentColor.withValues(alpha: 0.25)
                            : const Color(0xFFBAE6FD)),
                  width: 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: accentColor.withValues(alpha: isDark ? 0.12 : 0.06),
                    blurRadius: 14,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(
                            alpha: isDark ? 0.16 : 0.12,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(icon, color: accentColor, size: 18),
                      ),
                      if (isAttention)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFF43F5E,
                            ).withValues(alpha: isDark ? 0.20 : 0.14),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(
                                0xFFF43F5E,
                              ).withValues(alpha: isDark ? 0.30 : 0.25),
                            ),
                          ),
                          child: Text(
                            'owner.attention_badge'.tr(),
                            style: const TextStyle(
                              color: Color(0xFFF43F5E),
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: TextStyle(
                        color: isAttention
                            ? const Color(0xFFF43F5E)
                            : themeConfig.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.2,
                      ),
                      maxLines: 1,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF475569),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    sublabel,
                    style: TextStyle(
                      color: isAttention
                          ? const Color(0xFFF43F5E)
                          : (isDark
                                ? const Color(0xFFB0D4EC)
                                : const Color(0xFF0284C7)),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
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
