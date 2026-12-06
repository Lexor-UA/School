import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/parent/presentation/edit_child_sheet.dart';
import 'package:swimming_school_app/features/parent/presentation/family_management_sheet.dart';
import 'package:swimming_school_app/features/parent/presentation/graduate_child_sheet.dart';

/// Варіанти стилізації карток та елементів екрана профілю для порівняння та тестування
enum ProfileStyleVariant {
  deepSapphireGlass, // Варіант 1: «Deep Sapphire Glass» (Преміальне сапфірове скло, 85-90% непрозорість, перловий текст #E2E8F0, смарагдовий акцент)
  solidOceanicCards, // Варіант 2: «Solid Oceanic Cards» (Солідні океанічні плашки 96-98%, максимальний контраст #F1F5F9, неоновий контур #00E5FF)
  originalClassic,   // Оригінал (Повний відкат до попереднього стану: білий frost 10-12%, підписи #B0D4EC)
}

/// Поточний активний стиль профілю (для легкого перемикання між варіантами або повернення як було)
const ProfileStyleVariant currentProfileVariant = ProfileStyleVariant.solidOceanicCards;

class ProfileStyleConfig {
  static BoxDecoration cardDecoration(bool isDark, {double radius = 22}) {
    if (!isDark) {
      return BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFAFDFF),
            Color(0xFFEEF7FF),
            Color(0xFFE2F0FE),
          ],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: Colors.white,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0284C7).withValues(alpha: 0.15),
            blurRadius: 24,
            offset: const Offset(0, 7),
          ),
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      );
    }

    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF0E2847).withValues(alpha: 0.85),
              const Color(0xFF071B30).withValues(alpha: 0.90),
            ],
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.18),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF021020).withValues(alpha: 0.55),
              blurRadius: 20,
              offset: const Offset(0, 4),
            ),
          ],
        );

      case ProfileStyleVariant.solidOceanicCards:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF0A2239).withValues(alpha: 0.96),
              const Color(0xFF051525).withValues(alpha: 0.98),
            ],
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: const Color(0xFF38BDF8).withValues(alpha: 0.28),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF010A14).withValues(alpha: 0.70),
              blurRadius: 22,
              offset: const Offset(0, 6),
            ),
          ],
        );

      case ProfileStyleVariant.originalClassic:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.12),
              Colors.white.withValues(alpha: 0.04),
            ],
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.18),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.12),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
          ],
        );
    }
  }

  static Color subtitleColor(bool isDark, Color fallbackSubColor) {
    if (!isDark) return fallbackSubColor;
    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
        return const Color(0xFFE2E8F0);
      case ProfileStyleVariant.solidOceanicCards:
        return const Color(0xFFF1F5F9);
      case ProfileStyleVariant.originalClassic:
        return const Color(0xFFB0D4EC);
    }
  }

  static Color statsUnitColor(bool isDark, Color fallbackAccent) {
    if (!isDark) return fallbackAccent;
    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
        return const Color(0xFF38BDF8);
      case ProfileStyleVariant.solidOceanicCards:
        return const Color(0xFF38BDF8);
      case ProfileStyleVariant.originalClassic:
        return fallbackAccent;
    }
  }

  static BoxDecoration statusBadgeDecoration(bool isDark, Color accentColor) {
    if (!isDark) {
      return BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFFE0F2FE),
            Color(0xFFBAE6FD),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: const Color(0xFF7DD3FC),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0284C7).withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      );
    }

    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
        return BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF38BDF8).withValues(alpha: 0.22),
              const Color(0xFF0284C7).withValues(alpha: 0.10),
            ],
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: const Color(0xFF38BDF8).withValues(alpha: 0.65),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.18),
              blurRadius: 8,
            ),
          ],
        );
      case ProfileStyleVariant.solidOceanicCards:
        return BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF0284C7).withValues(alpha: 0.30),
              const Color(0xFF0369A1).withValues(alpha: 0.18),
            ],
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: const Color(0xFF38BDF8).withValues(alpha: 0.75),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0284C7).withValues(alpha: 0.25),
              blurRadius: 10,
            ),
          ],
        );
      case ProfileStyleVariant.originalClassic:
        return BoxDecoration(
          gradient: LinearGradient(
            colors: [
              accentColor.withValues(alpha: 0.22),
              accentColor.withValues(alpha: 0.08),
            ],
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: accentColor.withValues(alpha: 0.45),
            width: 0.9,
          ),
        );
    }
  }

  static Color statusBadgeTextColor(bool isDark, Color accentColor) {
    if (!isDark) return const Color(0xFF0284C7);
    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
        return const Color(0xFFE0F7FA);
      case ProfileStyleVariant.solidOceanicCards:
        return Colors.white;
      case ProfileStyleVariant.originalClassic:
        return accentColor;
    }
  }

  static BoxDecoration addChildButtonDecoration(bool isDark) {
    if (!isDark) {
      return BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF10B981), Color(0xFF059669)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: const Color(0xFF34D399).withValues(alpha: 0.60),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF10B981).withValues(alpha: 0.32),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      );
    }

    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
        return BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF10B981), Color(0xFF059669)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: const Color(0xFF34D399).withValues(alpha: 0.8),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF10B981).withValues(alpha: 0.35),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        );
      case ProfileStyleVariant.solidOceanicCards:
        return BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF059669), Color(0xFF047857)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: const Color(0xFF10B981),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF059669).withValues(alpha: 0.45),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        );
      case ProfileStyleVariant.originalClassic:
        return BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF10B981).withValues(alpha: isDark ? 0.25 : 0.14),
              const Color(0xFF059669).withValues(alpha: isDark ? 0.15 : 0.06),
            ],
          ),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: isDark
                ? const Color(0xFF10B981).withValues(alpha: 0.5)
                : const Color(0xFF059669).withValues(alpha: 0.45),
            width: 0.9,
          ),
        );
    }
  }

  static Color addChildTextColor(bool isDark) {
    if (!isDark) return Colors.white;
    switch (currentProfileVariant) {
      case ProfileStyleVariant.deepSapphireGlass:
      case ProfileStyleVariant.solidOceanicCards:
        return Colors.white;
      case ProfileStyleVariant.originalClassic:
        return isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
    }
  }
}

