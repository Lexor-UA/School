import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/payment/models/branch_payment_config.dart';
import 'package:swimming_school_app/features/payment/services/branch_payment_service.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';

/// Віджет-лист для перегляду та редагування банківських реквізитів філій (Київ / Відень)
/// Доступний для Адміністратора та Власника
class EditBranchRequisitesSheet extends ConsumerStatefulWidget {
  final String? initialBranchId;

  const EditBranchRequisitesSheet({
    super.key,
    this.initialBranchId,
  });

  static Future<void> show(BuildContext context, {String? initialBranchId}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditBranchRequisitesSheet(initialBranchId: initialBranchId),
    );
  }

  @override
  ConsumerState<EditBranchRequisitesSheet> createState() => _EditBranchRequisitesSheetState();
}

class _EditBranchRequisitesSheetState extends ConsumerState<EditBranchRequisitesSheet> {
  late String _selectedBranchId;
  late String _selectedProvider;
  late TextEditingController _companyController;
  late TextEditingController _taxIdController;
  late TextEditingController _taxIdLabelController;
  late TextEditingController _ibanController;
  late TextEditingController _bankNameController;
  late TextEditingController _addressController;
  late TextEditingController _contactPhoneController;
  late TextEditingController _contactEmailController;
  late TextEditingController _websiteController;
  bool _isSaving = false;
  String? _hydratedBranchId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final currentUser = ref.read(authControllerProvider);
    final tenancyState = ref.read(tenancyControllerProvider);
    final lockedBranchId = (currentUser != null &&
            !currentUser.isOwnerOrSuperAdmin &&
            currentUser.branchId.trim().isNotEmpty)
        ? currentUser.branchId.trim()
        : null;
    _selectedBranchId = lockedBranchId ??
        widget.initialBranchId ??
        tenancyState.activeBranchId ??
        'kyiv';
    _selectedProvider = _selectedBranchId == 'kyiv' ? 'liqpay' : 'bank_transfer';
    _companyController = TextEditingController();
    _taxIdController = TextEditingController();
    _taxIdLabelController = TextEditingController();
    _ibanController = TextEditingController();
    _bankNameController = TextEditingController();
    _addressController = TextEditingController();
    _contactPhoneController = TextEditingController();
    _contactEmailController = TextEditingController();
    _websiteController = TextEditingController();

