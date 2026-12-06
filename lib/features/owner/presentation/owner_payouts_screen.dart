import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/owner/controllers/owner_analytics_controller.dart';
import 'package:swimming_school_app/features/owner/presentation/owner_edit_salary_sheet.dart';
import 'package:swimming_school_app/features/owner/presentation/widgets/owner_payout_item_card.dart';
import 'package:swimming_school_app/features/owner/services/owner_payroll_calculator.dart';
import 'package:swimming_school_app/shared/widgets/animated_water_background.dart';
import 'package:swimming_school_app/shared/widgets/water_particles.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:go_router/go_router.dart';
import 'package:swimming_school_app/shared/widgets/premium_shimmer_skeleton.dart';

class OwnerPayoutsScreen extends ConsumerStatefulWidget {
  final bool isEmbedded;
  const OwnerPayoutsScreen({super.key, this.isEmbedded = false});

  @override
  ConsumerState<OwnerPayoutsScreen> createState() => _OwnerPayoutsScreenState();
}

class _OwnerPayoutsScreenState extends ConsumerState<OwnerPayoutsScreen> {
  int _selectedPeriod = 0; // 0: Цей місяць, 1: Минулий місяць
  int _historyLimit = 20;
  bool _useExtendedArchive = false;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _historyStream;
  int? _cachedHistoryLimit;

  Stream<QuerySnapshot<Map<String, dynamic>>>? _getExtendedHistoryStream() {
    if (!_useExtendedArchive || Firebase.apps.isEmpty) return null;
    if (_historyStream == null || _cachedHistoryLimit != _historyLimit) {
      _cachedHistoryLimit = _historyLimit;
      _historyStream = FirebaseFirestore.instance
          .collection('payouts')
          .orderBy('createdAt', descending: true)
          .limit(_historyLimit)
          .snapshots();
    }
    return _historyStream;
  }

  @override
  void initState() {
    super.initState();
    ensureAdminInFirestore();
  }

  String _formatMoney(int amount, String currencySymbol) =>
      OwnerPayrollCalculator.formatMoney(amount, currencySymbol);

  DateTime _currentTargetMonth() {
    final now = DateTime.now();
    return _selectedPeriod == 0 ? now : DateTime(now.year, now.month - 1, 1);
  }

  String _getPeriodKey(DateTime dt) => OwnerPayrollCalculator.getPeriodKey(dt);

  String _getMonthName(DateTime dt) {
    return '${_getMonthOnly(dt)} ${dt.year}';
  }

  String _getMonthOnly(DateTime dt) {
    return 'common.month_${dt.month}'.tr();
  }

