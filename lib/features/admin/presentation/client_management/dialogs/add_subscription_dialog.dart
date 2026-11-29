import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_discount.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';

void showAddSubscriptionDialog({
  required BuildContext context,
  required WidgetRef ref,
  required String clientId,
  required String initialName,
  required List<Map<String, dynamic>> services,
  required List<String> availableOwners,
  String? preselectedOwner,
  List<Map<String, dynamic>>? familyMembers,
  List<String> parentIds = const [],
}) {
  final isDark = ref.read(appThemeControllerProvider).isDark;
  final effectiveParentIds = parentIds.isNotEmpty
      ? parentIds.toSet().toList()
      : <String>[clientId];
  String selectedOwner = (preselectedOwner != null && availableOwners.contains(preselectedOwner))
      ? preselectedOwner
      : (availableOwners.isNotEmpty ? availableOwners.first : initialName);

  Map<String, dynamic>? findMember(String name) {
    final norm = name.trim().toLowerCase();
    return familyMembers
        ?.where((m) => (m['name']?.toString().trim().toLowerCase() ?? '') == norm)
        .firstOrNull;
  }

  int? getOwnerAge(String name) {
    final m = findMember(name);
    return (m?['age'] as num?)?.toInt();
  }

  bool isOwnerAdult(String name) {
    final m = findMember(name);
    if (m != null) return m['isParent'] == true;
    return name.trim().toLowerCase() == initialName.trim().toLowerCase();
  }

  List<Map<String, dynamic>> getFilteredServices(String owner) {
    final isAdult = isOwnerAdult(owner);
    final childAge = getOwnerAge(owner);

    return services.where((s) {
      final isServiceAdult = s['isAdult'] as bool?;
      final isSplit = s['isSplit'] as bool? ?? false;
      final isIndividual = s['isIndividual'] as bool? ?? false;

      if (isAdult) {
        return s['isAdult'] != false;
      }

      // Child
      if (isServiceAdult == true) return false;

      // Children <= 5 years: strictly individual subscriptions only
      if (childAge != null && childAge <= 5) {
        return isIndividual && !isSplit;
      }

      return true;
    }).toList();
  }

  int extractServiceBasePrice(Map<String, dynamic> s) {
    if (s['priceNum'] is num) return (s['priceNum'] as num).toInt();
    if (s['price'] is num) return (s['price'] as num).toInt();
    if (s['price'] is String) {
      return int.tryParse((s['price'] as String).replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    }
    return 0;
  }

  List<SubscriptionDiscount> loadCachedClientDiscounts() {
    final userDocs = ref.read(adminAllUsersDocsProvider).value;
    if (userDocs == null) return const [];
    final results = <SubscriptionDiscount>[];
    for (final doc in userDocs) {
      if (!effectiveParentIds.contains(doc.id)) continue;
      final raw = doc.data()['subscriptionDiscounts'];
      if (raw is List) {
        results.addAll(
          raw
              .whereType<Map>()
              .map((m) => SubscriptionDiscount.fromJson(Map<String, dynamic>.from(m))),
        );
      }
    }
    return results;
  }

  Branch resolveTargetClientBranch() {
    final tenancy = ref.read(tenancyControllerProvider);
    final fallbackBranch = ref.read(effectiveBranchProvider);
    final userDocs = ref.read(adminAllUsersDocsProvider).value;
    if (userDocs != null) {
      for (final doc in userDocs) {
        if (doc.id == clientId || effectiveParentIds.contains(doc.id)) {
          final bId = (doc.data()['branchId'] as String?)?.trim();
          if (bId != null && bId.isNotEmpty) {
            for (final b in tenancy.availableBranches) {
              if (b.id == bId) return b;
            }
          }
        }
      }
    }
    return fallbackBranch;
  }

  final initialServices = getFilteredServices(selectedOwner);
  String selectedService = initialServices.isNotEmpty ? initialServices.first['name'] : services.first['name'];

  showDialog(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setStateDialog) {
          final availableServices = getFilteredServices(selectedOwner);
          if (!availableServices.any((s) => s['name'] == selectedService)) {
            selectedService = availableServices.first['name'];
          }
          final ownerAge = getOwnerAge(selectedOwner);
          final effectiveBranchPreview = resolveTargetClientBranch();
          final selectedServiceMap = availableServices.firstWhere(
            (s) => s['name'] == selectedService,
            orElse: () => services.first,
          );
          final previewBasePrice = extractServiceBasePrice(selectedServiceMap);
          final cachedDiscounts = loadCachedClientDiscounts();
          final previewBestDiscount = SubscriptionDiscount.findBestDiscount(
            cachedDiscounts,
            service: selectedService,
            owner: selectedOwner,
            basePrice: previewBasePrice,
          );
          final previewFinalPrice = previewBestDiscount != null
              ? previewBestDiscount.calculatePrice(previewBasePrice)
              : previewBasePrice;

          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: isDark ? Colors.white.withValues(alpha: 0.15) : const Color(0xFFBAE6FD),
                width: 1.2,
              ),
            ),
            title: Text(
              'admin.assign_subscription'.tr(),
              style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                Text(
                  'admin.subscription_label'.tr(),
                  style: TextStyle(
                    color: isDark ? Colors.white70 : const Color(0xFF64748B),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark ? Colors.white.withValues(alpha: 0.15) : const Color(0xFFBAE6FD),
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                      value: selectedService,
                      isExpanded: true,
                      icon: Icon(LucideIcons.chevronDown, color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)),
                      items: availableServices.map((s) {
                        return DropdownMenuItem<String>(
                          value: s['name'],
                          child: Text(
                            s['name'],
                            style: TextStyle(
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setStateDialog(() => selectedService = val);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'admin.for_whom_label'.tr(),
                  style: TextStyle(
                    color: isDark ? Colors.white70 : const Color(0xFF64748B),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                if (availableOwners.isEmpty)
                  Text(
                    'admin.no_children_assign_to_client'.tr(),
                    style: TextStyle(color: isDark ? Colors.white54 : const Color(0xFF64748B)),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.15) : const Color(0xFFBAE6FD),
                      ),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                        value: selectedOwner,
                        isExpanded: true,
                        icon: Icon(LucideIcons.chevronDown, color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)),
                        items: availableOwners.map((owner) {
                          return DropdownMenuItem<String>(
                            value: owner,
                            child: Text(
                              owner,
                              style: TextStyle(
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setStateDialog(() {
                              selectedOwner = val;
                              final newAvailable = getFilteredServices(val);
                              if (!newAvailable.any((s) => s['name'] == selectedService)) {
                                selectedService = newAvailable.first['name'];
                              }
                            });
                          }
                        },
                      ),
                    ),
                  ),
                if (ownerAge != null && ownerAge <= 5)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'admin.under_6_sub_hint'.tr(namedArgs: {'age': '$ownerAge'}),
                      style: TextStyle(
                        color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (previewBestDiscount != null && previewFinalPrice < previewBasePrice)
                  Container(
                    margin: const EdgeInsets.only(top: 14),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.16 : 0.10),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.40),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.tag, color: Color(0xFF10B981), size: 17),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$previewBasePrice ${effectiveBranchPreview.currencySymbol} → $previewFinalPrice ${effectiveBranchPreview.currencySymbol}',
                            style: TextStyle(
                              color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'admin.cancel'.tr(),
                  style: TextStyle(color: isDark ? Colors.white54 : const Color(0xFF64748B)),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                  foregroundColor: isDark ? const Color(0xFF041E3A) : Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  Navigator.pop(context);

                  final serviceDetails = services.firstWhere((s) => s['name'] == selectedService);
                  final classes = (serviceDetails['classes'] as num).toInt();
                  final validityDays = (serviceDetails['validityDays'] as num).toInt();
                  final basePrice = extractServiceBasePrice(serviceDetails);
                  final isChildService = serviceDetails['isAdult'] == false;
                  final expiry = DateTime.now().add(Duration(days: validityDays));

                  final db = FirebaseFirestore.instance;
                  final batch = db.batch();

                  try {
                    await ref.read(authControllerProvider.notifier).syncCurrentAuthUserDoc();

                    // Resolve personal discounts across linked family members
                    var discounts = loadCachedClientDiscounts();
                    if (discounts.isEmpty) {
                      final usersSnap = await db
                          .collection('users')
                          .where(FieldPath.documentId, whereIn: effectiveParentIds)
                          .get();
                      final loaded = <SubscriptionDiscount>[];
                      for (final uDoc in usersSnap.docs) {
                        final rawDiscounts = uDoc.data()['subscriptionDiscounts'];
                        if (rawDiscounts is List) {
                          loaded.addAll(
                            rawDiscounts
                                .whereType<Map>()
                                .map((m) => SubscriptionDiscount.fromJson(Map<String, dynamic>.from(m))),
                          );
                        }
                      }
                      discounts = loaded;
                    }

                    final bestDiscount = SubscriptionDiscount.findBestDiscount(
                      discounts,
                      service: selectedService,
                      owner: selectedOwner,
                      basePrice: basePrice,
                    );
                    final finalPrice = (bestDiscount != null
                            ? bestDiscount.calculatePrice(basePrice)
                            : basePrice)
                        .toDouble();

                    var effectiveBranch = resolveTargetClientBranch();
                    try {
                      final clientDoc = await db.collection('users').doc(clientId).get();
                      final docBranchId = (clientDoc.data()?['branchId'] as String?)?.trim();
                      if (docBranchId != null && docBranchId.isNotEmpty) {
                        final available = ref.read(tenancyControllerProvider).availableBranches;
                        for (final b in available) {
                          if (b.id == docBranchId) {
                            effectiveBranch = b;
                            break;
                          }
                        }
                      }
                    } catch (_) {}
                    final paymentDocRef = db.collection('payments').doc();
                    final now = DateTime.now();
                    final selectedMember = findMember(selectedOwner);
                    final isAdultMember = selectedMember != null
                        ? selectedMember['isParent'] == true
                        : selectedOwner.trim().toLowerCase() == initialName.trim().toLowerCase();
                    final isChildOwner = !isAdultMember || isChildService;
                    final targetClientId = (isAdultMember &&
                            (selectedMember?['id']?.toString().trim().isNotEmpty ?? false))
                        ? selectedMember!['id'].toString().trim()
                        : clientId;
                    final resolvedChildId = isChildOwner
                        ? ((selectedMember?['id']?.toString().trim().isNotEmpty ?? false)
                            ? selectedMember!['id'].toString().trim()
                            : selectedOwner)
                        : null;

                    final newSub = Subscription(
                      id: 'sub_${now.microsecondsSinceEpoch}_${selectedOwner.hashCode.abs()}',
                      userId: targetClientId,
                      totalClasses: classes,
                      remainingClasses: classes,
                      isActive: true,
                      serviceName: selectedService,
                      expiryDate: expiry,
                      ownerName: selectedOwner,
                      organizationId: effectiveBranch.organizationId,
                      branchId: effectiveBranch.id,
                      currency: effectiveBranch.currencyCode,
                      currencySymbol: effectiveBranch.currencySymbol,
                      paymentDocId: paymentDocRef.id,
                    );

                    batch.set(db.collection('subscriptions').doc(newSub.id), newSub.toJson());
                    batch.set(paymentDocRef, {
                      'id': paymentDocRef.id,
                      'organization_id': effectiveBranch.organizationId,
                      'organizationId': effectiveBranch.organizationId,
                      'branch_id': effectiveBranch.id,
                      'branchId': effectiveBranch.id,
                      'client_id': targetClientId,
                      'clientId': targetClientId,
                      'client_name': isAdultMember ? selectedOwner : initialName,
                      'clientName': isAdultMember ? selectedOwner : initialName,
                      if (isChildOwner && resolvedChildId != null) 'child_id': resolvedChildId,
                      if (isChildOwner && resolvedChildId != null) 'childId': resolvedChildId,
                      if (isChildOwner) 'child_name': selectedOwner,
                      if (isChildOwner) 'childName': selectedOwner,
                      'package_id': (serviceDetails['id'] as String?) ?? (isChildOwner ? 'admin_child_pkg' : 'admin_adult_pkg'),
                      'packageId': (serviceDetails['id'] as String?) ?? (isChildOwner ? 'admin_child_pkg' : 'admin_adult_pkg'),
                      'package_name': selectedService,
                      'packageName': selectedService,
                      'amount': finalPrice,
                      'currency': effectiveBranch.currencyCode,
                      'currency_symbol': effectiveBranch.currencySymbol,
                      'currencySymbol': effectiveBranch.currencySymbol,
                      'payment_gateway': effectiveBranch.id == 'kyiv'
                          ? 'liqpay'
                          : 'bank_transfer',
                      'status': 'completed',
                      'transaction_id': 'ADM-${now.millisecondsSinceEpoch}',
                      'receipt_number': 'ADM-REC-${now.millisecondsSinceEpoch}',
                      'payment_method': 'admin_pos',
                      'created_at': Timestamp.fromDate(now),
                      'createdAt': Timestamp.fromDate(now),
                      'timestamp': Timestamp.fromDate(now),
                    });
                    await batch.commit();

                    final admin = ref.read(authControllerProvider);
                    if (admin != null) {
                      await logAdminAction(
                        'admin.log_sub_assigned'.tr(namedArgs: {'service': '${serviceDetails['name']}', 'owner': selectedOwner}),
                        admin.id,
                        branchId: effectiveBranch.id,
                      );
                    }
                  } catch (e) {
                    debugPrint('Error assigning sub: $e');
                    messenger?.showSnackBar(
                      SnackBar(
                        content: Text('$e'),
                        backgroundColor: Colors.redAccent,
                      ),
                    );
                  }
                },
                child: Text(
                  'admin.assign_btn'.tr(),
                  style: TextStyle(
                    color: isDark ? const Color(0xFF041E3A) : Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}
