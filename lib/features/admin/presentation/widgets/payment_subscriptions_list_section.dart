import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';
import 'package:swimming_school_app/features/payment/services/branch_payment_service.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/shared/utils/app_snack_bar.dart';

class UnpaidClientItem {
  final String clientId;
  final String clientName;
  final String ownerName;
  final String? phone;
  final String serviceName;
  final int remainingClasses;
  final int totalClasses;
  final DateTime? expiryDate;
  final String reason;

  UnpaidClientItem({
    required this.clientId,
    required this.clientName,
    required this.ownerName,
    required this.phone,
    required this.serviceName,
    required this.remainingClasses,
    required this.totalClasses,
    required this.expiryDate,
    required this.reason,
  });
}

String getPaymentInitials(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '?';
  final words = trimmed.split(RegExp(r'\s+'));
  if (words.length >= 2) {
    final first = words[0].isNotEmpty ? words[0][0].toUpperCase() : '';
    final second = words[1].isNotEmpty ? words[1][0].toUpperCase() : '';
    return '$first$second';
  }
  if (trimmed.length >= 2) {
    return trimmed.substring(0, 2).toUpperCase();
  }
  return trimmed[0].toUpperCase();
}

bool isPaymentSubActive(Subscription sub) {
  if (!sub.isActive) return false;
  if (sub.remainingClasses <= 0) return false;
  if (sub.expiryDate != null && DateTime.now().isAfter(sub.expiryDate!)) {
    return false;
  }
  return true;
}

bool isPaymentSubExpiringSoon(Subscription sub) {
  if (!isPaymentSubActive(sub)) return false;
  if (sub.totalClasses > 2 && sub.remainingClasses <= 2) return true;
  if (sub.expiryDate != null) {
    final days = sub.expiryDate!.difference(DateTime.now()).inDays;
    if (days <= 5) return true;
  }
  return false;
}

typedef SendPaymentReminderCallback = Future<void> Function({
  required String clientId,
  required String clientName,
  required String ownerName,
  String? reason,
});

class PaymentActiveSubsSection extends ConsumerWidget {
  final List<Subscription> allSubs;
  final List<Subscription> activeSubs;
  final List<Subscription> expiringSoonSubs;
  final Map<String, Map<String, dynamic>> clientsMap;
  final AppThemeConfig currentTheme;
  final Map<String, Map<String, dynamic>> pendingMap;
  final int activeFilterMode;
  final String searchQuery;
  final Set<String> sendingReminderClientIds;
  final Set<String> sentReminderClientIds;
  final SendPaymentReminderCallback onSendReminder;

