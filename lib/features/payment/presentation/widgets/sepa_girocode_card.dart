import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';

/// Scannable EPC SEPA Credit Transfer QR (GiroCode) card for CitySwim Vienna.
///
/// Austrian & German banking apps (George, Erste Bank, Raiffeisen, N26, Revolut)
/// parse this EPC069-12 payload directly on camera scan to pre-fill IBAN, BIC,
/// amount in EUR, and payment purpose.
class SepaGirocodeCard extends StatelessWidget {
  final String beneficiaryName;
  final String iban;
  final String bic;
  final double amountEur;
  final String remittanceInfo;
  final bool isDark;
  final Color textPrimary;
  final Color textSecondary;

  const SepaGirocodeCard({
    super.key,
    required this.beneficiaryName,
    required this.iban,
    this.bic = 'BAWAATWW',
    required this.amountEur,
    required this.remittanceInfo,
    required this.isDark,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final payload = DisplayFormatters.buildEpcSepaQrPayload(
      beneficiaryName: beneficiaryName,
      iban: iban,
      bic: bic,
      amountEur: amountEur,
      remittanceInfo: remittanceInfo,
    );

    final accentColor =
        isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF082038) : const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.35 : 0.28),
          width: 1.2,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: QrImageView(
              data: payload,
              version: QrVersions.auto,
              size: 112,
              backgroundColor: Colors.white,
              errorCorrectionLevel: QrErrorCorrectLevel.M,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: Color(0xFF0F172A),
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: Color(0xFF0F172A),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.qrCode, size: 15, color: accentColor),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'payment.sepa_qr_title'.tr(),
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  'payment.sepa_qr_subtitle'.tr(),
                  style: TextStyle(
                    color: textSecondary,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Clipboard.setData(ClipboardData(text: payload));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('payment.sepa_qr_title'.tr()),
                        behavior: SnackBarBehavior.floating,
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'payment.sepa_qr_hint'.tr(),
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
