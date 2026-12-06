import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_freeze_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/shared/utils/app_snack_bar.dart';

class AdminFreezeRequestsSection extends ConsumerStatefulWidget {
  final List<SubscriptionFreezeRequest>? overrideRequests;

  const AdminFreezeRequestsSection({super.key, this.overrideRequests});

  @override
  ConsumerState<AdminFreezeRequestsSection> createState() =>
      _AdminFreezeRequestsSectionState();
}

class _AdminFreezeRequestsSectionState
    extends ConsumerState<AdminFreezeRequestsSection> {
  final Map<String, int> _dayOverrides = <String, int>{};
  final Set<String> _busyIds = <String>{};

  int _daysFor(SubscriptionFreezeRequest req) =>
      _dayOverrides[req.id] ?? req.requestedDays.clamp(3, 30);

  void _stepDays(SubscriptionFreezeRequest req, int delta) {
    HapticFeedback.selectionClick();
    final next = (_daysFor(req) + delta).clamp(3, 30);
    setState(() {
      _dayOverrides[req.id] = next;
    });
  }

  Future<void> _approve(SubscriptionFreezeRequest req) async {
    if (_busyIds.contains(req.id)) return;
    HapticFeedback.mediumImpact();
    setState(() => _busyIds.add(req.id));
    final days = _daysFor(req);
    final adminId = ref.read(authControllerProvider)?.id ?? 'admin';
    try {
      await SubscriptionFreezeService.approveFreezeRequest(
        request: req,
        approvedDays: days,
        adminId: adminId,
        notifTitle: 'freeze.notif_approved_title'.tr(),
        notifBodyBuilder: (newExpiry) => 'freeze.notif_approved_body'.tr(
          namedArgs: {
            'service': req.serviceName,
            'days': '$days',
            'date': DateFormat('dd.MM.yyyy').format(newExpiry),
          },
        ),
      );
      if (!mounted) return;
      AppSnackBar.showSuccess(
        context,
        'freeze.admin_approved_toast'.tr(namedArgs: {'days': '$days'}),
      );
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showError(context, 'common.retry'.tr());
    } finally {
      if (mounted) {
        setState(() => _busyIds.remove(req.id));
      }
    }
  }

  Future<void> _reject(SubscriptionFreezeRequest req) async {
    if (_busyIds.contains(req.id)) return;
    HapticFeedback.lightImpact();
    setState(() => _busyIds.add(req.id));
    final adminId = ref.read(authControllerProvider)?.id ?? 'admin';
    try {
      await SubscriptionFreezeService.rejectFreezeRequest(
        request: req,
        adminId: adminId,
        notifTitle: 'freeze.notif_rejected_title'.tr(),
        notifBody: 'freeze.notif_rejected_body'.tr(
          namedArgs: {'service': req.serviceName},
        ),
      );
      if (!mounted) return;
      AppSnackBar.showInfo(context, 'freeze.admin_rejected_toast'.tr());
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showError(context, 'common.retry'.tr());
    } finally {
      if (mounted) {
        setState(() => _busyIds.remove(req.id));
      }
    }
  }

  void _showPhotoDialog(BuildContext context, String photoBase64, bool isDark) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? const Color(0xFF0A1D33) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(
                  base64Decode(photoBase64),
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text('parent.close'.tr()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final requests = widget.overrideRequests ??
        (ref.watch(adminPendingFreezeRequestsProvider).value ??
            const <SubscriptionFreezeRequest>[]);
    if (requests.isEmpty) {
      return const SizedBox.shrink();
    }

    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;
    final accent = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final langCode = context.locale.languageCode;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: currentTheme.accentGradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                LucideIcons.snowflake,
                color: Colors.white,
                size: 17,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'freeze.admin_section_title'.tr(),
                style: TextStyle(
                  color: currentTheme.textPrimary,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: accent.withValues(alpha: 0.45)),
              ),
              child: Text(
                'freeze.admin_badge_count'.tr(
                  namedArgs: {'count': '${requests.length}'},
                ),
                style: TextStyle(
                  color: accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...requests.map((req) {
          final isBusy = _busyIds.contains(req.id);
          final adjustedDays = _daysFor(req);
          final serviceLabel = req.serviceName.trim().isNotEmpty
              ? SubscriptionPackageCatalog.localizeServiceName(
                  req.serviceName,
                  langCode,
                )
              : 'parent.my_subscription'.tr();
          final ownerLabel = req.ownerName.trim().isNotEmpty
              ? req.ownerName
              : 'parent.client_fallback'.tr();

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [Color(0xFF0B2238), Color(0xFF07192C)]
                    : const [Colors.white, Color(0xFFF0F9FF)],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                    : const Color(0xFFBAE6FD),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  serviceLabel,
                  style: TextStyle(
                    color: currentTheme.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'freeze.admin_item_subtitle'.tr(
                    namedArgs: {'owner': ownerLabel, 'days': '$adjustedDays'},
                  ),
                  style: TextStyle(
                    color: currentTheme.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (req.reason != null && req.reason!.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    req.reason!.trim(),
                    style: TextStyle(
                      color: currentTheme.textSecondary,
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
                if (req.photoBase64 != null && req.photoBase64!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: () =>
                        _showPhotoDialog(context, req.photoBase64!, isDark),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.14 : 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: accent.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.fileImage, size: 14, color: accent),
                          const SizedBox(width: 6),
                          Text(
                            'freeze.admin_view_photo'.tr(),
                            style: TextStyle(
                              color: accent,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            constraints: const BoxConstraints(
                              minWidth: 30,
                              minHeight: 30,
                            ),
                            padding: EdgeInsets.zero,
                            icon: Icon(
                              LucideIcons.minus,
                              size: 15,
                              color: currentTheme.textPrimary,
                            ),
                            onPressed: isBusy
                                ? null
                                : () => _stepDays(req, -1),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              'freeze.admin_days_label'.tr(
                                namedArgs: {'days': '$adjustedDays'},
                              ),
                              style: TextStyle(
                                color: currentTheme.textPrimary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            constraints: const BoxConstraints(
                              minWidth: 30,
                              minHeight: 30,
                            ),
                            padding: EdgeInsets.zero,
                            icon: Icon(
                              LucideIcons.plus,
                              size: 15,
                              color: currentTheme.textPrimary,
                            ),
                            onPressed: isBusy ? null : () => _stepDays(req, 1),
                          ),
                        ],
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: ElevatedButton(
                        onPressed: isBusy ? null : () => _approve(req),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'freeze.admin_approve_btn'.tr(),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: OutlinedButton(
                        onPressed: isBusy ? null : () => _reject(req),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFF43F5E),
                          side: BorderSide(
                            color: const Color(
                              0xFFF43F5E,
                            ).withValues(alpha: 0.55),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'freeze.admin_reject_btn'.tr(),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 18),
      ],
    );
  }
}
