import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/shared/utils/password_security_helper.dart';

class OwnerStaffItemCard extends StatelessWidget {
  final Map<String, dynamic> staff;
  final String currencySymbol;
  final List<Branch> availableBranches;
  final AppThemeConfig themeConfig;
  final String Function(Branch branch) branchShortLabel;
  final String Function(int amount, String currencySymbol) formatMoney;
  final String Function(int count) formatLessonsCount;
  final void Function({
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
  }) onEditSalary;
  final void Function({
    required String name,
    required String role,
    required String loginId,
    required String password,
  }) onCopyCredentials;

  const OwnerStaffItemCard({
    super.key,
    required this.staff,
    required this.currencySymbol,
    required this.availableBranches,
    required this.themeConfig,
    required this.branchShortLabel,
    required this.formatMoney,
    required this.formatLessonsCount,
    required this.onEditSalary,
    required this.onCopyCredentials,
  });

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

  Widget _buildRateBadge(String title, String rate, IconData icon, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.10 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.30 : 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(
            '$title: ',
            style: TextStyle(
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            rate,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = themeConfig.isDark;
    final roleStr = staff['role'] as String? ?? '';
    final isCoach = roleStr == 'coach';
    final rawName = staff['name'] as String;
    final name = AuthErrorLocalizer.localizeStaffOrRoleName(
      rawName,
      role: roleStr,
      languageCode: context.locale.languageCode,
    );
    final avatarUrl = staff['avatarUrl'] as String;
    final earnedSum = staff['earnedSum'] as int;
    final scheduledSum = staff['scheduledSum'] as int;
    final conductedTotal = staff['conductedTotal'] as int;
    final phone = staff['phone'] as String;
    final loginId = staff['loginId'] as String;
    const password = '••••••';

    final rateGroup = staff['rateGroup'] as int;
    final rateIndividual = staff['rateIndividual'] as int;
    final rateSplit = staff['rateSplit'] as int;
    final adminSalary = staff['adminSalary'] as int;
    final staffBranchId = (staff['branchId'] as String? ?? 'kyiv').toLowerCase();
    final isVienna = staffBranchId == 'vienna';
    final matchedBranch = availableBranches
        .where((b) => b.id.toLowerCase() == staffBranchId)
        .firstOrNull;
    final branchBadgeLabel = matchedBranch != null
        ? '${matchedBranch.flagEmoji} ${branchShortLabel(matchedBranch)}'
        : (isVienna
            ? '🇦🇹 ${'branches.city_vienna'.tr()}'
            : '🇺🇦 ${'branches.city_kyiv'.tr()}');
    final isNonKyiv = staffBranchId != 'kyiv';
    final effectiveCurrency = staff['currency'] as String? ??
        (matchedBranch?.currencySymbol ?? (isVienna ? '€' : '₴'));

    final accentColor = isCoach
        ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
        : const Color(0xFFA855F7);

    void triggerEdit() {
      onEditSalary(
        staffId: staff['id'] as String,
        name: name,
        role: staff['role'] as String,
        phone: phone,
        loginId: loginId,
        password: password,
        rateGroup: rateGroup,
        rateIndividual: rateIndividual,
        rateSplit: rateSplit,
        adminSalary: adminSalary,
        currencySymbol: effectiveCurrency,
      );
    }

    return RepaintBoundary(
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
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
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isDark
                ? accentColor.withValues(alpha: 0.25)
                : (isCoach ? const Color(0xFFBAE6FD) : const Color(0xFFE9D5FF)),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black.withValues(alpha: 0.35) : const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: accentColor.withValues(alpha: isDark ? 0.07 : 0.04),
              blurRadius: 14,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Avatar + Info + Role & Branch Badges
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: (avatarUrl.isNotEmpty && !avatarUrl.contains('ui-avatars.com') && avatarUrl.startsWith('http'))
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
                        child: (avatarUrl.isNotEmpty && !avatarUrl.contains('ui-avatars.com') && avatarUrl.startsWith('http'))
                            ? Image.network(
                                avatarUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => _buildFallbackAvatar(name, isCoach),
                              )
                            : Center(
                                child: Text(
                                  name.isNotEmpty ? name.characters.first.toUpperCase() : '?',
                                  style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white, fontSize: 18),
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.2,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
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
                                  isCoach ? 'owner.staff.role_coach_upper'.tr() : 'owner.staff.role_admin_upper'.tr(),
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
                                  color: isNonKyiv
                                      ? const Color(0xFFA855F7).withValues(alpha: isDark ? 0.16 : 0.12)
                                      : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.16 : 0.10),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isNonKyiv
                                        ? const Color(0xFFA855F7).withValues(alpha: 0.35)
                                        : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.35 : 0.30),
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  branchBadgeLabel,
                                  style: TextStyle(
                                    color: isNonKyiv
                                        ? (isDark ? const Color(0xFFD8B4FE) : const Color(0xFF9333EA))
                                        : (isDark ? const Color(0xFF67E8F9) : const Color(0xFF0284C7)),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                              Text(
                                phone.isNotEmpty
                                    ? DisplayFormatters.formatPhoneDisplay(phone)
                                    : (loginId.isNotEmpty
                                        ? 'owner.staff.login_with_id'.tr(namedArgs: {'login': loginId})
                                        : 'owner.staff.staff_fallback'.tr()),
                                style: TextStyle(
                                  color: themeConfig.textSecondary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: triggerEdit,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFBAE6FD),
                          ),
                        ),
                        child: Icon(LucideIcons.slidersHorizontal, color: accentColor, size: 18),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),
                Container(
                  height: 1,
                  color: isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFF1F5F9),
                ),
                const SizedBox(height: 14),

                // Middle: Rates / Salary config pills
                if (isCoach) ...[
                  Text(
                    'owner.staff.coach_rates_upper'.tr(),
                    style: TextStyle(
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildRateBadge('owner.staff.rate_group'.tr(), formatMoney(rateGroup, effectiveCurrency), LucideIcons.users, isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7), isDark),
                      _buildRateBadge('owner.staff.rate_indiv'.tr(), formatMoney(rateIndividual, effectiveCurrency), LucideIcons.user, isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706), isDark),
                      _buildRateBadge('owner.staff.rate_split'.tr(), formatMoney(rateSplit, effectiveCurrency), LucideIcons.userPlus, isDark ? const Color(0xFFA855F7) : const Color(0xFF7C3AED), isDark),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Month Telemetry
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.black.withValues(alpha: 0.32) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'owner.staff.accrued_this_month'.tr(),
                              style: TextStyle(
                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              children: [
                                Text(
                                  formatMoney(earnedSum, effectiveCurrency),
                                  style: const TextStyle(
                                    color: Color(0xFF10B981),
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                Text(
                                  '(${formatLessonsCount(conductedTotal)})',
                                  style: TextStyle(
                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (scheduledSum > 0)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'owner.staff.plan_until_end_of_month'.tr(),
                                style: TextStyle(
                                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '+ ${formatMoney(scheduledSum, effectiveCurrency)}',
                                style: TextStyle(
                                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ] else ...[
                  // Admin Salary Card
                  Text(
                    'owner.staff.admin_salary_upper'.tr(),
                    style: TextStyle(
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.black.withValues(alpha: 0.32) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFFA855F7).withValues(alpha: isDark ? 0.25 : 0.20),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFA855F7).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(LucideIcons.landmark, color: Color(0xFFA855F7), size: 18),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'owner.staff.fixed_salary'.tr(),
                                style: TextStyle(
                                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '${formatMoney(adminSalary, effectiveCurrency)} / ${'owner.salary_sheet.per_month_short'.tr()}',
                                  style: TextStyle(
                                    color: themeConfig.textPrimary,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFA855F7).withValues(alpha: isDark ? 0.15 : 0.10),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFFA855F7).withValues(alpha: 0.3),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            'owner.staff.rate_badge'.tr(),
                            style: const TextStyle(
                              color: Color(0xFFA855F7),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                // Credentials Pill (Owner Exclusive — Full Unclipped Login & Password)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark ? accentColor.withValues(alpha: 0.25) : const Color(0xFFCBD5E1),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.keyRound, size: 15, color: accentColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${'owner.staff.login_label'.tr()}: $loginId',
                              style: TextStyle(
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${'owner.staff.password_label'.tr()}: ${PasswordSecurityHelper.maskForDisplay(password)}',
                              style: TextStyle(
                                color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => onCopyCredentials(
                          name: name,
                          role: staff['role'] as String,
                          loginId: loginId,
                          password: password,
                        ),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: accentColor.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.copy, size: 12.5, color: accentColor),
                              const SizedBox(width: 4),
                              Text(
                                'owner.staff.copy_short_btn'.tr(),
                                style: TextStyle(
                                  color: accentColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Bottom Action Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: triggerEdit,
                    icon: const Icon(LucideIcons.pencil, size: 14),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        isCoach ? 'owner.staff.configure_rates_btn'.tr() : 'owner.staff.change_salary_btn'.tr(),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isCoach
                          ? (isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.12) : const Color(0xFFE0F2FE))
                          : (isDark ? const Color(0xFFA855F7).withValues(alpha: 0.14) : const Color(0xFFF3E8FF)),
                      foregroundColor: isCoach
                          ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                          : (isDark ? const Color(0xFFC084FC) : const Color(0xFF7C3AED)),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: isCoach
                              ? (isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.35) : const Color(0xFFBAE6FD))
                              : (isDark ? const Color(0xFFA855F7).withValues(alpha: 0.35) : const Color(0xFFDDD6FE)),
                        ),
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
}
