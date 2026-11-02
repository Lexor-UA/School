import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/theme.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/shared/widgets/subscription_flip_card.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_discount.dart';
import 'package:collection/collection.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/payment/presentation/widgets/branch_payment_modal.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:swimming_school_app/features/payment/services/branch_payment_service.dart';

String _pluralizeClasses(int count, [String? langCode]) {
  if (langCode == 'de') {
    return count == 1 ? '1 Einheit' : '$count Einheiten';
  } else if (langCode == 'en') {
    return count == 1 ? '1 class' : '$count classes';
  } else if (langCode == 'ru') {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) {
      return '$count занятие';
    } else if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
      return '$count занятия';
    } else {
      return '$count занятий';
    }
  }
  final mod10 = count % 10;
  final mod100 = count % 100;
  if (mod10 == 1 && mod100 != 11) {
    return '$count заняття';
  } else if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
    return '$count заняття';
  } else {
    return '$count занять';
  }
}

class SelectedSubscriptionOwnerNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setSelectedOwner(String? name) {
    state = name;
  }
}

final selectedSubscriptionOwnerProvider =
    NotifierProvider<SelectedSubscriptionOwnerNotifier, String?>(SelectedSubscriptionOwnerNotifier.new);

final userDiscountsStreamProvider = StreamProvider.autoDispose<List<SubscriptionDiscount>>((ref) {
  final user = ref.watch(authControllerProvider);
  if (user == null) return Stream.value([]);

  final family = ref.watch(familyStreamProvider).value;
  final familyUserIds = (family != null && family.parentIds.isNotEmpty)
      ? family.parentIds
      : [user.id];

  if (familyUserIds.length <= 1) {
    return FirebaseFirestore.instance.collection('users').doc(user.id).snapshots().map((doc) {
      if (!doc.exists) return <SubscriptionDiscount>[];
      final raw = doc.data()?['subscriptionDiscounts'];
      if (raw is List) {
        return raw.map<SubscriptionDiscount>((d) => SubscriptionDiscount.fromJson(Map<String, dynamic>.from(d as Map))).toList();
      }
      return <SubscriptionDiscount>[];
    });
  } else {
    return FirebaseFirestore.instance
        .collection('users')
        .where(FieldPath.documentId, whereIn: familyUserIds)
        .snapshots()
        .map((snapshot) {
      final List<SubscriptionDiscount> all = [];
      for (final doc in snapshot.docs) {
        final raw = doc.data()['subscriptionDiscounts'];
        if (raw is List) {
          all.addAll(raw.map<SubscriptionDiscount>((d) => SubscriptionDiscount.fromJson(Map<String, dynamic>.from(d as Map))));
        }
      }
      return all;
    });
  }
});

class ParentSubscriptionTab extends ConsumerStatefulWidget {
  const ParentSubscriptionTab({super.key});

  @override
  ConsumerState<ParentSubscriptionTab> createState() => _ParentSubscriptionTabState();
}

class _ParentSubscriptionTabState extends ConsumerState<ParentSubscriptionTab> {
  bool _isLoading = false;
  String _selectedOwner = '';

  List<Map<String, dynamic>> get _services {
    final effectiveBranch = ref.watch(effectiveBranchProvider);
    return SubscriptionPackageCatalog.getServicesMapForBranch(effectiveBranch.id);
  }

