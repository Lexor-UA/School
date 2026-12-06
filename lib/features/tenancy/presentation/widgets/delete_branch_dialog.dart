import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/tenancy/presentation/widgets/edit_branch_sheet.dart';

class DeleteBranchDialog extends ConsumerStatefulWidget {
  final Branch branch;

  const DeleteBranchDialog({
    super.key,
    required this.branch,
  });

  static Future<void> show(BuildContext context, Branch branch) {
    HapticFeedback.heavyImpact();
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => DeleteBranchDialog(branch: branch),
    );
  }

  @override
  ConsumerState<DeleteBranchDialog> createState() => _DeleteBranchDialogState();
}

class _DeleteBranchDialogState extends ConsumerState<DeleteBranchDialog> {
  bool _isConfirmed = false;
  bool _isLoading = false;

  Future<void> _handleDelete() async {
    if (!_isConfirmed || _isLoading) return;

    setState(() => _isLoading = true);

    try {
      await ref
          .read(tenancyControllerProvider.notifier)
          .deleteBranch(widget.branch.id);

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(LucideIcons.trash2, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'tenancy.branch_deleted_msg'.tr(namedArgs: {'name': widget.branch.name}),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error deleting branch: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'tenancy.delete_error_msg'.tr(
                namedArgs: {'error': 'common.retry'.tr()},
              ),
            ),
            backgroundColor: const Color(0xFFE11D48),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    final isProtected = widget.branch.isProtected || widget.branch.isSystemDefault;

    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF131C2E) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: isProtected
              ? Colors.amber.withValues(alpha: 0.3)
              : const Color(0xFFE11D48).withValues(alpha: 0.35),
          width: 1.5,
        ),
      ),
      contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Icon Header
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isProtected
                    ? Colors.amber.withValues(alpha: 0.15)
                    : const Color(0xFFE11D48).withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isProtected ? LucideIcons.shieldCheck : LucideIcons.alertTriangle,
                color: isProtected ? Colors.amber : const Color(0xFFFB7185),
                size: 32,
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Title
          Text(
            isProtected ? 'tenancy.branch_protected_title'.tr() : 'tenancy.delete_branch_title'.tr(),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),

          // Branch Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : const Color(0xFFCBD5E1),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(widget.branch.flagEmoji,
                    style: const TextStyle(fontSize: 20)),
                const SizedBox(width: 8),
                Text(
                  widget.branch.name,
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  ' (${widget.branch.city})',
                  style: TextStyle(
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (isProtected) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.lock, color: Colors.amber, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.branch.isSystemDefault
                          ? 'tenancy.system_default_branch_desc'.tr()
                          : 'tenancy.protected_branch_desc'.tr(),
                      style: TextStyle(
                        color: isDark
                            ? Colors.amber.shade200
                            : Colors.amber.shade900,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFE11D48).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFE11D48).withValues(alpha: 0.28),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'tenancy.delete_confirm_question'.tr(),
                    style: TextStyle(
                      color: isDark ? const Color(0xFFFB7185) : const Color(0xFFE11D48),
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'tenancy.delete_consequences'.tr(),
                    style: TextStyle(
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Checkbox confirmation
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => setState(() => _isConfirmed = !_isConfirmed),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Checkbox(
                        value: _isConfirmed,
                        activeColor: const Color(0xFFE11D48),
                        onChanged: (val) =>
                            setState(() => _isConfirmed = val ?? false),
                      ),
                      Expanded(
                        child: Text(
                          'tenancy.confirm_irreversible_delete'.tr(),
                          style: TextStyle(
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        if (isProtected && !widget.branch.isSystemDefault)
          TextButton.icon(
            icon: const Icon(LucideIcons.pencil, size: 16),
            label: Text('tenancy.disable_protection'.tr()),
            onPressed: () {
              Navigator.of(context).pop();
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (context) => EditBranchSheet(branch: widget.branch),
              );
            },
          ),
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: Text(
            'common.cancel'.tr(),
            style: TextStyle(
              color: isDark ? Colors.white60 : const Color(0xFF64748B),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (!isProtected)
          ElevatedButton.icon(
            icon: _isLoading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(LucideIcons.trash2, size: 16),
            label: Text('tenancy.delete_forever'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE11D48),
              foregroundColor: Colors.white,
              disabledBackgroundColor: const Color(0xFFE11D48).withValues(alpha: 0.30),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            onPressed: _isConfirmed && !_isLoading ? _handleDelete : null,
          ),
      ],
    );
  }
}