  const PaymentActiveSubsSection({
    super.key,
    required this.allSubs,
    required this.activeSubs,
    required this.expiringSoonSubs,
    required this.clientsMap,
    required this.currentTheme,
    required this.pendingMap,
    required this.activeFilterMode,
    required this.searchQuery,
    required this.sendingReminderClientIds,
    required this.sentReminderClientIds,
    required this.onSendReminder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    List<Subscription> displayList;
    if (activeFilterMode == 0) {
      displayList = allSubs;
    } else if (activeFilterMode == 2) {
      displayList = expiringSoonSubs;
    } else {
      displayList = activeSubs;
    }

    if (searchQuery.isNotEmpty) {
      displayList = displayList.where((s) {
        final clientName = clientsMap[s.userId]?['name']?.toString().toLowerCase() ?? '';
        final ownerName = (s.ownerName ?? '').toLowerCase();
        final phone = clientsMap[s.userId]?['phone']?.toString().toLowerCase() ?? '';
        final service = (s.serviceName ?? '').toLowerCase();
        return clientName.contains(searchQuery) ||
            ownerName.contains(searchQuery) ||
            phone.contains(searchQuery) ||
            service.contains(searchQuery);
      }).toList();
    }

    final isDark = currentTheme.isDark;

    return Column(
      children: [
        if (pendingMap.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 18, 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? [
                          const Color(0xFFF59E0B).withValues(alpha: 0.18),
                          const Color(0xFFD97706).withValues(alpha: 0.10),
                        ]
                      : [
                          const Color(0xFFFEF3C7),
                          const Color(0xFFFFFBEB),
                        ],
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.45 : 0.35),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.15 : 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.25),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.clock,
                      size: 16,
                      color: Color(0xFFF59E0B),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'admin.payment_pending_count'.tr(namedArgs: {'count': '${pendingMap.length}'}),
                          style: TextStyle(
                            color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          'admin.payment_pending_desc'.tr(),
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFFFDE68A).withValues(alpha: 0.8)
                                : const Color(0xFFB45309),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 6),
        Expanded(
          child: displayList.isEmpty
              ? PaymentEmptyState(
                  icon: LucideIcons.badgeCheck,
                  title: 'admin.no_subs_found'.tr(),
                  subtitle: activeFilterMode == 2
                      ? 'admin.no_subs_expiring_desc'.tr()
                      : (activeFilterMode == 0
                          ? 'admin.no_subs_created_desc'.tr()
                          : 'admin.no_subs_active_desc'.tr()),
                  currentTheme: currentTheme,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                  physics: const BouncingScrollPhysics(),
                  itemCount: displayList.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final sub = displayList[idx];
                    final clientData = clientsMap[sub.userId];
                    final clientName =
                        clientData?['name'] ?? sub.ownerName ?? 'admin.client_default_name'.tr();
                    final phone = clientData?['phone'] ?? 'admin.payment_no_phone'.tr();
                    final owner = sub.ownerName ?? clientName;
                    final isExpiring = isPaymentSubExpiringSoon(sub);
                    final isPending = pendingMap.containsKey(sub.id);

                    return _buildActiveSubCard(
                      context: context,
                      ref: ref,
                      sub: sub,
                      clientName: clientName,
                      ownerName: owner,
                      phone: phone,
                      isExpiringSoon: isExpiring,
                      isPendingApproval: isPending,
                      currentTheme: currentTheme,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildActiveSubCard({
    required BuildContext context,
    required WidgetRef ref,
    required Subscription sub,
    required String clientName,
    required String ownerName,
    required String phone,
    required bool isExpiringSoon,
    bool isPendingApproval = false,
    required AppThemeConfig currentTheme,
  }) {
    final remaining = sub.remainingClasses;
    final total = sub.totalClasses > 0 ? sub.totalClasses : 1;
    final progress = (remaining / total).clamp(0.0, 1.0);

    final isActive = isPaymentSubActive(sub);
    final isDark = currentTheme.isDark;
    final bool isSameName = ownerName.trim().toLowerCase() == clientName.trim().toLowerCase();

    String expiryStr = 'admin.unlimited'.tr();
    String daysLeftStr = '';
    int? daysLeft;
    if (sub.expiryDate != null) {
      expiryStr = DateFormat('dd.MM.yyyy').format(sub.expiryDate!);
      daysLeft = sub.expiryDate!.difference(DateTime.now()).inDays;
      if (!isActive) {
        if (remaining <= 0) {
          daysLeftStr = 'admin.payment_status_exhausted'.tr();
        } else if (daysLeft < 0) {
          daysLeftStr = 'admin.payment_status_expired'.tr();
        } else {
          daysLeftStr = 'admin.payment_status_inactive'.tr();
        }
      } else {
        if (daysLeft < 0) {
          daysLeftStr = 'admin.payment_status_expired'.tr();
        } else if (daysLeft == 0) {
          daysLeftStr = 'admin.payment_status_today'.tr();
        } else if (daysLeft == 1) {
          daysLeftStr = 'admin.payment_days_left_1'.tr();
        } else {
          daysLeftStr = 'admin.payment_days_left_many'.tr(namedArgs: {'days': '$daysLeft'});
        }
      }
    }

    DateTime? purchaseDate;
    final parts = sub.id.split('_');
    if (parts.length > 1) {
      final ts = int.tryParse(parts[1]);
      if (ts != null) {
        if (ts > 1000000000000000) {
          purchaseDate = DateTime.fromMicrosecondsSinceEpoch(ts);
        } else if (ts > 1000000000000) {
          purchaseDate = DateTime.fromMillisecondsSinceEpoch(ts);
        }
      }
    }
    if (purchaseDate == null && sub.expiryDate != null) {
      purchaseDate = sub.expiryDate!.subtract(const Duration(days: 30));
    }
    final purchaseStr = purchaseDate != null ? DateFormat('dd.MM.yyyy').format(purchaseDate) : null;

    final avatarGradient = currentTheme
        .actionCardGradients[ownerName.hashCode.abs() % currentTheme.actionCardGradients.length];

    final accentColor = isPendingApproval
        ? const Color(0xFFF59E0B)
        : (!isActive
            ? const Color(0xFF64748B)
            : (isExpiringSoon ? const Color(0xFFF59E0B) : const Color(0xFF10B981)));
    final secondaryAccent = isPendingApproval
        ? const Color(0xFFFBBF24)
        : (!isActive
            ? const Color(0xFF475569)
            : (isExpiringSoon
                ? const Color(0xFFFB923C)
                : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF059669))));

    final bool isSubSending = sendingReminderClientIds.contains(sub.userId);
    final bool isSubSent = sentReminderClientIds.contains(sub.userId);
    final noPhoneLabel = 'admin.payment_no_phone'.tr();
    final formattedPhone = (phone.isNotEmpty && phone != noPhoneLabel)
        ? DisplayFormatters.formatPhoneDisplay(phone)
        : '';

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [
                    const Color(0xFF0C2238).withValues(alpha: 0.92),
                    const Color(0xFF061424).withValues(alpha: 0.96),
                  ]
                : [
                    Colors.white.withValues(alpha: 0.94),
                    const Color(0xFFF0F9FF).withValues(alpha: 0.90),
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isExpiringSoon
                ? const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.65 : 0.75)
                : (isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: 0.28)
                    : const Color(0xFFBAE6FD)),
            width: isExpiringSoon ? 1.4 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isExpiringSoon
                  ? const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.20 : 0.12)
                  : (isDark
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.08)
                      : const Color(0xFF0284C7).withValues(alpha: 0.08)),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.04),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: !isActive
                            ? [const Color(0xFF64748B), const Color(0xFF475569)]
                            : (isExpiringSoon
                                ? [const Color(0xFFF59E0B), const Color(0xFFFB923C)]
                                : avatarGradient),
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: isDark ? 0.45 : 0.8),
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (!isActive
                                  ? const Color(0xFF64748B)
                                  : (isExpiringSoon ? const Color(0xFFF59E0B) : avatarGradient.first))
                              .withValues(alpha: 0.45),
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        getPaymentInitials(ownerName),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                ownerName,
                                style: TextStyle(
                                  color: isDark ? Colors.white : currentTheme.textPrimary,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (isPendingApproval)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFFF59E0B).withValues(alpha: 0.22)
                                      : const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(0xFFF59E0B)
                                        .withValues(alpha: isDark ? 0.6 : 0.5),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(LucideIcons.clock, size: 10, color: Color(0xFFF59E0B)),
                                    const SizedBox(width: 4),
                                    Text(
                                      'admin.payment_badge_pending'.tr(),
                                      style: const TextStyle(
                                        color: Color(0xFFF59E0B),
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else if (!isActive)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                                  ),
                                ),
                                child: Text(
                                  'admin.payment_badge_inactive'.tr(),
                                  style: TextStyle(
                                    color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              )
                            else if (isExpiringSoon)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFFF59E0B).withValues(alpha: 0.2)
                                      : const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isDark
                                        ? const Color(0xFFF59E0B).withValues(alpha: 0.5)
                                        : const Color(0xFFFDE68A),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      LucideIcons.triangleAlert,
                                      size: 10,
                                      color: Color(0xFFF59E0B),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'admin.payment_badge_expiring'.tr(),
                                      style: const TextStyle(
                                        color: Color(0xFFF59E0B),
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        if (!isSameName || formattedPhone.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          InkWell(
                            onTap: formattedPhone.isNotEmpty
                                ? () {
                                    HapticFeedback.selectionClick();
                                    Clipboard.setData(ClipboardData(text: formattedPhone));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'admin.payment_phone_copied'.tr(namedArgs: {'phone': formattedPhone}),
                                        ),
                                        duration: const Duration(seconds: 1),
                                        behavior: SnackBarBehavior.floating,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                      ),
                                    );
                                  }
                                : null,
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 1.5, horizontal: 2),
                              child: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 4.5,
                                runSpacing: 2,
                                children: [
                                  Icon(
                                    isSameName ? LucideIcons.phone : LucideIcons.user,
                                    size: 12,
                                    color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                  ),
                                  if (!isSameName)
                                    Text(
                                      '${'admin.search_parents_prefix'.tr(namedArgs: {'name': clientName})}${formattedPhone.isNotEmpty ? " •" : ""}',
                                      style: TextStyle(
                                        color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  if (formattedPhone.isNotEmpty)
                                    Text(
                                      formattedPhone,
                                      style: TextStyle(
                                        color: isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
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
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF040D18).withValues(alpha: 0.65)
                      : const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF38BDF8).withValues(alpha: 0.18)
                        : const Color(0xFFBAE6FD),
                    width: 1.1,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            sub.serviceName ?? 'admin.sub_default_name'.tr(),
                            style: TextStyle(
                              color: isDark ? Colors.white : currentTheme.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              height: 1.25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: isDark
                                ? (remaining <= 0
                                    ? const Color(0xFF1E293B)
                                    : accentColor.withValues(alpha: 0.20))
                                : (remaining <= 0
                                    ? const Color(0xFFF1F5F9)
                                    : (isExpiringSoon
                                        ? const Color(0xFFFEF3C7)
                                        : const Color(0xFFECFDF5))),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: isDark
                                  ? (remaining <= 0
                                      ? const Color(0xFF334155)
                                      : accentColor.withValues(alpha: 0.50))
                                  : (remaining <= 0
                                      ? const Color(0xFFCBD5E1)
                                      : (isExpiringSoon
                                          ? const Color(0xFFFDE68A)
                                          : const Color(0xFFA7F3D0))),
                            ),
                          ),
                          child: Text(
                            remaining <= 0
                                ? 'admin.payment_zero_of_total'
                                    .tr(namedArgs: {'total': '${sub.totalClasses}'})
                                : 'admin.payment_remaining_of_total'.tr(namedArgs: {
                                    'remaining': '$remaining',
                                    'total': '${sub.totalClasses}',
                                  }),
                            style: TextStyle(
                              color: isDark
                                  ? (remaining <= 0 ? const Color(0xFFCBD5E1) : accentColor)
                                  : (remaining <= 0
                                      ? const Color(0xFF64748B)
                                      : (isExpiringSoon
                                          ? const Color(0xFFD97706)
                                          : const Color(0xFF047857))),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Stack(
                        children: [
                          Container(
                            height: 8,
                            color: isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFE2E8F0),
                          ),
                          FractionallySizedBox(
                            widthFactor: progress,
                            child: Container(
                              height: 8,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                gradient: LinearGradient(
                                  colors: [accentColor, secondaryAccent],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: accentColor.withValues(alpha: 0.5),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        if (purchaseStr != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.calendarPlus,
                                size: 12,
                                color: isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B),
                              ),
                              const SizedBox(width: 4.5),
                              Text(
                                'admin.payment_purchased_date'.tr(namedArgs: {'date': purchaseStr}),
                                style: TextStyle(
                                  color: isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        if (sub.expiryDate != null)
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.calendarClock,
                                    size: 12,
                                    color: !isActive
                                        ? (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B))
                                        : (isExpiringSoon
                                            ? const Color(0xFFF59E0B)
                                            : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))),
                                  ),
                                  const SizedBox(width: 4.5),
                                  Flexible(
                                    child: Text(
                                      'admin.payment_valid_until_date'.tr(namedArgs: {'date': expiryStr}),
                                      style: TextStyle(
                                        color: !isActive
                                            ? (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B))
                                            : (isExpiringSoon
                                                ? const Color(0xFFF59E0B)
                                                : (isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B))),
                                        fontSize: 11,
                                        fontWeight: isExpiringSoon ? FontWeight.w800 : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (daysLeftStr.isNotEmpty) ...[
                                Text(
                                  '•',
                                  style: TextStyle(
                                    color: isDark
                                        ? const Color(0xFFCBD5E1).withValues(alpha: 0.5)
                                        : const Color(0xFF94A3B8),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: isExpiringSoon
                                        ? const Color(0xFFF59E0B).withValues(alpha: 0.18)
                                        : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                            .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    daysLeftStr,
                                    style: TextStyle(
                                      color: !isActive
                                          ? (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B))
                                          : (isExpiringSoon
                                              ? const Color(0xFFF59E0B)
                                              : (isDark
                                                  ? const Color(0xFF38BDF8)
                                                  : const Color(0xFF0284C7))),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (isPendingApproval)
                    InkWell(
                      onTap: () async {
                        HapticFeedback.mediumImpact();
                        try {
                          await ref
                              .read(branchPaymentServiceProvider)
                              .confirmPendingSubscription(sub.id);
                          if (context.mounted) {
                            AppSnackBar.showSuccess(
                              context,
                              'admin.payment_confirmed_success'.tr(),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            AppSnackBar.showError(
                              context,
                              'admin.payment_confirm_error'.tr(namedArgs: {'error': '$e'}),
                            );
                          }
                        }
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF10B981), Color(0xFF059669)],
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.45),
                            width: 1.1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF10B981)
                                  .withValues(alpha: isDark ? 0.45 : 0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.checkCheck, size: 14, color: Colors.white),
                            const SizedBox(width: 7),
                            Text(
                              'admin.payment_confirm_btn'.tr(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    InkWell(
                      onTap: isSubSent || isSubSending
                          ? null
                          : () => onSendReminder(
                                clientId: sub.userId,
                                clientName: clientName,
                                ownerName: ownerName,
                                reason: isExpiringSoon
                                    ? 'admin.payment_reason_expiring_remaining'
                                        .tr(namedArgs: {'remaining': '$remaining'})
                                    : 'admin.payment_reason_sub_info'.tr(),
                              ),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          gradient: isSubSent
                              ? const LinearGradient(
                                  colors: [Color(0xFF10B981), Color(0xFF059669)],
                                )
                              : (isExpiringSoon
                                  ? const LinearGradient(
                                      colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                                    )
                                  : LinearGradient(
                                      colors: isDark
                                          ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                          : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                    )),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (isSubSent
                                      ? const Color(0xFF10B981)
                                      : (isExpiringSoon
                                          ? const Color(0xFFF59E0B)
                                          : (isDark
                                              ? const Color(0xFF38BDF8)
                                              : const Color(0xFF0284C7))))
                                  .withValues(alpha: isDark ? 0.35 : 0.20),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isSubSending) ...[
                              const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                'admin.payment_sending_btn'.tr(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ] else if (isSubSent) ...[
                              const Icon(LucideIcons.checkCheck, size: 14, color: Colors.white),
                              const SizedBox(width: 7),
                              Text(
                                'admin.payment_sent_btn'.tr(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ] else ...[
                              const Icon(
                                LucideIcons.bellRing,
                                size: 14,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 7),
                              Text(
                                isExpiringSoon
                                    ? 'admin.payment_remind_client_btn'.tr()
                                    : 'admin.payment_message_client_btn'.tr(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PaymentUnpaidClientsSection extends StatelessWidget {
  final List<UnpaidClientItem> unpaidList;
  final AppThemeConfig currentTheme;
  final String searchQuery;
  final Set<String> sendingReminderClientIds;
  final Set<String> sentReminderClientIds;
  final SendPaymentReminderCallback onSendReminder;

  const PaymentUnpaidClientsSection({
    super.key,
    required this.unpaidList,
    required this.currentTheme,
    required this.searchQuery,
    required this.sendingReminderClientIds,
    required this.sentReminderClientIds,
    required this.onSendReminder,
  });

  @override
  Widget build(BuildContext context) {
    var displayList = unpaidList;
    if (searchQuery.isNotEmpty) {
      displayList = displayList.where((u) {
        return u.clientName.toLowerCase().contains(searchQuery) ||
            u.ownerName.toLowerCase().contains(searchQuery) ||
            (u.phone?.toLowerCase().contains(searchQuery) ?? false);
      }).toList();
    }

    if (displayList.isEmpty) {
      return PaymentEmptyState(
        icon: LucideIcons.partyPopper,
        title: 'admin.payment_all_paid_title'.tr(),
        subtitle: 'admin.payment_all_paid_subtitle'.tr(),
        currentTheme: currentTheme,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      physics: const BouncingScrollPhysics(),
      itemCount: displayList.length,
      separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
      itemBuilder: (ctx, idx) {
        final item = displayList[idx];
        return _buildUnpaidCard(item);
      },
    );
  }

  Widget _buildUnpaidCard(UnpaidClientItem item) {
    final isDark = currentTheme.isDark;
    final bool isUnpaidSending = sendingReminderClientIds.contains(item.clientId);
    final bool isUnpaidSent = sentReminderClientIds.contains(item.clientId);
    final bool isSameUnpaidName =
        item.ownerName.trim().toLowerCase() == item.clientName.trim().toLowerCase();

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [
                    const Color(0xFF180A16).withValues(alpha: 0.94),
                    const Color(0xFF0C050B).withValues(alpha: 0.98),
                  ]
                : [
                    Colors.white.withValues(alpha: 0.94),
                    const Color(0xFFFFF1F2).withValues(alpha: 0.90),
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isDark
                ? const Color(0xFFF43F5E).withValues(alpha: 0.40)
                : const Color(0xFFFECDD3),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFF43F5E).withValues(alpha: isDark ? 0.18 : 0.08),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.04),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? const [Color(0xFFF43F5E), Color(0xFFFB7185)]
                            : const [Color(0xFFE11D48), Color(0xFFF43F5E)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: isDark ? 0.45 : 0.8),
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFF43F5E)
                              .withValues(alpha: isDark ? 0.45 : 0.25),
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        getPaymentInitials(item.ownerName),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          letterSpacing: 0.5,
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
                          item.ownerName,
                          style: TextStyle(
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              isSameUnpaidName ? LucideIcons.phone : LucideIcons.user,
                              size: 12,
                              color: isDark ? const Color(0xFFF43F5E) : const Color(0xFFE11D48),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                isSameUnpaidName
                                    ? (item.phone ?? 'admin.payment_no_phone_short'.tr())
                                    : '${'admin.search_parents_prefix'.tr(namedArgs: {'name': item.clientName})}${item.phone != null && item.phone!.isNotEmpty ? " • ${item.phone}" : ""}',
                                style: TextStyle(
                                  color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF261019).withValues(alpha: 0.75)
                      : const Color(0xFFFFF1F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFFF43F5E).withValues(alpha: 0.35)
                        : const Color(0xFFFECDD3),
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.circleAlert,
                      color: isDark ? const Color(0xFFFB7185) : const Color(0xFFE11D48),
                      size: 15,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.reason,
                        style: TextStyle(
                          color: isDark ? const Color(0xFFFF859B) : const Color(0xFF9F1239),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              InkWell(
                onTap: isUnpaidSent || isUnpaidSending
                    ? null
                    : () {
                        HapticFeedback.mediumImpact();
                        onSendReminder(
                          clientId: item.clientId,
                          clientName: item.clientName,
                          ownerName: item.ownerName,
                          reason: item.reason,
                        );
                      },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: double.infinity,
                  height: 46,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isUnpaidSent
                          ? const [Color(0xFF10B981), Color(0xFF059669)]
                          : (isDark
                              ? const [Color(0xFFF43F5E), Color(0xFFBE123C)]
                              : const [Color(0xFFE11D48), Color(0xFFBE123C)]),
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (isUnpaidSent
                                ? const Color(0xFF10B981)
                                : const Color(0xFFF43F5E))
                            .withValues(alpha: isDark ? 0.35 : 0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isUnpaidSending) ...[
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'admin.payment_sending_btn'.tr(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ] else if (isUnpaidSent) ...[
                        const Icon(
                          LucideIcons.checkCheck,
                          size: 17,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'admin.payment_sent_btn'.tr(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ] else ...[
                        const Icon(
                          LucideIcons.bellRing,
                          size: 16,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'admin.payment_send_reminder_btn'.tr(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ],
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

class PaymentEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final AppThemeConfig currentTheme;

  const PaymentEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.currentTheme,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: currentTheme.isDark
                  ? [
                      const Color(0xFF0C2238).withValues(alpha: 0.90),
                      const Color(0xFF061424).withValues(alpha: 0.95),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.92),
                      const Color(0xFFF0F9FF).withValues(alpha: 0.88),
                    ],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: currentTheme.isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                  : const Color(0xFFBAE6FD),
              width: 1.2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: currentTheme.isDark
                        ? const [
                            Color(0xFF0EA5E9),
                            Color(0xFF0284C7),
                          ]
                        : const [
                            Color(0xFF0284C7),
                            Color(0xFF0369A1),
                          ],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (currentTheme.isDark
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF0284C7))
                          .withValues(alpha: currentTheme.isDark ? 0.40 : 0.22),
                      blurRadius: 16,
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(
                    icon,
                    size: 26,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: currentTheme.isDark ? Colors.white : const Color(0xFF0F172A),
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: currentTheme.isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B),
                  fontSize: 12.5,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

