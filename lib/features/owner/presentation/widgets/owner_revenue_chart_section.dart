import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/owner/controllers/owner_analytics_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';

class OwnerRevenueChartSection extends StatelessWidget {
  final AppThemeConfig themeConfig;
  final TenancyState tenancyState;
  final OwnerAnalyticsState analytics;
  final String selectedTimeframe;
  final int? selectedChartPointIndex;
  final ValueChanged<String> onTimeframeSelected;
  final ValueChanged<int> onPointSelected;

  const OwnerRevenueChartSection({
    super.key,
    required this.themeConfig,
    required this.tenancyState,
    required this.analytics,
    required this.selectedTimeframe,
    required this.selectedChartPointIndex,
    required this.onTimeframeSelected,
    required this.onPointSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = themeConfig.isDark;
    final isAll = tenancyState.isAllLocations;
    final summaries = analytics.branchSummaries;
    final currentSummary = analytics.currentBranchSummary;
    final activeTimeframe = analytics.selectedTimeframe.isNotEmpty
        ? analytics.selectedTimeframe
        : selectedTimeframe;

    final templateBuckets = currentSummary.chartBuckets;
    final bucketCount = templateBuckets.isNotEmpty ? templateBuckets.length : 4;

    String localizeBucketLabel(String rawLabel, int index) {
      if (activeTimeframe == 'day') return rawLabel;
      if (activeTimeframe == 'week') {
        final dayIdx = int.tryParse(rawLabel) ?? (index + 1);
        return 'common.day_short_$dayIdx'.tr();
      }
      if (activeTimeframe == 'month') {
        return 'owner.week_num'.tr(namedArgs: {'num': '${index + 1}'});
      }
      if (activeTimeframe == 'quarter' && rawLabel.startsWith('M')) {
        final m = int.tryParse(rawLabel.substring(1));
        if (m != null) return 'common.month_$m'.tr();
      }
      return rawLabel;
    }

    final points = <OwnerChartPoint>[];
    for (int i = 0; i < bucketCount; i++) {
      final rawLabel = i < templateBuckets.length
          ? templateBuckets[i].label
          : '${i + 1}';
      final dateLabel = localizeBucketLabel(rawLabel, i);
      final xFraction = bucketCount > 1 ? (i / (bucketCount - 1)) : 0.5;

      late final String amountLabel;
      late final double yFraction;

      if (isAll) {
        amountLabel = summaries
            .map((s) {
              final cum = i < s.chartBuckets.length
                  ? s.chartBuckets[i].cumulativeRevenue
                  : s.totalRevenue;
              return s.formatMoney(cum);
            })
            .join(' • ');

        final ratios = <double>[];
        for (final s in summaries) {
          if (s.totalRevenue > 0 && i < s.chartBuckets.length) {
            ratios.add(
              (s.chartBuckets[i].cumulativeRevenue / s.totalRevenue).clamp(
                0.0,
                1.0,
              ),
            );
          }
        }
        if (ratios.isEmpty) {
          yFraction = 0.85;
        } else {
          final avgRatio = ratios.fold(0.0, (a, b) => a + b) / ratios.length;
          yFraction = 0.86 - (avgRatio * 0.76);
        }
      } else {
        final cum = i < currentSummary.chartBuckets.length
            ? currentSummary.chartBuckets[i].cumulativeRevenue
            : currentSummary.totalRevenue;
        amountLabel = currentSummary.formatMoney(cum);
        if (currentSummary.totalRevenue <= 0) {
          yFraction = 0.85;
        } else {
          final ratio = (cum / currentSummary.totalRevenue).clamp(0.0, 1.0);
          yFraction = 0.86 - (ratio * 0.76);
        }
      }

      points.add(
        OwnerChartPoint(
          dateLabel: dateLabel,
          amountLabel: amountLabel,
          xFraction: xFraction,
          yFraction: yFraction,
        ),
      );
    }

    final activePointIndex =
        (selectedChartPointIndex != null &&
            selectedChartPointIndex! < points.length)
        ? selectedChartPointIndex!
        : points.length - 1;

    return RepaintBoundary(
      child: Container(
        height: 274,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [
                    const Color(0xFF0A2038).withValues(alpha: 0.94),
                    const Color(0xFF061526).withValues(alpha: 0.96),
                  ]
                : [Colors.white, const Color(0xFFF8FAFC)],
          ),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
            color: isDark
                ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                : const Color(0xFFBAE6FD),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.35)
                  : const Color(0xFF0F172A).withValues(alpha: 0.05),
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
                  child: Text(
                    'owner.profit_dynamics'.tr(),
                    style: TextStyle(
                      color: themeConfig.textPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.2,
                    ),
                    maxLines: 1,
                  ),
                ),
                Row(
                  children:
                      [
                        {'key': 'owner.day'.tr(), 'val': 'day'},
                        {'key': 'owner.week'.tr(), 'val': 'week'},
                        {'key': 'owner.month'.tr(), 'val': 'month'},
                      ].map((item) {
                        final periodLabel = item['key']!;
                        final periodVal = item['val']!;
                        final isSelected = selectedTimeframe == periodVal;

                        return GestureDetector(
                          onTap: () => onTimeframeSelected(periodVal),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.only(left: 3),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4.5,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? (isDark
                                        ? const Color(
                                            0xFF38BDF8,
                                          ).withValues(alpha: 0.20)
                                        : const Color(
                                            0xFF0284C7,
                                          ).withValues(alpha: 0.12))
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected
                                    ? (isDark
                                          ? const Color(0xFF38BDF8)
                                          : const Color(0xFF0284C7))
                                    : Colors.transparent,
                              ),
                            ),
                            child: Text(
                              periodLabel,
                              style: TextStyle(
                                color: isSelected
                                    ? (isDark
                                          ? const Color(0xFF38BDF8)
                                          : const Color(0xFF0284C7))
                                    : (isDark
                                          ? const Color(0xFF94A3B8)
                                          : const Color(0xFF64748B)),
                                fontSize: 11,
                                fontWeight: isSelected
                                    ? FontWeight.w900
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              'owner.revenue_trend'.tr(),
              style: TextStyle(
                color: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            LayoutBuilder(
              builder: (context, constraints) {
                const double pad = 8.0;
                final double w = constraints.maxWidth - (pad * 2);

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) {
                    HapticFeedback.selectionClick();
                    final double touchX = details.localPosition.dx;
                    int bestIdx = 0;
                    double bestDist = double.infinity;
                    for (int i = 0; i < points.length; i++) {
                      final px = pad + (w * points[i].xFraction);
                      final dist = (touchX - px).abs();
                      if (dist < bestDist) {
                        bestDist = dist;
                        bestIdx = i;
                      }
                    }
                    onPointSelected(bestIdx);
                  },
                  child: SizedBox(
                    height: 140,
                    width: double.infinity,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        key: ValueKey('$selectedTimeframe-$activePointIndex'),
                        painter: SplineChartPainter(
                          isDark: isDark,
                          points: points,
                          selectedIndex: activePointIndex,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class OwnerRevenueBreakdownSection extends StatelessWidget {
  final AppThemeConfig themeConfig;
  final TenancyState tenancyState;
  final OwnerAnalyticsState analytics;

  const OwnerRevenueBreakdownSection({
    super.key,
    required this.themeConfig,
    required this.tenancyState,
    required this.analytics,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = themeConfig.isDark;
    final summaries = analytics.branchSummaries;
    final currentBranch = analytics.currentBranchSummary;

    double childPercent = 0.0;
    double adultPercent = 0.0;

    if (tenancyState.isAllLocations) {
      final activeRatios = <double>[];
      for (final s in summaries) {
        final total = s.childRevenue + s.adultRevenue;
        if (total > 0) {
          activeRatios.add(s.childRevenue / total);
        }
      }
      if (activeRatios.isNotEmpty) {
        childPercent =
            activeRatios.fold(0.0, (a, b) => a + b) / activeRatios.length;
        adultPercent = 1.0 - childPercent;
      }
    } else {
      final totalRevenue =
          currentBranch.childRevenue + currentBranch.adultRevenue;
      childPercent = totalRevenue > 0
          ? currentBranch.childRevenue / totalRevenue
          : 0.0;
      adultPercent = totalRevenue > 0
          ? currentBranch.adultRevenue / totalRevenue
          : 0.0;
    }

    final childPercentStr = '${(childPercent * 100).round()}%';
    final adultPercentStr = '${(adultPercent * 100).round()}%';

    final childAmountStr = tenancyState.isAllLocations
        ? summaries
              .map((s) => '${s.flagEmoji} ${s.formatMoney(s.childRevenue)}')
              .join(' / ')
        : currentBranch.formatMoney(currentBranch.childRevenue);

    final adultAmountStr = tenancyState.isAllLocations
        ? summaries
              .map((s) => '${s.flagEmoji} ${s.formatMoney(s.adultRevenue)}')
              .join(' / ')
        : currentBranch.formatMoney(currentBranch.adultRevenue);

    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [
                    const Color(0xFF0A2038).withValues(alpha: 0.94),
                    const Color(0xFF061526).withValues(alpha: 0.96),
                  ]
                : [Colors.white, const Color(0xFFF8FAFC)],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isDark
                ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                : const Color(0xFFBAE6FD),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.35)
                  : const Color(0xFF0F172A).withValues(alpha: 0.05),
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
                Text(
                  tenancyState.isAllLocations
                      ? 'owner.network_revenue_structure'.tr()
                      : 'owner.revenue_structure'.tr(),
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF0369A1),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _buildBreakdownItem(
              label: 'owner.child_subscriptions'.tr(),
              percent: childPercentStr,
              value: childPercent,
              amount: childAmountStr,
              gradient: themeConfig.isDark
                  ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                  : const [Color(0xFF0284C7), Color(0xFF0369A1)],
            ),
            const SizedBox(height: 14),
            _buildBreakdownItem(
              label: 'owner.adult_subscriptions'.tr(),
              percent: adultPercentStr,
              value: adultPercent,
              amount: adultAmountStr,
              gradient: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBreakdownItem({
    required String label,
    required String percent,
    required double value,
    required String amount,
    required List<Color> gradient,
  }) {
    final isDark = themeConfig.isDark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                color: themeConfig.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            Row(
              children: [
                Text(
                  amount,
                  style: TextStyle(
                    color: gradient.first,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  percent,
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Container(
            height: 6,
            decoration: BoxDecoration(
              color: isDark ? Colors.white10 : Colors.black12,
            ),
            child: Row(
              children: [
                if ((value * 100).round() > 0)
                  Expanded(
                    flex: (value * 100).round(),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: gradient),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                if (100 - (value * 100).round() > 0)
                  Expanded(
                    flex: (100 - (value * 100)).round(),
                    child: const SizedBox(),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class OwnerLiveActivitySection extends StatelessWidget {
  final AppThemeConfig themeConfig;
  final OwnerAnalyticsState analytics;
  final ValueChanged<String> onActivityTap;

  const OwnerLiveActivitySection({
    super.key,
    required this.themeConfig,
    required this.analytics,
    required this.onActivityTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 12),
          child: Text(
            'owner.recent_network_operations'.tr(),
            style: TextStyle(
              color: themeConfig.isDark
                  ? const Color(0xFF94A3B8)
                  : const Color(0xFF0F172A),
              fontSize: 12,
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
        if (analytics.recentTransactions.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              'owner.no_recent_operations'.tr(),
              style: TextStyle(
                color: themeConfig.isDark ? Colors.white54 : Colors.black54,
                fontSize: 13,
              ),
            ),
          )
        else
          ...analytics.recentTransactions.take(4).map((tx) {
            final langCode = context.locale.languageCode;
            final localizedPkg = SubscriptionPackageCatalog.localizeServiceName(
              tx.packageName,
              langCode,
            );
            final title = '${tx.clientName}: $localizedPkg';
            final effectiveSym = (tx.currencySymbol == 'грн' &&
                    langCode != 'uk' &&
                    langCode != 'ru')
                ? '₴'
                : tx.currencySymbol;
            return _buildActivityItem(
              icon: LucideIcons.arrowDownCircle,
              title: title,
              amount:
                  '+ ${effectiveSym == '€' ? '€ ' : ''}${tx.amount.toStringAsFixed(0)}${effectiveSym != '€' ? ' $effectiveSym' : ''}',
              color: const Color(0xFF10B981),
              flagEmoji: tx.branchId == 'vienna' ? '🇦🇹' : '🇺🇦',
            );
          }),
      ],
    );
  }

  Widget _buildActivityItem({
    required IconData icon,
    required String title,
    required String amount,
    required Color color,
    String? flagEmoji,
  }) {
    final isDark = themeConfig.isDark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onActivityTap('${'owner.transaction_details'.tr()}: $title');
        },
        borderRadius: BorderRadius.circular(18),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF08182B).withValues(alpha: 0.75)
                : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFBAE6FD),
              width: 1,
            ),
            boxShadow: [
              if (!isDark)
                BoxShadow(
                  color: const Color(0xFF003B73).withValues(alpha: 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 18),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (flagEmoji != null) ...[
                          Text(flagEmoji, style: const TextStyle(fontSize: 14)),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      amount,
                      style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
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

class OwnerChartPoint {
  final String dateLabel;
  final String amountLabel;
  final double xFraction;
  final double yFraction;

  const OwnerChartPoint({
    required this.dateLabel,
    required this.amountLabel,
    required this.xFraction,
    required this.yFraction,
  });
}

class SplineChartPainter extends CustomPainter {
  final bool isDark;
  final List<OwnerChartPoint> points;
  final int? selectedIndex;

  SplineChartPainter({
    this.isDark = true,
    this.points = const [],
    this.selectedIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const double padding = 8.0;
    final double w = size.width - (padding * 2);
    final double h = size.height;

    final lineColor = isDark
        ? const Color(0xFF38BDF8)
        : const Color(0xFF0284C7);

    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path();
    final firstPt = Offset(
      padding + (w * points.first.xFraction),
      h * points.first.yFraction,
    );
    path.moveTo(firstPt.dx, firstPt.dy);

    for (int i = 0; i < points.length - 1; i++) {
      final p0 = Offset(
        padding + (w * points[i].xFraction),
        h * points[i].yFraction,
      );
      final p1 = Offset(
        padding + (w * points[i + 1].xFraction),
        h * points[i + 1].yFraction,
      );
      final c1 = Offset((p0.dx + p1.dx) / 2, p0.dy);
      final c2 = Offset((p0.dx + p1.dx) / 2, p1.dy);
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p1.dx, p1.dy);
    }

    if (isDark) {
      canvas.drawShadow(path, const Color(0xFF38BDF8), 12, true);
    } else {
      canvas.drawShadow(
        path,
        const Color(0xFF0284C7).withValues(alpha: 0.4),
        10,
        true,
      );
    }

    final lastPt = Offset(
      padding + (w * points.last.xFraction),
      h * points.last.yFraction,
    );
    final fillPath = Path.from(path)
      ..lineTo(lastPt.dx, h)
      ..lineTo(firstPt.dx, h)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? [
                const Color(0xFF38BDF8).withValues(alpha: 0.24),
                const Color(0xFF38BDF8).withValues(alpha: 0.0),
              ]
            : [
                const Color(0xFF0284C7).withValues(alpha: 0.18),
                const Color(0xFF0284C7).withValues(alpha: 0.0),
              ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, paint);

    for (int i = 0; i < points.length; i++) {
      final pt = points[i];
      final offset = Offset(padding + (w * pt.xFraction), h * pt.yFraction);
      final isSelected = selectedIndex == i;

      if (isSelected) {
        final haloPaint = Paint()
          ..color = (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
              .withValues(alpha: 0.30);
        canvas.drawCircle(offset, 9, haloPaint);
      }

      if (isDark) {
        final dotPaint = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.fill;
        canvas.drawCircle(offset, isSelected ? 5.0 : 4.0, dotPaint);
      } else {
        final outerDotPaint = Paint()
          ..color = const Color(0xFF0284C7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 3.0 : 2.5;
        final innerDotPaint = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.fill;
        canvas.drawCircle(offset, isSelected ? 5.5 : 4.5, innerDotPaint);
        canvas.drawCircle(offset, isSelected ? 5.5 : 4.5, outerDotPaint);
      }
    }

    if (selectedIndex != null &&
        selectedIndex! >= 0 &&
        selectedIndex! < points.length) {
      final sel = points[selectedIndex!];
      final dotOffset = Offset(
        padding + (w * sel.xFraction),
        h * sel.yFraction,
      );

      final textSpan = TextSpan(
        children: [
          TextSpan(
            text: '${sel.dateLabel}: ',
            style: TextStyle(
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          TextSpan(
            text: sel.amountLabel,
            style: TextStyle(
              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
              fontSize: 11,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      );

      final textPainter = TextPainter(
        text: textSpan,
        textDirection: TextDirection.ltr,
      )..layout();

      const double padH = 8.0;
      const double padV = 5.0;
      final tooltipW = textPainter.width + (padH * 2);
      final tooltipH = textPainter.height + (padV * 2);

      double tooltipX = dotOffset.dx - (tooltipW / 2);
      if (tooltipX < padding) tooltipX = padding;
      if (tooltipX + tooltipW > size.width - padding) {
        tooltipX = size.width - padding - tooltipW;
      }

      double tooltipY = dotOffset.dy - tooltipH - 8;
      if (tooltipY < 0) {
        tooltipY = dotOffset.dy + 12;
      }

      final tooltipRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(tooltipX, tooltipY, tooltipW, tooltipH),
        const Radius.circular(8),
      );

      final bgPaint = Paint()
        ..color = isDark ? const Color(0xFF0A1E34) : Colors.white;
      final borderPaint = Paint()
        ..color = isDark
            ? const Color(0xFF38BDF8).withValues(alpha: 0.50)
            : const Color(0xFFBAE6FD)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;

      canvas.drawRRect(tooltipRect, bgPaint);
      canvas.drawRRect(tooltipRect, borderPaint);

      textPainter.paint(canvas, Offset(tooltipX + padH, tooltipY + padV));
    }
  }

  @override
  bool shouldRepaint(covariant SplineChartPainter oldDelegate) =>
      oldDelegate.isDark != isDark ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.points != points;
}
