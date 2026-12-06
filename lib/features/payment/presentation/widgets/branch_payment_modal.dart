import 'dart:async';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/payment/models/branch_payment_config.dart';
import 'package:swimming_school_app/features/payment/models/payment_receipt.dart';
import 'package:swimming_school_app/features/payment/presentation/widgets/sepa_girocode_card.dart';
import 'package:swimming_school_app/features/payment/services/branch_payment_service.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_invitation_service.dart';

/// Преміальний модальний діалог тестової оплати абонемента за ТЗ (Етап 9)
/// Гарантує повну ізоляцію шлюзів (LiqPay для Києва, Stripe для Відня)
/// у безпечному тестовому режимі без реальних списувань коштів.
class BranchPaymentModal extends ConsumerStatefulWidget {
  final SubscriptionPackage package;
  final String clientId;
  final String clientName;
  final String? childId;
  final String? childName;
  final VoidCallback? onPaymentSuccess;

  const BranchPaymentModal({
    super.key,
    required this.package,
    required this.clientId,
    required this.clientName,
    this.childId,
    this.childName,
    this.onPaymentSuccess,
  });

  static Future<PaymentReceipt?> show({
    required BuildContext context,
    required SubscriptionPackage package,
    required String clientId,
    required String clientName,
    String? childId,
    String? childName,
    VoidCallback? onPaymentSuccess,
  }) {
    return showModalBottomSheet<PaymentReceipt>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BranchPaymentModal(
        package: package,
        clientId: clientId,
        clientName: clientName,
        childId: childId,
        childName: childName,
        onPaymentSuccess: onPaymentSuccess,
      ),
    );
  }

  @override
  ConsumerState<BranchPaymentModal> createState() => _BranchPaymentModalState();
}