class ParentFamilyAccessSection extends ConsumerWidget {
  final List<Child> children;
  final bool isDark;
  final Color textColor;
  final Color subColor;
  final Color accentColor;
  final bool isCompact;

  const ParentFamilyAccessSection({
    super.key,
    required this.children,
    required this.isDark,
    required this.textColor,
    required this.subColor,
    required this.accentColor,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final familyAsync = ref.watch(familyStreamProvider);
    final family = familyAsync.value;
    final user = ref.watch(authControllerProvider);
    final isPaired = family?.isPaired ?? false;
    final partnerName = family?.getOtherParentName(user?.id ?? '') ?? '';
    final partnerPhone = family?.getOtherParentPhone(user?.id ?? '') ?? '';
    final formattedPartnerPhone = DisplayFormatters.formatPhoneDisplay(partnerPhone);
    final partnerDisplayName = partnerName.trim().isNotEmpty
        ? partnerName.trim()
        : (formattedPartnerPhone.isNotEmpty ? formattedPartnerPhone : 'parent.second_parent'.tr());
    final partnerInitial = partnerDisplayName.characters.isNotEmpty
        ? partnerDisplayName.characters.first.toUpperCase()
        : 'P';

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: isCompact ? 11 : 14),
      decoration: ProfileStyleConfig.cardDecoration(isDark, radius: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Row: Family header & Family Access Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: isCompact ? 29 : 32,
                      height: isCompact ? 29 : 32,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF10B981), Color(0xFF059669)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(isCompact ? 8 : 9),
                        border: isDark
                            ? null
                            : Border.all(
                                color: Colors.white.withValues(alpha: 0.55),
                                width: 1.0,
                              ),
                        boxShadow: isDark
                            ? null
                            : [
                                BoxShadow(
                                  color: const Color(0xFF059669).withValues(alpha: 0.28),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                      ),
                      child: Center(
                        child: Icon(
                          LucideIcons.users,
                          color: Colors.white,
                          size: isCompact ? 15 : 16,
                        ),
                      ),
                    ),
                    SizedBox(width: isCompact ? 8 : 9),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'parent.family_and_children'.tr(),
                          maxLines: 1,
                          style: TextStyle(
                            color: textColor,
                            fontSize: isCompact ? 14.5 : 15.0,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => FamilyManagementSheet.show(context),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 8.5 : 10,
                      vertical: isCompact ? 4.5 : 5.5,
                    ),
                    decoration: BoxDecoration(
                      color: isPaired
                          ? const Color(0xFF10B981).withValues(alpha: isDark ? 0.22 : 0.12)
                          : (isDark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.16)
                              : const Color(0xFF0284C7).withValues(alpha: 0.10)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isPaired
                            ? const Color(0xFF10B981).withValues(alpha: 0.45)
                            : (isDark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.4)
                                : const Color(0xFF0284C7).withValues(alpha: 0.3)),
                        width: 0.9,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isPaired ? LucideIcons.heartHandshake : LucideIcons.userPlus,
                          size: isCompact ? 12.5 : 13.5,
                          color: isPaired
                              ? const Color(0xFF10B981)
                              : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                        ),
                        const SizedBox(width: 4.5),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              isPaired
                                  ? '${'parent.family'.tr()}: $partnerDisplayName'
                                  : 'parent.family_account'.tr(),
                              maxLines: 1,
                              style: TextStyle(
                                color: isPaired
                                    ? (isDark ? const Color(0xFF34D399) : const Color(0xFF047857))
                                    : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                                fontSize: isCompact ? 11.0 : 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 3.5),
                        Icon(
                          LucideIcons.chevronRight,
                          size: isCompact ? 12 : 13,
                          color: isPaired
                              ? const Color(0xFF10B981)
                              : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: isCompact ? 8 : 12),

