import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/tenancy/presentation/branch_invitation_qr_dialog.dart';

class BranchInvitationQrButton extends ConsumerWidget {
  final String? branchId;

  const BranchInvitationQrButton({
    super.key,
    this.branchId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          BranchInvitationQrDialog.show(context, branchId: branchId);
        },
        borderRadius: BorderRadius.circular(isDark ? 14 : 18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? [
                      const Color(0xFF38BDF8).withValues(alpha: 0.16),
                      const Color(0xFF0EA5E9).withValues(alpha: 0.10),
                    ]
                  : const [
                      Color(0xFFFAFDFF),
                      Color(0xFFEEF7FF),
                    ],
            ),
            borderRadius: BorderRadius.circular(isDark ? 14 : 18),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.36)
                  : Colors.white.withValues(alpha: 0.96),
              width: isDark ? 1.1 : 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.16 : 0.10),
                blurRadius: isDark ? 8 : 12,
                offset: Offset(0, isDark ? 2 : 3),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(4.5),
                decoration: BoxDecoration(
                  gradient: isDark
                      ? null
                      : const LinearGradient(
                          colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                  color: isDark ? const Color(0xFF38BDF8) : null,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  LucideIcons.qrCode,
                  size: 13,
                  color: isDark ? const Color(0xFF0B192C) : Colors.white,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                'admin.qr_reception'.tr(),
                style: TextStyle(
                  color: currentTheme.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
