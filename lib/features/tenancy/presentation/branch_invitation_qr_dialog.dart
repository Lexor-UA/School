import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_invitation_service.dart';

class BranchInvitationQrDialog extends ConsumerStatefulWidget {
  final String? initialBranchId;

  const BranchInvitationQrDialog({
    super.key,
    this.initialBranchId,
  });

  static Future<void> show(BuildContext context, {String? branchId}) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.75),
      builder: (_) => BranchInvitationQrDialog(initialBranchId: branchId),
    );
  }

  @override
  ConsumerState<BranchInvitationQrDialog> createState() => _BranchInvitationQrDialogState();
}

class _BranchInvitationQrDialogState extends ConsumerState<BranchInvitationQrDialog> {
  late String _selectedBranchId;
  bool _isCopied = false;

  @override
  void initState() {
    super.initState();
    final effective = ref.read(effectiveBranchProvider);
    _selectedBranchId = widget.initialBranchId ?? effective.id;
  }

  void _copyLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    HapticFeedback.mediumImpact();
    setState(() => _isCopied = true);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(LucideIcons.checkCircle2, color: Color(0xFF00E5FF), size: 18),
              const SizedBox(width: 8),
              Text(
                'tenancy.qr_dialog.link_copied_toast'.tr(),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF0F1E36),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 2),
        ),
      );
    }

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _isCopied = false);
    });
  }

  void _openFullScreenQr(BuildContext context, BranchInvitationDetails details) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.90),
      builder: (_) => Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Stack(
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(details.flag, style: const TextStyle(fontSize: 32)),
                          const SizedBox(width: 10),
                          Text(
                            details.branchName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        details.locationName,
                        style: const TextStyle(
                          color: Color(0xFF00E5FF),
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Large QR Card
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF00E5FF).withValues(alpha: 0.45),
                              blurRadius: 36,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        child: QrImageView(
                          data: details.registrationUrl,
                          version: QrVersions.auto,
                          size: 280.0,
                          backgroundColor: Colors.white,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: Color(0xFF0B192C),
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: Color(0xFF0B192C),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        details.getWelcomeMessage(context.locale.languageCode),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 16,
                right: 16,
                child: IconButton(
                  icon: const Icon(LucideIcons.x, color: Colors.white, size: 28),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;
    final details = BranchInvitationService.getInvitationDetails(_selectedBranchId);

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
      child: Center(
        child: SingleChildScrollView(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            constraints: const BoxConstraints(maxWidth: 440),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? [
                        const Color(0xFF132742),
                        const Color(0xFF0B192C),
                      ]
                    : [
                        Colors.white,
                        const Color(0xFFF0F9FF),
                      ],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF00E5FF).withValues(alpha: 0.35)
                    : const Color(0xFFBAE6FD),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.20 : 0.14),
                  blurRadius: 32,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top Row: Title, Pill & Close Button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.15 : 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                LucideIcons.qrCode,
                                color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'admin.qr_reception'.tr(),
                                    style: TextStyle(
                                      color: currentTheme.textPrimary,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    'admin.qr_reception_subtitle'.tr(),
                                    style: TextStyle(
                                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0C2238).withValues(alpha: 0.85)
                              : const Color(0xFFF0F9FF),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF00E5FF).withValues(alpha: 0.35)
                                : const Color(0xFFBAE6FD),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.15 : 0.08),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: IconButton(
                          icon: Icon(
                            LucideIcons.x,
                            color: isDark ? Colors.white70 : const Color(0xFF0284C7),
                            size: 17,
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            Navigator.of(context).pop();
                          },
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Dynamic Branch Toggle Pills (supports 2, 3, or N SaaS branches)
                  Builder(
                    builder: (context) {
                      final tenancyState = ref.watch(tenancyControllerProvider);
                      final currentUser = ref.watch(authControllerProvider);
                      final isLocked = currentUser != null &&
                          !currentUser.isOwnerOrSuperAdmin &&
                          currentUser.branchId.trim().isNotEmpty;
                      final branches = isLocked
                          ? tenancyState.availableBranches
                              .where((b) => b.id == currentUser.branchId)
                              .toList()
                          : tenancyState.availableBranches;
                      final lang = context.locale.languageCode;

                      if (branches.isEmpty) return const SizedBox.shrink();

                      Widget buildPill(dynamic b) {
                        final String bId = b.id as String;
                        final bool selected = _selectedBranchId == bId;
                        final String cityLabel = bId == 'kyiv'
                            ? 'branches.city_kyiv'.tr()
                            : (bId == 'vienna'
                                ? 'branches.city_vienna'.tr()
                                : b.localizedCity(lang) as String);
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedBranchId = bId);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                            decoration: BoxDecoration(
                              gradient: selected
                                  ? LinearGradient(
                                      colors: isDark
                                          ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                                          : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    )
                                  : null,
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: selected
                                    ? (isDark
                                        ? const Color(0xFF00E5FF).withValues(alpha: 0.70)
                                        : Colors.white.withValues(alpha: 0.45))
                                    : Colors.transparent,
                                width: 1.2,
                              ),
                              boxShadow: selected
                                  ? [
                                      BoxShadow(
                                        color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
                                            .withValues(alpha: isDark ? 0.25 : 0.22),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(b.flagEmoji as String, style: const TextStyle(fontSize: 14)),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      cityLabel,
                                      style: TextStyle(
                                        color: selected
                                            ? Colors.white
                                            : (isDark ? Colors.white60 : const Color(0xFF475569)),
                                        fontSize: 13,
                                        fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      if (branches.length <= 1) {
                        return const SizedBox.shrink();
                      }

                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(3.5),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : const Color(0xFFF0F9FF),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : const Color(0xFFBAE6FD),
                            width: 1.2,
                          ),
                        ),
                        child: branches.length <= 3
                            ? Row(
                                children: [
                                  for (int i = 0; i < branches.length; i++) ...[
                                    if (i > 0) const SizedBox(width: 4),
                                    Expanded(child: buildPill(branches[i])),
                                  ],
                                ],
                              )
                            : SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                physics: const BouncingScrollPhysics(),
                                child: Row(
                                  children: [
                                    for (int i = 0; i < branches.length; i++) ...[
                                      if (i > 0) const SizedBox(width: 6),
                                      SizedBox(width: 136, child: buildPill(branches[i])),
                                    ],
                                  ],
                                ),
                              ),
                      );
                    },
                  ),

                  const SizedBox(height: 18),

                  // Acrylic Desk Stand Card with QR
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F1E36)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF00E5FF).withValues(alpha: 0.30)
                            : const Color(0xFFBAE6FD),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.12 : 0.08),
                          blurRadius: 18,
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        // Branch Title and Location
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(details.flag, style: const TextStyle(fontSize: 22)),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                details.branchName,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: currentTheme.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          details.locationName,
                          style: TextStyle(
                            color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 2),
                        Builder(
                          builder: (context) {
                            final cleanedAddress =
                                DisplayFormatters.stripDuplicateVenueFromAddress(
                              address: details.address,
                              venueTitle: details.locationName,
                            );
                            if (cleanedAddress.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return Text(
                              cleanedAddress,
                              style: TextStyle(
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF64748B),
                                fontSize: 11.5,
                                height: 1.25,
                              ),
                              textAlign: TextAlign.center,
                            );
                          },
                        ),

                        const SizedBox(height: 16),

                        // QR Code inside glowing white container
                        GestureDetector(
                          onTap: () => _openFullScreenQr(context, details),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.15),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: QrImageView(
                              data: details.registrationUrl,
                              version: QrVersions.auto,
                              size: 184.0,
                              backgroundColor: Colors.white,
                              eyeStyle: const QrEyeStyle(
                                eyeShape: QrEyeShape.square,
                                color: Color(0xFF0B192C),
                              ),
                              dataModuleStyle: const QrDataModuleStyle(
                                dataModuleShape: QrDataModuleShape.square,
                                color: Color(0xFF0B192C),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 10),

                        Text(
                          'tenancy.qr_dialog.tap_fullscreen_hint'.tr(),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),

                        const SizedBox(height: 12),

                        // URL link pill
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : const Color(0xFFF0F9FF),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.10)
                                  : const Color(0xFFBAE6FD),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(LucideIcons.link, size: 13, color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)),
                              const SizedBox(width: 6),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.center,
                                  child: Text(
                                    details.registrationUrl,
                                    style: TextStyle(
                                      color: isDark ? currentTheme.textPrimary : const Color(0xFF0369A1),
                                      fontSize: 12,
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Harmonious Full-Width Vertical Action Stack (Equal 48px Height)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Primary Full Screen Button (Sapphire VIP CTA)
                      Container(
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isDark
                                ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                                : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF00E5FF).withValues(alpha: 0.70)
                                : Colors.white.withValues(alpha: 0.45),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.28 : 0.24),
                              blurRadius: 12,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            _openFullScreenQr(context, details);
                          },
                          icon: const Icon(LucideIcons.maximize2, size: 17, color: Colors.white),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'tenancy.qr_dialog.fullscreen_btn'.tr(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Secondary Copy Link Button
                      SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: isDark
                                ? Colors.white.withValues(alpha: 0.03)
                                : const Color(0xFFF0F9FF),
                            foregroundColor: _isCopied
                                ? const Color(0xFF10B981)
                                : (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7)),
                            side: BorderSide(
                              color: _isCopied
                                  ? const Color(0xFF10B981)
                                  : (isDark
                                      ? const Color(0xFF00E5FF).withValues(alpha: 0.55)
                                      : const Color(0xFFBAE6FD)),
                              width: 1.2,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            _copyLink(details.registrationUrl);
                          },
                          icon: Icon(
                            _isCopied ? LucideIcons.check : LucideIcons.copy,
                            size: 16,
                          ),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _isCopied ? 'tenancy.qr_dialog.copied_btn'.tr() : 'tenancy.qr_dialog.copy_link_btn'.tr(),
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
