import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/payment_subscriptions_list_section.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/chat/repositories/chat_repository.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/shared/utils/app_snack_bar.dart';
import 'package:swimming_school_app/shared/widgets/premium_shimmer_skeleton.dart';

final pendingSubscriptionsProvider = StreamProvider.autoDispose<Map<String, Map<String, dynamic>>>((ref) {
  final tenancy = ref.watch(tenancyControllerProvider);
  return FirebaseFirestore.instance
      .collection('subscriptions')
      .where('pendingApproval', isEqualTo: true)
      .snapshots()
      .map((snap) {
    final Map<String, Map<String, dynamic>> map = {};
    for (final doc in snap.docs) {
      final data = doc.data();
      final bId = data['branchId'] as String? ?? data['branch_id'] as String? ?? 'kyiv';
      if (tenancy.isAllLocationsSelected || bId == tenancy.activeBranchId) {
        map[doc.id] = data;
      }
    }
    return map;
  });
});

class PaymentSheet extends ConsumerStatefulWidget {
  final int initialTabIndex;
  final String? initialSearchQuery;

  const PaymentSheet({
    super.key,
    this.initialTabIndex = 0,
    this.initialSearchQuery,
  });

  @override
  ConsumerState<PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<PaymentSheet> {
  late int _selectedTab; // 0: Абонементи, 1: Не оплатили / Закінчились
  int _activeFilterMode = 1; // 0: Всього, 1: Активні, 2: Закінчуються
  String _searchQuery = '';

  final TextEditingController _searchController = TextEditingController();
  final Set<String> _sentReminderClientIds = {};
  final Set<String> _sendingReminderClientIds = {};

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTabIndex.clamp(0, 1);
    if (widget.initialSearchQuery != null && widget.initialSearchQuery!.trim().isNotEmpty) {
      _searchQuery = widget.initialSearchQuery!.trim().toLowerCase();
      _searchController.text = widget.initialSearchQuery!.trim();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _sendReminderDirectly({
    required String clientId,
    required String clientName,
    required String ownerName,
    String? reason,
  }) async {
    if (_sendingReminderClientIds.contains(clientId)) return;
    if (_sentReminderClientIds.contains(clientId)) {
      AppSnackBar.showInfo(
        context,
        'admin.payment_reminder_already_sent'.tr(namedArgs: {'name': clientName}),
      );
      return;
    }

    setState(() {
      _sendingReminderClientIds.add(clientId);
    });

    HapticFeedback.mediumImpact();

    final bool hasDistinctChild = ownerName.trim().isNotEmpty &&
        ownerName.trim().toLowerCase() != clientName.trim().toLowerCase();
    final String childDetail = hasDistinctChild
        ? ' ${'admin.payment_for_owner'.tr(namedArgs: {'owner': ownerName})}'
        : '';
    final String notifTitle = hasDistinctChild
        ? 'admin.payment_sub_expired_title_owner'.tr(namedArgs: {'owner': ownerName})
        : 'admin.payment_sub_expired_title'.tr();
    final text = 'admin.payment_reminder_body'
        .tr(namedArgs: {'name': clientName, 'childDetail': childDetail});

    try {
      await FirebaseFirestore.instance.collection('notifications').add({
        'userId': clientId,
        'title': notifTitle,
        'message': text,
        'timestamp': FieldValue.serverTimestamp(),
        'icon': 'creditCard',
        'iconColor': 0xFFF59E0B,
        'type': 'subscription_reminder',
        'isRead': false,
        'actionType': 'subscription',
        'senderName': 'admin.cityswim_admin_sender'.tr(),
        'branchId': ref.read(tenancyControllerProvider).activeBranchId ?? 'kyiv',
      });

      await ChatRepository().sendMessage(
        dialogId: clientId,
        clientId: clientId,
        clientName: clientName,
        clientAvatar: 'https://ui-avatars.com/api/?name=${Uri.encodeComponent(clientName)}',
        senderId: 'admin',
        text: text,
      );

      final admin = ref.read(authControllerProvider);
      if (admin != null) {
        await logAdminAction(
          'admin.log_sent_payment_reminder'.tr(namedArgs: {'name': clientName}),
          admin.id,
        );
      }

      if (mounted) {
        setState(() {
          _sendingReminderClientIds.remove(clientId);
          _sentReminderClientIds.add(clientId);
        });
        AppSnackBar.showSuccess(
          context,
          'admin.payment_reminder_sent_success'.tr(namedArgs: {'name': clientName}),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _sendingReminderClientIds.remove(clientId);
        });
        AppSnackBar.show(
          context,
          message: 'admin.payment_send_error'.tr(namedArgs: {'error': '$e'}),
          backgroundColor: const Color(0xFFEF4444),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final subsAsync = ref.watch(allSubscriptionsProvider);
    final tenancyState = ref.watch(tenancyControllerProvider);
    final pendingMap = ref.watch(pendingSubscriptionsProvider).value ?? {};
    final userDocs = ref.watch(adminAllUsersDocsProvider).value ?? [];

    final Map<String, Map<String, dynamic>> clientsMap = {};
    for (final doc in userDocs) {
      final data = doc.data();
      if (data['role'] != 'parent') continue;
      final bId = data['branchId'] as String? ?? 'kyiv';
      if (tenancyState.isAllLocationsSelected ||
          tenancyState.activeBranchId == null ||
          bId == tenancyState.activeBranchId) {
        clientsMap[doc.id] = data;
      }
    }

    return subsAsync.when(
      data: (allSubs) =>
          _buildMainSheet(context, allSubs, clientsMap, pendingMap, currentTheme, tenancyState),
      loading: () => _buildLoadingSheet(context, currentTheme),
      error: (err, stack) => _buildErrorSheet(context, err.toString(), currentTheme),
    );
  }

  Widget _buildLoadingSheet(BuildContext context, AppThemeConfig currentTheme) {
    final isDark = currentTheme.isDark;
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF071426) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: PremiumListSkeleton(
        isDark: isDark,
        variant: SkeletonCardVariant.schedule,
        padding: const EdgeInsets.all(20),
      ),
    );
  }

  Widget _buildErrorSheet(BuildContext context, String error, AppThemeConfig currentTheme) {
    final isDark = currentTheme.isDark;
    return Container(
      height: MediaQuery.of(context).size.height * 0.5,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF071426) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Center(
        child: Text(
          '${'common.error'.tr()}: $error',
          style: TextStyle(color: currentTheme.textSecondary),
        ),
      ),
    );
  }

  Widget _buildMainSheet(
    BuildContext context,
    List<Subscription> allSubs,
    Map<String, Map<String, dynamic>> clientsMap,
    Map<String, Map<String, dynamic>> pendingMap,
    AppThemeConfig currentTheme,
    TenancyState tenancyState,
  ) {
    final activeBranchId = tenancyState.activeBranchId;
    final isAllLocations = tenancyState.isAllLocationsSelected;

    // 1. Separate Active & Pending Subscriptions
    final activeSubs =
        allSubs.where((s) => isPaymentSubActive(s) || pendingMap.containsKey(s.id)).toList();

    activeSubs.sort((a, b) {
      final aPending = pendingMap.containsKey(a.id);
      final bPending = pendingMap.containsKey(b.id);
      if (aPending && !bPending) return -1;
      if (!aPending && bPending) return 1;
      if (a.expiryDate == null && b.expiryDate == null) return 0;
      if (a.expiryDate == null) return 1;
      if (b.expiryDate == null) return -1;
      return a.expiryDate!.compareTo(b.expiryDate!);
    });

    final expiringSoonSubs = activeSubs.where((sub) {
      if (!isPaymentSubExpiringSoon(sub)) return false;
      final ownerKey = (sub.ownerName ?? '').trim().toLowerCase();
      final hasHealthyActiveSub = activeSubs.any((other) =>
          other.id != sub.id &&
          other.userId == sub.userId &&
          (other.ownerName ?? '').trim().toLowerCase() == ownerKey &&
          !isPaymentSubExpiringSoon(other));
      return !hasHealthyActiveSub;
    }).toList();

    final Set<String> activeOrPendingOwnerKeys = {
      ...activeSubs.map((s) => '${s.userId}_${(s.ownerName ?? '').trim().toLowerCase()}'),
      ...allSubs.where((s) => pendingMap.containsKey(s.id) || s.pendingApproval).map(
            (s) => '${s.userId}_${(s.ownerName ?? '').trim().toLowerCase()}',
          ),
    };

    // 2. Identify Unpaid / Expired / Lapsed clients
    final List<UnpaidClientItem> unpaidList = [];
    final Set<String> seenUnpaidOwnerKeys = {};

    for (final sub in allSubs) {
      if (!isPaymentSubActive(sub) && !pendingMap.containsKey(sub.id) && !sub.pendingApproval) {
        final ownerKey = '${sub.userId}_${(sub.ownerName ?? '').trim().toLowerCase()}';
        if (activeOrPendingOwnerKeys.contains(ownerKey) || seenUnpaidOwnerKeys.contains(ownerKey)) {
          continue;
        }
        seenUnpaidOwnerKeys.add(ownerKey);
        final clientData = clientsMap[sub.userId];
        final clientName =
            clientData?['name'] ?? sub.ownerName ?? 'admin.client_default_name'.tr();
        final phone = clientData?['phone'];
        final owner = sub.ownerName ?? clientName;

        String reason;
        if (sub.remainingClasses <= 0) {
          final total = sub.totalClasses;
          reason = 'admin.payment_reason_exhausted'.tr(namedArgs: {'total': '$total'});
        } else if (sub.expiryDate != null && DateTime.now().isAfter(sub.expiryDate!)) {
          final days = DateTime.now().difference(sub.expiryDate!).inDays;
          reason = 'admin.payment_reason_expired_days'.tr(namedArgs: {'days': '$days'});
        } else {
          reason = 'admin.payment_reason_inactive'.tr();
        }

        unpaidList.add(UnpaidClientItem(
          clientId: sub.userId,
          clientName: clientName,
          ownerName: owner,
          phone: phone,
          serviceName: sub.serviceName ?? 'admin.sub_default_name'.tr(),
          remainingClasses: sub.remainingClasses,
          totalClasses: sub.totalClasses,
          expiryDate: sub.expiryDate,
          reason: reason,
        ));
      }
    }

    clientsMap.forEach((clientId, data) {
      final userBranch = data['branchId'] as String? ?? 'kyiv';
      final userBranches =
          (data['branchIds'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [userBranch];
      final bool belongsToBranch =
          isAllLocations || userBranch == activeBranchId || userBranches.contains(activeBranchId);
      if (!belongsToBranch) return;

      final userHasSub = allSubs.any((s) => s.userId == clientId);
      if (!userHasSub) {
        unpaidList.add(UnpaidClientItem(
          clientId: clientId,
          clientName: data['name'] ?? 'admin.client_default_name'.tr(),
          ownerName: data['name'] ?? 'admin.client_default_name'.tr(),
          phone: data['phone'],
          serviceName: 'admin.without_subscription'.tr(),
          remainingClasses: 0,
          totalClasses: 0,
          expiryDate: null,
          reason: 'admin.payment_reason_no_sub'.tr(),
        ));
      }
    });

    final Map<String, UnpaidClientItem> uniqueUnpaid = {};
    for (var item in unpaidList) {
      final key = '${item.clientId}_${item.ownerName}';
      if (!uniqueUnpaid.containsKey(key)) {
        uniqueUnpaid[key] = item;
      }
    }
    final finalUnpaidList = uniqueUnpaid.values.toList();
    final isDark = currentTheme.isDark;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.92,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF071426) : Colors.white,
          gradient: isDark
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF0C1F38),
                    Color(0xFF050E1A),
                  ],
                )
              : const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white,
                    Color(0xFFF8FAFC),
                  ],
                ),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border.all(
            color: isDark
                ? const Color(0xFF38BDF8).withValues(alpha: 0.38)
                : const Color(0xFFBAE6FD),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                  : const Color(0xFF0284C7).withValues(alpha: 0.12),
              blurRadius: 28,
              offset: const Offset(0, -6),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.70 : 0.08),
              blurRadius: 36,
              offset: const Offset(0, -10),
            ),
          ],
        ),
        child: Column(
          children: [
            _buildHeader(context, currentTheme, tenancyState),
            _buildTelemetryKPIs(
              totalCount: activeSubs.length + finalUnpaidList.length,
              activeCount: activeSubs.length,
              expiringCount: expiringSoonSubs.length,
              unpaidCount: finalUnpaidList.length,
              currentTheme: currentTheme,
            ),
            _buildSegmentedTabs(
              totalCount: activeSubs.length + finalUnpaidList.length,
              activeCount: activeSubs.length,
              expiringCount: expiringSoonSubs.length,
              unpaidCount: finalUnpaidList.length,
              currentTheme: currentTheme,
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: _buildSearchBar(currentTheme),
            ),
            Expanded(
              child: _selectedTab == 0
                  ? PaymentActiveSubsSection(
                      allSubs: allSubs,
                      activeSubs: activeSubs,
                      expiringSoonSubs: expiringSoonSubs,
                      clientsMap: clientsMap,
                      currentTheme: currentTheme,
                      pendingMap: pendingMap,
                      activeFilterMode: _activeFilterMode,
                      searchQuery: _searchQuery,
                      sendingReminderClientIds: _sendingReminderClientIds,
                      sentReminderClientIds: _sentReminderClientIds,
                      onSendReminder: _sendReminderDirectly,
                    )
                  : PaymentUnpaidClientsSection(
                      unpaidList: finalUnpaidList,
                      currentTheme: currentTheme,
                      searchQuery: _searchQuery,
                      sendingReminderClientIds: _sendingReminderClientIds,
                      sentReminderClientIds: _sentReminderClientIds,
                      onSendReminder: _sendReminderDirectly,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, AppThemeConfig currentTheme, TenancyState tenancyState) {
    final String branchName = tenancyState.isAllLocationsSelected
        ? 'admin.all_branches_label'.tr()
        : DisplayFormatters.localizedBranchCity(
            tenancyState.effectiveBranch.id,
            context.locale.languageCode,
          );
    final String branchEmoji = tenancyState.isAllLocationsSelected
        ? '🌐'
        : tenancyState.effectiveBranch.flagEmoji;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
      child: Column(
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: currentTheme.isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: 0.40)
                    : const Color(0xFFBAE6FD),
                borderRadius: BorderRadius.circular(10),
                boxShadow: currentTheme.isDark
                    ? [
                        BoxShadow(
                          color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: currentTheme.isDark
                        ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                        : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (currentTheme.isDark
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF0284C7))
                          .withValues(alpha: currentTheme.isDark ? 0.40 : 0.24),
                      blurRadius: 14,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(LucideIcons.walletCards, color: Colors.white, size: 22),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          'admin.payment_title'.tr(),
                          style: TextStyle(
                            color: currentTheme.isDark ? Colors.white : const Color(0xFF0F172A),
                            fontSize: 18.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: currentTheme.isDark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.14)
                                : const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: currentTheme.isDark
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.40)
                                  : const Color(0xFF38BDF8).withValues(alpha: 0.50),
                              width: 0.9,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(branchEmoji, style: const TextStyle(fontSize: 10.5)),
                              const SizedBox(width: 4),
                              Text(
                                branchName,
                                style: TextStyle(
                                  color: currentTheme.isDark
                                      ? const Color(0xFF38BDF8)
                                      : const Color(0xFF0284C7),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'admin.payment_subtitle'.tr(),
                      style: TextStyle(
                        color: currentTheme.isDark
                            ? const Color(0xFFB0D4EC)
                            : const Color(0xFF64748B),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        height: 1.25,
                      ),
                      maxLines: 4,
                    ),
                  ],
                ),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: currentTheme.isDark
                        ? const Color(0xFF0C2238).withValues(alpha: 0.85)
                        : const Color(0xFFF0F9FF),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: currentTheme.isDark
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                          : const Color(0xFFBAE6FD),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF38BDF8)
                            .withValues(alpha: currentTheme.isDark ? 0.15 : 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: IconButton(
                    icon: Icon(
                      LucideIcons.x,
                      color: currentTheme.isDark ? Colors.white : const Color(0xFF0284C7),
                      size: 18,
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.pop(context);
                    },
                    padding: EdgeInsets.zero,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryKPIs({
    required int totalCount,
    required int activeCount,
    required int expiringCount,
    required int unpaidCount,
    required AppThemeConfig currentTheme,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: _buildTelemetryCard(
              count: '$totalCount',
              label: 'admin.tab_total'.tr(),
              color: const Color(0xFF38BDF8),
              icon: LucideIcons.layers,
              isSelected: _selectedTab == 0 && _activeFilterMode == 0,
              currentTheme: currentTheme,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectedTab = 0;
                  _activeFilterMode = 0;
                });
              },
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _buildTelemetryCard(
              count: '$activeCount',
              label: 'admin.tab_active'.tr(),
              color: const Color(0xFF10B981),
              icon: LucideIcons.circleCheck,
              isSelected: _selectedTab == 0 && _activeFilterMode == 1,
              currentTheme: currentTheme,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectedTab = 0;
                  _activeFilterMode = 1;
                });
              },
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _buildTelemetryCard(
              count: '$expiringCount',
              label: 'admin.tab_expiring'.tr(),
              color: const Color(0xFFF59E0B),
              icon: LucideIcons.hourglass,
              isSelected: _selectedTab == 0 && _activeFilterMode == 2,
              currentTheme: currentTheme,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectedTab = 0;
                  _activeFilterMode = 2;
                });
              },
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _buildTelemetryCard(
              count: '$unpaidCount',
              label: 'admin.tab_unpaid'.tr(),
              color: const Color(0xFFF43F5E),
              icon: LucideIcons.alertCircle,
              isSelected: _selectedTab == 1,
              currentTheme: currentTheme,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedTab = 1);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryCard({
    required String count,
    required String label,
    required Color color,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
    required AppThemeConfig currentTheme,
  }) {
    final bool isDark = currentTheme.isDark;

    final Color effectiveColor = isDark
        ? color
        : (color == const Color(0xFF38BDF8)
            ? const Color(0xFF0284C7)
            : (color == const Color(0xFF10B981)
                ? const Color(0xFF059669)
                : (color == const Color(0xFFF59E0B)
                    ? const Color(0xFFD97706)
                    : const Color(0xFFE11D48))));

    final Color lightBg = color == const Color(0xFF38BDF8)
        ? const Color(0xFFF0F9FF)
        : (color == const Color(0xFF10B981)
            ? const Color(0xFFF0FDF4)
            : (color == const Color(0xFFF59E0B)
                ? const Color(0xFFFFFBEB)
                : const Color(0xFFFFF1F2)));

    final Color lightBorder = color == const Color(0xFF38BDF8)
        ? const Color(0xFFBAE6FD)
        : (color == const Color(0xFF10B981)
            ? const Color(0xFFBBF7D0)
            : (color == const Color(0xFFF59E0B)
                ? const Color(0xFFFDE68A)
                : const Color(0xFFFECDD3)));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(
                    colors: [
                      effectiveColor.withValues(alpha: isDark ? 0.30 : 0.22),
                      effectiveColor.withValues(alpha: isDark ? 0.08 : 0.04),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: isSelected
                ? null
                : (isDark ? const Color(0xFF0C2238).withValues(alpha: 0.70) : lightBg),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? effectiveColor.withValues(alpha: isDark ? 0.90 : 1.0)
                  : (isDark
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.16)
                      : lightBorder),
              width: isSelected ? 1.6 : 1.1,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: effectiveColor.withValues(alpha: isDark ? 0.35 : 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : (isDark
                    ? null
                    : [
                        BoxShadow(
                          color: effectiveColor.withValues(alpha: 0.06),
                          blurRadius: 5,
                          offset: const Offset(0, 1.5),
                        ),
                      ]),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: effectiveColor.withValues(alpha: isDark ? 0.20 : 0.14),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: effectiveColor.withValues(alpha: 0.30),
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: Icon(icon, color: effectiveColor, size: 12),
                    ),
                  ),
                  Text(
                    count,
                    style: TextStyle(
                      color: effectiveColor,
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: isSelected
                        ? (isDark ? Colors.white : const Color(0xFF0F172A))
                        : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155)),
                    fontSize: 11,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSegmentedTabs({
    required int totalCount,
    required int activeCount,
    required int expiringCount,
    required int unpaidCount,
    required AppThemeConfig currentTheme,
  }) {
    final int currentSubsCount = _activeFilterMode == 0
        ? totalCount
        : (_activeFilterMode == 1 ? activeCount : expiringCount);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: currentTheme.isDark
              ? const Color(0xFF08192E).withValues(alpha: 0.85)
              : const Color(0xFFF0F9FF),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: currentTheme.isDark
                ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                : const Color(0xFFBAE6FD),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: _buildTabButton(
                index: 0,
                title: 'admin.tab_subs'.tr(),
                badge: '$currentSubsCount',
                accentColor: const Color(0xFF38BDF8),
                icon: LucideIcons.walletCards,
                currentTheme: currentTheme,
              ),
            ),
            Expanded(
              child: _buildTabButton(
                index: 1,
                title: 'admin.tab_unpaid'.tr(),
                badge: '$unpaidCount',
                accentColor: const Color(0xFFF43F5E),
                icon: LucideIcons.alertCircle,
                currentTheme: currentTheme,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton({
    required int index,
    required String title,
    required String? badge,
    required Color accentColor,
    required IconData icon,
    required AppThemeConfig currentTheme,
  }) {
    final isSelected = _selectedTab == index;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedTab = index);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 9.5),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(
                  colors: index == 0
                      ? (currentTheme.isDark
                          ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                          : const [Color(0xFF0284C7), Color(0xFF0369A1)])
                      : const [Color(0xFFF43F5E), Color(0xFFBE123C)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected ? null : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: (index == 0
                            ? (currentTheme.isDark
                                ? const Color(0xFF38BDF8)
                                : const Color(0xFF0284C7))
                            : const Color(0xFFF43F5E))
                        .withValues(alpha: currentTheme.isDark ? 0.35 : 0.22),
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
              size: 15,
              color: isSelected
                  ? Colors.white
                  : (currentTheme.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF475569)),
            ),
            const SizedBox(width: 7),
            Text(
              title,
              style: TextStyle(
                color: isSelected
                    ? Colors.white
                    : (currentTheme.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155)),
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.25)
                      : (currentTheme.isDark ? const Color(0xFF0C2238) : Colors.white),
                  borderRadius: BorderRadius.circular(10),
                  border: isSelected
                      ? null
                      : (currentTheme.isDark
                          ? Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.20))
                          : Border.all(color: const Color(0xFFBAE6FD))),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : (currentTheme.isDark ? const Color(0xFF38BDF8) : const Color(0xFF334155)),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar(AppThemeConfig currentTheme) {
    final isDark = currentTheme.isDark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [
                    const Color(0xFF0C2238).withValues(alpha: 0.85),
                    const Color(0xFF061424).withValues(alpha: 0.90),
                  ]
                : [
                    Colors.white.withValues(alpha: 0.95),
                    const Color(0xFFF0F9FF).withValues(alpha: 0.90),
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.30) : const Color(0xFFBAE6FD),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF38BDF8).withValues(alpha: isDark ? 0.08 : 0.04),
              blurRadius: 16,
              offset: const Offset(0, 3),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
          onChanged: (val) => setState(() => _searchQuery = val.toLowerCase()),
          decoration: InputDecoration(
            hintText: 'admin.payment_search_hint'.tr(),
            hintStyle: TextStyle(
              color: isDark
                  ? const Color(0xFFB0D4EC).withValues(alpha: 0.65)
                  : const Color(0xFF64748B),
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
            prefixIcon: Icon(
              LucideIcons.search,
              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
              size: 18,
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      LucideIcons.x,
                      color: isDark ? const Color(0xFF38BDF8) : currentTheme.textSecondary,
                      size: 16,
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            border: InputBorder.none,
          ),
        ),
      ),
    );
  }
}
