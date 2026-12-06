import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_freeze_controller.dart';
import 'package:swimming_school_app/shared/utils/app_snack_bar.dart';
import 'package:swimming_school_app/shared/widgets/subscription_flip_card.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_discount.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:swimming_school_app/features/parent/presentation/widgets/parent_package_catalog_sheet.dart';
import 'package:swimming_school_app/features/subscription/presentation/widgets/subscription_freeze_sheet.dart';
import 'package:swimming_school_app/features/subscription/presentation/widgets/wallet_pass_sheet.dart';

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
  String _selectedOwner = '';

  void _showPaymentSheet(String userId, String effectiveOwner, bool isDark, AppThemeConfig themeConfig, {List<SubscriptionDiscount> discounts = const []}) {
    showParentSubscriptionCatalogSheet(
      context: context,
      ref: ref,
      userId: userId,
      effectiveOwner: effectiveOwner,
      isDark: isDark,
      themeConfig: themeConfig,
      discounts: discounts,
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
    final bool isFrozenSub = currentSub != null && currentSub.isCurrentlyFrozen();
    final freezeRequests =
        ref.watch(clientFreezeRequestsProvider).value ??
        const <SubscriptionFreezeRequest>[];
    final pendingFreezeReq = currentSub == null
        ? null
        : freezeRequests.firstWhereOrNull(
            (r) => r.subscriptionId == currentSub.id && r.status == 'pending',
          );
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
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'parent.my_subscription'.tr(),
            style: TextStyle(
              color: themeConfig.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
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
                                                const Color(0xFF38BDF8).withValues(alpha: 0.32),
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
                                      ? (isDark ? const Color(0xFF38BDF8) : Colors.white.withValues(alpha: 0.70))
                                      : (isDark
                                          ? Colors.white.withValues(alpha: 0.15)
                                          : Colors.white),
                                  width: isSelected ? 1.3 : (isDark ? 1.0 : 1.3),
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.30 : 0.26),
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
                                        ? (isDark ? const Color(0xFF38BDF8) : Colors.white)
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
              ParentPersonalDiscountPromoBanner(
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
                    color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.35) : Colors.white,
                    width: isDark ? 1.1 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.10)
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
                                  const Color(0xFF38BDF8).withValues(alpha: 0.35),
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
                          color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.60) : Colors.white,
                          width: 1.6,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.35 : 0.28),
                            blurRadius: 18,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: Center(
                        child: Icon(
                          LucideIcons.creditCard,
                          color: isDark ? const Color(0xFF38BDF8) : Colors.white,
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
                    color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.35) : Colors.white,
                    width: isDark ? 1.1 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.10)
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
                                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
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
                      iconColor: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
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
                      icon: isFrozenSub
                          ? LucideIcons.snowflake
                          : (isPendingSub ? LucideIcons.clock : LucideIcons.shieldCheck),
                      label: 'parent.status'.tr(),
                      valueWidget: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                        decoration: BoxDecoration(
                          color: (isFrozenSub
                                  ? const Color(0xFF38BDF8)
                                  : (isPendingSub ? const Color(0xFFF59E0B) : const Color(0xFF10B981)))
                              .withValues(alpha: isDark ? 0.16 : 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isFrozenSub
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
                                : (isPendingSub
                                    ? const Color(0xFFF59E0B).withValues(alpha: 0.45)
                                    : (isDark
                                        ? const Color(0xFF10B981).withValues(alpha: 0.45)
                                        : const Color(0xFF059669).withValues(alpha: 0.40))),
                            width: 0.9,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (isFrozenSub
                                      ? const Color(0xFF38BDF8)
                                      : (isPendingSub ? const Color(0xFFF59E0B) : const Color(0xFF10B981)))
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
                                  color: isFrozenSub
                                      ? const Color(0xFF38BDF8)
                                      : (isPendingSub
                                          ? const Color(0xFFF59E0B)
                                          : (isDark ? const Color(0xFF10B981) : const Color(0xFF059669))),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                            const SizedBox(width: 5.5),
                            Flexible(
                              child: Text(
                                isFrozenSub
                                    ? 'freeze.card_frozen_badge'.tr()
                                    : (isPendingSub ? 'parent.pending_approval_status'.tr() : 'parent.active'.tr()),
                                style: TextStyle(
                                  color: isFrozenSub
                                      ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                      : (isPendingSub
                                          ? (isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706))
                                          : (isDark ? const Color(0xFF34D399) : const Color(0xFF047857))),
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
                      iconColor: isFrozenSub
                          ? const Color(0xFF38BDF8)
                          : (isPendingSub
                              ? const Color(0xFFF59E0B)
                              : (isDark ? const Color(0xFF34D399) : const Color(0xFF059669))),
                    ),

                    if (family != null && family.isPaired && currentSub.userId != user?.id && !currentSub.isAdultSubscription) ...[
                      _buildRowDivider(isDark),
                      _buildDetailRow(
                        icon: LucideIcons.heartHandshake,
                        label: 'parent.shared_access'.tr(),
                        valueWidget: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.users, size: 14, color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                            const SizedBox(width: 5),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'parent.shared_from'.tr(args: [family.getOtherParentName(user?.id ?? "") ?? 'parent.partner'.tr()]),
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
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
                        iconColor: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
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
                    color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.65) : Colors.white.withValues(alpha: 0.35),
                    width: 1.4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.32)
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
                  onPressed: (user == null && FirebaseAuth.instance.currentUser == null)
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
                  icon: const Icon(LucideIcons.creditCard, color: Colors.white, size: 21),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      (effectiveOwner.isEmpty || effectiveOwner == user?.name || effectiveOwner == parentName || effectiveOwner == 'Мій абонемент' || effectiveOwner == 'parent.my_subscription'.tr()
                          ? 'parent.pay_subscription'.tr()
                          : 'parent.purchase_for_owner_btn'.tr(args: [effectiveOwner])),
                      maxLines: 1,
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
            
            const SizedBox(height: 12),

            if (hasActiveSubscription && !isPendingSub) ...[
              if (isFrozenSub && currentSub.frozenUntil != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(
                        0xFF38BDF8,
                      ).withValues(alpha: isDark ? 0.14 : 0.12),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: const Color(
                          0xFF38BDF8,
                        ).withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.snowflake,
                          size: 18,
                          color: isDark
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF0284C7),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'freeze.status_frozen_badge'.tr(
                              namedArgs: {
                                'date': DateFormat(
                                  'dd.MM.yyyy',
                                ).format(currentSub.frozenUntil!),
                              },
                            ),
                            style: TextStyle(
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0C4A6E),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (pendingFreezeReq != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(
                        0xFFF59E0B,
                      ).withValues(alpha: isDark ? 0.14 : 0.12),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: const Color(
                          0xFFF59E0B,
                        ).withValues(alpha: 0.42),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.clock,
                          size: 17,
                          color: isDark
                              ? const Color(0xFFFBBF24)
                              : const Color(0xFFD97706),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'freeze.status_pending_badge'.tr(
                              namedArgs: {
                                'days': '${pendingFreezeReq.requestedDays}',
                              },
                            ),
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            HapticFeedback.lightImpact();
                            await SubscriptionFreezeService.cancelFreezeRequest(
                              pendingFreezeReq.id,
                            );
                            if (!context.mounted) return;
                            AppSnackBar.showInfo(
                              context,
                              'freeze.cancelled_toast'.tr(),
                            );
                          },
                          child: Text(
                            'freeze.cancel_request_btn'.tr(),
                            style: const TextStyle(
                              color: Color(0xFFF43F5E),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (!isFrozenSub &&
                  (safeRemaining > 0 || pendingFreezeReq == null))
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Row(
                    children: [
                      if (safeRemaining > 0)
                        Expanded(
                          child: Material(
                            color: Colors.transparent,
                            child: OutlinedButton.icon(
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                WalletPassSheet.show(
                                  context,
                                  sub: currentSub,
                                  qrData:
                                      'SWIM_SUB:${currentSub.id}:${currentSub.userId}',
                                );
                              },
                              icon: Icon(
                                LucideIcons.wallet,
                                size: 16,
                                color: isDark
                                    ? const Color(0xFF38BDF8)
                                    : const Color(0xFF0284C7),
                              ),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'wallet.quick_pass_btn'.tr(),
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: themeConfig.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                                side: BorderSide(
                                  color: (isDark
                                          ? const Color(0xFF38BDF8)
                                          : const Color(0xFF0284C7))
                                      .withValues(alpha: 0.45),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (safeRemaining > 0 && pendingFreezeReq == null)
                        const SizedBox(width: 10),
                      if (pendingFreezeReq == null)
                        Expanded(
                          child: Material(
                            color: Colors.transparent,
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                HapticFeedback.lightImpact();
                                final ok = await SubscriptionFreezeSheet.show(
                                  context,
                                  sub: currentSub,
                                  userId: user?.id ?? currentSub.userId,
                                );
                                if (ok == true && context.mounted) {
                                  AppSnackBar.showSuccess(
                                    context,
                                    'freeze.submitted_toast'.tr(),
                                  );
                                }
                              },
                              icon: Icon(
                                LucideIcons.snowflake,
                                size: 16,
                                color: isDark
                                    ? const Color(0xFF38BDF8)
                                    : const Color(0xFF0284C7),
                              ),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'freeze.freeze_btn'.tr(),
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: themeConfig.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                                side: BorderSide(
                                  color: (isDark
                                          ? const Color(0xFF38BDF8)
                                          : const Color(0xFF0284C7))
                                      .withValues(alpha: 0.45),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],

            const SizedBox(height: 112),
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
    final effectiveIconColor = iconColor ?? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7));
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
                  const Color(0xFF38BDF8).withValues(alpha: 0.16),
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