  Future<void> _recordPayout({
    required String staffId,
    required String name,
    required String role,
    required int amount,
    required String periodName,
    required String currencySymbol,
    String branchId = 'kyiv',
  }) async {
    HapticFeedback.mediumImpact();
    try {
      final currentUser = ref.read(authControllerProvider);
      final periodKey = _getPeriodKey(_currentTargetMonth());
      final docRef = await FirebaseFirestore.instance.collection('payouts').add({
        'staffId': staffId,
        'staffName': name,
        'role': role,
        'branchId': branchId,
        'currency': currencySymbol,
        'amount': amount,
        'period': periodName,
        'periodKey': periodKey,
        'createdAt': FieldValue.serverTimestamp(),
        'paidBy': currentUser?.name ?? 'owner.role_owner'.tr(),
        'status': 'completed',
      });

      await logAdminAction(
        'owner.payout_audit_single'.tr(namedArgs: {
          'name': name,
          'role': role,
          'branch': branchId,
          'amount': _formatMoney(amount, currencySymbol),
          'period': periodName,
        }),
        currentUser?.id ?? 'owner',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(LucideIcons.checkCircle2, color: Colors.greenAccent, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'owner.payout_recorded_msg'.tr(namedArgs: {
                      'amount': _formatMoney(amount, currencySymbol),
                      'name': name,
                    }),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Colors.white),
                  ),
                ),
              ],
            ),
            action: SnackBarAction(
              label: 'common.undo'.tr(),
              textColor: const Color(0xFFF43F5E),
              onPressed: () async {
                try {
                  await docRef.delete();
                  HapticFeedback.lightImpact();
                } catch (_) {}
              },
            ),
            backgroundColor: const Color(0xFF0C1D2A),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Color(0xFF10B981), width: 1),
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error registering payout: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'owner.payout_register_error'.tr(
                namedArgs: {'error': 'common.retry'.tr()},
              ),
            ),
            backgroundColor: const Color(0xFFE11D48),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _cancelPayoutDialog({
    required String payoutDocId,
    required String name,
    required int amount,
    required String currencySymbol,
    required String periodName,
  }) async {
    HapticFeedback.selectionClick();
    final themeConfig = ref.read(appThemeControllerProvider);
    final isDark = themeConfig.isDark;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF0C182B) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: isDark ? const Color(0xFFF43F5E).withValues(alpha: 0.35) : const Color(0xFFFECDD3)),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF43F5E).withValues(alpha: isDark ? 0.15 : 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(LucideIcons.undo2, color: Color(0xFFF43F5E), size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'owner.cancel_payout_title'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'owner.cancel_payout_confirm'.tr(namedArgs: {
            'amount': _formatMoney(amount, currencySymbol),
            'name': name,
            'period': periodName,
          }),
          style: TextStyle(
            color: isDark ? Colors.white.withValues(alpha: 0.8) : const Color(0xFF475569),
            fontSize: 14,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'owner.no_keep_it'.tr(),
              style: TextStyle(color: isDark ? Colors.white54 : const Color(0xFF64748B)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF43F5E),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text('owner.cancel_payout_title'.tr()),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await FirebaseFirestore.instance.collection('payouts').doc(payoutDocId).delete();
        HapticFeedback.lightImpact();
        if (mounted) {
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(LucideIcons.info, color: Color(0xFF38BDF8), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'owner.payout_cancelled_for'.tr(namedArgs: {'name': name}),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Colors.white),
                    ),
                  ),
                ],
              ),
              backgroundColor: const Color(0xFF0C1D2A),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Color(0xFF38BDF8), width: 1),
              ),
            ),
          );
        }
      } catch (e) {
        debugPrint('Error cancelling payout: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'owner.cancel_error_msg'.tr(
                  namedArgs: {'error': 'common.retry'.tr()},
                ),
              ),
              backgroundColor: const Color(0xFFE11D48),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _confirmPayoutAll({
    required List<Map<String, dynamic>> unpaidStaff,
    required Map<String, int> remainingByCurrency,
    required List<String> preferredCurrencies,
    required bool isAllLocations,
    required String periodName,
    required String currencySymbol,
  }) async {
    final count = unpaidStaff.length;
    if (count == 0) return;

    final totalDisplay = isAllLocations
        ? OwnerPayrollCalculator.formatMultiCurrencyMap(
            remainingByCurrency,
            preferredCurrencies: preferredCurrencies,
          )
        : _formatMoney(remainingByCurrency[currencySymbol] ?? 0, currencySymbol);

    final themeConfig = ref.read(appThemeControllerProvider);
    final isDark = themeConfig.isDark;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF0C182B) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: isDark ? const Color(0xFFF43F5E).withValues(alpha: 0.4) : const Color(0xFFFECDD3),
          ),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF43F5E).withValues(alpha: isDark ? 0.15 : 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(LucideIcons.checkCheck, color: Color(0xFFF43F5E), size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'owner.mark_all_paid_title'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'owner.mark_all_paid_desc'.tr(namedArgs: {'count': '$count'}),
              style: TextStyle(
                color: isDark ? Colors.white.withValues(alpha: 0.7) : const Color(0xFF475569),
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'owner.unpaid_label'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.white.withValues(alpha: 0.5) : const Color(0xFF64748B),
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        'owner.persons_count'.tr(namedArgs: {'count': '$count'}),
                        style: TextStyle(
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'owner.period_label'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.white.withValues(alpha: 0.5) : const Color(0xFF64748B),
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        periodName,
                        style: TextStyle(
                          color: isDark ? Colors.white70 : const Color(0xFF1E293B),
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Divider(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'owner.amount_to_mark_label'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      Flexible(
                        child: Text(
                          totalDisplay,
                          style: TextStyle(
                            color: isDark ? const Color(0xFF10B981) : const Color(0xFF059669),
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'common.cancel'.tr(),
              style: TextStyle(color: isDark ? Colors.white54 : const Color(0xFF64748B)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF43F5E),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text('owner.register_all_btn'.tr()),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        final currentUser = ref.read(authControllerProvider);
        final firestore = FirebaseFirestore.instance;
        final batch = firestore.batch();
        final periodKey = _getPeriodKey(_currentTargetMonth());

        for (final item in unpaidStaff) {
          final docRef = firestore.collection('payouts').doc();
          batch.set(docRef, {
            'staffId': item['id'],
            'staffName': item['name'],
            'role': item['role'],
            'branchId': item['branchId'] ?? 'kyiv',
            'currency': item['currency'] ?? '₴',
            'amount': item['earnedSum'],
            'period': periodName,
            'periodKey': periodKey,
            'createdAt': FieldValue.serverTimestamp(),
            'paidBy': currentUser?.name ?? 'owner.role_owner'.tr(),
            'status': 'completed',
          });
        }

        await batch.commit();
        HapticFeedback.mediumImpact();

        await logAdminAction(
          'owner.payout_audit_bulk'.tr(namedArgs: {
            'amount': totalDisplay,
            'count': '$count',
            'period': periodName,
          }),
          currentUser?.id ?? 'owner',
        );

        if (mounted) {
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(LucideIcons.checkCircle2, color: Colors.greenAccent, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'owner.bulk_payout_saved_msg'.tr(namedArgs: {
                        'amount': totalDisplay,
                        'count': '$count',
                      }),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                ],
              ),
              backgroundColor: const Color(0xFF0F261C),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        debugPrint('Error registering batch payout: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'owner.payout_register_error'.tr(
                  namedArgs: {'error': 'common.retry'.tr()},
                ),
              ),
              backgroundColor: const Color(0xFFE11D48),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  void _openEditSalarySheet({
    required String staffId,
    required String name,
    required String role,
    required String phone,
    required String loginId,
    required int rateGroup,
    required int rateIndividual,
    required int rateSplit,
    required int adminSalary,
    String currencySymbol = '₴',
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => OwnerEditSalarySheet(
        staffId: staffId,
        name: name,
        role: role,
        phone: phone,
        loginId: loginId,
        initialRateGroup: rateGroup,
        initialRateIndividual: rateIndividual,
        initialRateSplit: rateSplit,
        initialAdminSalary: adminSalary,
        currencySymbol: currencySymbol,
      ),
    );
  }

  String _branchShortLabel(Branch b) {
    if (b.id == 'kyiv') return 'tenancy.kyiv_short'.tr();
    if (b.id == 'vienna') return 'tenancy.vienna_short'.tr();
    return b.city.isNotEmpty ? b.city : b.name;
  }

  Widget _buildSegmentedBranchSwitcher(TenancyState tenancyState, AppThemeConfig themeConfig) {
    final isDark = themeConfig.isDark;
    final branches = tenancyState.availableBranches.isNotEmpty
        ? tenancyState.availableBranches
        : Branch.defaultBranches;

    final tabs = <Map<String, String>>[
      {'id': 'all', 'label': 'owner.entire_network'.tr(), 'flag': '🌐'},
      for (final b in branches)
        {'id': b.id, 'label': _branchShortLabel(b), 'flag': b.flagEmoji},
    ];
    final isScrollable = tabs.length > 3;

    Widget buildTabButton(Map<String, String> tab) {
      final tabId = tab['id']!;
      final isSelected = (tabId == 'all' && tenancyState.isAllLocations) ||
          (!tenancyState.isAllLocations && tenancyState.activeBranch?.id == tabId);

      final LinearGradient selectedGradient = tabId == 'all'
          ? const LinearGradient(colors: [Color(0xFF4F46E5), Color(0xFF6366F1)])
          : (tabId == 'kyiv'
              ? LinearGradient(
                  colors: isDark
                      ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                      : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                )
              : (tabId == 'vienna'
                  ? const LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF4338CA)])
                  : const LinearGradient(colors: [Color(0xFF059669), Color(0xFF047857)])));
      final Color glowColor = tabId == 'all'
          ? const Color(0xFF4F46E5)
          : (tabId == 'kyiv'
              ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
              : (tabId == 'vienna' ? const Color(0xFF6366F1) : const Color(0xFF059669)));

      return GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          ref.read(tenancyControllerProvider.notifier).switchBranch(tabId);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(vertical: 9, horizontal: isScrollable ? 14 : 6),
          decoration: BoxDecoration(
            gradient: isSelected ? selectedGradient : null,
            borderRadius: BorderRadius.circular(14),
            border: isSelected
                ? Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1)
                : Border.all(color: Colors.transparent),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: glowColor.withValues(alpha: isDark ? 0.38 : 0.24),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (tabId == 'all')
                Icon(
                  LucideIcons.globe,
                  size: 15,
                  color: isSelected
                      ? Colors.white
                      : (isDark ? const Color(0xFF67E8F9) : const Color(0xFF0284C7)),
                )
              else
                Text(tab['flag']!, style: const TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tab['label']!,
                    style: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569)),
                      fontSize: 12.5,
                      fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF07182C).withValues(alpha: 0.94) : Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.18) : const Color(0xFFBAE6FD),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black.withValues(alpha: 0.40) : const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: isScrollable
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  for (int i = 0; i < tabs.length; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    buildTabButton(tabs[i]),
                  ],
                ],
              ),
            )
          : Row(
              children: tabs
                  .map((tab) => Expanded(child: buildTabButton(tab)))
                  .toList(),
            ),
    );
  }

  bool _matchesBranchHistory(
    Map<String, dynamic> d, {
    required bool isAllLocations,
    required String? activeBranchId,
    required String currencySymbol,
  }) {
    if (isAllLocations) return true;
    final bId = (d['branchId'] as String?)?.trim().toLowerCase();
    final targetBranch = activeBranchId?.toLowerCase();
    if (bId != null && bId.isNotEmpty) return bId == targetBranch;
    final cur = (d['currency'] as String?)?.trim() ?? '';
    if (targetBranch == 'vienna') {
      return cur == '€' || cur.toUpperCase() == 'EUR';
    }
    if (targetBranch == 'kyiv') {
      return cur.isEmpty || cur == '₴' || cur.toUpperCase() == 'UAH';
    }
    return cur == currencySymbol;
  }

  Widget _buildVirtualizedPayoutContent({
    required DateTime now,
    required DateTime targetMonth,
    required String periodName,
    required AppThemeConfig themeConfig,
    required bool isAllLocations,
    required String? activeBranchId,
    required String currencySymbol,
    required Map<String, String> branchCurrencies,
    required List<String> preferredCurrencies,
    required List<StaffRawDoc> staffDocs,
    required List<dynamic> allClasses,
    required List<PayoutRecord> sharedPayouts,
    List<QueryDocumentSnapshot<Map<String, dynamic>>>? extendedDocs,
  }) {
    final mergedPayrollDocsMap = <String, PayoutRecordRawDoc>{
      for (final p in sharedPayouts)
        p.id: PayoutRecordRawDoc(
          id: p.id,
          data: {
            'staffId': p.staffId,
            'staffName': p.staffName,
            'branchId': p.branchId,
            'currency': p.currency,
            'amount': p.amount,
            'period': p.period,
            if (p.hasExplicitPeriodKey) 'periodKey': p.periodKey,
          },
        ),
      if (extendedDocs != null)
        for (final d in extendedDocs)
          d.id: PayoutRecordRawDoc(id: d.id, data: d.data()),
    };

    final payrollSummary = OwnerPayrollCalculator.calculateMonthlyPayroll(
      staffDocs: staffDocs,
      allClasses: allClasses.cast(),
      payoutHistoryDocs: mergedPayrollDocsMap.values.toList(),
      targetMonth: targetMonth,
      isAllLocations: isAllLocations,
      activeBranchId: activeBranchId,
      branchCurrencies: branchCurrencies,
      defaultAdminName: 'owner.role_admin_full'.tr(),
      defaultStaffName: 'owner.unnamed_staff'.tr(),
      localizedMonthName: periodName,
    );
    final staffPayouts = payrollSummary.staffPayouts;
    final unpaidCount = payrollSummary.unpaidCount;

    final List<Map<String, dynamic>> rawHistoryList = extendedDocs != null && extendedDocs.isNotEmpty
        ? [for (final d in extendedDocs) d.data()]
        : [
            for (final p in sharedPayouts)
              <String, dynamic>{
                'staffName': p.staffName,
                'amount': p.amount,
                'period': p.period,
                'branchId': p.branchId,
                'currency': p.currency,
              },
          ];

    final filteredHistoryAll = rawHistoryList
        .where((d) => _matchesBranchHistory(
              d,
              isAllLocations: isAllLocations,
              activeBranchId: activeBranchId,
              currencySymbol: currencySymbol,
            ))
        .toList();
    final displayedHistory = extendedDocs != null && extendedDocs.isNotEmpty
        ? filteredHistoryAll
        : filteredHistoryAll.take(_historyLimit).toList();
    final bool canLoadMoreHistory = extendedDocs != null && extendedDocs.isNotEmpty
        ? extendedDocs.length >= _historyLimit
        : (filteredHistoryAll.length > _historyLimit ||
            (Firebase.apps.isNotEmpty &&
                sharedPayouts.length >= _historyLimit &&
                !_useExtendedArchive));
    final isDark = themeConfig.isDark;

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20.0, 12.0, 20.0, 14.0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildPeriodSwitcher(now, themeConfig),
                const SizedBox(height: 16),
                _buildBalanceCard(
                  totalsByCurrency: payrollSummary.totalsByCurrency,
                  remainingByCurrency: payrollSummary.remainingByCurrency,
                  preferredCurrencies: preferredCurrencies,
                  unpaidCount: unpaidCount,
                  isAllLocations: isAllLocations,
                  periodName: periodName,
                  staffPayouts: staffPayouts,
                  currencySymbol: currencySymbol,
                  themeConfig: themeConfig,
                ).animate().fadeIn().slideY(begin: 0.1),
                const SizedBox(height: 28),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'owner.payout_calculation_section'.tr(),
                        style: TextStyle(
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                          shadows: isDark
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
                    const SizedBox(width: 8),
                    Text(
                      periodName,
                      style: TextStyle(
                        color: isDark ? const Color(0xFFFB7185) : const Color(0xFFE11D48),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ).animate().fadeIn(delay: 150.ms),
              ],
            ),
          ),
        ),
        if (staffPayouts.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            sliver: SliverToBoxAdapter(
              child: OwnerPayoutEmptyState(themeConfig: themeConfig),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            sliver: SliverList.builder(
              itemCount: staffPayouts.length,
              itemBuilder: (context, index) {
                final item = staffPayouts[index];
                final staffBranchId = item['branchId'] as String? ?? 'kyiv';
                final effectiveCurrency = item['currency'] as String? ??
                    OwnerPayrollCalculator.defaultCurrencyForBranch(
                      staffBranchId,
                      branchCurrencies,
                    );
                return OwnerPayoutItemCard(
                  item: item,
                  periodName: periodName,
                  themeConfig: themeConfig,
                  onEditSalary: () => _openEditSalarySheet(
                    staffId: item['id'],
                    name: item['name'],
                    role: item['role'],
                    phone: item['phone'],
                    loginId: item['loginId'],
                    rateGroup: item['rateGroup'],
                    rateIndividual: item['rateIndividual'],
                    rateSplit: item['rateSplit'],
                    adminSalary: item['adminSalary'],
                    currencySymbol: effectiveCurrency,
                  ),
                  onRecordPayout: () => _recordPayout(
                    staffId: item['id'],
                    name: item['name'],
                    role: item['role'],
                    amount: item['earnedSum'],
                    periodName: periodName,
                    currencySymbol: effectiveCurrency,
                    branchId: staffBranchId,
                  ),
                  onCancelPayout: (payoutDocId) => _cancelPayoutDialog(
                    payoutDocId: payoutDocId,
                    name: item['name'],
                    amount: item['earnedSum'],
                    currencySymbol: effectiveCurrency,
                    periodName: periodName,
                  ),
                );
              },
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20.0, 32.0, 20.0, 14.0),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Icon(
                  LucideIcons.history,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                  size: 14,
                ),
                const SizedBox(width: 8),
                Text(
                  'owner.recent_payouts_history_section'.tr(),
                  style: TextStyle(
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                    shadows: isDark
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
              ],
            ).animate().fadeIn(delay: 350.ms),
          ),
        ),
        if (displayedHistory.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            sliver: SliverToBoxAdapter(
              child: OwnerPayoutEmptyHistory(themeConfig: themeConfig),
            ),
          )
        else ...[
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            sliver: SliverList.builder(
              itemCount: displayedHistory.length,
              itemBuilder: (context, index) {
                final d = displayedHistory[index];
                final rawName = (d['staffName'] as String?) ?? 'owner.staff_fallback'.tr();
                final sName = AuthErrorLocalizer.localizeStaffOrRoleName(
                  rawName,
                  role: (d['role'] as String?) ?? 'admin',
                  languageCode: context.locale.languageCode,
                );
                final amount = (d['amount'] as num?)?.toInt() ?? 0;
                final period = (d['period'] as String?) ?? '';
                final itemBranch = (d['branchId'] as String?) ?? 'kyiv';
                final itemCur = (d['currency'] as String?) ??
                    OwnerPayrollCalculator.defaultCurrencyForBranch(
                      itemBranch,
                      branchCurrencies,
                    );
                return OwnerPayoutHistoryItem(
                  title: 'owner.payout_history_item_title'.tr(namedArgs: {'name': sName}),
                  date: period,
                  amount: '- ${_formatMoney(amount, itemCur)}',
                  themeConfig: themeConfig,
                );
              },
            ),
          ),
          if (canLoadMoreHistory)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Center(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _historyLimit += 20;
                        if (_historyLimit > sharedPayouts.length && Firebase.apps.isNotEmpty) {
                          _useExtendedArchive = true;
                        }
                      });
                    },
                    icon: Icon(
                      LucideIcons.chevronDown,
                      size: 16,
                      color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                    ),
                    label: Text(
                      'owner.load_more_history'.tr(),
                      style: TextStyle(
                        color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      side: BorderSide(
                        color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                            .withValues(alpha: 0.35),
                      ),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ),
            ),
        ],
        SliverToBoxAdapter(
          child: SizedBox(height: widget.isEmbedded ? 180 : 48),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final targetMonth = _selectedPeriod == 0 ? now : DateTime(now.year, now.month - 1, 1);
    final periodName = _getMonthName(targetMonth);
    final themeConfig = ref.watch(appThemeControllerProvider);
    final tenancyState = ref.watch(tenancyControllerProvider);
    final activeBranchId = tenancyState.activeBranchId;
    final isAllLocations = tenancyState.isAllLocations;
    final currencySymbol = tenancyState.activeBranch?.currencySymbol ?? '₴';
    final availableBranches = tenancyState.availableBranches.isNotEmpty
        ? tenancyState.availableBranches
        : Branch.defaultBranches;

    final staffAsync = ref.watch(ownerStaffStreamProvider);
    final allNetworkClasses = ref.watch(ownerClassesProvider);
    final sharedPayouts = ref.watch(ownerPayoutsProvider);

    final allClasses = (isAllLocations || activeBranchId == null)
        ? allNetworkClasses
        : allNetworkClasses
            .where((c) => c.branchId.toLowerCase() == activeBranchId.toLowerCase())
            .toList();

    final branchCurrencies = <String, String>{
      for (final b in availableBranches) b.id.toLowerCase(): b.currencySymbol,
    };
    final preferredCurrencies = <String>[
      for (final b in availableBranches) b.currencySymbol,
    ];
    final extendedStream = _getExtendedHistoryStream();

    return Scaffold(
      backgroundColor: widget.isEmbedded ? Colors.transparent : themeConfig.scaffoldBg,
      body: Stack(
        children: [
          if (!widget.isEmbedded) ...[
            const Positioned.fill(
              child: RepaintBoundary(child: AnimatedWaterBackground()),
            ),
            if (themeConfig.isDark)
              const Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(child: WaterParticles()),
                ),
              ),
          ],
          SafeArea(
            child: Column(
              children: [
                _buildHeader(context, themeConfig),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20.0, 0, 20.0, 10.0),
                  child: _buildSegmentedBranchSwitcher(tenancyState, themeConfig),
                ),
                Expanded(
                  child: staffAsync.isLoading && !staffAsync.hasValue
                      ? PremiumListSkeleton(
                          isDark: themeConfig.isDark,
                          variant: SkeletonCardVariant.payout,
                        )
                      : extendedStream == null
                          ? _buildVirtualizedPayoutContent(
                              now: now,
                              targetMonth: targetMonth,
                              periodName: periodName,
                              themeConfig: themeConfig,
                              isAllLocations: isAllLocations,
                              activeBranchId: activeBranchId,
                              currencySymbol: currencySymbol,
                              branchCurrencies: branchCurrencies,
                              preferredCurrencies: preferredCurrencies,
                              staffDocs: staffAsync.value ?? const <StaffRawDoc>[],
                              allClasses: allClasses,
                              sharedPayouts: sharedPayouts,
                            )
                          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                              stream: extendedStream,
                              builder: (context, payoutHistorySnap) {
                                return _buildVirtualizedPayoutContent(
                                  now: now,
                                  targetMonth: targetMonth,
                                  periodName: periodName,
                                  themeConfig: themeConfig,
                                  isAllLocations: isAllLocations,
                                  activeBranchId: activeBranchId,
                                  currencySymbol: currencySymbol,
                                  branchCurrencies: branchCurrencies,
                                  preferredCurrencies: preferredCurrencies,
                                  staffDocs: staffAsync.value ?? const <StaffRawDoc>[],
                                  allClasses: allClasses,
                                  sharedPayouts: sharedPayouts,
                                  extendedDocs: payoutHistorySnap.data?.docs,
                                );
                              },
                            ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, AppThemeConfig themeConfig) {
    final isDark = themeConfig.isDark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 14.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                if (!widget.isEmbedded) ...[
                  GestureDetector(
                    onTap: () => context.pop(),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: themeConfig.glassCardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: themeConfig.cardBorder),
                      ),
                      child: Icon(LucideIcons.arrowLeft, color: themeConfig.textPrimary, size: 20),
                    ),
                  ),
                  const SizedBox(width: 14),
                ] else ...[
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE11D48), Color(0xFF9F1239)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFE11D48).withValues(alpha: isDark ? 0.24 : 0.16),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(LucideIcons.walletCards, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'owner.payroll_fund_subtitle'.tr(),
                        style: TextStyle(
                          color: isDark ? const Color(0xFFFB7185) : const Color(0xFFE11D48),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'owner.staff_payouts_title'.tr(),
                          maxLines: 1,
                          style: TextStyle(
                            color: themeConfig.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const ThemeHeaderButton(size: 38),
        ],
      ),
    );
  }

  Widget _buildPeriodSwitcher(DateTime now, AppThemeConfig themeConfig) {
    final isDark = themeConfig.isDark;
    final currentMonthName = _getMonthOnly(now);
    final prevMonthDate = DateTime(now.year, now.month - 1, 1);
    final prevMonthName = _getMonthOnly(prevMonthDate);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF07182C).withValues(alpha: 0.94) : Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.18) : const Color(0xFFBAE6FD),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black.withValues(alpha: 0.35) : const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildPeriodButton(
              0,
              'owner.month_current_tab'.tr(namedArgs: {'month': currentMonthName}),
              LucideIcons.calendar,
              themeConfig,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _buildPeriodButton(
              1,
              'owner.month_prev_tab'.tr(namedArgs: {'month': prevMonthName}),
              LucideIcons.history,
              themeConfig,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodButton(int index, String title, IconData icon, AppThemeConfig themeConfig) {
    final isSelected = _selectedPeriod == index;
    final isDark = themeConfig.isDark;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedPeriod = index);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        decoration: BoxDecoration(
          gradient: isSelected
              ? const LinearGradient(
                  colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          borderRadius: BorderRadius.circular(14),
          border: isSelected
              ? Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1)
              : Border.all(color: Colors.transparent),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF0284C7).withValues(alpha: isDark ? 0.28 : 0.20),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 13,
              color: isSelected ? Colors.white : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  style: TextStyle(
                    color: isSelected ? Colors.white : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569)),
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  ),
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceCard({
    required Map<String, int> totalsByCurrency,
    required Map<String, int> remainingByCurrency,
    required List<String> preferredCurrencies,
    required int unpaidCount,
    required bool isAllLocations,
    required String periodName,
    required List<Map<String, dynamic>> staffPayouts,
    required String currencySymbol,
    required AppThemeConfig themeConfig,
  }) {
    final isDark = themeConfig.isDark;
    final unpaidStaff = staffPayouts
        .where(
          (item) =>
              item['isPaid'] != true &&
              ((item['earnedSum'] as num?)?.toInt() ?? 0) > 0,
        )
        .toList();
    final effectiveUnpaidCount = unpaidStaff.length;
    final allPaid = staffPayouts.isNotEmpty && unpaidCount == 0;
    final singleRemaining = remainingByCurrency[currencySymbol] ?? 0;
    final singleTotal = totalsByCurrency[currencySymbol] ?? 0;
    final hasFund = (isAllLocations && remainingByCurrency.values.any((v) => v > 0)) ||
        (!isAllLocations && singleRemaining > 0);
    final orderedCurrencies = <String>[
      for (final c in preferredCurrencies)
        if (c.trim().isNotEmpty) c.trim(),
    ];
    for (final c in {...totalsByCurrency.keys, ...remainingByCurrency.keys}) {
      if (!orderedCurrencies.contains(c)) orderedCurrencies.add(c);
    }
    final uniqueCurrencies = orderedCurrencies.toSet().toList();

    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF071A2E).withValues(alpha: 0.94) : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: allPaid
                ? const Color(0xFF10B981).withValues(alpha: isDark ? 0.45 : 0.6)
                : (isDark ? const Color(0xFFF43F5E).withValues(alpha: 0.30) : const Color(0xFFFECDD3)),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black.withValues(alpha: 0.35) : const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: (allPaid ? const Color(0xFF10B981) : const Color(0xFFF43F5E))
                  .withValues(alpha: isDark ? 0.10 : 0.06),
              blurRadius: 18,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: (allPaid ? const Color(0xFF10B981) : const Color(0xFFF43F5E))
                                  .withValues(alpha: isDark ? 0.16 : 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: (allPaid ? const Color(0xFF10B981) : const Color(0xFFF43F5E))
                                    .withValues(alpha: 0.35),
                                width: 0.8,
                              ),
                            ),
                            child: Icon(
                              allPaid ? LucideIcons.checkCheck : LucideIcons.walletCards,
                              color: allPaid ? const Color(0xFF10B981) : const Color(0xFFF43F5E),
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                allPaid ? 'owner.all_salaries_paid_badge'.tr() : 'owner.to_pay_badge'.tr(),
                                maxLines: 1,
                                style: TextStyle(
                                  color: allPaid
                                      ? const Color(0xFF10B981)
                                      : (isDark ? const Color(0xFFFB7185) : const Color(0xFFE11D48)),
                                  fontSize: 11,
                                  letterSpacing: 1.0,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.calendar, size: 12, color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                          const SizedBox(width: 5),
                          Text(
                            periodName,
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (allPaid) ...[
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      isAllLocations
                          ? OwnerPayrollCalculator.formatMultiCurrencyMap(
                              totalsByCurrency,
                              preferredCurrencies: uniqueCurrencies,
                            )
                          : _formatMoney(singleTotal, currencySymbol),
                      style: const TextStyle(
                        color: Color(0xFF10B981),
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'owner.all_payouts_recorded_desc'.tr(namedArgs: {
                      'count': '${staffPayouts.length}',
                      'period': periodName,
                    }),
                    style: TextStyle(color: themeConfig.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ] else ...[
                  if (isAllLocations) ...[
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 6,
                      children: [
                        for (int i = 0; i < uniqueCurrencies.length; i++) ...[
                          if (i > 0)
                            Text('•', style: TextStyle(color: themeConfig.textSecondary, fontSize: 22)),
                          Text(
                            _formatMoney(remainingByCurrency[uniqueCurrencies[i]] ?? 0, uniqueCurrencies[i]),
                            style: TextStyle(
                              color: i == 0
                                  ? themeConfig.textPrimary
                                  : (isDark ? const Color(0xFFC084FC) : themeConfig.textPrimary),
                              fontSize: uniqueCurrencies.length > 2 ? 23 : 28,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ] else ...[
                    Text(
                      _formatMoney(singleRemaining, currencySymbol),
                      style: TextStyle(
                        color: themeConfig.textPrimary,
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    'owner.unpaid_summary_line'.tr(namedArgs: {
                      'unpaid': '$effectiveUnpaidCount',
                      'total': '${staffPayouts.length}',
                      'fund': isAllLocations
                          ? OwnerPayrollCalculator.formatMultiCurrencyMap(
                              totalsByCurrency,
                              preferredCurrencies: uniqueCurrencies,
                            )
                          : _formatMoney(singleTotal, currencySymbol),
                    }),
                    style: TextStyle(color: themeConfig.textSecondary, fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                ],
                if (!allPaid && hasFund && unpaidStaff.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE11D48), Color(0xFF9F1239)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFE11D48).withValues(alpha: isDark ? 0.24 : 0.16),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ElevatedButton(
                      onPressed: () => _confirmPayoutAll(
                        unpaidStaff: unpaidStaff,
                        remainingByCurrency: remainingByCurrency,
                        preferredCurrencies: uniqueCurrencies,
                        isAllLocations: isAllLocations,
                        periodName: periodName,
                        currencySymbol: currencySymbol,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(LucideIcons.checkCheck, size: 18, color: Colors.white),
                          const SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                isAllLocations
                                    ? 'owner.pay_all_btn'.tr(namedArgs: {'value': '$effectiveUnpaidCount'})
                                    : 'owner.pay_all_btn'.tr(namedArgs: {
                                        'value': _formatMoney(singleRemaining, currencySymbol),
                                      }),
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 0.2),
                                maxLines: 1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
  }
}