  void _payForSubscription(String userId, String owner, String selectedService, {int? customPrice}) async {
    setState(() => _isLoading = true);

    try {
      await Future.delayed(const Duration(seconds: 1)); // Імітація оплати

      final currentUser = ref.read(authControllerProvider);
      final family = ref.read(familyStreamProvider).value;
      final otherParentName = family?.getOtherParentName(currentUser?.id ?? '');
      final otherParentId = family?.getOtherParentId(currentUser?.id ?? '');
      final isPartner = otherParentName != null && owner.trim().toLowerCase() == otherParentName.trim().toLowerCase();
      final isOwnerAdult = owner.trim().toLowerCase() == (currentUser?.name ?? '').trim().toLowerCase() || isPartner;

      final serviceDetails = _services.firstWhere((s) => s['name'] == selectedService);
      final isServiceAdult = serviceDetails['isAdult'] as bool?;
      final isSplit = serviceDetails['isSplit'] as bool? ?? false;

      if (isSplit && !isOwnerAdult) {
        final children = ref.read(childrenControllerProvider).value ?? [];
        final child = children.where((c) => c.name.trim().toLowerCase() == owner.trim().toLowerCase()).firstOrNull;
        final childAge = child?.currentAge;
        if (childAge != null && childAge <= 5) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('parent.under6_no_split_err'.tr(args: [owner, childAge.toString()])),
                backgroundColor: Colors.redAccent,
              ),
            );
          }
          return;
        }
      }

      if (!isSplit) {
        if (isServiceAdult == true && !isOwnerAdult) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('parent.adult_sub_not_for_child_err'.tr()),
                backgroundColor: Colors.redAccent,
              ),
            );
          }
          return;
        }

        if (isServiceAdult == false && isOwnerAdult) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('parent.child_sub_not_for_adult_err'.tr()),
                backgroundColor: Colors.redAccent,
              ),
            );
          }
          return;
        }

        // Validate child's age matches subscription age group
        if (isServiceAdult == false && !isOwnerAdult) {
          final children = ref.read(childrenControllerProvider).value ?? [];
          final child = children.where((c) => c.name.trim().toLowerCase() == owner.trim().toLowerCase()).firstOrNull;
          final childAge = child?.currentAge;
          if (childAge != null && !isServiceAgeCompatible(selectedService, childAge)) {
            if (childAge <= 5) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('parent.child_under6_individual_only_named'.tr(args: [owner, childAge.toString()])),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
              return;
            }
            final range = parseAgeRange(selectedService);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('parent.sub_age_group_mismatch_err'.tr(args: [(range?.$1 ?? 0).toString(), (range?.$2 ?? 0).toString(), owner, childAge.toString()])),
                  backgroundColor: Colors.redAccent,
                ),
              );
            }
            return;
          }
        }
      }

      // Check if this owner already has an active subscription in this family
      final familyDoc = await FirebaseFirestore.instance
          .collection('families')
          .where('parentIds', arrayContains: userId)
          .limit(1)
          .get();
      final List<String> relevantUserIds = familyDoc.docs.isNotEmpty
          ? List<String>.from(familyDoc.docs.first.data()['parentIds'] ?? [userId])
          : [userId];
      final targetUserId = (isPartner && otherParentId != null) ? otherParentId : userId;
      final queryUserIds = isServiceAdult == true
          ? (isPartner && otherParentId != null ? [otherParentId, userId] : [userId])
          : relevantUserIds;

      final existingSubSnap = await FirebaseFirestore.instance
          .collection('subscriptions')
          .where('userId', whereIn: queryUserIds)
          .where('ownerName', isEqualTo: owner)
          .where('isActive', isEqualTo: true)
          .get();

      final hasActive = existingSubSnap.docs.any((d) {
        final data = d.data();
        final remaining = data['remainingClasses'] as int? ?? 0;
        final expiry = (data['expiryDate'] as Timestamp?)?.toDate();
        final isNotExpired = expiry == null || expiry.isAfter(DateTime.now());
        return remaining > 0 && isNotExpired;
      });

      if (hasActive) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('parent.active_sub_already_exists_err'.tr(args: [owner])),
              backgroundColor: Colors.orangeAccent,
            ),
          );
        }
        return;
      }

      final classes = serviceDetails['classes'] as int;
      final validityDays = serviceDetails['validityDays'] as int;
      final effectiveBranch = ref.read(effectiveBranchProvider);
      
      final basePkg = SubscriptionPackageCatalog.getPackagesForBranch(effectiveBranch.id)
          .firstWhereOrNull((p) => p.name == selectedService);
      final pkg = (basePkg != null && customPrice != null && customPrice > 0)
          ? basePkg.copyWith(price: customPrice)
          : (basePkg ??
              SubscriptionPackage(
                id: 'pkg_${selectedService.hashCode}',
                name: selectedService,
                branchId: effectiveBranch.id,
                price: customPrice ?? (serviceDetails['priceNum'] as num?)?.toInt() ?? 0,
                currency: effectiveBranch.currencyCode,
                currencySymbol: effectiveBranch.currencySymbol,
                classes: classes,
                validityDays: validityDays,
              ));

      await ref.read(branchPaymentServiceProvider).processMockPayment(
        branchId: effectiveBranch.id,
        clientId: targetUserId,
        clientName: currentUser?.name ?? owner,
        childName: isOwnerAdult ? null : owner,
        package: pkg,
        latency: Duration.zero,
      );

      ref.invalidate(subscriptionControllerProvider);
      
      if (mounted) {
        final successMsg = isPartner
            ? 'parent.sub_purchased_for_partner_msg'.tr(args: [classes.toString(), owner])
            : 'parent.payment_success'.tr();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(LucideIcons.circleCheck, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(successMsg, style: const TextStyle(fontWeight: FontWeight.bold))),
              ],
            ),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('parent.payment_error'.tr(args: [e.toString()])),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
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
                color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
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

  void _showPaymentSheet(String userId, String effectiveOwner, bool isDark, AppThemeConfig themeConfig, {List<SubscriptionDiscount> discounts = const []}) {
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
        final effectiveBranch = ref.watch(effectiveBranchProvider);
        final currencySymbol = effectiveBranch.currencySymbol;

        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            int totalPrice = 0;
            int originalSelectedPrice = 0;
            SubscriptionDiscount? activeDiscount;
            if (selectedService != null) {
              final service = _services.firstWhere((s) => s['name'] == selectedService);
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

            final displayedServices = _services.where((s) {
              final isServiceAdult = s['isAdult'] as bool?;
              final isSplit = s['isSplit'] as bool? ?? false;
              final isIndividual = s['isIndividual'] as bool? ?? false;
              final ageGroup = s['ageGroup'] as String?;

              if (isOwnerAdult) {
                // Adult owner: strictly exclude child-only subscriptions
                if (isServiceAdult == false && !isSplit) return false;
                if (categoryFilter == 'adult') return isServiceAdult == true && !isSplit;
                if (categoryFilter == 'split') return isSplit;
                return true; // only adult & split
              } else {
                // Child owner: strictly exclude all adult subscriptions!
                if (isServiceAdult == true) return false;

                // 1. STRICT AGE RESTRICTION:
                if (childAge != null) {
                  if (childAge <= 5) {
                    // Children up to 5 years old: ONLY individual child subscriptions!
                    if (!isIndividual || isSplit) return false;
                  } else {
                    final targetGroup = childAge >= 9 ? '9-15' : '6-8';
                    // Never show group subscriptions from another age group
                    if (ageGroup != null && ageGroup != targetGroup) {
                      return false;
                    }
                  }
                }

                // 2. Tab filter:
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
                    color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.35) : const Color(0xFFBAE6FD),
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
                                      ? (isPartner ? '${'parent.for_owner'.tr(args: [effectiveOwner])} (${'parent.spouse_role'.tr()})' : '${'parent.for_owner'.tr(args: [effectiveOwner])} (${'parent.adult_role'.tr()})')
                                      : '${'parent.for_owner'.tr(args: [effectiveOwner])}${childAge != null ? " ($childAge ${'parent.years_short'.tr()} • ${childAge <= 5 ? 'parent.only_individual_under6'.tr() : (childAge >= 9 ? 'parent.older_group_9_15'.tr() : 'parent.younger_group_6_8'.tr())})" : " (${'parent.child_badge'.tr()})"}',
                                  style: TextStyle(
                                    color: isPartner
                                        ? const Color(0xFFA78BFA)
                                        : (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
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

                      // Audience Tabs (Strictly filtered by owner role & age recommendation)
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
                                      final s = _services.firstWhere((e) => e['name'] == selectedService);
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
                                    final s = _services.firstWhere((e) => e['name'] == selectedService);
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
                                      final s = _services.firstWhere((e) => e['name'] == selectedService);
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
                                  final s = _services.firstWhere((e) => e['name'] == selectedService);
                                  if (s['isAdult'] != true) selectedService = null;
                                }
                              });
                            }),
                            const SizedBox(width: 6),
                            _buildModalCategoryTab('split', 'parent.tab_split'.tr(), LucideIcons.heartHandshake, categoryFilter == 'split', isDark, () {
                              setModalState(() {
                                categoryFilter = 'split';
                                if (selectedService != null) {
                                  final s = _services.firstWhere((e) => e['name'] == selectedService);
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
                                        ? (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
                                        : (isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.22) : const Color(0xFFBAE6FD)),
                                    width: isSelected ? 1.6 : 1.0,
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: isSelected
                                      ? [
                                          BoxShadow(
                                            color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.30 : 0.18),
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
                                                      color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.5) : const Color(0xFF38BDF8),
                                                      width: 1,
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        LucideIcons.users,
                                                        size: 11,
                                                        color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        'parent.age_group_years'.tr(args: [ageGroup]),
                                                        style: TextStyle(
                                                          color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0369A1),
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
                                                    '$itemBasePrice $currencySymbol',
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
                                                          : '-$savedAmount $currencySymbol',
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
                                                            const Color(0xFF00E5FF).withValues(alpha: 0.22),
                                                            const Color(0xFF10B981).withValues(alpha: 0.22),
                                                          ]
                                                        : [
                                                            const Color(0xFFE0F2FE),
                                                            const Color(0xFFD1FAE5),
                                                          ],
                                                  ),
                                                  borderRadius: BorderRadius.circular(10),
                                                  border: Border.all(
                                                    color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.50) : const Color(0xFF0284C7),
                                                    width: 1.2,
                                                  ),
                                                ),
                                                child: Text(
                                                  '$discountedPrice $currencySymbol',
                                                  style: TextStyle(
                                                    color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0369A1),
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
                                            service['price'],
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
                          gradient: totalPrice > 0 && selectedService != null
                              ? LinearGradient(
                                  colors: isDark
                                      ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                                      : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                )
                              : null,
                          borderRadius: BorderRadius.circular(18),
                          border: totalPrice > 0 && selectedService != null
                              ? Border.all(
                                  color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.65) : Colors.white.withValues(alpha: 0.35),
                                  width: 1.4,
                                )
                              : null,
                          boxShadow: totalPrice > 0 && selectedService != null
                              ? [
                                  BoxShadow(
                                    color: isDark
                                        ? const Color(0xFF00E5FF).withValues(alpha: 0.30)
                                        : const Color(0xFF0284C7).withValues(alpha: 0.22),
                                    blurRadius: 16,
                                    offset: const Offset(0, 4),
                                  ),
                                ]
                              : [],
                        ),
                        child: ElevatedButton(
                          onPressed: totalPrice > 0 && selectedService != null
                              ? () async {
                                  HapticFeedback.lightImpact();
                                  final branch = ref.read(effectiveBranchProvider);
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
                                      currencySymbol: branch.currencySymbol,
                                      isDark: isDark,
                                      themeConfig: themeConfig,
                                    );
                                    if (confirm != true) return;
                                  }
                                  if (!context.mounted) return;
                                  Navigator.pop(context);

                                  final package = SubscriptionPackageCatalog.getPackagesForBranch(branch.id)
                                      .firstWhereOrNull((p) => p.name == selectedService);
                                  final payablePackage = (package != null && totalPrice > 0 && totalPrice != package.price)
                                      ? package.copyWith(price: totalPrice)
                                      : package;
                                  if (payablePackage != null && context.mounted) {
                                    await BranchPaymentModal.show(
                                      context: context,
                                      package: payablePackage,
                                      clientId: targetUserId,
                                      clientName: currentUser?.name ?? effectiveOwner,
                                      childName: isOwnerAdult ? null : effectiveOwner,
                                      onPaymentSuccess: () {
                                        ref.invalidate(subscriptionControllerProvider);
                                      },
                                    );
                                  } else {
                                    _payForSubscription(targetUserId, effectiveOwner, selectedService!, customPrice: totalPrice);
                                  }
                                }
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: totalPrice > 0 ? Colors.transparent : Colors.white.withValues(alpha: 0.08),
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
                                totalPrice > 0
                                    ? '${'parent.pay'.tr()} $totalPrice $currencySymbol'
                                    : 'parent.choose_subscription_btn'.tr(),
                                style: TextStyle(
                                  color: totalPrice > 0 ? Colors.white : (isDark ? Colors.white38 : themeConfig.textMuted),
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.bold,
                                  height: 1.2,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              if (activeDiscount != null && totalPrice > 0) ...[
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
  }

  Widget _buildPersonalDiscountPromoBanner({
    required List<SubscriptionDiscount> discounts,
    required String ownerName,
    required bool isDark,
    required AppThemeConfig themeConfig,
    required VoidCallback onTap,
  }) {
    if (discounts.isEmpty) return const SizedBox.shrink();

    final primaryDiscount = discounts.first;
    final branch = ref.watch(effectiveBranchProvider);
    final currencySymbol = branch.currencySymbol;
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
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16, tileMode: TileMode.decal),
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
      ),
    ).animate().fadeIn(duration: 350.ms).slideY(begin: -0.05);
  }

  Widget _buildModalCategoryTab(String tabKey, String label, IconData icon, bool isSelected, bool isDark, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(
                    colors: isDark
                        ? const [Color(0xFF00E5FF), Color(0xFF0284C7)]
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
                  : (isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.20) : const Color(0xFFCBD5E1)),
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

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider);
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;

    final childrenAsync = ref.watch(childrenControllerProvider);
    final children = childrenAsync.value ?? [];

    final presetOwner = ref.watch(selectedSubscriptionOwnerProvider);
    if (presetOwner != null && presetOwner.isNotEmpty && _selectedOwner != presetOwner) {
      _selectedOwner = presetOwner;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(selectedSubscriptionOwnerProvider.notifier).setSelectedOwner(null);
        }
      });
    }

    final familyAsync = ref.watch(familyStreamProvider);
    final family = familyAsync.value;
    final familyUserIds = (family != null && family.parentIds.isNotEmpty)
        ? family.parentIds
        : (user != null ? [user.id] : <String>[]);

    final otherParentId = family?.getOtherParentId(user?.id ?? '');
    final otherParentName = family?.getOtherParentName(user?.id ?? '');

    final subscriptions = ref.watch(subscriptionControllerProvider);
    final allSubs = user != null
        ? subscriptions.where((s) {
            final isFamilyUser = familyUserIds.contains(s.userId);
            final isOwnOrPartnerName = s.ownerName != null && (
              s.ownerName!.trim().toLowerCase() == user.name.trim().toLowerCase() ||
              (otherParentName != null && s.ownerName!.trim().toLowerCase() == otherParentName.trim().toLowerCase())
            );
            return isFamilyUser || isOwnOrPartnerName;
          }).toList()
        : <Subscription>[];
    
    final fbUser = FirebaseAuth.instance.currentUser;
    final parentName = (user?.name != null && user!.name.trim().isNotEmpty && user.name != 'New User')
        ? user.name.trim()
        : (fbUser?.displayName?.trim().isNotEmpty == true
            ? fbUser!.displayName!.trim()
            : 'parent.my_subscription'.tr());

    final filterOwners = [
      {'id': parentName, 'name': parentName, 'isParent': true, 'isCurrentUser': true},
      if (otherParentName != null && otherParentName.isNotEmpty)
        {'id': otherParentName, 'name': otherParentName, 'isParent': true, 'isPartner': true, 'targetUserId': otherParentId},
      ...children.map((c) => {'id': c.name, 'name': c.currentAge != null ? '${c.name} (${c.currentAge} ${'parent.years_short'.tr()})' : c.name, 'isParent': false}),
    ];

    String effectiveOwner = _selectedOwner;
    if (effectiveOwner.isEmpty || !filterOwners.any((o) => o['id'] == effectiveOwner)) {
      if (filterOwners.isNotEmpty) {
        effectiveOwner = filterOwners.first['id'] as String;
      }
    }
    _selectedOwner = effectiveOwner;

    final activeForMember = allSubs.where((s) {
      final owner = (s.ownerName == null || s.ownerName!.isEmpty) ? (user?.name ?? '') : s.ownerName!;
      final matchesDirect = owner.trim().toLowerCase() == effectiveOwner.trim().toLowerCase();
      final isSplitLegacyForParent = s.isSplitSubscription && s.ownerName == 'Всі (Спліт)' && (effectiveOwner == parentName);
      return (matchesDirect || isSplitLegacyForParent) && (s.isActive || s.pendingApproval) && s.remainingClasses > 0;
    }).toList()
      ..sort((a, b) {
        if (a.isActive && !b.isActive) return -1;
        if (!a.isActive && b.isActive) return 1;
        return 0;
      });

    final currentSub = activeForMember.isNotEmpty ? activeForMember.first : null;
    final bool hasActiveSubscription = currentSub != null;
    final bool isPendingSub = currentSub != null && currentSub.pendingApproval && !currentSub.isActive;
    final safeRemaining = currentSub != null
        ? (currentSub.totalClasses > 0
            ? currentSub.remainingClasses.clamp(0, currentSub.totalClasses)
            : currentSub.remainingClasses)
        : 0;

    final userDiscountsAsync = ref.watch(userDiscountsStreamProvider);
    final userDiscounts = userDiscountsAsync.value ?? <SubscriptionDiscount>[];

    final matchingDiscountsForOwner = userDiscounts.where((d) {
      if (d.targetMember == 'all') return true;
      return d.targetMember.trim().toLowerCase() == effectiveOwner.trim().toLowerCase();
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        centerTitle: true,
        title: Text('parent.my_subscription'.tr()),
        titleTextStyle: TextStyle(
          color: themeConfig.textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.bold,
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 14),
            child: ThemeHeaderButton(size: 38),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            
            // Filters (Visible only when multiple family members exist)
            if (filterOwners.length > 1) ...[
              Center(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: filterOwners.map((owner) {
                      final isSelected = effectiveOwner == owner['id'];
                      return Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _selectedOwner = owner['id'] as String;
                              });
                            },
                            borderRadius: BorderRadius.circular(20),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                gradient: isSelected
                                    ? LinearGradient(
                                        colors: isDark
                                            ? [
                                                const Color(0xFF00E5FF).withValues(alpha: 0.32),
                                                const Color(0xFF0284C7).withValues(alpha: 0.20),
                                              ]
                                            : const [
                                                Color(0xFF0EA5E9),
                                                Color(0xFF0284C7),
                                              ],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      )
                                    : (isDark
                                        ? null
                                        : const LinearGradient(
                                            colors: [Color(0xFFFAFDFF), Color(0xFFE6F4FE)],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          )),
                                color: isSelected
                                    ? null
                                    : (isDark
                                        ? Colors.white.withValues(alpha: 0.08)
                                        : null),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected
                                      ? (isDark ? const Color(0xFF00E5FF) : Colors.white.withValues(alpha: 0.70))
                                      : (isDark
                                          ? Colors.white.withValues(alpha: 0.15)
                                          : Colors.white),
                                  width: isSelected ? 1.3 : (isDark ? 1.0 : 1.3),
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.30 : 0.26),
                                          blurRadius: 12,
                                          offset: const Offset(0, 3),
                                        ),
                                      ]
                                    : (isDark
                                        ? null
                                        : [
                                            BoxShadow(
                                              color: const Color(0xFF0284C7).withValues(alpha: 0.10),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            ),
                                          ]),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    owner['isPartner'] == true
                                        ? LucideIcons.heartHandshake
                                        : (owner['isParent'] == true ? LucideIcons.user : LucideIcons.baby),
                                    size: 15,
                                    color: isSelected
                                        ? (isDark ? const Color(0xFF00E5FF) : Colors.white)
                                        : (isDark ? Colors.white70 : const Color(0xFF0284C7)),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    owner['name'] as String,
                                    style: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : (isDark ? Colors.white70 : themeConfig.textPrimary),
                                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            
            if (matchingDiscountsForOwner.isNotEmpty) ...[
              _buildPersonalDiscountPromoBanner(
                discounts: matchingDiscountsForOwner,
                ownerName: effectiveOwner,
                isDark: isDark,
                themeConfig: themeConfig,
                onTap: () {
                  if (user != null) {
                    _showPaymentSheet(user.id, effectiveOwner, isDark, themeConfig, discounts: userDiscounts);
                  }
                },
              ),
              const SizedBox(height: 14),
            ],

            // 3D Subscription Card or Empty State (True Liquid Glassmorphism)
            if (currentSub == null)
              Container(
                width: double.infinity,
                height: 230,
                margin: const EdgeInsets.symmetric(horizontal: 4.0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? const [
                            Color(0xFF0B2238),
                            Color(0xFF07192C),
                            Color(0xFF04101D),
                          ]
                        : const [
                            Color(0xFFFAFDFF),
                            Color(0xFFEEF7FF),
                            Color(0xFFE2F0FE),
                          ],
                  ),
                  border: Border.all(
                    color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.35) : Colors.white,
                    width: isDark ? 1.1 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? const Color(0xFF00E5FF).withValues(alpha: 0.10)
                          : const Color(0xFF0284C7).withValues(alpha: 0.15),
                      blurRadius: 24,
                      offset: const Offset(0, 7),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.40 : 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // 3D Concentric Glowing Orb badge
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          center: const Alignment(-0.25, -0.3),
                          radius: 0.9,
                          colors: isDark
                              ? [
                                  const Color(0xFF00E5FF).withValues(alpha: 0.35),
                                  const Color(0xFF0284C7).withValues(alpha: 0.25),
                                  const Color(0xFF003B73).withValues(alpha: 0.45),
                                ]
                              : const [
                                  Color(0xFF38BDF8),
                                  Color(0xFF0EA5E9),
                                  Color(0xFF0284C7),
                                ],
                        ),
                        border: Border.all(
                          color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.60) : Colors.white,
                          width: 1.6,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.35 : 0.28),
                            blurRadius: 18,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: Center(
                        child: Icon(
                          LucideIcons.creditCard,
                          color: isDark ? const Color(0xFF00E5FF) : Colors.white,
                          size: 26,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'parent.no_active_sub'.tr(),
                      style: TextStyle(
                        color: isDark ? Colors.white : themeConfig.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      effectiveOwner.isNotEmpty && effectiveOwner != 'Мій абонемент' && effectiveOwner != 'parent.my_subscription'.tr()
                          ? 'parent.sub_not_issued_for'.tr(args: [effectiveOwner])
                          : 'parent.sub_not_issued'.tr(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark ? const Color(0xFFE2E8F0) : themeConfig.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              )
            else
              SizedBox(
                height: 230,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 4.0),
                  child: SubscriptionFlipCard(
                    key: ValueKey(currentSub.id),
                    currentSub: currentSub,
                  ),
                ),
              ),
            
            const SizedBox(height: 12),

            // Info Details (Oceanic Sapphire Liquid Glass Panel)
            if (currentSub != null)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 4.0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? const [
                            Color(0xFF0B2238),
                            Color(0xFF07192C),
                            Color(0xFF04101D),
                          ]
                        : const [
                            Color(0xFFFAFDFF),
                            Color(0xFFEEF7FF),
                            Color(0xFFE2F0FE),
                          ],
                  ),
                  border: Border.all(
                    color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.35) : Colors.white,
                    width: isDark ? 1.1 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? const Color(0xFF00E5FF).withValues(alpha: 0.10)
                          : const Color(0xFF0284C7).withValues(alpha: 0.15),
                      blurRadius: 24,
                      offset: const Offset(0, 7),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.40 : 0.05),
                      blurRadius: 14,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  children: [
                    // Row 1: Власник
                    _buildDetailRow(
                      icon: LucideIcons.user,
                      label: 'parent.owner'.tr(),
                      valueWidget: Text(
                        currentSub.ownerName ?? 'parent.client_fallback'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.white : themeConfig.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                      isDark: isDark,
                      themeConfig: themeConfig,
                      iconColor: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                    ),

                    _buildRowDivider(isDark),

                    // Row 2: Залишилось занять
                    _buildDetailRow(
                      icon: LucideIcons.waves,
                      label: 'parent.remaining_classes'.tr(),
                      valueWidget: RichText(
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: '$safeRemaining',
                              style: TextStyle(
                                color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            TextSpan(
                              text: ' ${'parent.of_total'.tr(args: ['${currentSub.totalClasses > 0 ? currentSub.totalClasses : safeRemaining}'])}',
                              style: TextStyle(
                                color: isDark ? const Color(0xFFE2E8F0) : themeConfig.textPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      isDark: isDark,
                      themeConfig: themeConfig,
                      iconColor: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                    ),

                    _buildRowDivider(isDark),

                    // Row 3: Діє до
                    _buildDetailRow(
                      icon: LucideIcons.calendar,
                      label: 'parent.valid_until'.tr(),
                      valueWidget: Text(
                        currentSub.expiryDate != null
                            ? DateFormat('dd.MM.yyyy').format(currentSub.expiryDate!)
                            : 'parent.unlimited'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.white : themeConfig.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                      isDark: isDark,
                      themeConfig: themeConfig,
                      iconColor: isDark ? const Color(0xFF818CF8) : const Color(0xFF0284C7),
                    ),

                    _buildRowDivider(isDark),

                    // Row 4: Статус
                    _buildDetailRow(
                      icon: isPendingSub ? LucideIcons.clock : LucideIcons.shieldCheck,
                      label: 'parent.status'.tr(),
                      valueWidget: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                        decoration: BoxDecoration(
                          color: (isPendingSub ? const Color(0xFFF59E0B) : const Color(0xFF10B981))
                              .withValues(alpha: isDark ? 0.16 : 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isPendingSub
                                ? const Color(0xFFF59E0B).withValues(alpha: 0.45)
                                : (isDark
                                    ? const Color(0xFF10B981).withValues(alpha: 0.45)
                                    : const Color(0xFF059669).withValues(alpha: 0.40)),
                            width: 0.9,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (isPendingSub ? const Color(0xFFF59E0B) : const Color(0xFF10B981))
                                  .withValues(alpha: isDark ? 0.20 : 0.08),
                              blurRadius: 8,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Transform.translate(
                              offset: isDark ? const Offset(0, 1.0) : Offset.zero,
                              child: Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: isPendingSub
                                      ? const Color(0xFFF59E0B)
                                      : (isDark ? const Color(0xFF10B981) : const Color(0xFF059669)),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                            const SizedBox(width: 5.5),
                            Flexible(
                              child: Text(
                                isPendingSub ? 'parent.pending_approval_status'.tr() : 'parent.active'.tr(),
                                style: TextStyle(
                                  color: isPendingSub
                                      ? (isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706))
                                      : (isDark ? const Color(0xFF34D399) : const Color(0xFF047857)),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                  letterSpacing: 0.3,
                                  height: 1.15,
                                  leadingDistribution: TextLeadingDistribution.even,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      isDark: isDark,
                      themeConfig: themeConfig,
                      iconColor: isPendingSub
                          ? const Color(0xFFF59E0B)
                          : (isDark ? const Color(0xFF34D399) : const Color(0xFF059669)),
                    ),

                    if (family != null && family.isPaired && currentSub.userId != user?.id && !currentSub.isAdultSubscription) ...[
                      _buildRowDivider(isDark),
                      _buildDetailRow(
                        icon: LucideIcons.heartHandshake,
                        label: 'parent.shared_access'.tr(),
                        valueWidget: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.users, size: 14, color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)),
                            const SizedBox(width: 5),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'parent.shared_from'.tr(args: [family.getOtherParentName(user?.id ?? "") ?? 'parent.partner'.tr()]),
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        isDark: isDark,
                        themeConfig: themeConfig,
                        iconColor: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                      ),
                    ],
                  ],
                ),
              ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.08),

            const SizedBox(height: 12),

            // Action Button or Active Subscription Status Card
            if (hasActiveSubscription)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 4.0),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isPendingSub
                        ? (isDark
                            ? const [Color(0xFF3B2406), Color(0xFF231403)]
                            : const [Color(0xFFFFFBEB), Color(0xFFFEF3C7), Color(0xFFFDE68A)])
                        : (isDark
                            ? const [
                                Color(0xFF042F24),
                                Color(0xFF021C15),
                              ]
                            : const [
                                Color(0xFFF0FDF4),
                                Color(0xFFD1FAE5),
                                Color(0xFFA7F3D0),
                              ]),
                  ),
                  border: Border.all(
                    color: isDark
                        ? (isPendingSub ? const Color(0xFFF59E0B) : const Color(0xFF10B981)).withValues(alpha: 0.50)
                        : Colors.white,
                    width: isDark ? 1.1 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (isPendingSub ? const Color(0xFFF59E0B) : const Color(0xFF059669))
                          .withValues(alpha: isDark ? 0.16 : 0.14),
                      blurRadius: 20,
                      offset: const Offset(0, 6),
                    ),
                    if (isDark)
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      )
                    else
                      BoxShadow(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7.5),
                      decoration: BoxDecoration(
                        gradient: isDark
                            ? null
                            : LinearGradient(
                                colors: isPendingSub
                                    ? const [Color(0xFFF59E0B), Color(0xFFD97706)]
                                    : const [Color(0xFF10B981), Color(0xFF059669)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                        color: isDark
                            ? (isPendingSub ? const Color(0xFFF59E0B) : const Color(0xFF10B981)).withValues(alpha: 0.22)
                            : null,
                        border: Border.all(
                          color: isDark
                              ? (isPendingSub ? const Color(0xFFF59E0B) : const Color(0xFF10B981)).withValues(alpha: 0.50)
                              : Colors.white.withValues(alpha: 0.65),
                          width: 1.1,
                        ),
                        boxShadow: isDark
                            ? null
                            : [
                                BoxShadow(
                                  color: (isPendingSub ? const Color(0xFFF59E0B) : const Color(0xFF059669)).withValues(alpha: 0.28),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isPendingSub
                            ? LucideIcons.clock
                            : (isDark ? LucideIcons.checkCircle2 : LucideIcons.check),
                        color: isDark
                            ? (isPendingSub ? const Color(0xFFF59E0B) : const Color(0xFF10B981))
                            : Colors.white,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isPendingSub
                                ? 'parent.payment_under_review_title'.tr()
                                : 'parent.subscription_active_title'.tr(),
                            style: TextStyle(
                              color: isDark
                                  ? Colors.white
                                  : (isPendingSub ? const Color(0xFF92400E) : const Color(0xFF064E3B)),
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isPendingSub
                                ? 'parent.payment_under_review_desc'.tr(args: [
                                    effectiveOwner,
                                    _pluralizeClasses(safeRemaining, context.locale.languageCode),
                                  ])
                                : 'parent.sub_active_desc'.tr(args: [
                                    effectiveOwner,
                                    _pluralizeClasses(safeRemaining, context.locale.languageCode),
                                  ]),
                            style: TextStyle(
                              color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ).animate().fadeIn(delay: 450.ms).slideY(begin: 0.08)
            else
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 4.0),
                width: double.infinity,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                        : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                  ),
                  border: Border.all(
                    color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.65) : Colors.white.withValues(alpha: 0.35),
                    width: 1.4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? const Color(0xFF00E5FF).withValues(alpha: 0.32)
                          : const Color(0xFF0284C7).withValues(alpha: 0.22),
                      blurRadius: 20,
                      offset: const Offset(0, 4),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.10),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ElevatedButton.icon(
                  onPressed: _isLoading || (user == null && FirebaseAuth.instance.currentUser == null)
                      ? null
                      : () {
                          HapticFeedback.lightImpact();
                          _showPaymentSheet(
                            user?.id ?? FirebaseAuth.instance.currentUser!.uid,
                            effectiveOwner,
                            isDark,
                            themeConfig,
                            discounts: userDiscounts,
                          );
                        },
                  icon: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(LucideIcons.creditCard, color: Colors.white, size: 21),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _isLoading
                          ? 'parent.processing'.tr()
                          : (effectiveOwner.isEmpty || effectiveOwner == user?.name || effectiveOwner == parentName || effectiveOwner == 'Мій абонемент' || effectiveOwner == 'parent.my_subscription'.tr()
                              ? 'parent.pay_subscription'.tr()
                              : 'parent.purchase_for_owner_btn'.tr(args: [effectiveOwner])),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                ),
              ),
            
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required Widget valueWidget,
    required bool isDark,
    required AppThemeConfig themeConfig,
    Color? iconColor,
    Color? iconBgColor,
  }) {
    final effectiveIconColor = iconColor ?? (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7));
    final bool isEmerald = effectiveIconColor == const Color(0xFF059669) || effectiveIconColor == const Color(0xFF34D399);
    final bool isAmber = effectiveIconColor == const Color(0xFFF59E0B);
    final List<Color> lightGradientColors = isEmerald
        ? const [Color(0xFF10B981), Color(0xFF059669)]
        : (isAmber
            ? const [Color(0xFFF59E0B), Color(0xFFD97706)]
            : const [Color(0xFF38BDF8), Color(0xFF0284C7)]);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: isDark
                    ? null
                    : LinearGradient(
                        colors: lightGradientColors,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                color: isDark ? (iconBgColor ?? effectiveIconColor.withValues(alpha: 0.12)) : null,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? effectiveIconColor.withValues(alpha: 0.25)
                      : Colors.white.withValues(alpha: 0.55),
                  width: 0.9,
                ),
                boxShadow: isDark
                    ? null
                    : [
                        BoxShadow(
                          color: lightGradientColors.last.withValues(alpha: 0.25),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: Icon(
                icon,
                size: 14,
                color: isDark ? effectiveIconColor : Colors.white,
              ),
            ),
            const SizedBox(width: 9),
            Text(
              label,
              style: TextStyle(
                color: isDark ? const Color(0xFFE2E8F0) : themeConfig.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Align(
            alignment: Alignment.centerRight,
            child: valueWidget,
          ),
        ),
      ],
    );
  }

  Widget _buildRowDivider(bool isDark) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  Colors.transparent,
                  const Color(0xFF00E5FF).withValues(alpha: 0.16),
                  Colors.transparent,
                ]
              : [
                  Colors.transparent,
                  const Color(0xFF7DD3FC).withValues(alpha: 0.65),
                  Colors.transparent,
                ],
        ),
      ),
    );
  }
}