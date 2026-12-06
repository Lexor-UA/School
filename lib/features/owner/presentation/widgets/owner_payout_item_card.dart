import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/owner/services/owner_payroll_calculator.dart';

class OwnerPayoutItemCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final String periodName;
  final AppThemeConfig themeConfig;
  final VoidCallback onEditSalary;
  final VoidCallback onRecordPayout;
  final void Function(String payoutDocId) onCancelPayout;

  const OwnerPayoutItemCard({
    super.key,
    required this.item,
    required this.periodName,
    required this.themeConfig,
    required this.onEditSalary,
    required this.onRecordPayout,
    required this.onCancelPayout,
  });

  String _formatLessonsCount(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod100 >= 11 && mod100 <= 19) {
      return 'owner.lessons_count_many'.tr(namedArgs: {'count': '$count'});
    }
    if (mod10 == 1) {
      return 'owner.lessons_count_one'.tr(namedArgs: {'count': '$count'});
    }
    if (mod10 >= 2 && mod10 <= 4) {
      return 'owner.lessons_count_few'.tr(namedArgs: {'count': '$count'});
    }
    return 'owner.lessons_count_many'.tr(namedArgs: {'count': '$count'});
  }

  Widget _buildFallbackAvatar(String name, bool isCoach) {
    return Container(
      decoration: BoxDecoration(
        gradient: isCoach
            ? const LinearGradient(colors: [Color(0xFF06B6D4), Color(0xFF0284C7)])
            : const LinearGradient(colors: [Color(0xFFA855F7), Color(0xFF7C3AED)]),
      ),
      child: Center(
        child: Text(
          name.isNotEmpty ? name.characters.first.toUpperCase() : '?',
          style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white, fontSize: 18),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = themeConfig.isDark;
    final isCoach = item['role'] == 'coach';
    final name = AuthErrorLocalizer.localizeStaffOrRoleName(
      item['name'] as String,
      role: (item['role'] as String?) ?? 'coach',
      languageCode: context.locale.languageCode,
    );
    final avatarUrl = item['avatarUrl'] as String;
    final earnedSum = item['earnedSum'] as int;
    final conductedTotal = item['conductedTotal'] as int;
    final staffBranchId = item['branchId'] as String? ?? 'kyiv';
    final isVienna = staffBranchId == 'vienna';
    final effectiveCurrency = item['currency'] as String? ?? (isVienna ? '€' : '₴');
    final isPaid = item['isPaid'] == true;

    final accentColor = isPaid
        ? const Color(0xFF10B981)
        : (isCoach
            ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
            : const Color(0xFFA855F7));

    return RepaintBoundary(
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [
                    const Color(0xFF0A2038).withValues(alpha: 0.94),
                    const Color(0xFF061526).withValues(alpha: 0.96),
                  ]
                : [
                    Colors.white,
                    const Color(0xFFF8FAFC),
                  ],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isPaid
                ? const Color(0xFF10B981).withValues(alpha: isDark ? 0.45 : 0.6)
                : (isDark
                    ? accentColor.withValues(alpha: 0.25)
                    : (isCoach ? const Color(0xFFBAE6FD) : const Color(0xFFE9D5FF))),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black.withValues(alpha: 0.35) : const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: accentColor.withValues(alpha: isDark ? 0.08 : 0.04),
              blurRadius: 14,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: (avatarUrl.isNotEmpty &&
                                !avatarUrl.contains('ui-avatars.com') &&
                                avatarUrl.startsWith('http'))
                            ? null
                            : (isCoach
                                ? const LinearGradient(
                                    colors: [Color(0xFF06B6D4), Color(0xFF0284C7)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  )
                                : const LinearGradient(
                                    colors: [Color(0xFFA855F7), Color(0xFF7C3AED)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  )),
                        boxShadow: [
                          BoxShadow(
                            color: accentColor.withValues(alpha: isDark ? 0.35 : 0.25),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: (avatarUrl.isNotEmpty &&
                                !avatarUrl.contains('ui-avatars.com') &&
                                avatarUrl.startsWith('http'))
                            ? Image.network(
                                avatarUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => _buildFallbackAvatar(name, isCoach),
                              )
                            : Center(
                                child: Text(
                                  name.isNotEmpty ? name.characters.first.toUpperCase() : '?',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                    fontSize: 18,
                                  ),
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Expanded(
                                child: Text(
                                  name,
                                  style: TextStyle(
                                    color: themeConfig.textPrimary,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (isPaid) ...[
                                    const Icon(LucideIcons.checkCheck, size: 16, color: Color(0xFF10B981)),
                                    const SizedBox(width: 4),
                                  ],
                                  Text(
                                    OwnerPayrollCalculator.formatMoney(earnedSum, effectiveCurrency),
                                    style: const TextStyle(
                                      color: Color(0xFF10B981),
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (isPaid)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.22 : 0.16),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.55),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(LucideIcons.check, size: 10, color: Color(0xFF10B981)),
                                      const SizedBox(width: 3),
                                      Text(
                                        'owner.paid_badge'.tr().toUpperCase(),
                                        style: const TextStyle(
                                          color: Color(0xFF10B981),
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isCoach
                                      ? const Color(0xFF06B6D4).withValues(alpha: isDark ? 0.16 : 0.12)
                                      : const Color(0xFFA855F7).withValues(alpha: isDark ? 0.16 : 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isCoach
                                        ? const Color(0xFF06B6D4).withValues(alpha: 0.35)
                                        : const Color(0xFFA855F7).withValues(alpha: 0.35),
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  isCoach ? 'owner.role_coach'.tr().toUpperCase() : 'owner.role_admin'.tr().toUpperCase(),
                                  style: TextStyle(
                                    color: isCoach
                                        ? (isDark ? const Color(0xFF22D3EE) : const Color(0xFF0284C7))
                                        : (isDark ? const Color(0xFFC084FC) : const Color(0xFF7C3AED)),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isVienna
                                      ? const Color(0xFFA855F7).withValues(alpha: isDark ? 0.16 : 0.12)
                                      : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                          .withValues(alpha: isDark ? 0.16 : 0.10),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isVienna
                                        ? const Color(0xFFA855F7).withValues(alpha: 0.35)
                                        : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                            .withValues(alpha: isDark ? 0.35 : 0.30),
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  isVienna ? '🇦🇹 ${'tenancy.vienna_short'.tr()}' : '🇺🇦 ${'tenancy.kyiv_short'.tr()}',
                                  style: TextStyle(
                                    color: isVienna
                                        ? (isDark ? const Color(0xFFD8B4FE) : const Color(0xFF9333EA))
                                        : (isDark ? const Color(0xFF67E8F9) : const Color(0xFF0284C7)),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                              Text(
                                isCoach
                                    ? 'owner.coach_lessons_breakdown'.tr(namedArgs: {
                                        'total': _formatLessonsCount(conductedTotal),
                                        'g': '${item['conductedG']}',
                                        'i': '${item['conductedI']}',
                                        's': '${item['conductedS']}',
                                      })
                                    : '${'owner.base_salary_short'.tr()} • ${(item['phone'] as String).isNotEmpty ? DisplayFormatters.formatPhoneDisplay(item['phone'] as String) : (item['loginId'] ?? '')}',
                                style: TextStyle(
                                  color: themeConfig.textSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 44,
                        child: OutlinedButton.icon(
                          onPressed: onEditSalary,
                          icon: Icon(
                            LucideIcons.sliders,
                            size: 14,
                            color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          ),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'owner.tariff_btn'.tr(),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: themeConfig.textPrimary,
                              ),
                              maxLines: 1,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC),
                            side: BorderSide(
                              color: isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFBAE6FD),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: SizedBox(
                        height: 44,
                        child: isPaid
                            ? Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.15 : 0.12),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: const Color(0xFF10B981).withValues(alpha: 0.5),
                                    width: 1,
                                  ),
                                ),
                                child: ElevatedButton.icon(
                                  onPressed: () {
                                    final pId = item['payoutDocId'] as String?;
                                    if (pId != null && pId.isNotEmpty) {
                                      onCancelPayout(pId);
                                    }
                                  },
                                  icon: const Icon(LucideIcons.checkCheck, size: 15, color: Color(0xFF10B981)),
                                  label: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '${'owner.paid_badge'.tr()} ${OwnerPayrollCalculator.formatMoney(earnedSum, effectiveCurrency)}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF10B981),
                                      ),
                                      maxLines: 1,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                              )
                            : (earnedSum <= 0
                                ? Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.06)
                                          : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isDark
                                            ? Colors.white.withValues(alpha: 0.14)
                                            : const Color(0xFFCBD5E1),
                                      ),
                                    ),
                                    child: Center(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          'owner.no_accruals_status'.tr(),
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: isDark
                                                ? const Color(0xFF94A3B8)
                                                : const Color(0xFF64748B),
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                : Container(
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [Color(0xFFF43F5E), Color(0xFFBE185D)],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFFF43F5E).withValues(alpha: isDark ? 0.35 : 0.22),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: ElevatedButton.icon(
                                      onPressed: onRecordPayout,
                                      icon: const Icon(LucideIcons.check, size: 15, color: Colors.white),
                                      label: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '${'owner.pay_action_btn'.tr()} ${OwnerPayrollCalculator.formatMoney(earnedSum, effectiveCurrency)}',
                                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
                                          maxLines: 1,
                                        ),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        shadowColor: Colors.transparent,
                                        elevation: 0,
                                        padding: const EdgeInsets.symmetric(horizontal: 10),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                      ),
                                    ),
                                  )),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
  }
}

class OwnerPayoutHistoryItem extends StatelessWidget {
  final String title;
  final String date;
  final String amount;
  final AppThemeConfig themeConfig;

  const OwnerPayoutHistoryItem({
    super.key,
    required this.title,
    required this.date,
    required this.amount,
    required this.themeConfig,
  });

  String _localizePeriodDate(String raw, String langCode) {
    if (langCode == 'uk' || raw.trim().isEmpty) return raw;
    const months = <String, Map<String, String>>{
      'Січень': {'en': 'January', 'de': 'Januar', 'ru': 'Январь'},
      'Лютий': {'en': 'February', 'de': 'Februar', 'ru': 'Февраль'},
      'Березень': {'en': 'March', 'de': 'März', 'ru': 'Март'},
      'Квітень': {'en': 'April', 'de': 'April', 'ru': 'Апрель'},
      'Травень': {'en': 'May', 'de': 'Mai', 'ru': 'Май'},
      'Червень': {'en': 'June', 'de': 'Juni', 'ru': 'Июнь'},
      'Липень': {'en': 'July', 'de': 'Juli', 'ru': 'Июль'},
      'Серпень': {'en': 'August', 'de': 'August', 'ru': 'Август'},
      'Вересень': {'en': 'September', 'de': 'September', 'ru': 'Сентябрь'},
      'Жовтень': {'en': 'October', 'de': 'Oktober', 'ru': 'Октябрь'},
      'Листопад': {'en': 'November', 'de': 'November', 'ru': 'Ноябрь'},
      'Грудень': {'en': 'December', 'de': 'Dezember', 'ru': 'Декабрь'},
    };
    var out = raw;
    months.forEach((ukMonth, translations) {
      if (out.contains(ukMonth) && translations.containsKey(langCode)) {
        out = out.replaceAll(ukMonth, translations[langCode]!);
      }
    });
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = themeConfig.isDark;
    final localizedDate = _localizePeriodDate(date, context.locale.languageCode);

    return RepaintBoundary(
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF081C30).withValues(alpha: 0.90) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black.withValues(alpha: 0.25) : const Color(0xFF0F172A).withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF43F5E).withValues(alpha: isDark ? 0.15 : 0.10),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(LucideIcons.arrowUpRight, color: Color(0xFFF43F5E), size: 14),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: themeConfig.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          localizedDate,
                          style: TextStyle(
                            color: themeConfig.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              amount,
              style: const TextStyle(
                color: Color(0xFFF43F5E),
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OwnerPayoutEmptyState extends StatelessWidget {
  final AppThemeConfig themeConfig;

  const OwnerPayoutEmptyState({super.key, required this.themeConfig});

  @override
  Widget build(BuildContext context) {
    final isDark = themeConfig.isDark;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Icon(
                LucideIcons.users,
                color: isDark ? Colors.white30 : const Color(0xFF94A3B8),
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'owner.no_accruals_period'.tr(),
              style: TextStyle(
                color: themeConfig.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OwnerPayoutEmptyHistory extends StatelessWidget {
  final AppThemeConfig themeConfig;

  const OwnerPayoutEmptyHistory({super.key, required this.themeConfig});

  @override
  Widget build(BuildContext context) {
    final isDark = themeConfig.isDark;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Center(
        child: Text(
          'owner.payout_history_empty'.tr(),
          style: TextStyle(
            color: themeConfig.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