    _loadConfigForBranch(_selectedBranchId);
  }

  String _defaultTaxLabelForBranch(String branchId) {
    final branch = ref
        .read(tenancyControllerProvider)
        .availableBranches
        .where((b) => b.id == branchId)
        .firstOrNull;
    if (branch != null) {
      return BranchPaymentConfig.defaultTaxIdLabelForCountry(branch.country);
    }
    return branchId == 'vienna' ? 'UID-Nummer' : 'ЄДРПОУ';
  }

  void _applyConfigDetails(String branchId, BranchPaymentConfig config) {
    final details = config.legalEntityDetails;
    final normProv = config.provider.trim().toLowerCase();
    _selectedProvider = branchId == 'kyiv'
        ? (normProv == 'bank_transfer' ? 'bank_transfer' : 'liqpay')
        : (normProv == 'liqpay' ? 'bank_transfer' : normProv);
    _companyController.text = details['companyName'] ?? '';
    _taxIdController.text = details['taxId'] ?? '';
    _taxIdLabelController.text = (details['taxIdLabel'] ?? '').trim().isNotEmpty
        ? details['taxIdLabel']!
        : _defaultTaxLabelForBranch(branchId);
    _ibanController.text = details['iban'] ?? '';
    _bankNameController.text = details['bankName'] ?? '';
    _addressController.text = details['address'] ?? '';
    _contactPhoneController.text = details['contactPhone'] ??
        (branchId == 'vienna' ? '+4367763148001' : '+380672032273');
    _contactEmailController.text = details['contactEmail'] ??
        (branchId == 'vienna' ? 'info@cityswim.at' : 'info@cityswim.ua');
    _websiteController.text = details['websiteUrl'] ??
        (branchId == 'vienna' ? 'https://cityswim.at' : 'https://cityswim.ua');
  }

  void _loadConfigForBranch(String branchId) {
    _hydratedBranchId = null;
    final cachedAsync = ref.read(branchPaymentConfigStreamProvider(branchId));
    if (cachedAsync.hasValue && cachedAsync.value != null) {
      _applyConfigDetails(branchId, cachedAsync.value!);
      _hydratedBranchId = branchId;
      return;
    }

    final fallback = ref.read(branchPaymentServiceProvider).getPaymentConfig(branchId);
    _applyConfigDetails(branchId, fallback);

    ref.read(branchPaymentServiceProvider).getPaymentConfigAsync(branchId).then((remoteCfg) {
      if (!mounted || _isSaving || _selectedBranchId != branchId || _hydratedBranchId == branchId) return;
      setState(() {
        _applyConfigDetails(branchId, remoteCfg);
        _hydratedBranchId = branchId;
      });
    });
  }

  @override
  void dispose() {
    _companyController.dispose();
    _taxIdController.dispose();
    _taxIdLabelController.dispose();
    _ibanController.dispose();
    _bankNameController.dispose();
    _addressController.dispose();
    _contactPhoneController.dispose();
    _contactEmailController.dispose();
    _websiteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final company = _companyController.text.trim();
    final iban = _ibanController.text.trim().replaceAll(' ', '');
    final bankName = _bankNameController.text.trim();
    final taxId = _taxIdController.text.trim();
    final taxLabel = _taxIdLabelController.text.trim();
    final address = _addressController.text.trim();
    final contactPhone = _contactPhoneController.text.trim();
    final contactEmail = _contactEmailController.text.trim();
    final websiteUrl = _websiteController.text.trim();

    if (company.isEmpty || iban.isEmpty) {
      setState(() {
        _errorMessage = 'payment.req_fill_company_iban_error'.tr();
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final baseConfig = ref.read(branchPaymentServiceProvider).getPaymentConfig(_selectedBranchId);
      final updatedDetails = Map<String, String>.from(baseConfig.legalEntityDetails);
      updatedDetails['companyName'] = company;
      updatedDetails['iban'] = iban;
      updatedDetails['bankName'] = bankName;
      updatedDetails['taxId'] = taxId;
      updatedDetails['taxIdLabel'] = taxLabel.isNotEmpty
          ? taxLabel
          : _defaultTaxLabelForBranch(_selectedBranchId);
      updatedDetails['address'] = address;
      if (contactPhone.isNotEmpty) updatedDetails['contactPhone'] = contactPhone;
      if (contactEmail.isNotEmpty) updatedDetails['contactEmail'] = contactEmail;
      if (websiteUrl.isNotEmpty) updatedDetails['websiteUrl'] = websiteUrl;

      final resolvedGatewayName = _selectedProvider == 'liqpay'
          ? 'LiqPay'
          : (_selectedProvider == 'stripe' ? 'Stripe' : 'BankTransfer');
      final updatedConfig = baseConfig.copyWith(
        provider: _selectedProvider,
        gatewayName: resolvedGatewayName,
        legalEntityDetails: updatedDetails,
      );
      await ref.read(branchPaymentServiceProvider).savePaymentConfig(updatedConfig);

      final admin = ref.read(authControllerProvider);
      if (admin != null) {
        await logAdminAction(
          'Оновлено банківські реквізити філії $_selectedBranchId (IBAN: $iban)',
          admin.id,
          branchId: _selectedBranchId,
        );
      }

      if (mounted) {
        HapticFeedback.mediumImpact();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('payment.req_saved_success'.tr()),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;
    final mediaQuery = MediaQuery.of(context);

    // Listen to live config stream updates without mutating controllers on every build
    ref.listen(branchPaymentConfigStreamProvider(_selectedBranchId), (prev, next) {
      next.whenData((cfg) {
        if (!_isSaving && _hydratedBranchId != _selectedBranchId) {
          setState(() {
            _applyConfigDetails(_selectedBranchId, cfg);
            _hydratedBranchId = _selectedBranchId;
          });
        }
      });
    });

    return Container(
      constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.90),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF030D1B).withValues(alpha: 0.96) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.all(
          color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.35) : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black.withValues(alpha: 0.60) : const Color(0xFF003B73).withValues(alpha: 0.12),
            blurRadius: 32,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top Handle & Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 16, 12),
              child: Column(
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.40) : const Color(0xFFBAE6FD),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: isDark
                                      ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                      : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(LucideIcons.landmark, color: Colors.white, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'payment.req_sheet_title'.tr(),
                                    style: TextStyle(
                                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    'payment.req_sheet_subtitle'.tr(),
                                    style: TextStyle(
                                      color: isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.x, size: 20),
                        color: isDark ? Colors.white70 : const Color(0xFF64748B),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Dynamic Branch Selector Pills (supports 2, 3, or N SaaS branches)
                  Builder(
                    builder: (context) {
                      final tenancyState = ref.watch(tenancyControllerProvider);
                      final currentUser = ref.watch(authControllerProvider);
                      final isLockedToSingleBranch = currentUser != null &&
                          !currentUser.isOwnerOrSuperAdmin &&
                          currentUser.branchId.trim().isNotEmpty;
                      final visibleBranches = isLockedToSingleBranch
                          ? tenancyState.availableBranches
                              .where((b) => b.id == currentUser.branchId)
                              .toList()
                          : tenancyState.availableBranches;
                      final lang = context.locale.languageCode;

                      if (visibleBranches.isEmpty) {
                        return const SizedBox.shrink();
                      }

                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0A2238) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.20) : const Color(0xFFCBD5E1),
                          ),
                        ),
                        child: visibleBranches.length <= 2
                            ? Row(
                                children: [
                                  for (int i = 0; i < visibleBranches.length; i++) ...[
                                    if (i > 0) const SizedBox(width: 4),
                                    Expanded(
                                      child: _buildBranchTab(
                                        id: visibleBranches[i].id,
                                        label: '${visibleBranches[i].flagEmoji} ${visibleBranches[i].localizedCity(lang)} (${visibleBranches[i].currency} ${visibleBranches[i].currencySymbol})',
                                        isSelected: _selectedBranchId == visibleBranches[i].id,
                                        isDark: isDark,
                                      ),
                                    ),
                                  ],
                                ],
                              )
                            : SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                physics: const BouncingScrollPhysics(),
                                child: Row(
                                  children: [
                                    for (int i = 0; i < visibleBranches.length; i++) ...[
                                      if (i > 0) const SizedBox(width: 6),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 2),
                                        child: SizedBox(
                                          width: 170,
                                          child: _buildBranchTab(
                                            id: visibleBranches[i].id,
                                            label: '${visibleBranches[i].flagEmoji} ${visibleBranches[i].localizedCity(lang)} (${visibleBranches[i].currencySymbol})',
                                            isSelected: _selectedBranchId == visibleBranches[i].id,
                                            isDark: isDark,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                      );
                    },
                  ),
                ],
              ),
            ),

            // Form content
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  4,
                  20,
                  mediaQuery.viewInsets.bottom + math.max(mediaQuery.padding.bottom, 16) + 20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.40)),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: Color(0xFFF87171), fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],

                    // Independent Payment System Selector per Country/Region
                    Text(
                      'payment.req_payment_system_label'.tr(),
                      style: TextStyle(
                        color: isDark ? const Color(0xFFB0D4EC) : const Color(0xFF475569),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0A2238) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.20)
                              : const Color(0xFFCBD5E1),
                        ),
                      ),
                      child: Row(
                        children: _selectedBranchId == 'kyiv'
                            ? [
                                Expanded(
                                  child: _buildProviderOptionChip(
                                    value: 'liqpay',
                                    label: 'payment.mode_liqpay_online'.tr(),
                                    isDark: isDark,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: _buildProviderOptionChip(
                                    value: 'bank_transfer',
                                    label: 'payment.mode_iban_transfer'.tr(),
                                    isDark: isDark,
                                  ),
                                ),
                              ]
                            : [
                                Expanded(
                                  child: _buildProviderOptionChip(
                                    value: 'bank_transfer',
                                    label: 'SEPA / IBAN',
                                    isDark: isDark,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: _buildProviderOptionChip(
                                    value: 'stripe',
                                    label: 'Stripe / SEPA',
                                    isDark: isDark,
                                  ),
                                ),
                              ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    _buildField(
                      label: 'payment.req_company_field'.tr(),
                      controller: _companyController,
                      icon: LucideIcons.building,
                      currentTheme: currentTheme,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          flex: 2,
                          child: _buildField(
                            label: 'payment.req_tax_id_field'.tr(),
                            controller: _taxIdController,
                            icon: LucideIcons.fileText,
                            currentTheme: currentTheme,
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: _buildField(
                            label: 'payment.req_tax_label_short'.tr(),
                            controller: _taxIdLabelController,
                            icon: LucideIcons.tag,
                            currentTheme: currentTheme,
                            isDark: isDark,
                            hint: _selectedBranchId == 'vienna' ? 'UID-Nummer' : 'ЄДРПОУ',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    _buildField(
                      label: 'payment.req_iban_field'.tr(),
                      controller: _ibanController,
                      icon: LucideIcons.creditCard,
                      currentTheme: currentTheme,
                      isDark: isDark,
                      isMonospace: true,
                      hint: _selectedBranchId == 'vienna'
                          ? 'AT891400000910262955'
                          : 'UA903052990000026002015019742',
                    ),
                    const SizedBox(height: 12),

                    _buildField(
                      label: 'payment.req_bank_name_field'.tr(),
                      controller: _bankNameController,
                      icon: LucideIcons.landmark,
                      currentTheme: currentTheme,
                      isDark: isDark,
                      hint: _selectedBranchId == 'vienna'
                          ? 'BAWAG P.S.K., Austria'
                          : 'АТ КБ «ПРИВАТБАНК»',
                    ),
                    const SizedBox(height: 12),

                    _buildField(
                      label: 'payment.req_address_field'.tr(),
                      controller: _addressController,
                      icon: LucideIcons.mapPin,
                      currentTheme: currentTheme,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),

                    Row(
                      children: [
                        Expanded(
                          child: _buildField(
                            label: 'payment.req_phone_field'.tr(),
                            controller: _contactPhoneController,
                            icon: LucideIcons.phone,
                            currentTheme: currentTheme,
                            isDark: isDark,
                            hint: _selectedBranchId == 'vienna'
                                ? '+4367763148001'
                                : '+380672032273',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildField(
                            label: 'Email',
                            controller: _contactEmailController,
                            icon: LucideIcons.mail,
                            currentTheme: currentTheme,
                            isDark: isDark,
                            hint: _selectedBranchId == 'vienna'
                                ? 'info@cityswim.at'
                                : 'info@cityswim.ua',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    _buildField(
                      label: 'payment.req_website_field'.tr(),
                      controller: _websiteController,
                      icon: LucideIcons.globe,
                      currentTheme: currentTheme,
                      isDark: isDark,
                      hint: _selectedBranchId == 'vienna'
                          ? 'https://cityswim.at'
                          : 'https://cityswim.ua',
                    ),
                    const SizedBox(height: 22),

                    // Save Button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isDark
                                ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.35 : 0.22),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: _isSaving ? null : _save,
                            child: Center(
                              child: _isSaving
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                                    )
                                  : Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(LucideIcons.check, color: Colors.white, size: 20),
                                        const SizedBox(width: 8),
                                        Text(
                                          'payment.req_save_btn'.tr(),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.2,
                                          ),
                                        ),
                                      ],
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
          ],
        ),
      ),
    );
  }

  Widget _buildProviderOptionChip({
    required String value,
    required String label,
    required bool isDark,
  }) {
    final isSelected = _selectedProvider == value;
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedProvider = value);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          gradient: isSelected
              ? const LinearGradient(
                  colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                )
              : null,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: isSelected
                    ? Colors.white
                    : (isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B)),
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBranchTab({
    required String id,
    required String label,
    required bool isSelected,
    required bool isDark,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: () {
        if (_selectedBranchId != id) {
          setState(() {
            _selectedBranchId = id;
            _errorMessage = null;
          });
          _loadConfigForBranch(id);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.20) : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          border: isSelected
              ? Border.all(
                  color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.40 : 0.35),
                )
              : null,
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: isSelected
                      ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                      : (isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B)),
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    required AppThemeConfig currentTheme,
    required bool isDark,
    bool isMonospace = false,
    String? hint,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: isDark ? const Color(0xFFB0D4EC) : const Color(0xFF475569),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF051526) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.25) : const Color(0xFFCBD5E1),
              width: 1.1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: controller,
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    fontFamily: isMonospace ? 'monospace' : null,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.only(right: 4, top: 8, bottom: 8),
                    hintText: hint,
                    hintStyle: TextStyle(
                      color: isDark ? Colors.white24 : Colors.black26,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
