import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';

class EditCoachSheet extends ConsumerStatefulWidget {
  final String coachId;
  final String initialName;
  final String initialPhone;
  final String? initialLoginId;
  final int initialRateGroup;
  final int initialRateIndividual;
  final int initialRateSplit;
  final String? branchId;

  const EditCoachSheet({
    super.key,
    required this.coachId,
    required this.initialName,
    required this.initialPhone,
    this.initialLoginId,
    this.initialRateGroup = 400,
    this.initialRateIndividual = 450,
    this.initialRateSplit = 600,
    this.branchId,
  });

  @override
  ConsumerState<EditCoachSheet> createState() => _EditCoachSheetState();
}

class _EditCoachSheetState extends ConsumerState<EditCoachSheet> {
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _rateGroupController;
  late TextEditingController _rateIndividualController;
  late TextEditingController _rateSplitController;
  
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _phoneController = TextEditingController(text: widget.initialPhone);
    _rateGroupController = TextEditingController(
      text: widget.initialRateGroup >= 0 ? widget.initialRateGroup.toString() : '400',
    );
    _rateIndividualController = TextEditingController(
      text: widget.initialRateIndividual >= 0 ? widget.initialRateIndividual.toString() : '450',
    );
    _rateSplitController = TextEditingController(
      text: widget.initialRateSplit >= 0 ? widget.initialRateSplit.toString() : '600',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _rateGroupController.dispose();
    _rateIndividualController.dispose();
    _rateSplitController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_nameController.text.trim().isEmpty || _phoneController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = 'admin.add_client_fill_required'.tr();
      });
      return;
    }
    
    setState(() => _isLoading = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    final rateGroup = int.tryParse(_rateGroupController.text.trim()) ?? 0;
    final rateIndividual = int.tryParse(_rateIndividualController.text.trim()) ?? 0;
    final rateSplit = int.tryParse(_rateSplitController.text.trim()) ?? 0;

    try {
      final db = FirebaseFirestore.instance;
      final updatePayload = {
        'name': _nameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'rateGroup': rateGroup,
        'rateIndividual': rateIndividual,
        'rateSplit': rateSplit,
      };

      await db.collection('users').doc(widget.coachId).set(
        updatePayload,
        SetOptions(merge: true),
      ).timeout(const Duration(seconds: 15));

      // Keep /coaches free of staff PII (phone) and compensation rates
      await db.collection('coaches').doc(widget.coachId).set(
        {'name': _nameController.text.trim()},
        SetOptions(merge: true),
      ).catchError((_) {});

      if (mounted) {
        final admin = ref.read(authControllerProvider);
        if (admin != null) {
          await logAdminAction(
            'admin.coach_action_updated'.tr(args: [
              _nameController.text.trim(),
              rateGroup.toString(),
              rateIndividual.toString(),
              rateSplit.toString(),
            ]),
            admin.id,
          );
        }

        navigator.pop();
        messenger.showSnackBar(
          SnackBar(content: Text('admin.edit_coach_success'.tr(), style: const TextStyle(color: Colors.white)), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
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
    final maxHeight = mediaQuery.size.height * 0.90;
    final activeBranchId = ref.watch(tenancyControllerProvider).activeBranchId;
    final isVienna = (widget.branchId ?? activeBranchId) == 'vienna';
    final currencySymbol = isVienna ? '€' : '₴';

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF030D1B).withValues(alpha: 0.95) : null,
        gradient: isDark
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withValues(alpha: 0.98),
                  const Color(0xFFF0F9FF).withValues(alpha: 0.96),
                ],
              ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
              : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.60)
                : const Color(0xFF003B73).withValues(alpha: 0.12),
            blurRadius: 32,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildHeader(context, currentTheme),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(24, 16, 24, mediaQuery.viewInsets.bottom + 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTextField('admin.add_client_name_hint'.tr(), LucideIcons.user, _nameController, currentTheme),
                      const SizedBox(height: 14),
                      _buildTextField('admin.add_client_phone_hint'.tr(), LucideIcons.phone, _phoneController, currentTheme, isNumber: true),
                      const SizedBox(height: 22),

                      // Section: Персональні ставки (ЗП)
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                            ),
                            child: const Icon(LucideIcons.banknote, color: Color(0xFF10B981), size: 16),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'admin.coach_salary_rates_title'.tr(),
                            style: TextStyle(
                              color: currentTheme.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildRateField(
                        label: 'admin.coach_rate_group_label'.tr(args: [currencySymbol]),
                        icon: LucideIcons.users,
                        controller: _rateGroupController,
                        color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                        currentTheme: currentTheme,
                        unitBadge: '$currencySymbol / ${'admin.coach_rate_unit_short'.tr()}',
                      ),
                      const SizedBox(height: 10),
                      _buildRateField(
                        label: 'admin.coach_rate_ind_label'.tr(args: [currencySymbol]),
                        icon: LucideIcons.user,
                        controller: _rateIndividualController,
                        color: const Color(0xFFA855F7),
                        currentTheme: currentTheme,
                        unitBadge: '$currencySymbol / ${'admin.coach_rate_unit_short'.tr()}',
                      ),
                      const SizedBox(height: 10),
                      _buildRateField(
                        label: 'admin.coach_rate_split_label'.tr(args: [currencySymbol]),
                        icon: LucideIcons.userCheck,
                        controller: _rateSplitController,
                        color: const Color(0xFFF59E0B),
                        currentTheme: currentTheme,
                        unitBadge: '$currencySymbol / ${'admin.coach_rate_unit_short'.tr()}',
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFFFFB300).withValues(alpha: 0.10)
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFFFFB300).withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.shieldCheck, color: Color(0xFFFFB300), size: 18),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'owner.staff.managed_by_owner_notice'.tr(),
                                style: TextStyle(
                                  color: isDark ? Colors.white70 : const Color(0xFF78350F),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                  
                      if (_errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
                          ),
                          child: Text(
                            '${'common.error'.tr()}: $_errorMessage',
                            style: const TextStyle(color: Colors.redAccent, fontSize: 14),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            gradient: LinearGradient(
                              colors: isDark
                                  ? currentTheme.accentGradient
                                  : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: isDark ? 0.20 : 0.45),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: (isDark ? currentTheme.accentPrimary : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.40 : 0.25),
                                blurRadius: 18,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            onPressed: _isLoading
                                ? null
                                : () {
                                    HapticFeedback.mediumImpact();
                                    _submit();
                                  },
                            child: _isLoading 
                                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                : Text('admin.add_coach_save_btn'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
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

  Widget _buildHeader(BuildContext context, AppThemeConfig currentTheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 14, 16, 14),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: currentTheme.isDark
                ? Colors.white.withValues(alpha: 0.08)
                : currentTheme.cardBorder,
            width: 1,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: currentTheme.isDark
                    ? Colors.white.withValues(alpha: 0.30)
                    : const Color(0xFFBAE6FD),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: currentTheme.isDark
                          ? currentTheme.accentPrimary.withValues(alpha: 0.15)
                          : const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: currentTheme.isDark
                            ? currentTheme.accentPrimary.withValues(alpha: 0.3)
                            : const Color(0xFFBAE6FD),
                      ),
                    ),
                    child: Icon(
                      LucideIcons.edit2,
                      color: currentTheme.isDark ? currentTheme.accentPrimary : const Color(0xFF0284C7),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'admin.edit_coach_title'.tr(),
                    style: TextStyle(
                      color: currentTheme.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).pop();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: currentTheme.isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF0F9FF),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: currentTheme.isDark ? Colors.white.withValues(alpha: 0.15) : const Color(0xFFBAE6FD),
                        width: 1.2,
                      ),
                      boxShadow: currentTheme.isDark
                          ? null
                          : [
                              BoxShadow(
                                color: const Color(0xFF0284C7).withValues(alpha: 0.08),
                                blurRadius: 6,
                                offset: const Offset(0, 1),
                              ),
                            ],
                    ),
                    child: Icon(
                      LucideIcons.x,
                      color: currentTheme.isDark ? currentTheme.textSecondary : const Color(0xFF0284C7),
                      size: 18,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(String hint, IconData icon, TextEditingController controller, AppThemeConfig currentTheme, {bool isNumber = false}) {
    final isDark = currentTheme.isDark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.10) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.20) : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, child) {
          return TextField(
            controller: controller,
            keyboardType: isNumber
                ? const TextInputType.numberWithOptions(decimal: false, signed: false)
                : TextInputType.text,
            inputFormatters: isNumber
                ? [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(15),
                  ]
                : null,
            style: TextStyle(color: currentTheme.textPrimary, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                color: isDark ? const Color(0xFFB0D4EC).withValues(alpha: 0.65) : const Color(0xFF64748B),
                fontSize: 13.5,
              ),
              prefixIcon: Icon(
                icon,
                color: isDark ? currentTheme.accentPrimary : const Color(0xFF0284C7),
              ),
              suffixIcon: value.text.isNotEmpty
                  ? IconButton(
                      icon: Icon(LucideIcons.x, color: currentTheme.textSecondary, size: 16),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        controller.clear();
                      },
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRateField({
    required String label,
    required IconData icon,
    required TextEditingController controller,
    required Color color,
    required AppThemeConfig currentTheme,
    String? unitBadge,
  }) {
    final isDark = currentTheme.isDark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? Colors.black.withValues(alpha: 0.25) : const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.35 : 0.45),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: isDark ? 0.08 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.18 : 0.14),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: isDark ? 0.30 : 0.15),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                TextField(
                  controller: controller,
                  keyboardType: const TextInputType.numberWithOptions(decimal: false, signed: false),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  style: TextStyle(
                    color: currentTheme.textPrimary,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    hintText: '0',
                    hintStyle: TextStyle(color: currentTheme.textMuted),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.18 : 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: color.withValues(alpha: isDark ? 0.45 : 0.35)),
            ),
            child: Text(
              unitBadge ?? '₴ / ${'admin.coach_rate_unit_short'.tr()}',
              style: TextStyle(
                color: isDark ? color : (color == const Color(0xFF38BDF8) ? const Color(0xFF0284C7) : color),
                fontSize: 11,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
