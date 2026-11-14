import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';

class ChildInputEntry {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController ageController = TextEditingController();

  void dispose() {
    nameController.dispose();
    ageController.dispose();
  }
}

class AddClientBranchSelector extends ConsumerWidget {
  final String? selectedBranchId;
  final bool isDark;
  final ValueChanged<String> onBranchSelected;

  const AddClientBranchSelector({
    super.key,
    required this.selectedBranchId,
    required this.isDark,
    required this.onBranchSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tenancyState = ref.watch(tenancyControllerProvider);
    final effectiveBranch = tenancyState.effectiveBranch;
    final user = ref.watch(authControllerProvider);
    final isOwner = user?.isOwnerOrSuperAdmin == true;
    final activeId = selectedBranchId ?? effectiveBranch.id;
    final lang = context.locale.languageCode;

    if (!isOwner) {
      final branchObj = tenancyState.availableBranches
              .where((b) => b.id == activeId)
              .firstOrNull ??
          effectiveBranch;
      final branchLabel = activeId == 'vienna'
          ? 'CitySwim ${'branches.vienna_short'.tr()} (EUR €)'
          : (activeId == 'kyiv'
              ? 'CitySwim ${'branches.kyiv_short'.tr()} (UAH ₴)'
              : 'CitySwim ${branchObj.localizedCity(lang)} (${branchObj.currency} ${branchObj.currencySymbol})');
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF081829).withValues(alpha: 0.70)
              : const Color(0xFFF0F9FF),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark
                ? const Color(0xFF00E5FF).withValues(alpha: 0.20)
                : const Color(0xFFBAE6FD),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white,
                shape: BoxShape.circle,
              ),
              child: Text(
                branchObj.flagEmoji,
                style: const TextStyle(fontSize: 20),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'admin.client_branch_registration'.tr(),
                    style: TextStyle(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.6)
                          : const Color(0xFF64748B),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    branchLabel,
                    style: TextStyle(
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'admin.auto_badge'.tr(),
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final branches = tenancyState.availableBranches;
    Widget buildBranchItem(dynamic b) {
      final String bId = b.id as String;
      final String title = bId == 'kyiv'
          ? 'branches.kyiv_short'.tr()
          : (bId == 'vienna' ? 'branches.vienna_short'.tr() : b.localizedCity(lang) as String);
      return _buildBranchOption(
        branchId: bId,
        title: title,
        flag: b.flagEmoji as String,
        subtitle: '${b.currency} ${b.currencySymbol}',
        isSelected: activeId == bId,
        isDark: isDark,
      );
    }

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF081829).withValues(alpha: 0.70)
            : const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFF00E5FF).withValues(alpha: 0.20)
              : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
      ),
      child: branches.length <= 3
          ? Row(
              children: [
                for (int i = 0; i < branches.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(child: buildBranchItem(branches[i])),
                ],
              ],
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  for (int i = 0; i < branches.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    SizedBox(width: 132, child: buildBranchItem(branches[i])),
                  ],
                ],
              ),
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
        onBranchSelected(branchId);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(
                  colors: isVienna
                      ? [const Color(0xFFEF4444), const Color(0xFFB91C1C)]
                      : (isDark
                            ? [const Color(0xFF00E5FF), const Color(0xFF0077B6)]
                            : [
                                const Color(0xFF0284C7),
                                const Color(0xFF0369A1),
                              ]),
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected ? null : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: isSelected
              ? Border.all(
                  color: isVienna
                      ? const Color(0xFFFCA5A5).withValues(alpha: 0.60)
                      : const Color(0xFFBAE6FD).withValues(alpha: 0.60),
                  width: 1.2,
                )
              : null,
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: (isVienna
                            ? const Color(0xFFEF4444)
                            : (isDark
                                  ? const Color(0xFF00E5FF)
                                  : const Color(0xFF0284C7)))
                        .withValues(alpha: isDark ? 0.40 : 0.22),
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(flag, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : (isDark
                              ? Colors.white.withValues(alpha: 0.85)
                              : const Color(0xFF0F172A)),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.85)
                        : (isDark
                              ? const Color(0xFFB0D4EC).withValues(alpha: 0.70)
                              : const Color(0xFF64748B)),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class AddClientChildrenSection extends StatelessWidget {
  final List<ChildInputEntry> entries;
  final bool isDark;
  final VoidCallback onAddChild;
  final ValueChanged<int> onRemoveChild;
  final Widget Function(
    String hint,
    IconData icon,
    TextEditingController controller, {
    bool isNumber,
    required bool isDark,
  }) buildTextField;

  const AddClientChildrenSection({
    super.key,
    required this.entries,
    required this.isDark,
    required this.onAddChild,
    required this.onRemoveChild,
    required this.buildTextField,
  });

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            onAddChild();
          },
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 15,
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [
                        const Color(0xFF0C2B48).withValues(alpha: 0.65),
                        const Color(0xFF061A2D).withValues(alpha: 0.75),
                      ]
                    : [
                        const Color(0xFFE0F2FE).withValues(alpha: 0.90),
                        const Color(0xFFF0F9FF),
                      ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF00E5FF).withValues(alpha: 0.45)
                    : const Color(0xFFBAE6FD),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF00E5FF).withValues(alpha: isDark ? 0.16 : 0.08),
                  blurRadius: 14,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? const [Color(0xFF00E5FF), Color(0xFF0077B6)]
                          : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
                            .withValues(alpha: isDark ? 0.45 : 0.22),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    LucideIcons.baby,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'admin.add_client_add_child_full'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.white : const Color(0xFF0284C7),
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'admin.add_client_link_child_desc'.tr(),
                        style: TextStyle(
                          color: isDark
                              ? const Color(0xFFA5F3FC).withValues(alpha: 0.8)
                              : const Color(0xFF64748B),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF00E5FF).withValues(alpha: 0.15)
                        : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF00E5FF).withValues(alpha: 0.40)
                          : const Color(0xFFBAE6FD),
                      width: 1.2,
                    ),
                    boxShadow: isDark
                        ? null
                        : [
                            BoxShadow(
                              color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                              blurRadius: 6,
                              offset: const Offset(0, 1),
                            ),
                          ],
                  ),
                  child: Icon(
                    LucideIcons.plus,
                    color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                    size: 16,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
                    .withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
                      .withValues(alpha: 0.35),
                  width: 1,
                ),
              ),
              child: Icon(
                LucideIcons.baby,
                color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                size: 16,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${'admin.add_client_children_title'.tr()} (${entries.length})',
              style: TextStyle(
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
              ),
            ),
            const Spacer(),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  HapticFeedback.lightImpact();
                  onAddChild();
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [
                              const Color(0xFF00E5FF).withValues(alpha: 0.20),
                              const Color(0xFF0284C7).withValues(alpha: 0.25),
                            ]
                          : [
                              const Color(0xFFE0F2FE),
                              const Color(0xFFBAE6FD),
                            ],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF00E5FF).withValues(alpha: 0.50)
                          : const Color(0xFFBAE6FD),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF00E5FF).withValues(alpha: isDark ? 0.20 : 0.08),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.plus,
                        color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                        size: 14,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'admin.add_client_add_more_child_short'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.white : const Color(0xFF0284C7),
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...List.generate(entries.length, (index) {
          final entry = entries[index];
          return Container(
            margin: const EdgeInsets.only(bottom: 12.0),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF091C30).withValues(alpha: 0.70)
                  : const Color(0xFFF0F9FF),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF00E5FF).withValues(alpha: 0.30)
                    : const Color(0xFFBAE6FD),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? const Color(0xFF00E5FF).withValues(alpha: 0.06)
                      : const Color(0xFF0284C7).withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isDark
                              ? const [Color(0xFF00E5FF), Color(0xFF0077B6)]
                              : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
                                .withValues(alpha: isDark ? 0.35 : 0.20),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                      child: const Icon(
                        LucideIcons.baby,
                        color: Colors.white,
                        size: 14,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'admin.add_client_student_num'.tr(
                            namedArgs: {'num': '${index + 1}'},
                          ),
                          style: TextStyle(
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          'admin.add_client_young_swimmer'.tr(),
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFFA5F3FC).withValues(alpha: 0.8)
                                : const Color(0xFF64748B),
                            fontWeight: FontWeight.w500,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          onRemoveChild(index);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFFEF4444).withValues(alpha: 0.15)
                                : const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFFEF4444).withValues(alpha: 0.40)
                                  : const Color(0xFFFCA5A5),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.trash2,
                                color: Color(0xFFF87171),
                                size: 13,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'common.delete'.tr(),
                                style: const TextStyle(
                                  color: Color(0xFFF87171),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: buildTextField(
                        'admin.add_client_child_name_hint'.tr(),
                        LucideIcons.user,
                        entry.nameController,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: buildTextField(
                        'admin.add_client_child_age_hint'.tr(),
                        LucideIcons.calendarDays,
                        entry.ageController,
                        isNumber: true,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.08, end: 0);
        }),
      ],
    );
  }
}

