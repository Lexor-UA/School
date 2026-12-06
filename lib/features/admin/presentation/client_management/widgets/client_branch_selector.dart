import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';

class ClientBranchSelector extends ConsumerWidget {
  final String selectedBranchId;
  final ValueChanged<String> onBranchChanged;
  final bool isDark;

  const ClientBranchSelector({
    super.key,
    required this.selectedBranchId,
    required this.onBranchChanged,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tenancyState = ref.watch(tenancyControllerProvider);
    final currentUser = ref.watch(authControllerProvider);
    final isOwner = currentUser?.isOwnerOrSuperAdmin == true;
    final lang = context.locale.languageCode;
    final visibleBranches = isOwner
        ? tenancyState.availableBranches
        : tenancyState.availableBranches
            .where((b) => b.id == (currentUser?.branchId ?? selectedBranchId))
            .toList();
    final branches = visibleBranches.isNotEmpty
        ? visibleBranches
        : tenancyState.availableBranches;

    Widget buildItem(dynamic b) {
      final String bId = b.id as String;
      final String title = bId == 'kyiv'
          ? 'branches.kyiv_short'.tr()
          : (bId == 'vienna'
              ? 'branches.vienna_short'.tr()
              : b.localizedCity(lang) as String);
      final String subtitle = bId == 'kyiv'
          ? 'branches.currency_uah'.tr()
          : (bId == 'vienna'
              ? 'Euro (€)'
              : '${b.currency} (${b.currencySymbol})');
      return _buildBranchOption(
        branchId: bId,
        title: title,
        flag: b.flagEmoji as String,
        subtitle: subtitle,
        isSelected: selectedBranchId == bId,
        isDark: isDark,
      );
    }

    if (!isOwner && branches.length == 1) {
      final onlyBranch = branches.first;
      final isVienna = onlyBranch.id.toLowerCase() == 'vienna';
      final cityText = onlyBranch.localizedCity(lang);
      final currencyText = isVienna ? 'EUR €' : 'UAH ₴';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark
                ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                : const Color(0xFFBAE6FD),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Text(onlyBranch.flagEmoji, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'admin.client_assigned_branch'.tr(),
                    style: TextStyle(
                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'CitySwim $cityText ($currencyText)',
                      maxLines: 1,
                      style: TextStyle(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE0F2FE),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.16)
                      : const Color(0xFFBAE6FD),
                ),
              ),
              child: Text(
                'admin.auto_badge'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white70 : const Color(0xFF0284C7),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final List<Widget> rows = [];
    for (int i = 0; i < branches.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 10));
      if (i + 1 < branches.length) {
        rows.add(
          Row(
            children: [
              Expanded(child: buildItem(branches[i])),
              const SizedBox(width: 10),
              Expanded(child: buildItem(branches[i + 1])),
            ],
          ),
        );
      } else {
        rows.add(buildItem(branches[i]));
      }
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
              : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF003B73).withValues(alpha: 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 1.5),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(
                    0xFF0284C7,
                  ).withValues(alpha: isDark ? 0.25 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
                    width: 0.9,
                  ),
                ),
                child: const Icon(
                  LucideIcons.building2,
                  size: 16,
                  color: Color(0xFF38BDF8),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'admin.client_assigned_branch'.tr(),
                      style: TextStyle(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      'admin.client_assigned_branch_hint'.tr(),
                      style: TextStyle(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.50)
                            : const Color(0xFF64748B),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...rows,
        ],
      ),
    );
  }

  Widget _buildBranchOption({
    required String branchId,
    required String title,
    required String flag,
    required String subtitle,
    required bool isSelected,
    required bool isDark,
  }) {
    final isVienna = branchId == 'vienna';
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onBranchChanged(branchId);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(
                  colors: isVienna
                      ? [const Color(0xFFEF4444), const Color(0xFFB91C1C)]
                      : (isDark
                          ? [const Color(0xFF0EA5E9), const Color(0xFF0284C7)]
                          : [const Color(0xFF0284C7), const Color(0xFF0369A1)]),
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected
              ? null
              : (isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? (isVienna ? const Color(0xFFFCA5A5) : const Color(0xFFBAE6FD))
                : (isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : const Color(0xFFE2E8F0)),
            width: isSelected ? 1.6 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color:
                        (isVienna
                                ? const Color(0xFFEF4444)
                                : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)))
                            .withValues(alpha: isDark ? 0.35 : 0.20),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(flag, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : (isDark ? Colors.white : const Color(0xFF0F172A)),
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: TextStyle(
                color: isSelected
                    ? Colors.white.withValues(alpha: 0.85)
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.50)
                          : const Color(0xFF64748B)),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