class _BranchPaymentModalState extends ConsumerState<BranchPaymentModal>
    with WidgetsBindingObserver {
  bool _isProcessing = false;
  String? _errorMessage;
  PaymentReceipt? _completedReceipt;
  String? _activeLiqPayOrderId;
  String? _activeCheckoutUrl;
  bool _hasLaunchedCheckout = false;
  bool _preferManualIbanInKyiv = false;
  StreamSubscription<Map<String, dynamic>?>? _liqPayOrderSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _liqPayOrderSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _activeLiqPayOrderId != null &&
        _completedReceipt == null) {
      ref
          .read(branchPaymentServiceProvider)
          .requestLiqPayOrderStatusCheck(_activeLiqPayOrderId!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;
    final tenancyState = ref.watch(tenancyControllerProvider);
    final activeBranch = tenancyState.effectiveBranch;
    final liveConfigAsync = ref.watch(branchPaymentConfigStreamProvider(widget.package.branchId));
    final paymentConfig = liveConfigAsync.value ??
        ref.watch(branchPaymentServiceProvider).getPaymentConfig(widget.package.branchId);

    final mediaQuery = MediaQuery.of(context);
    final bottomPadding = math.max(mediaQuery.padding.bottom, 16.0) +
        (mediaQuery.viewInsets.bottom > 0 ? mediaQuery.viewInsets.bottom : 16.0);

    return Container(
      constraints: BoxConstraints(
        maxHeight: mediaQuery.size.height * 0.92,
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: bottomPadding,
      ),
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
              : const [
                  Colors.white,
                  Color(0xFFF0F9FF),
                ],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
              : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.50 : 0.20),
            blurRadius: 30,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_completedReceipt == null) ...[
            _buildCheckoutStickyHeader(context, currentTheme, isDark, paymentConfig),
            const SizedBox(height: 12),
          ],
          Flexible(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: _completedReceipt != null
                  ? _buildReceiptView(context, _completedReceipt!, currentTheme, isDark)
                  : _buildCheckoutView(context, currentTheme, isDark, activeBranch, paymentConfig),
            ),
          ),
        ],
      ),
    );
  }

  String _resolveBranchTitle(BuildContext context, dynamic branchObj) {
    if (widget.package.branchId == 'vienna' || widget.package.branchId == 'kyiv') {
      return DisplayFormatters.localizedCitySwimBranchTitle(
        widget.package.branchId,
        context.locale.languageCode,
      );
    }
    if (branchObj != null) {
      final name = branchObj.name.toString();
      return name.toLowerCase().startsWith('cityswim') ? name : 'CitySwim $name';
    }
    return 'CitySwim ${widget.package.branchId}';
  }

  Widget _buildCheckoutStickyHeader(
    BuildContext context,
    dynamic currentTheme,
    bool isDark,
    BranchPaymentConfig paymentConfig,
  ) {
    final tenancyState = ref.read(tenancyControllerProvider);
    final branchObj = tenancyState.availableBranches
            .where((b) => b.id == widget.package.branchId)
            .firstOrNull ??
        BranchInvitationService.getRegisteredBranch(widget.package.branchId);
    final isVienna = widget.package.branchId == 'vienna';
    final canUseOnlineLiqPay = widget.package.branchId == 'kyiv' &&
        paymentConfig.provider.toLowerCase() == 'liqpay';
    final useOnlineLiqPay = canUseOnlineLiqPay && !_preferManualIbanInKyiv;
    final isBankTransferBranch = !useOnlineLiqPay;
    final branchFlag = branchObj?.flagEmoji ?? (isVienna ? '🇦🇹' : '🇺🇦');
    final branchTitle = _resolveBranchTitle(context, branchObj);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Container(
            width: 44,
            height: 4.5,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : Colors.black12,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F2640) : const Color(0xFFE8F4FD),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: currentTheme.accentPrimary.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(branchFlag, style: const TextStyle(fontSize: 16)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          branchTitle,
                          maxLines: 1,
                          style: TextStyle(
                            color: currentTheme.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isBankTransferBranch
                      ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: 0.15)
                      : const Color(0xFF10B981).withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isBankTransferBranch
                        ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: 0.4)
                        : const Color(0xFF10B981).withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isBankTransferBranch ? LucideIcons.landmark : LucideIcons.zap,
                      color: isBankTransferBranch
                          ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                          : (isDark ? const Color(0xFF34D399) : const Color(0xFF059669)),
                      size: 14,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          isBankTransferBranch ? 'payment.bank_transfer_badge'.tr() : 'payment.liqpay_instant_badge'.tr(),
                          maxLines: 1,
                          style: TextStyle(
                            color: isBankTransferBranch
                                ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                : (isDark ? const Color(0xFF34D399) : const Color(0xFF059669)),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).pop();
              },
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  LucideIcons.x,
                  size: 16,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCheckoutView(
    BuildContext context,
    dynamic currentTheme,
    bool isDark,
    dynamic activeBranch,
    BranchPaymentConfig paymentConfig,
  ) {
    final isVienna = widget.package.branchId == 'vienna';
    final branchTitle = _resolveBranchTitle(context, activeBranch);
    final canUseOnlineLiqPay = widget.package.branchId == 'kyiv' &&
        paymentConfig.provider.toLowerCase() == 'liqpay';
    final useOnlineLiqPay = canUseOnlineLiqPay && !_preferManualIbanInKyiv;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [

        // Package Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const [
                      Color(0xFF0C2642),
                      Color(0xFF071B30),
                    ]
                  : const [
                      Color(0xFFF0F9FF),
                      Colors.white,
                    ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.28) : const Color(0xFFBAE6FD),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.05),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      widget.package.getLocalizedName(context.locale.languageCode),
                      style: TextStyle(
                        color: isDark ? Colors.white : currentTheme.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    widget.package.formatLocalizedPrice(context.locale.languageCode),
                    style: TextStyle(
                      color: isDark ? const Color(0xFF38BDF8) : currentTheme.accentPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      shadows: isDark
                          ? [
                              Shadow(
                                color: const Color(0xFF38BDF8).withValues(alpha: 0.5),
                                blurRadius: 10,
                              ),
                            ]
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _buildMetaBadge(
                    icon: LucideIcons.calendar,
                    text: _formatClassesCount(widget.package.classes),
                    currentTheme: currentTheme,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                  _buildMetaBadge(
                    icon: LucideIcons.clock,
                    text: 'payment.days_count'.tr(args: ['${widget.package.validityDays}']),
                    currentTheme: currentTheme,
                    isDark: isDark,
                  ),
                  if (widget.childName != null) ...[
                    const SizedBox(width: 8),
                    _buildMetaBadge(
                      icon: LucideIcons.user,
                      text: widget.childName!,
                      currentTheme: currentTheme,
                      isDark: isDark,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        if (canUseOnlineLiqPay) ...[
          Container(
            padding: const EdgeInsets.all(4),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF071A2E) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: 0.22)
                    : const Color(0xFFCBD5E1),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _preferManualIbanInKyiv = false);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        gradient: !_preferManualIbanInKyiv
                            ? const LinearGradient(
                                colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                              )
                            : null,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            'payment.mode_liqpay_online'.tr(),
                            style: TextStyle(
                              color: !_preferManualIbanInKyiv
                                  ? Colors.white
                                  : (isDark ? Colors.white70 : const Color(0xFF475569)),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _preferManualIbanInKyiv = true);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        gradient: _preferManualIbanInKyiv
                            ? const LinearGradient(
                                colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                              )
                            : null,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            'payment.mode_iban_transfer'.tr(),
                            style: TextStyle(
                              color: _preferManualIbanInKyiv
                                  ? Colors.white
                                  : (isDark ? Colors.white70 : const Color(0xFF475569)),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Checkout content: LiqPay Online for Kyiv, Bank Transfer for Vienna & IBAN mode
        if (useOnlineLiqPay)
          _buildKyivLiqPaySection(context, currentTheme, isDark, paymentConfig)
        else ...[
          // Bank Requisites Pod (Vienna & Custom SaaS Branches)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [
                        Color(0xFF071A2E),
                        Color(0xFF041220),
                      ]
                    : const [
                        Color(0xFFF8FAFC),
                        Color(0xFFF0F9FF),
                      ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.28) : const Color(0xFFBAE6FD),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          LucideIcons.landmark,
                          size: 16,
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isVienna ? 'payment.vienna_requisites_title'.tr() : 'payment.requisites_title'.tr(),
                            style: TextStyle(
                              color: currentTheme.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            isVienna ? 'payment.vienna_requisites_subtitle'.tr() : 'payment.requisites_subtitle'.tr(),
                            style: TextStyle(
                              color: currentTheme.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Requisite fields with individual copy actions
                _buildRequisiteItem(
                  label: 'payment.recipient_label'.tr(),
                  value: (paymentConfig.legalEntityDetails['companyName'] ?? '').trim().isNotEmpty
                      ? paymentConfig.legalEntityDetails['companyName']!
                      : (isVienna ? 'Andrii Forys' : branchTitle),
                  icon: LucideIcons.userCheck,
                  context: context,
                  currentTheme: currentTheme,
                  isDark: isDark,
                ),
                const SizedBox(height: 8),
                _buildRequisiteItem(
                  label: 'IBAN',
                  value: (paymentConfig.legalEntityDetails['iban'] ?? '').trim().isNotEmpty
                      ? paymentConfig.legalEntityDetails['iban']!
                      : (isVienna
                          ? 'AT891400000910262955'
                          : (widget.package.branchId == 'kyiv' ? 'UA903052990000026002015019742' : '—')),
                  icon: LucideIcons.creditCard,
                  isMonospace: true,
                  isHighlight: true,
                  isIban: true,
                  context: context,
                  currentTheme: currentTheme,
                  isDark: isDark,
                ),
                if ((paymentConfig.legalEntityDetails['taxId'] ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _buildRequisiteItem(
                    label: (paymentConfig.legalEntityDetails['taxIdLabel'] ?? '').trim().isNotEmpty
                        ? paymentConfig.legalEntityDetails['taxIdLabel']!
                        : BranchPaymentConfig.defaultTaxIdLabelForCountry(
                            paymentConfig.legalEntityDetails['country'] ?? (isVienna ? 'AT' : 'UA'),
                          ),
                    value: paymentConfig.legalEntityDetails['taxId']!,
                    icon: LucideIcons.fileText,
                    context: context,
                    currentTheme: currentTheme,
                    isDark: isDark,
                  ),
                ],
                if ((paymentConfig.legalEntityDetails['bankName'] ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _buildRequisiteItem(
                    label: 'payment.bank_label'.tr(),
                    value: paymentConfig.legalEntityDetails['bankName']!,
                    icon: LucideIcons.landmark,
                    context: context,
                    currentTheme: currentTheme,
                    isDark: isDark,
                  ),
                ],
                const SizedBox(height: 8),
                _buildRequisiteItem(
                  label: 'payment.amount_to_pay_label'.tr(),
                  value: widget.package.formatLocalizedPrice(context.locale.languageCode),
                  icon: LucideIcons.coins,
                  isHighlight: true,
                  context: context,
                  currentTheme: currentTheme,
                  isDark: isDark,
                ),
                const SizedBox(height: 8),
                _buildRequisiteItem(
                  label: 'payment.payment_purpose_label'.tr(),
                  value: _buildPaymentPurposeValue(isVienna),
                  icon: LucideIcons.messageSquare,
                  context: context,
                  currentTheme: currentTheme,
                  isDark: isDark,
                ),
                const SizedBox(height: 14),

                // Button: Copy all requisites
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _copyAllRequisites(context, paymentConfig, isVienna),
                    icon: Icon(
                      LucideIcons.copy,
                      size: 15,
                      color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                    ),
                    label: Text(
                      'payment.copy_all_requisites'.tr(),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      side: BorderSide(
                        color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.35) : const Color(0xFFBAE6FD),
                      ),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Vienna Scannable EPC SEPA GiroCode QR & Hinweis Banner
          if (isVienna) ...[
            SepaGirocodeCard(
              beneficiaryName: (paymentConfig.legalEntityDetails['companyName'] ?? '').trim().isNotEmpty
                  ? paymentConfig.legalEntityDetails['companyName']!
                  : 'Andrii Forys',
              iban: (paymentConfig.legalEntityDetails['iban'] ?? '').trim().isNotEmpty
                  ? paymentConfig.legalEntityDetails['iban']!
                  : 'AT891400000910262955',
              bic: (paymentConfig.legalEntityDetails['bic'] ?? '').trim().isNotEmpty
                  ? paymentConfig.legalEntityDetails['bic']!
                  : 'BAWAATWW',
              amountEur: widget.package.price.toDouble(),
              remittanceInfo: _buildPaymentPurposeValue(isVienna),
              isDark: isDark,
              textPrimary: currentTheme.textPrimary,
              textSecondary: currentTheme.textSecondary,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.45 : 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1.5),
                    child: Icon(LucideIcons.triangleAlert, color: Color(0xFFF59E0B), size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'payment.vienna_hinweis_title'.tr(),
                          style: TextStyle(
                            color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'payment.vienna_hinweis_desc'.tr(),
                          style: TextStyle(
                            color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF78350F),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.32,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],

          // Information banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF082238) : currentTheme.accentPrimary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.30) : currentTheme.accentPrimary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.info, color: isDark ? const Color(0xFF38BDF8) : currentTheme.accentPrimary, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'payment.bank_transfer_info_banner'.tr(),
                    style: TextStyle(
                      color: isDark ? const Color(0xFFE2E8F0) : currentTheme.textPrimary,
                      fontSize: 12,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Error display if payment failed
          if (_errorMessage != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.20 : 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.55 : 0.40),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.20 : 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.alertCircle, color: Color(0xFFEF4444), size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(
                        color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                  ),
                ],
              ),
            ).animate().fadeIn(duration: 250.ms).shake(duration: 350.ms, hz: 4),
          ],

          // Action Button: "Я оплатив(ла) за реквізитами"
          Container(
            width: double.infinity,
            height: 52,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [Color(0xFF0E2E50), Color(0xFF081C32)]
                    : const [Color(0xFF0284C7), Color(0xFF0369A1)],
              ),
              border: Border.all(
                color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.65) : Colors.white.withValues(alpha: 0.35),
                width: 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.30 : 0.20),
                  blurRadius: 18,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ElevatedButton(
              onPressed: _isProcessing ? null : () => _handlePayment(paymentConfig),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                disabledBackgroundColor: Colors.transparent,
                disabledForegroundColor: Colors.white60,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _isProcessing
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        color: isDark ? const Color(0xFF38BDF8) : Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.sendHorizontal,
                            color: isDark ? const Color(0xFF38BDF8) : Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'payment.i_have_paid_btn'.tr(),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ],
        const SizedBox(height: 10),

        // Cancel / Pay later button
        Center(
          child: TextButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            child: Text(
              'payment.pay_later_btn'.tr(),
              style: TextStyle(
                color: currentTheme.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRequisiteItem({
    required String label,
    required String value,
    required IconData icon,
    bool isMonospace = false,
    bool isHighlight = false,
    bool isIban = false,
    required BuildContext context,
    required dynamic currentTheme,
    required bool isDark,
  }) {
    final displayValue = isIban ? DisplayFormatters.formatIbanDisplay(value) : value;
    final copyValue = isIban ? DisplayFormatters.stripIbanSpaces(value) : value;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C243C).withValues(alpha: 0.60) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isHighlight
              ? (isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.45) : const Color(0xFF38BDF8))
              : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)),
          width: isHighlight ? 1.2 : 0.8,
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 15,
            color: isHighlight
                ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 1),
                SelectableText(
                  displayValue,
                  style: TextStyle(
                    color: isHighlight
                        ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                        : (isDark ? Colors.white : currentTheme.textPrimary),
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    fontFamily: isMonospace ? 'monospace' : null,
                    letterSpacing: isMonospace ? 0.6 : null,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'common.copy'.tr(),
            icon: Icon(
              LucideIcons.copy,
              size: 15,
              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
            ),
            onPressed: () {
              HapticFeedback.lightImpact();
              Clipboard.setData(ClipboardData(text: copyValue));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('payment.copied_field_msg'.tr(args: [label, copyValue])),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  duration: const Duration(seconds: 1),
                ),
              );
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          ),
        ],
      ),
    );
  }

  String _buildPaymentPurposeValue(bool isVienna) {
    final swimmerName = (widget.childName != null && widget.childName!.trim().isNotEmpty)
        ? widget.childName!.trim()
        : widget.clientName.trim();
    if (isVienna) {
      final courseNameDe = widget.package.getLocalizedName('de');
      final unitsDe = widget.package.classes == 1
          ? '1 Einheit'
          : '${widget.package.classes} Einheiten';
      return '$swimmerName, Schwimmkurs ($courseNameDe • $unitsDe) – HappyLand Klosterneuburg';
    }
    return DisplayFormatters.sanitizePaymentPurpose(
      'payment.payment_purpose_value'.tr(args: [
        widget.package.getLocalizedName(context.locale.languageCode),
        swimmerName,
      ]),
    );
  }

  void _copyAllRequisites(BuildContext context, BranchPaymentConfig config, bool isVienna) {
    HapticFeedback.mediumImpact();
    final purpose = _buildPaymentPurposeValue(isVienna);
    final recipient = config.legalEntityDetails['companyName'] ?? (isVienna ? 'Andrii Forys' : '');
    final iban = config.legalEntityDetails['iban'] ?? (isVienna ? 'AT891400000910262955' : '');
    final taxId = (config.legalEntityDetails['taxId'] ?? '').trim();
    final bankName = (config.legalEntityDetails['bankName'] ?? '').trim();

    final text = StringBuffer()
      ..writeln('${'payment.recipient_label'.tr()}: $recipient')
      ..writeln('IBAN: $iban');
    if (taxId.isNotEmpty) {
      text.writeln('${config.legalEntityDetails['taxIdLabel'] ?? (isVienna ? 'UID-Nummer' : 'ЄДРПОУ')}: $taxId');
    }
    if (bankName.isNotEmpty) {
      text.writeln('${'payment.bank_label'.tr()}: $bankName');
    }
    text
      ..writeln('${'payment.amount_to_pay_label'.tr()}: ${widget.package.formatLocalizedPrice(context.locale.languageCode)}')
      ..writeln('${'payment.payment_purpose_label'.tr()}: $purpose');

    Clipboard.setData(ClipboardData(text: text.toString().trim()));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('payment.all_requisites_copied'.tr()),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Widget _buildMetaBadge({
    required IconData icon,
    required String text,
    required dynamic currentTheme,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F3152) : const Color(0xFFE0F2FE),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.25) : const Color(0xFFBAE6FD),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: isDark ? const Color(0xFF38BDF8) : currentTheme.accentPrimary),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              color: isDark ? const Color(0xFFE2E8F0) : currentTheme.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKyivLiqPaySection(
    BuildContext context,
    dynamic currentTheme,
    bool isDark,
    BranchPaymentConfig paymentConfig,
  ) {
    final isWaitingForLiqPay = _activeLiqPayOrderId != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // LiqPay Checkout Pod
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const [
                      Color(0xFF071A2E),
                      Color(0xFF041220),
                    ]
                  : const [
                      Colors.white,
                      Color(0xFFFAFCFF),
                    ],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.28) : const Color(0xFFE2E8F0),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.18 : 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.45),
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        LucideIcons.shieldCheck,
                        size: 18,
                        color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'payment.liqpay_checkout_title'.tr(),
                          style: TextStyle(
                            color: currentTheme.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'payment.liqpay_checkout_subtitle'.tr(),
                          style: TextStyle(
                            color: currentTheme.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Payment method badges
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildMetaBadge(
                    icon: LucideIcons.smartphone,
                    text: 'Apple Pay',
                    currentTheme: currentTheme,
                    isDark: isDark,
                  ),
                  _buildMetaBadge(
                    icon: LucideIcons.wallet,
                    text: 'Google Pay',
                    currentTheme: currentTheme,
                    isDark: isDark,
                  ),
                  _buildMetaBadge(
                    icon: LucideIcons.zap,
                    text: 'payment.privat24_badge'.tr(),
                    currentTheme: currentTheme,
                    isDark: isDark,
                  ),
                  _buildMetaBadge(
                    icon: LucideIcons.creditCard,
                    text: 'Visa / Mastercard',
                    currentTheme: currentTheme,
                    isDark: isDark,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Waiting status card when checkout page is open
        if (isWaitingForLiqPay) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.14 : 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFF10B981).withValues(alpha: 0.40),
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'payment.liqpay_waiting_title'.tr(),
                        style: TextStyle(
                          color: isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'payment.liqpay_waiting_desc'.tr(),
                        style: TextStyle(
                          color: isDark ? const Color(0xFFE2E8F0) : currentTheme.textSecondary,
                          fontSize: 11.5,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ).animate().fadeIn(duration: 250.ms),
          const SizedBox(height: 14),
        ] else ...[
          // Security banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF082238) : currentTheme.accentPrimary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.30) : currentTheme.accentPrimary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.lock, color: isDark ? const Color(0xFF38BDF8) : currentTheme.accentPrimary, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'payment.liqpay_security_banner'.tr(),
                    style: TextStyle(
                      color: isDark ? const Color(0xFFE2E8F0) : currentTheme.textPrimary,
                      fontSize: 12,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        // Error display if payment failed
        if (_errorMessage != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.55 : 0.40),
                width: 1.2,
              ),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.alertCircle, color: Color(0xFFEF4444), size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(
                      color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
          ).animate().fadeIn(duration: 250.ms).shake(duration: 350.ms, hz: 4),
        ],

        // Primary CTA button (Pay via LiqPay or Check Status)
        Container(
          width: double.infinity,
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const [Color(0xFF0E2E50), Color(0xFF081C32)]
                  : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
            ),
            border: Border.all(
              color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.65) : Colors.white.withValues(alpha: 0.35),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.30 : 0.20),
                blurRadius: 18,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ElevatedButton(
            onPressed: _isProcessing
                ? null
                : () => isWaitingForLiqPay
                    ? _verifyKyivLiqPayStatus()
                    : _startKyivLiqPayCheckout(paymentConfig),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              disabledForegroundColor: Colors.white60,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: _isProcessing
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      color: isDark ? const Color(0xFF38BDF8) : Colors.white,
                      strokeWidth: 2.5,
                    ),
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isWaitingForLiqPay ? LucideIcons.refreshCw : LucideIcons.creditCard,
                          color: isDark ? const Color(0xFF38BDF8) : Colors.white,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isWaitingForLiqPay
                              ? 'payment.liqpay_verify_btn'.tr()
                              : 'payment.liqpay_pay_btn'.tr(),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),

        if (isWaitingForLiqPay && _activeCheckoutUrl != null) ...[
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: () => _launchLiqPayCheckoutUrl(_activeCheckoutUrl!),
              icon: Icon(
                LucideIcons.externalLink,
                size: 14,
                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
              ),
              label: Text(
                'payment.liqpay_reopen_btn'.tr(),
                style: TextStyle(
                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildReceiptView(
    BuildContext context,
    PaymentReceipt receipt,
    dynamic currentTheme,
    bool isDark,
  ) {
    final isVienna = widget.package.branchId == 'vienna';
    final isLiqPayCompleted = receipt.paymentGateway.toLowerCase() == 'liqpay' ||
        (widget.package.branchId == 'kyiv' && receipt.paymentMethod != 'bank_transfer');
    final statusColor = isLiqPayCompleted ? const Color(0xFF10B981) : const Color(0xFFF59E0B);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Status icon circle (Emerald for instant LiqPay, Amber for pending Bank Transfer)
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: statusColor.withValues(alpha: 0.18),
            border: Border.all(color: statusColor, width: 2),
            boxShadow: [
              BoxShadow(
                color: statusColor.withValues(alpha: 0.35),
                blurRadius: 16,
              ),
            ],
          ),
          child: Center(
            child: Icon(
              isLiqPayCompleted ? LucideIcons.circleCheckBig : LucideIcons.clockAlert,
              color: statusColor,
              size: 30,
            ),
          ),
        ).animate().scale(duration: 350.ms, curve: Curves.easeOutBack),
        const SizedBox(height: 14),

        Text(
          isLiqPayCompleted
              ? 'payment.liqpay_paid_title'.tr()
              : 'payment.verification_sent_title'.tr(),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: currentTheme.textPrimary,
            fontSize: 19,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          isLiqPayCompleted
              ? 'payment.liqpay_paid_subtitle'.tr()
              : 'payment.verification_sent_subtitle'.tr(),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: currentTheme.textSecondary,
            fontSize: 12.5,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 16),

        // Receipt Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const [
                      Color(0xFF0C2642),
                      Color(0xFF071B30),
                    ]
                  : const [
                      Color(0xFFF0F9FF),
                      Colors.white,
                    ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.28) : const Color(0xFFBAE6FD),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'payment.receipt_no'.tr(args: [receipt.receiptNumber]),
                        style: TextStyle(
                          color: isDark ? const Color(0xFF38BDF8) : currentTheme.accentPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      isLiqPayCompleted
                          ? 'payment.liqpay_paid_badge'.tr()
                          : 'payment.awaiting_verification_badge'.tr(),
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                margin: const EdgeInsets.symmetric(vertical: 10),
                height: 1,
                color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.18) : const Color(0xFFE2E8F0),
              ),
              _buildReceiptRow('payment.payer'.tr(), receipt.clientName, currentTheme, isDark),
              if (receipt.childName != null)
                _buildReceiptRow('payment.student'.tr(), receipt.childName!, currentTheme, isDark),
              _buildReceiptRow(
                'payment.package'.tr(),
                SubscriptionPackageCatalog.localizeServiceName(receipt.packageName, context.locale.languageCode),
                currentTheme,
                isDark,
              ),
              _buildReceiptRow('payment.amount_label'.tr(), receipt.formattedAmount, currentTheme, isDark),
              _buildReceiptRow('payment.classes_count'.tr(), _formatClassesCount(receipt.classesCount), currentTheme, isDark),
              _buildReceiptRow(
                'payment.payment_method_label'.tr(),
                isLiqPayCompleted ? 'payment.liqpay_method_label'.tr() : 'payment.bank_transfer_method'.tr(),
                currentTheme,
                isDark,
              ),
              _buildReceiptRow('payment.transaction'.tr(), receipt.transactionId, currentTheme, isDark),
              Container(
                margin: const EdgeInsets.symmetric(vertical: 10),
                height: 1,
                color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.18) : const Color(0xFFE2E8F0),
              ),
              // Legal summary
              Text(
                'payment.service_provider_details'.tr(args: [receipt.legalDetails['companyName'] ?? '']),
                style: TextStyle(
                  color: isDark ? const Color(0xFF94A3B8) : currentTheme.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                (receipt.legalDetails['taxId'] ?? '').trim().isNotEmpty
                    ? 'IBAN: ${receipt.legalDetails['iban'] ?? ''} • ${receipt.legalDetails['taxIdLabel'] ?? (isVienna ? 'UID-Nummer' : 'ЄДРПОУ')}: ${receipt.legalDetails['taxId']}'
                    : 'IBAN: ${receipt.legalDetails['iban'] ?? ''}${(receipt.legalDetails['address'] ?? '').trim().isNotEmpty ? " • ${receipt.legalDetails['address']}" : ""}',
                style: TextStyle(
                  color: isDark ? const Color(0xFF64748B) : currentTheme.textSecondary,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Close button
        Container(
          width: double.infinity,
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                  : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
            ),
            border: Border.all(
              color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.65) : Colors.white.withValues(alpha: 0.35),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.30 : 0.20),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ElevatedButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).pop(receipt);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'payment.done'.tr(),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _formatClassesCount(int count) {
    final lang = context.locale.languageCode;
    if (lang == 'de') {
      return count == 1 ? '1 Einheit' : '$count Einheiten';
    } else if (lang == 'en') {
      return count == 1 ? '1 class' : '$count classes';
    } else if (lang == 'ru') {
      final mod10 = count % 10;
      final mod100 = count % 100;
      if (mod10 == 1 && mod100 != 11) {
        return '$count занятие';
      } else if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
        return '$count занятия';
      } else {
        return '$count занятий';
      }
    }
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) {
      return '$count заняття';
    } else if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
      return '$count заняття';
    } else {
      return '$count занять';
    }
  }

  Widget _buildReceiptRow(String label, String value, dynamic currentTheme, [bool isDark = false]) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: isDark ? const Color(0xFF94A3B8) : currentTheme.textSecondary, fontSize: 12),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: isDark ? Colors.white : currentTheme.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _launchLiqPayCheckoutUrl(String checkoutUrl) async {
    final uri = Uri.tryParse(checkoutUrl);
    if (uri == null) return;
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.inAppBrowserView,
      );
      if (!launched) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _startKyivLiqPayCheckout(BranchPaymentConfig config) async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
      _hasLaunchedCheckout = false;
    });
    HapticFeedback.mediumImpact();

    try {
      final paymentService = ref.read(branchPaymentServiceProvider);
      final orderId = await paymentService.createKyivLiqPayOrder(
        branchId: 'kyiv',
        clientId: widget.clientId,
        clientName: widget.clientName,
        childId: widget.childId,
        childName: widget.childName,
        package: widget.package,
        language: context.locale.languageCode,
        customConfig: config,
      );

      _liqPayOrderSub?.cancel();
      _liqPayOrderSub = paymentService.watchLiqPayOrder(orderId).listen((orderData) async {
        if (!mounted || orderData == null) return;
        final status = orderData['status'] as String? ?? 'creating';
        final checkoutUrl = orderData['checkoutUrl'] as String?;

        if (status == 'ready' && checkoutUrl != null && checkoutUrl.isNotEmpty) {
          setState(() {
            _activeLiqPayOrderId = orderId;
            _activeCheckoutUrl = checkoutUrl;
            _isProcessing = false;
          });
          if (!_hasLaunchedCheckout) {
            _hasLaunchedCheckout = true;
            await _launchLiqPayCheckoutUrl(checkoutUrl);
          }
        } else if (status == 'completed') {
          final receipt = paymentService.buildReceiptFromLiqPayOrder(
            orderData: orderData,
            package: widget.package,
            customConfig: config,
          );
          HapticFeedback.heavyImpact();
          widget.onPaymentSuccess?.call();
          if (mounted) {
            setState(() {
              _isProcessing = false;
              _completedReceipt = receipt;
            });
          }
        } else if (status == 'failed') {
          final err =
              orderData['errorMessage'] as String? ??
              'payment.liqpay_failed_fallback'.tr();
          if (mounted) {
            setState(() {
              _isProcessing = false;
              _errorMessage = err;
            });
          }
        }
      });
    } catch (e, stack) {
      debugPrint('BranchPaymentModal: LiqPay checkout error: $e\n$stack');
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _errorMessage = AuthErrorLocalizer.localize(e);
        });
      }
    }
  }

  Future<void> _verifyKyivLiqPayStatus() async {
    final orderId = _activeLiqPayOrderId;
    if (orderId == null) return;
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });
    HapticFeedback.lightImpact();

    try {
      await ref.read(branchPaymentServiceProvider).requestLiqPayOrderStatusCheck(orderId);
      await Future.delayed(const Duration(milliseconds: 1200));
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted && _completedReceipt == null) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  Future<void> _handlePayment(BranchPaymentConfig config) async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });
    HapticFeedback.mediumImpact();
    debugPrint('BranchPaymentModal: _handlePayment bank transfer invoked for package ${widget.package.name} (branch: ${widget.package.branchId})');

    try {
      final paymentService = ref.read(branchPaymentServiceProvider);
      final receipt = await paymentService.submitBankTransferPayment(
        branchId: widget.package.branchId,
        clientId: widget.clientId,
        clientName: widget.clientName,
        childId: widget.childId,
        childName: widget.childName,
        package: widget.package,
        customConfig: config,
      );

      HapticFeedback.heavyImpact();
      widget.onPaymentSuccess?.call();

      if (mounted) {
        setState(() {
          _isProcessing = false;
          _completedReceipt = receipt;
        });
      }
    } catch (e, stack) {
      debugPrint('BranchPaymentModal: Payment error: $e\n$stack');
      final rawMsg = e is StateError
          ? e.message
          : e.toString().replaceAll('Exception: ', '');
      final friendlyMsg = rawMsg == 'payment.duplicate_pending_iban_err'
          ? 'payment.duplicate_pending_iban_err'.tr()
          : rawMsg;
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _errorMessage = friendlyMsg;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              rawMsg == 'payment.duplicate_pending_iban_err'
                  ? friendlyMsg
                  : 'payment.request_send_error'.tr(args: [friendlyMsg]),
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }
}
