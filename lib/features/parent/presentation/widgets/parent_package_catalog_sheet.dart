import 'package:collection/collection.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/theme/theme.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/payment/presentation/widgets/branch_payment_modal.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/subscription/controllers/tariff_catalog_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_discount.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/shared/utils/currency_formatter.dart';

class ParentPersonalDiscountPromoBanner extends ConsumerWidget {
  final List<SubscriptionDiscount> discounts;
  final String ownerName;
  final bool isDark;
  final AppThemeConfig themeConfig;
  final VoidCallback onTap;

  const ParentPersonalDiscountPromoBanner({
    super.key,
    required this.discounts,
    required this.ownerName,
    required this.isDark,
    required this.themeConfig,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (discounts.isEmpty) return const SizedBox.shrink();

    final primaryDiscount = discounts.first;
    final branch = ref.watch(effectiveBranchProvider);
    final langCode = context.locale.languageCode;
    final currencySymbol = (branch.currencyCode.toUpperCase() == 'UAH' &&
            langCode != 'uk' &&
            langCode != 'ru')
        ? '₴'
        : branch.currencySymbol;
    final localizedDiscountServiceName = SubscriptionPackageCatalog.localizeServiceName(
      primaryDiscount.serviceName,
      context.locale.languageCode,
    );
    final String discountDescription;
    if (primaryDiscount.discountType == 'percent') {
      discountDescription = primaryDiscount.serviceName == 'all'
          ? 'parent.discount_percent_any'.tr(args: [primaryDiscount.discountPercent.toString()])
          : 'parent.discount_percent_service'.tr(args: [primaryDiscount.discountPercent.toString(), localizedDiscountServiceName]);
    } else {
      final orig = primaryDiscount.originalPrice;
      final disc = primaryDiscount.discountedPrice;
      final saved = orig - disc;
      discountDescription = primaryDiscount.serviceName == 'all'
          ? 'parent.discount_fixed_any'.tr(args: [disc.toString(), currencySymbol])
          : 'parent.discount_fixed_service'.tr(args: [
              disc.toString(),
              currencySymbol,
              localizedDiscountServiceName,
              saved > 0 ? ' (${'parent.savings_short'.tr(args: [saved.toString(), currencySymbol])})' : '',
            ]);
    }

    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4.0),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? [
                        const Color(0xFFD97706).withValues(alpha: 0.28),
                        const Color(0xFFB45309).withValues(alpha: 0.15),
                        const Color(0xFF0E3D64).withValues(alpha: 0.50),
                      ]
                    : [
                        const Color(0xFFFEF3C7),
                        const Color(0xFFFDE68A).withValues(alpha: 0.6),
                        Colors.white.withValues(alpha: 0.9),
                      ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.60 : 0.70),
                width: 1.3,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.25 : 0.15),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(LucideIcons.sparkles, color: Colors.white, size: 16),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'parent.personal_offer_title'.tr(),
                                style: TextStyle(
                                  color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEF4444).withValues(alpha: 0.9),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'parent.promo_badge'.tr(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'parent.for_owner_label'.tr(args: [ownerName]),
                            style: TextStyle(
                              color: isDark ? Colors.white70 : const Color(0xFF78350F),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.black.withValues(alpha: 0.25) : Colors.white.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.35 : 0.30),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.tag, size: 15, color: Color(0xFFF59E0B)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          discountDescription,
                          style: TextStyle(
                            color: isDark ? Colors.white : const Color(0xFF1E293B),
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (discounts.length > 1) ...[
                  const SizedBox(height: 4),
                  Text(
                    'parent.more_active_discounts'.tr(args: [(discounts.length - 1).toString()]),
                    style: TextStyle(
                      color: isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
      ),
    ).animate().fadeIn(duration: 350.ms).slideY(begin: -0.05);
  }
}

Future<bool?> _showPartnerPaymentConfirmationDialog({
  required BuildContext context,
  required String currentUserName,
  required String partnerName,
  required String serviceName,
  required int price,
  String currencySymbol = '₴',
  required bool isDark,
  required AppThemeConfig themeConfig,
}) {
  final localizedService = SubscriptionPackageCatalog.localizeServiceName(serviceName, context.locale.languageCode);
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      backgroundColor: isDark ? const Color(0xFF0F1E32) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.6 : 0.4),
          width: 1.5,
        ),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF8B5CF6), Color(0xFF6366F1)],
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(LucideIcons.heartHandshake, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'parent.partner_payment_warn_title'.tr(),
                  style: TextStyle(
                    color: isDark ? Colors.white : themeConfig.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'parent.partner_payment_warn_sub'.tr(args: [partnerName]),
                  style: const TextStyle(
                    color: Color(0xFFA78BFA),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.15 : 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.45 : 0.3),
                width: 1.0,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(LucideIcons.triangleAlert, color: Color(0xFFF59E0B), size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'parent.partner_payment_warn_desc'.tr(args: [partnerName, currentUserName]),
                    style: TextStyle(
                      color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'parent.subscription_label'.tr(),
            style: TextStyle(
              color: isDark ? Colors.white60 : themeConfig.textSecondary,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            localizedService,
            style: TextStyle(
              color: isDark ? Colors.white : themeConfig.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'parent.amount_to_pay_label'.tr(args: [price.toString(), currencySymbol]),
            style: TextStyle(
              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'parent.partner_payment_warn_footer'.tr(args: [partnerName]),
            style: TextStyle(
              color: isDark ? Colors.white70 : themeConfig.textSecondary,
              fontSize: 12,
              height: 1.3,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(
            'admin.cancel'.tr(),
            style: TextStyle(color: isDark ? Colors.white60 : themeConfig.textSecondary),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF8B5CF6),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(
            'parent.yes_pay_for_partner_btn'.tr(args: [partnerName]),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
        ),
      ],
    ),
  );
}

Widget _buildModalCategoryTab(
  String tabKey,
  String label,
  IconData icon,
  bool isSelected,
  bool isDark,
  VoidCallback onTap,
) {
  return Expanded(
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(
                  colors: isDark
                      ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                      : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                )
              : null,
          color: isSelected
              ? null
              : (isDark ? const Color(0xFF0B2540) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? Colors.white.withValues(alpha: 0.35)
                : (isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.20) : const Color(0xFFCBD5E1)),
            width: 1,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: isSelected ? Colors.white : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF475569))),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.white : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF475569)),
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void showParentSubscriptionCatalogSheet({
  required BuildContext context,
  required WidgetRef ref,
  required String userId,
  required String effectiveOwner,
  required bool isDark,
  required AppThemeConfig themeConfig,
  List<SubscriptionDiscount> discounts = const [],
}) {
  final currentUser = ref.read(authControllerProvider);
  final family = ref.read(familyStreamProvider).value;
  final otherParentName = family?.getOtherParentName(currentUser?.id ?? '');
  final otherParentId = family?.getOtherParentId(currentUser?.id ?? '');
  final bool isPartner = otherParentName != null && effectiveOwner.trim().toLowerCase() == otherParentName.trim().toLowerCase();
  final bool isOwnerAdult = effectiveOwner.trim().toLowerCase() == (currentUser?.name ?? '').trim().toLowerCase() || isPartner;
  final targetUserId = (isPartner && otherParentId != null) ? otherParentId : userId;
  final children = ref.read(childrenControllerProvider).value ?? [];
  final child = children.where((c) => c.name.trim().toLowerCase() == effectiveOwner.trim().toLowerCase()).firstOrNull;
  final childAge = child?.currentAge;

  String? selectedService;
  String categoryFilter = isOwnerAdult
      ? 'adult'
      : (childAge != null && childAge <= 5 ? 'individual' : 'group');

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return Consumer(
        builder: (ctx, sheetRef, _) {
          sheetRef.watch(tariffCatalogControllerProvider);
          final effectiveBranch = sheetRef.watch(effectiveBranchProvider);
          final langCode = ctx.locale.languageCode;
          final currencySymbol = (effectiveBranch.currencyCode.toUpperCase() == 'UAH' &&
                  langCode != 'uk' &&
                  langCode != 'ru')
              ? '₴'
              : effectiveBranch.currencySymbol;
          final services = SubscriptionPackageCatalog.getServicesMapForBranch(effectiveBranch.id);

          return StatefulBuilder(
            builder: (BuildContext context, StateSetter setModalState) {
              int totalPrice = 0;
              int originalSelectedPrice = 0;
              SubscriptionDiscount? activeDiscount;
              if (selectedService != null) {
                final service = services.firstWhere((s) => s['name'] == selectedService);
                final priceStr = service['price'] as String;
                originalSelectedPrice = int.tryParse(priceStr.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                activeDiscount = SubscriptionDiscount.findBestDiscount(
                  discounts,
                  service: selectedService!,
                  owner: effectiveOwner,
                  basePrice: originalSelectedPrice,
                );
                totalPrice = activeDiscount != null ? activeDiscount.calculatePrice(originalSelectedPrice) : originalSelectedPrice;
              }

              final displayedServices = services.where((s) {
                final isServiceAdult = s['isAdult'] as bool?;
                final isSplit = s['isSplit'] as bool? ?? false;
                final isIndividual = s['isIndividual'] as bool? ?? false;
                final ageGroup = s['ageGroup'] as String?;

                if (isOwnerAdult) {
                  if (isServiceAdult == false && !isSplit) return false;
                  if (categoryFilter == 'adult') return isServiceAdult == true && !isSplit;
                  if (categoryFilter == 'split') return isSplit;
                  return true;
                } else {
                  if (isServiceAdult == true) return false;

                  if (childAge != null) {
                    if (childAge <= 5) {
                      if (!isIndividual || isSplit) return false;
                    } else {
                      final targetGroup = childAge >= 9 ? '9-15' : '6-8';
                      if (ageGroup != null && ageGroup != targetGroup) {
                        return false;
                      }
                    }
                  }

                  if (categoryFilter == 'group' || categoryFilter == 'recommended') {
                    return ageGroup != null;
                  }
                  if (categoryFilter == 'individual') {
                    return isIndividual && !isSplit;
                  }
                  if (categoryFilter == 'split') {
                    if (childAge != null && childAge <= 5) return false;
                    return isSplit;
                  }
                  return true;
                }
              }).toList();

              return ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  height: MediaQuery.of(context).size.height * 0.85,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isDark
                          ? const [
                              Color(0xFF0B2238),
                              Color(0xFF07192C),
                              Color(0xFF04101D),
                            ]
                          : const [
                              Colors.white,
                              Color(0xFFF0F9FF),
                            ],
                    ),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                    border: Border.all(
                      color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.35) : const Color(0xFFBAE6FD),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.15),
                        blurRadius: 28,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 44,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 20),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withValues(alpha: 0.25) : const Color(0xFF94A3B8),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              gradient: isPartner
                                  ? const LinearGradient(colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)])
                                  : const LinearGradient(colors: [Color(0xFF06B6D4), Color(0xFF0284C7)]),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              isPartner ? LucideIcons.heartHandshake : LucideIcons.creditCard,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'parent.choose_subscription'.tr(),
                                  style: TextStyle(
                                    color: isDark ? Colors.white : themeConfig.textPrimary,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isOwnerAdult
                                      ? '${'parent.for_owner'.tr(args: [effectiveOwner])} • ${isPartner ? 'parent.spouse_role'.tr() : 'parent.adult_role'.tr()}'
                                      : '${'parent.for_owner'.tr(args: [effectiveOwner])} • ${childAge != null ? "$childAge ${'parent.years_short'.tr()} • ${(childAge <= 5 ? 'parent.only_individual_under6'.tr() : (childAge >= 9 ? 'parent.older_group_9_15'.tr() : 'parent.younger_group_6_8'.tr())).replaceAll(RegExp(r'[()]'), '')}" : 'parent.child_badge'.tr()}',
                                  style: TextStyle(
                                    color: isPartner
                                        ? const Color(0xFFA78BFA)
                                        : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              Navigator.pop(context);
                            },
                            tooltip: 'admin.close'.tr(),
                            padding: const EdgeInsets.all(6),
                            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                            icon: Icon(
                              LucideIcons.x,
                              color: isDark ? Colors.white60 : Colors.black54,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      if (isPartner) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.15 : 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.4 : 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(LucideIcons.info, size: 16, color: Color(0xFFA78BFA)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'parent.partner_sub_info_banner'.tr(args: [effectiveOwner]),
                                  style: TextStyle(
                                    color: isDark ? const Color(0xFFDDD6FE) : const Color(0xFF5B21B6),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),

                      // Audience Tabs
                      Row(
                        children: [
                          if (!isOwnerAdult) ...[
                            if (childAge == null || childAge >= 6) ...[
                              _buildModalCategoryTab(
                                'group',
                                (childAge != null && childAge >= 9) ? 'parent.tab_group_9_15'.tr() : 'parent.tab_group_6_8'.tr(),
                                LucideIcons.users,
                                categoryFilter == 'group' || categoryFilter == 'recommended',
                                isDark,
                                () {
                                  setModalState(() {
                                    categoryFilter = 'group';
                                    if (selectedService != null) {
                                      final s = services.firstWhere((e) => e['name'] == selectedService);
                                      final targetGroup = (childAge != null && childAge >= 9) ? '9-15' : '6-8';
                                      if (s['ageGroup'] != targetGroup) {
                                        selectedService = null;
                                      }
                                    }
                                  });
                                },
                              ),
                              const SizedBox(width: 6),
                            ],
                            _buildModalCategoryTab(
                              'individual',
                              'parent.tab_individual'.tr(),
                              LucideIcons.userCheck,
                              categoryFilter == 'individual',
                              isDark,
                              () {
                                setModalState(() {
                                  categoryFilter = 'individual';
                                  if (selectedService != null) {
                                    final s = services.firstWhere((e) => e['name'] == selectedService);
                                    if (s['isIndividual'] != true) {
                                      selectedService = null;
                                    }
                                  }
                                });
                              },
                            ),
                            const SizedBox(width: 6),
                            if (childAge == null || childAge >= 6) ...[
                              _buildModalCategoryTab(
                                'split',
                                'parent.tab_split'.tr(),
                                LucideIcons.heartHandshake,
                                categoryFilter == 'split',
                                isDark,
                                () {
                                  setModalState(() {
                                    categoryFilter = 'split';
                                    if (selectedService != null) {
                                      final s = services.firstWhere((e) => e['name'] == selectedService);
                                      if (s['isSplit'] != true) {
                                        selectedService = null;
                                      }
                                    }
                                  });
                                },
                              ),
                            ],
                          ],
                          if (isOwnerAdult) ...[
                            _buildModalCategoryTab('adult', 'parent.tab_adults'.tr(), LucideIcons.user, categoryFilter == 'adult', isDark, () {
                              setModalState(() {
                                categoryFilter = 'adult';
                                if (selectedService != null) {
                                  final s = services.firstWhere((e) => e['name'] == selectedService);
                                  if (s['isAdult'] != true) selectedService = null;
                                }
                              });
                            }),
                            const SizedBox(width: 6),
                            _buildModalCategoryTab('split', 'parent.tab_split'.tr(), LucideIcons.heartHandshake, categoryFilter == 'split', isDark, () {
                              setModalState(() {
                                categoryFilter = 'split';
                                if (selectedService != null) {
                                  final s = services.firstWhere((e) => e['name'] == selectedService);
                                  if (s['isSplit'] != true) selectedService = null;
                                }
                              });
                            }),
                          ],
                        ],
                      ),
                      const SizedBox(height: 14),

                      Expanded(
                        child: ListView.builder(
                          physics: const BouncingScrollPhysics(),
                          itemCount: displayedServices.length,
                          itemBuilder: (context, index) {
                            final service = displayedServices[index];
                            final serviceName = service['name'] as String;
                            final isSelected = selectedService == serviceName;
                            final bool isServiceAdult = service['isAdult'] as bool? ?? false;
                            final bool isSplit = service['isSplit'] as bool? ?? false;
                            final String? ageGroup = service['ageGroup'] as String?;
                            final bool isAgeMismatch = !isOwnerAdult && childAge != null && !isServiceAgeCompatible(serviceName, childAge);

                            return GestureDetector(
                              onTap: () {
                                if (isAgeMismatch) {
                                  if (childAge <= 5) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('parent.child_under6_individual_only_named'.tr(args: [effectiveOwner, childAge.toString()])),
                                        backgroundColor: Colors.orangeAccent,
                                      ),
                                    );
                                    return;
                                  }
                                  final range = parseAgeRange(serviceName);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('parent.sub_age_group_mismatch_err'.tr(args: [(range?.$1 ?? 0).toString(), (range?.$2 ?? 0).toString(), effectiveOwner, childAge.toString()])),
                                      backgroundColor: Colors.orangeAccent,
                                    ),
                                  );
                                  return;
                                }
                                setModalState(() {
                                  if (isSelected) {
                                    selectedService = null;
                                  } else {
                                    selectedService = serviceName;
                                  }
                                });
                              },
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: isSelected
                                        ? [
                                            (isDark ? const Color(0xFF0E3860) : const Color(0xFFE0F2FE)),
                                            (isDark ? const Color(0xFF0A2644) : const Color(0xFFBAE6FD)),
                                          ]
                                        : [
                                            isDark ? const Color(0xFF0B2540) : Colors.white,
                                            isDark ? const Color(0xFF071B2F) : const Color(0xFFF8FAFC),
                                          ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  border: Border.all(
                                    color: isSelected
                                        ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                        : (isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.22) : const Color(0xFFBAE6FD)),
                                    width: isSelected ? 1.6 : 1.0,
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: isSelected
                                      ? [
                                          BoxShadow(
                                            color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.30 : 0.18),
                                            blurRadius: 14,
                                            offset: const Offset(0, 3),
                                          ),
                                        ]
                                      : [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: isSelected ? (isDark ? AppTheme.accentTeal : const Color(0xFF0284C7)) : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                                          width: 2,
                                        ),
                                        color: isSelected ? (isDark ? AppTheme.accentTeal : const Color(0xFF0284C7)) : Colors.transparent,
                                      ),
                                      child: isSelected
                                          ? const Icon(LucideIcons.check, size: 14, color: Colors.white)
                                          : null,
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            SubscriptionPackageCatalog.localizeServiceName(
                                              serviceName,
                                              context.locale.languageCode,
                                            ),
                                            style: TextStyle(
                                              color: isDark ? (isSelected ? Colors.white : Colors.white.withValues(alpha: 0.9)) : themeConfig.textPrimary,
                                              fontSize: 14,
                                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: isSplit
                                                      ? const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.25 : 0.12)
                                                      : (isServiceAdult
                                                          ? const Color(0xFF6366F1).withValues(alpha: isDark ? 0.25 : 0.12)
                                                          : (service['isIndividual'] == true
                                                              ? const Color(0xFF06B6D4).withValues(alpha: isDark ? 0.25 : 0.14)
                                                              : const Color(0xFF10B981).withValues(alpha: isDark ? 0.22 : 0.12))),
                                                  borderRadius: BorderRadius.circular(6),
                                                  border: Border.all(
                                                    color: isSplit
                                                        ? const Color(0xFFA78BFA).withValues(alpha: 0.5)
                                                        : (isServiceAdult
                                                            ? const Color(0xFF818CF8).withValues(alpha: 0.45)
                                                            : (service['isIndividual'] == true
                                                                ? const Color(0xFF06B6D4).withValues(alpha: 0.5)
                                                                : const Color(0xFF10B981).withValues(alpha: 0.45))),
                                                    width: 0.8,
                                                  ),
                                                ),
                                                child: Text(
                                                  isSplit
                                                      ? 'parent.split_2_persons'.tr()
                                                      : (isServiceAdult
                                                          ? 'parent.adult_badge'.tr()
                                                          : (service['isIndividual'] == true ? 'parent.individual_badge'.tr() : 'parent.child_badge'.tr())),
                                                  style: TextStyle(
                                                    color: isSplit
                                                        ? (isDark ? const Color(0xFFC4B5FD) : const Color(0xFF7C3AED))
                                                        : (isServiceAdult
                                                            ? (isDark ? const Color(0xFFA5B4FC) : const Color(0xFF4F46E5))
                                                            : (service['isIndividual'] == true
                                                                ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                                                : (isDark ? const Color(0xFF34D399) : const Color(0xFF059669)))),
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                              if (ageGroup != null)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    gradient: isDark
                                                        ? LinearGradient(
                                                            colors: [
                                                              const Color(0xFF06B6D4).withValues(alpha: 0.25),
                                                              const Color(0xFF0284C7).withValues(alpha: 0.20),
                                                            ],
                                                          )
                                                        : const LinearGradient(
                                                            colors: [
                                                              Color(0xFFE0F2FE),
                                                              Color(0xFFBAE6FD),
                                                            ],
                                                          ),
                                                    borderRadius: BorderRadius.circular(8),
                                                    border: Border.all(
                                                      color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.5) : const Color(0xFF38BDF8),
                                                      width: 1,
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        LucideIcons.users,
                                                        size: 11,
                                                        color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        'parent.age_group_years'.tr(args: [ageGroup]),
                                                        style: TextStyle(
                                                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                                                          fontSize: 10.5,
                                                          fontWeight: FontWeight.bold,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Builder(
                                      builder: (context) {
                                        final rawPriceStr = service['price'] as String;
                                        final itemBasePrice = int.tryParse(rawPriceStr.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                                        final itemDiscount = SubscriptionDiscount.findBestDiscount(
                                          discounts,
                                          service: serviceName,
                                          owner: effectiveOwner,
                                          basePrice: itemBasePrice,
                                        );

                                        if (itemDiscount != null) {
                                          final discountedPrice = itemDiscount.calculatePrice(itemBasePrice);
                                          final savedAmount = itemBasePrice - discountedPrice;
                                          return Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    CurrencyFormatter.format(itemBasePrice, currencySymbol: currencySymbol),
                                                    style: TextStyle(
                                                      color: isDark ? Colors.white38 : themeConfig.textMuted,
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w600,
                                                      decoration: TextDecoration.lineThrough,
                                                      decorationColor: isDark ? Colors.redAccent.shade100 : Colors.red,
                                                      decorationThickness: 2,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                    decoration: BoxDecoration(
                                                      gradient: const LinearGradient(
                                                        colors: [Color(0xFFFFB300), Color(0xFFFF8F00)],
                                                      ),
                                                      borderRadius: BorderRadius.circular(6),
                                                      boxShadow: [
                                                        BoxShadow(
                                                          color: const Color(0xFFFF8F00).withValues(alpha: 0.35),
                                                          blurRadius: 4,
                                                          offset: const Offset(0, 1),
                                                        ),
                                                      ],
                                                    ),
                                                    child: Text(
                                                      itemDiscount.discountType == 'percent'
                                                          ? '-${itemDiscount.discountPercent}%'
                                                          : '-${CurrencyFormatter.format(savedAmount, currencySymbol: currencySymbol)}',
                                                      style: const TextStyle(
                                                        color: Colors.black,
                                                        fontSize: 9.5,
                                                        fontWeight: FontWeight.w900,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 3),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                decoration: BoxDecoration(
                                                  gradient: LinearGradient(
                                                    colors: isDark
                                                        ? [
                                                            const Color(0xFF38BDF8).withValues(alpha: 0.22),
                                                            const Color(0xFF10B981).withValues(alpha: 0.22),
                                                          ]
                                                        : [
                                                            const Color(0xFFE0F2FE),
                                                            const Color(0xFFD1FAE5),
                                                          ],
                                                  ),
                                                  borderRadius: BorderRadius.circular(10),
                                                  border: Border.all(
                                                    color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.50) : const Color(0xFF0284C7),
                                                    width: 1.2,
                                                  ),
                                                ),
                                                child: Text(
                                                  CurrencyFormatter.format(discountedPrice, currencySymbol: currencySymbol),
                                                  style: TextStyle(
                                                    color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          );
                                        }

                                        return Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.15 : 0.12),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(
                                              color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.35 : 0.40),
                                              width: 1,
                                            ),
                                          ),
                                          child: Text(
                                            CurrencyFormatter.format(itemBasePrice, currencySymbol: currencySymbol),
                                            style: TextStyle(
                                              color: isDark ? Colors.greenAccent : const Color(0xFF047857),
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        height: 56,
                        decoration: BoxDecoration(
                          gradient: selectedService != null && (totalPrice > 0 || activeDiscount != null)
                              ? LinearGradient(
                                  colors: isDark
                                      ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                                      : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                )
                              : null,
                          borderRadius: BorderRadius.circular(18),
                          border: selectedService != null && (totalPrice > 0 || activeDiscount != null)
                              ? Border.all(
                                  color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.65) : Colors.white.withValues(alpha: 0.35),
                                  width: 1.4,
                                )
                              : null,
                          boxShadow: selectedService != null && (totalPrice > 0 || activeDiscount != null)
                              ? [
                                  BoxShadow(
                                    color: isDark
                                        ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                                        : const Color(0xFF0284C7).withValues(alpha: 0.22),
                                    blurRadius: 16,
                                    offset: const Offset(0, 4),
                                  ),
                                ]
                              : [],
                        ),
                        child: ElevatedButton(
                          onPressed: selectedService != null && (totalPrice > 0 || activeDiscount != null)
                              ? () async {
                                  HapticFeedback.lightImpact();
                                  final branch = sheetRef.read(effectiveBranchProvider);
                                  if (isPartner) {
                                    final confirm = await _showPartnerPaymentConfirmationDialog(
                                      context: context,
                                      currentUserName: currentUser?.name ?? 'parent.me_short'.tr(),
                                      partnerName: effectiveOwner,
                                      serviceName: SubscriptionPackageCatalog.localizeServiceName(
                                        selectedService!,
                                        context.locale.languageCode,
                                      ),
                                      price: totalPrice,
                                      currencySymbol: currencySymbol,
                                      isDark: isDark,
                                      themeConfig: themeConfig,
                                    );
                                    if (confirm != true) return;
                                  }
                                  if (!context.mounted) return;
                                  final selectedDetails = services.firstWhere((s) => s['name'] == selectedService);
                                  Navigator.pop(context);

                                  final package = SubscriptionPackageCatalog.matchByServiceName(
                                        selectedService,
                                        branchId: branch.id,
                                      ) ??
                                      SubscriptionPackage(
                                        id: (selectedDetails['id'] as String?) ?? 'pkg_${selectedService.hashCode.abs()}',
                                        name: selectedService!,
                                        branchId: branch.id,
                                        price: originalSelectedPrice,
                                        currency: branch.currencyCode,
                                        currencySymbol: branch.currencySymbol,
                                        classes: (selectedDetails['classes'] as num?)?.toInt() ?? 1,
                                        validityDays: (selectedDetails['validityDays'] as num?)?.toInt() ?? 30,
                                        isAdult: selectedDetails['isAdult'] as bool?,
                                        isIndividual: selectedDetails['isIndividual'] as bool? ?? false,
                                        isSplit: selectedDetails['isSplit'] as bool? ?? false,
                                        ageGroup: selectedDetails['ageGroup'] as String?,
                                      );
                                  final payablePackage = totalPrice != package.price
                                      ? package.copyWith(price: totalPrice)
                                      : package;
                                  if (context.mounted) {
                                    await BranchPaymentModal.show(
                                      context: context,
                                      package: payablePackage,
                                      clientId: targetUserId,
                                      clientName: isPartner
                                          ? effectiveOwner
                                          : (currentUser?.name ?? effectiveOwner),
                                      childId: isOwnerAdult ? null : child?.id,
                                      childName: isOwnerAdult ? null : effectiveOwner,
                                      onPaymentSuccess: () {
                                        ref.invalidate(subscriptionControllerProvider);
                                      },
                                    );
                                  }
                                }
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: selectedService != null && (totalPrice > 0 || activeDiscount != null)
                                ? Colors.transparent
                                : Colors.white.withValues(alpha: 0.08),
                            shadowColor: Colors.transparent,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                            disabledBackgroundColor: Colors.white.withValues(alpha: 0.08),
                            disabledForegroundColor: Colors.white38,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                selectedService != null && (totalPrice > 0 || activeDiscount != null)
                                    ? '${'parent.pay'.tr()} $totalPrice $currencySymbol'
                                    : 'parent.choose_subscription_btn'.tr(),
                                style: TextStyle(
                                  color: selectedService != null && (totalPrice > 0 || activeDiscount != null)
                                      ? Colors.white
                                      : (isDark ? Colors.white38 : themeConfig.textMuted),
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.bold,
                                  height: 1.2,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              if (activeDiscount != null && selectedService != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'parent.discount_applied_savings'.tr(args: [(originalSelectedPrice - totalPrice).toString(), currencySymbol]),
                                  style: TextStyle(
                                    color: Colors.amber.shade200,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
    },
  );
}
