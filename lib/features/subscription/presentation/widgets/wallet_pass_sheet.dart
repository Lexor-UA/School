import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:swimming_school_app/core/services/screen_brightness_service.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:url_launcher/url_launcher.dart';

typedef WalletPassFetcher =
    Future<Map<String, dynamic>?> Function(Subscription sub);

/// Express QR Pass modal with automatic 100% screen brightness boost and
/// Apple Wallet / Google Wallet pass generation integration.
class WalletPassSheet extends ConsumerStatefulWidget {
  final Subscription sub;
  final String qrData;
  final WalletPassFetcher? walletPassFetcher;

  const WalletPassSheet({
    super.key,
    required this.sub,
    required this.qrData,
    this.walletPassFetcher,
  });

  static Future<void> show(
    BuildContext context, {
    required Subscription sub,
    required String qrData,
    WalletPassFetcher? walletPassFetcher,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WalletPassSheet(
        sub: sub,
        qrData: qrData,
        walletPassFetcher: walletPassFetcher,
      ),
    );
  }

  @override
  ConsumerState<WalletPassSheet> createState() => _WalletPassSheetState();
}

class _WalletPassSheetState extends ConsumerState<WalletPassSheet> {
  static const String _walletEndpoint =
      'https://europe-west1-city-swim.cloudfunctions.net/generateWalletPass';

  int? _brightnessToken;
  bool _isRequestingWallet = false;
  String? _inlineNotice;

  bool get _isApplePlatform =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void initState() {
    super.initState();
    _brightnessToken = ScreenBrightnessService.instance.acquireBoost();
  }

  @override
  void dispose() {
    final token = _brightnessToken;
    if (token != null) {
      ScreenBrightnessService.instance.releaseBoost(token);
    }
    super.dispose();
  }

  Future<void> _handleWalletTap() async {
    if (_isRequestingWallet) return;
    HapticFeedback.lightImpact();
    setState(() {
      _isRequestingWallet = true;
      _inlineNotice = null;
    });

    try {
      Map<String, dynamic>? payload;
      if (widget.walletPassFetcher != null) {
        payload = await widget.walletPassFetcher!(widget.sub);
      } else if (Firebase.apps.isNotEmpty) {
        final fbUser = FirebaseAuth.instance.currentUser;
        if (fbUser != null) {
          final idToken = await fbUser.getIdToken().timeout(
            const Duration(seconds: 4),
          );
          final response = await http
              .post(
                Uri.parse(_walletEndpoint),
                headers: {
                  'Content-Type': 'application/json',
                  'Authorization': 'Bearer $idToken',
                },
                body: jsonEncode({
                  'subscriptionId': widget.sub.id,
                  'platform': _isApplePlatform ? 'apple' : 'google',
                }),
              )
              .timeout(const Duration(seconds: 4));

          if (response.statusCode >= 200 && response.statusCode < 300) {
            final decoded = jsonDecode(response.body);
            if (decoded is Map<String, dynamic>) {
              payload = decoded;
            } else if (decoded is Map) {
              payload = Map<String, dynamic>.from(decoded);
            }
          }
        }
      }

      if (!mounted) return;
      final status = payload?['status']?.toString();
      final saveUrl = payload?['saveUrl']?.toString();
      if (status == 'ready' && saveUrl != null && saveUrl.isNotEmpty) {
        final uri = Uri.tryParse(saveUrl);
        if (uri != null) {
          setState(() => _inlineNotice = 'wallet.wallet_ready_opening'.tr());
          await launchUrl(uri, mode: LaunchMode.externalApplication);
          return;
        }
      }

      setState(() => _inlineNotice = 'wallet.wallet_quick_pass_fallback'.tr());
    } catch (_) {
      if (!mounted) return;
      setState(() => _inlineNotice = 'wallet.wallet_quick_pass_fallback'.tr());
    } finally {
      if (mounted) {
        setState(() => _isRequestingWallet = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    final sub = widget.sub;
    final langCode = context.locale.languageCode;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final accent = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);

    final serviceLabel =
        (sub.serviceName != null && sub.serviceName!.trim().isNotEmpty)
        ? SubscriptionPackageCatalog.localizeServiceName(
            sub.serviceName!,
            langCode,
          )
        : null;
    final validUntil = sub.expiryDate != null
        ? DateFormat('dd.MM.yyyy').format(sub.expiryDate!)
        : 'parent.unlimited'.tr();
    final safeTotal = sub.totalClasses > 0
        ? sub.totalClasses
        : sub.remainingClasses;

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: screenHeight * 0.90,
          ),
          child: Container(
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
                    : const [Colors.white, Color(0xFFF0F9FF)],
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                    : const Color(0xFFBAE6FD),
                width: 1.2,
              ),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
                            : Colors.black12,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.16 : 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          LucideIcons.wallet,
                          color: accent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'wallet.pass_sheet_title'.tr(),
                          style: TextStyle(
                            color: themeConfig.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          LucideIcons.x,
                          color: themeConfig.textSecondary,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(
                        0xFFF59E0B,
                      ).withValues(alpha: isDark ? 0.16 : 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.42),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.sun,
                          size: 16,
                          color: isDark
                              ? const Color(0xFFFBBF24)
                              : const Color(0xFFD97706),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'wallet.brightness_boost_active'.tr(),
                            style: TextStyle(
                              color: isDark
                                  ? const Color(0xFFFDE68A)
                                  : const Color(0xFF92400E),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: isDark ? 0.25 : 0.18),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: QrImageView(
                      data: widget.qrData,
                      version: QrVersions.auto,
                      size: 210,
                      backgroundColor: Colors.white,
                    ),
                  ),
                  if (serviceLabel != null && serviceLabel.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      serviceLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: themeConfig.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Column(
                      children: [
                        _buildInfoRow(
                          label: 'wallet.pass_holder_label'.tr(),
                          value: sub.ownerName ?? 'parent.client_fallback'.tr(),
                          themeConfig: themeConfig,
                        ),
                        Divider(
                          height: 16,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : const Color(0xFFE2E8F0),
                        ),
                        _buildInfoRow(
                          label: 'wallet.pass_remaining_label'.tr(),
                          value: '${sub.remainingClasses} / $safeTotal',
                          themeConfig: themeConfig,
                          valueColor: accent,
                        ),
                        Divider(
                          height: 16,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : const Color(0xFFE2E8F0),
                        ),
                        _buildInfoRow(
                          label: 'wallet.pass_valid_until_label'.tr(),
                          value: validUntil,
                          themeConfig: themeConfig,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_inlineNotice != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(LucideIcons.info, size: 16, color: accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _inlineNotice!,
                              style: TextStyle(
                                color: themeConfig.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ] else
                    const SizedBox(height: 4),
                  Material(
                    color: Colors.transparent,
                    child: SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: _isRequestingWallet
                            ? null
                            : _handleWalletTap,
                        icon: _isRequestingWallet
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                _isApplePlatform
                                    ? LucideIcons.smartphone
                                    : LucideIcons.walletCards,
                                color: Colors.white,
                                size: 20,
                              ),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _isApplePlatform
                                ? 'wallet.apple_wallet_btn'.tr()
                                : 'wallet.google_wallet_btn'.tr(),
                            maxLines: 1,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F172A),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(
                              color: accent.withValues(alpha: 0.45),
                              width: 1.1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required String label,
    required String value,
    required AppThemeConfig themeConfig,
    Color? valueColor,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: themeConfig.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: valueColor ?? themeConfig.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}