          // Prominent Partner Tile (when paired)
          if (isPaired) ...[
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => FamilyManagementSheet.show(context),
              child: Container(
                margin: EdgeInsets.only(bottom: isCompact ? 8 : 11),
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: isCompact ? 8 : 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? [
                            const Color(0xFF10B981).withValues(alpha: 0.16),
                            Colors.white.withValues(alpha: 0.03),
                          ]
                        : [
                            const Color(0xFFECFDF5),
                            Colors.white.withValues(alpha: 0.85),
                          ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.35 : 0.28),
                    width: 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: isCompact ? 30 : 34,
                      height: isCompact ? 30 : 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [Color(0xFF10B981), Color(0xFF059669)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF10B981).withValues(alpha: 0.35),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          partnerInitial,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  partnerDisplayName,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.25 : 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'parent.partner'.tr(),
                                  style: const TextStyle(
                                    color: Color(0xFF10B981),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            formattedPartnerPhone.isNotEmpty
                                ? '$formattedPartnerPhone • ${'parent.shared_access'.tr()}'
                                : 'parent.shared_access_active'.tr(),
                            style: TextStyle(
                              color: isDark ? const Color(0xFFB0D4EC) : subColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 16,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                  ],
                ),
              ),
            ),
          ],

          // Graduation callout banner for teens reaching 16+
          if (children.any((c) => c.isAdultAge)) ...[
            ...children.where((c) => c.isAdultAge).map((adultChild) => Container(
                  margin: const EdgeInsets.only(bottom: 11),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [
                              const Color(0xFF10B981).withValues(alpha: 0.22),
                              const Color(0xFF06B6D4).withValues(alpha: 0.12),
                            ]
                          : [
                              const Color(0xFFECFDF5),
                              const Color(0xFFF0FDF4),
                            ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.45 : 0.35),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.18 : 0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [Color(0xFF10B981), Color(0xFF059669)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: const Center(
                          child: Icon(LucideIcons.graduationCap, color: Colors.white, size: 17),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'parent.child_turned_16'.tr(args: [adultChild.name]),
                              style: TextStyle(
                                color: textColor,
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 1.5),
                            Text(
                              'parent.time_to_transfer_adult_account'.tr(),
                              style: TextStyle(
                                color: isDark ? const Color(0xFFB0D4EC) : subColor,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => GraduateChildSheet.show(context, adultChild),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF10B981), Color(0xFF059669)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF10B981).withValues(alpha: 0.35),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Text(
                            'parent.graduate'.tr(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
          ],

          // Bottom Row: Children List & Add Button
          if (!isDark && children.isEmpty)
            Container(
              padding: EdgeInsets.fromLTRB(
                isCompact ? 10 : 12,
                isCompact ? 6 : 7,
                isCompact ? 6 : 7,
                isCompact ? 6 : 7,
              ),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFF0FDF4), Color(0xFFDCFCE7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFFA7F3D0),
                  width: 1.0,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'parent.add_child_for_training'.tr(),
                        style: TextStyle(
                          color: const Color(0xFF065F46),
                          fontSize: isCompact ? 12.2 : 13.0,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                      ),
                    ),
                  ),
                  SizedBox(width: isCompact ? 7 : 9),
                  InkWell(
                    borderRadius: BorderRadius.circular(11),
                    onTap: () => _showAddChildDialog(context, isDark),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompact ? 10 : 12,
                        vertical: isCompact ? 5.5 : 7,
                      ),
                      decoration: ProfileStyleConfig.addChildButtonDecoration(isDark),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.plus,
                            size: isCompact ? 13 : 14,
                            color: ProfileStyleConfig.addChildTextColor(isDark),
                          ),
                          const SizedBox(width: 4.5),
                          Text(
                            'parent.add_btn'.tr(),
                            style: TextStyle(
                              color: ProfileStyleConfig.addChildTextColor(isDark),
                              fontSize: isCompact ? 11.5 : 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Row(
              children: [
                if (children.isNotEmpty) ...[
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: children.map((child) {
                          final childColor = Color(int.tryParse(child.colorHex) ?? 0xFF06B6D4);
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _showEditChildDialog(context, child, isDark),
                            child: Container(
                              margin: const EdgeInsets.only(right: 7),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: isDark ? 0.06 : 0.40),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: childColor.withValues(alpha: isDark ? 0.35 : 0.25),
                                  width: 0.9,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      color: childColor,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: Text(
                                        child.name.isNotEmpty ? child.name[0].toUpperCase() : '?',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    child.currentAge != null
                                        ? '${child.name} (${formatAgeUk(child.currentAge!, context.locale.languageCode)})'
                                        : child.name,
                                    style: TextStyle(
                                      color: textColor,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (child.isAdultAge) ...[
                                    const SizedBox(width: 3.5),
                                    const Text('🎓', style: TextStyle(fontSize: 11.5)),
                                  ],
                                  const SizedBox(width: 5),
                                  Icon(
                                    LucideIcons.pencil,
                                    size: 12,
                                    color: childColor.withValues(alpha: isDark ? 0.75 : 0.85),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ] else ...[
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'parent.add_child_for_training'.tr(),
                        style: TextStyle(
                          color: ProfileStyleConfig.subtitleColor(isDark, subColor),
                          fontSize: isCompact ? 12.0 : 13.0,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ],
                SizedBox(width: isCompact ? 7 : 9),
                // Add child button
                InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: () => _showAddChildDialog(context, isDark),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 10 : 12,
                      vertical: isCompact ? 5.5 : 7,
                    ),
                    decoration: ProfileStyleConfig.addChildButtonDecoration(isDark),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.plus,
                          size: isCompact ? 13 : 14,
                          color: ProfileStyleConfig.addChildTextColor(isDark),
                        ),
                        const SizedBox(width: 4.5),
                        Text(
                          'parent.add_btn'.tr(),
                          style: TextStyle(
                            color: ProfileStyleConfig.addChildTextColor(isDark),
                            fontSize: isCompact ? 11.5 : 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  void _showAddChildDialog(BuildContext context, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AddChildSheet(isDark: isDark),
    );
  }

  void _showEditChildDialog(BuildContext context, Child child, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EditChildSheet(child: child, isDark: isDark),
    );
  }
}

