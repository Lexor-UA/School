import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/shared/utils/password_security_helper.dart';

class OwnerEditSalarySheet extends ConsumerStatefulWidget {
  final String staffId;
  final String name;
  final String role; // 'coach' or 'admin'
  final String phone;
  final String loginId;
  final String initialPassword;
  final int initialRateGroup;
  final int initialRateIndividual;
  final int initialRateSplit;
  final int initialAdminSalary;
  final String currencySymbol;

  const OwnerEditSalarySheet({
    super.key,
    required this.staffId,
    required this.name,
    required this.role,
    required this.phone,
    required this.loginId,
    this.initialPassword = '••••••',
    this.initialRateGroup = 400,
    this.initialRateIndividual = 450,
    this.initialRateSplit = 600,
    this.initialAdminSalary = 20000,
    this.currencySymbol = '₴',
  });

  @override
  ConsumerState<OwnerEditSalarySheet> createState() =>
      _OwnerEditSalarySheetState();
}

class _OwnerEditSalarySheetState extends ConsumerState<OwnerEditSalarySheet> {
  late TextEditingController _rateGroupController;
  late TextEditingController _rateIndividualController;
  late TextEditingController _rateSplitController;
  late TextEditingController _adminSalaryController;
  late TextEditingController _loginIdController;
  late TextEditingController _passwordController;

  bool _isLoading = false;
  bool _obscurePassword = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _rateGroupController = TextEditingController(
      text: widget.initialRateGroup > 0
          ? widget.initialRateGroup.toString()
          : '400',
    );
    _rateIndividualController = TextEditingController(
      text: widget.initialRateIndividual > 0
          ? widget.initialRateIndividual.toString()
          : '450',
    );
    _rateSplitController = TextEditingController(
      text: widget.initialRateSplit > 0
          ? widget.initialRateSplit.toString()
          : '600',
    );
    _adminSalaryController = TextEditingController(
      text: widget.initialAdminSalary > 0
          ? widget.initialAdminSalary.toString()
          : '20000',
    );
    final fallbackLogin = widget.loginId.trim().isNotEmpty
        ? widget.loginId.trim()
        : (widget.role == 'admin'
              ? (widget.staffId == 'admin_vienna'
                    ? 'admin_vienna'
                    : 'admin_kyiv')
              : 'coach');
    _loginIdController = TextEditingController(text: fallbackLogin);
    final initPass = widget.initialPassword.trim();
    _passwordController = TextEditingController(
      text:
          (initPass.isEmpty ||
              initPass == PasswordSecurityHelper.maskedPlaceholder)
          ? PasswordSecurityHelper.maskedPlaceholder
          : PasswordSecurityHelper.maskForDisplay(initPass),
    );
    _loadCurrentCredentials();
  }

  Future<void> _loadCurrentCredentials() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.staffId)
          .get();
      if (!mounted || !snap.exists) return;
      final data = snap.data() ?? {};
      final dbLogin = (data['loginId'] as String?)?.trim() ?? '';
      setState(() {
        if (dbLogin.isNotEmpty) {
          _loginIdController.text = dbLogin;
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _rateGroupController.dispose();
    _rateIndividualController.dispose();
    _rateSplitController.dispose();
    _adminSalaryController.dispose();
    _loginIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _generateRandomPassword() {
    const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
    final rand = Random.secure();
    final generated = List.generate(
      6,
      (_) => chars[rand.nextInt(chars.length)],
    ).join();
    HapticFeedback.lightImpact();
    setState(() {
      _passwordController.text = generated;
      _obscurePassword = false;
    });
  }

  void _resetPasswordToDefault() {
    HapticFeedback.lightImpact();
    setState(() {
      _passwordController.text = '1';
      _obscurePassword = false;
    });
  }

  void _copyCredentials() {
    final login = _loginIdController.text.trim();
    final pass = _passwordController.text.trim();
    final isMasked =
        pass.isEmpty ||
        pass == PasswordSecurityHelper.maskedPlaceholder ||
        PasswordSecurityHelper.isHashed(pass);
    final displayPass = isMasked
        ? 'owner.staff.password_hidden_copy_hint'.tr()
        : pass;
    final roleLabel = widget.role == 'coach'
        ? 'owner.role_coach'.tr()
        : 'owner.role_admin_full'.tr();
    final localizedName = AuthErrorLocalizer.localizeStaffOrRoleName(
      widget.name,
      role: widget.role,
      languageCode: context.locale.languageCode,
    );
    final copyText =
        '${'owner.staff.copy_staff_header'.tr()}\n'
        '👤 $localizedName ($roleLabel)\n'
        '${'owner.staff.copy_login_line'.tr(namedArgs: {'login': login})}\n'
        '${'owner.staff.copy_password_line'.tr(namedArgs: {'secret': displayPass})}';
    Clipboard.setData(ClipboardData(text: copyText));
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(LucideIcons.copyCheck, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'owner.staff.credentials_copied'.tr(
                  namedArgs: {'name': localizedName},
                ),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _submit() async {
    final newLogin = _loginIdController.text.trim().toLowerCase();
    final newPassword = _passwordController.text.trim();

    if (newLogin.isEmpty || newPassword.isEmpty) {
      setState(() {
        _errorMessage = 'owner.staff.fill_credentials_error'.tr();
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    try {
      // Check uniqueness of loginId across users
      final dupSnap = await FirebaseFirestore.instance
          .collection('users')
          .where('loginId', isEqualTo: newLogin)
          .get();
      final hasConflict = dupSnap.docs.any((d) => d.id != widget.staffId);
      if (hasConflict) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = 'owner.staff.login_taken_error'.tr(
              namedArgs: {'login': newLogin},
            );
          });
        }
        return;
      }

      final userRef = FirebaseFirestore.instance
          .collection('users')
          .doc(widget.staffId);
      final isCoach = widget.role == 'coach';
      final bool keptExistingMasked =
          newPassword == PasswordSecurityHelper.maskedPlaceholder;

      if (isCoach) {
        final rateGroup = int.tryParse(_rateGroupController.text.trim()) ?? 400;
        final rateIndividual =
            int.tryParse(_rateIndividualController.text.trim()) ?? 450;
        final rateSplit = int.tryParse(_rateSplitController.text.trim()) ?? 600;
        final ratePayload = {
          'rateGroup': rateGroup,
          'rateIndividual': rateIndividual,
          'rateSplit': rateSplit,
          'loginId': newLogin,
        };

        await userRef
            .set(ratePayload, SetOptions(merge: true))
            .timeout(const Duration(seconds: 15));
        await FirebaseFirestore.instance
            .collection('coaches')
            .doc(widget.staffId)
            .set(ratePayload, SetOptions(merge: true))
            .catchError((_) {});
        await AuthGatewayClient.manageCredentials(
          targetUserId: widget.staffId,
          loginId: newLogin,
          password: keptExistingMasked ? null : newPassword,
          role: 'coach',
        );

        final owner = ref.read(authControllerProvider);
        if (owner != null) {
          await logAdminAction(
            'owner.salary_sheet.log_coach_rates'.tr(
              namedArgs: {
                'name': widget.name,
                'group': '$rateGroup',
                'indiv': '$rateIndividual',
                'split': '$rateSplit',
                'currency': widget.currencySymbol,
              },
            ),
            owner.id,
          );
        }
      } else {
        final adminSalary =
            int.tryParse(_adminSalaryController.text.trim()) ?? 20000;

        await userRef
            .set({
              'adminSalary': adminSalary,
              'salaryType': 'monthly',
              'role': 'admin',
              'loginId': newLogin,
              'currency': widget.currencySymbol,
              if (widget.staffId == 'admin' ||
                  widget.staffId == 'admin_vienna') ...{
                'name': widget.staffId == 'admin'
                    ? 'auth.default_admin'.tr()
                    : 'Admin Vienna',
                'branchId': widget.staffId == 'admin' ? 'kyiv' : 'vienna',
                'phone': widget.staffId == 'admin'
                    ? '+380672032273'
                    : '+4367763148001',
                'avatarUrl': widget.staffId == 'admin'
                    ? 'https://ui-avatars.com/api/?name=Admin&background=8b5cf6&color=ffffff'
                    : 'https://ui-avatars.com/api/?name=Admin+Vienna&background=8b5cf6&color=ffffff',
              },
            }, SetOptions(merge: true))
            .timeout(const Duration(seconds: 15));
        await AuthGatewayClient.manageCredentials(
          targetUserId: widget.staffId,
          loginId: newLogin,
          password: keptExistingMasked ? null : newPassword,
          role: 'admin',
        );

        final owner = ref.read(authControllerProvider);
        if (owner != null) {
          await logAdminAction(
            'owner.salary_sheet.log_admin_salary'.tr(
              namedArgs: {
                'name': widget.name,
                'salary': '$adminSalary',
                'currency': widget.currencySymbol,
              },
            ),
            owner.id,
          );
        }
      }

      if (mounted) {
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  LucideIcons.checkCircle2,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isCoach
                        ? 'owner.salary_sheet.coach_rates_saved'.tr()
                        : 'owner.salary_sheet.admin_salary_saved'.tr(),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = AuthErrorLocalizer.localize(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.90;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final isCoach = widget.role == 'coach';
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    final perLessonUnit =
        '${widget.currencySymbol} / ${'owner.salary_sheet.per_lesson_short'.tr()}';
    final perMonthUnit =
        '${widget.currencySymbol} / ${'owner.salary_sheet.per_month_short'.tr()}';

    return RepaintBoundary(
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF030D1B).withValues(alpha: 0.985)
              : const Color(0xFFF0F9FF),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border.all(
            color: isDark
                ? (isCoach ? const Color(0xFF00E5FF) : const Color(0xFF10B981))
                      .withValues(alpha: 0.35)
                : const Color(0xFFBAE6FD),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.65)
                  : const Color(0xFF003B73).withValues(alpha: 0.12),
              blurRadius: 36,
              offset: const Offset(0, -8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(context, isCoach, isDark, themeConfig),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                      // Staff Identity Card
                      _buildStaffIdentityCard(isCoach, isDark, themeConfig),

                      const SizedBox(height: 24),

                      if (isCoach) ...[
                        // Coach Rate Section
                        _buildSectionHeader(
                          icon: LucideIcons.banknote,
                          title: 'owner.salary_sheet.coach_rates_title'.tr(),
                          subtitle: 'owner.salary_sheet.coach_rates_subtitle'
                              .tr(),
                          color: const Color(0xFF00E5FF),
                          isDark: isDark,
                        ),
                        const SizedBox(height: 14),
                        _buildRateField(
                          label: 'owner.salary_sheet.group_training_label'.tr(
                            namedArgs: {'unit': perLessonUnit},
                          ),
                          icon: LucideIcons.users,
                          controller: _rateGroupController,
                          color: const Color(0xFF00E5FF),
                          unit: perLessonUnit,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 12),
                        _buildRateField(
                          label: 'owner.salary_sheet.indiv_training_label'.tr(
                            namedArgs: {'unit': perLessonUnit},
                          ),
                          icon: LucideIcons.user,
                          controller: _rateIndividualController,
                          color: const Color(0xFFA855F7),
                          unit: perLessonUnit,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 12),
                        _buildRateField(
                          label: 'owner.salary_sheet.split_training_label'.tr(
                            namedArgs: {'unit': perLessonUnit},
                          ),
                          icon: LucideIcons.userCheck,
                          controller: _rateSplitController,
                          color: const Color(0xFFF59E0B),
                          unit: perLessonUnit,
                          isDark: isDark,
                        ),
                      ] else ...[
                        // Admin Salary Section
                        _buildSectionHeader(
                          icon: LucideIcons.shieldCheck,
                          title: 'owner.salary_sheet.admin_salary_title'.tr(),
                          subtitle: 'owner.salary_sheet.admin_salary_subtitle'
                              .tr(),
                          color: const Color(0xFF10B981),
                          isDark: isDark,
                        ),
                        const SizedBox(height: 14),
                        _buildRateField(
                          label: 'owner.salary_sheet.fixed_salary_label'.tr(
                            namedArgs: {'currency': widget.currencySymbol},
                          ),
                          icon: LucideIcons.wallet,
                          controller: _adminSalaryController,
                          color: const Color(0xFF10B981),
                          unit: perMonthUnit,
                          isDark: isDark,
                        ),
                      ],

                      const SizedBox(height: 22),

                      _buildCredentialsSection(isCoach, isDark),

                      const SizedBox(height: 22),

                      if (_errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.redAccent.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            'owner.salary_sheet.error_with_msg'.tr(
                              namedArgs: {'error': '$_errorMessage'},
                            ),
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(24, 10, 24, bottomInset + 18),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF030D1B).withValues(alpha: 0.96)
                      : const Color(0xFFF0F9FF),
                  border: Border(
                    top: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFFBAE6FD),
                    ),
                  ),
                ),
                child: Container(
                        width: double.infinity,
                        height: 52,
                        decoration: BoxDecoration(
                          gradient: isCoach
                              ? (isDark
                                    ? null
                                    : const LinearGradient(
                                        colors: [
                                          Color(0xFF0284C7),
                                          Color(0xFF0369A1),
                                        ],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ))
                              : (isDark
                                    ? null
                                    : const LinearGradient(
                                        colors: [
                                          Color(0xFF059669),
                                          Color(0xFF10B981),
                                        ],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      )),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  (isCoach
                                          ? const Color(0xFF0284C7)
                                          : const Color(0xFF059669))
                                      .withValues(alpha: isDark ? 0.4 : 0.25),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isDark
                                ? (isCoach
                                      ? const Color(0xFF00E5FF)
                                      : const Color(0xFF10B981))
                                : Colors.transparent,
                            foregroundColor: isDark
                                ? const Color(0xFF041221)
                                : Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            elevation: isDark ? 8 : 0,
                            shadowColor: isDark
                                ? (isCoach
                                          ? const Color(0xFF00E5FF)
                                          : const Color(0xFF10B981))
                                      .withValues(alpha: 0.4)
                                : Colors.transparent,
                          ),
                          onPressed: _isLoading ? null : _submit,
                          child: _isLoading
                              ? SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    color: isDark ? Colors.black : Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  'owner.salary_sheet.save_settings'.tr(),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                        ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  Widget _buildHeader(
    BuildContext context,
    bool isCoach,
    bool isDark,
    AppThemeConfig themeConfig,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 14, 16, 14),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFBAE6FD),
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
                color: isDark
                    ? Colors.white.withValues(alpha: 0.30)
                    : const Color(0xFF94A3B8),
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
                      color: isDark
                          ? (isCoach
                                    ? const Color(0xFF00E5FF)
                                    : const Color(0xFF10B981))
                                .withValues(alpha: 0.15)
                          : (isCoach
                                ? const Color(0xFFE0F2FE)
                                : const Color(0xFFDCFCE7)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark
                            ? (isCoach
                                      ? const Color(0xFF00E5FF)
                                      : const Color(0xFF10B981))
                                  .withValues(alpha: 0.35)
                            : (isCoach
                                  ? const Color(0xFFBAE6FD)
                                  : const Color(0xFF86EFAC)),
                      ),
                    ),
                    child: Icon(
                      LucideIcons.badgePercent,
                      color: isCoach
                          ? (isDark
                                ? const Color(0xFF00E5FF)
                                : const Color(0xFF0284C7))
                          : (isDark
                                ? const Color(0xFF10B981)
                                : const Color(0xFF059669)),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'owner.salary_sheet.header_title'.tr(),
                    style: TextStyle(
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : const Color(0xFFBAE6FD),
                    ),
                    boxShadow: [
                      if (!isDark)
                        BoxShadow(
                          color: const Color(
                            0xFF003B73,
                          ).withValues(alpha: 0.05),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                    ],
                  ),
                  child: Center(
                    child: Icon(
                      LucideIcons.x,
                      color: isDark ? Colors.white70 : const Color(0xFF0284C7),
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

  Widget _buildStaffIdentityCard(
    bool isCoach,
    bool isDark,
    AppThemeConfig themeConfig,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : const Color(0xFFBAE6FD),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF003B73).withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isCoach
                    ? (isDark
                          ? [const Color(0xFF00E5FF), const Color(0xFF0077B6)]
                          : [const Color(0xFF06B6D4), const Color(0xFF0284C7)])
                    : (isDark
                          ? [const Color(0xFF10B981), const Color(0xFF047857)]
                          : [const Color(0xFF10B981), const Color(0xFF059669)]),
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color:
                      (isCoach
                              ? const Color(0xFF00E5FF)
                              : const Color(0xFF10B981))
                          .withValues(alpha: 0.35),
                  blurRadius: 10,
                ),
              ],
            ),
            child: Center(
              child: Text(
                widget.name.isNotEmpty ? widget.name[0].toUpperCase() : '?',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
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
                  widget.name,
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isCoach
                            ? (isDark
                                  ? const Color(
                                      0xFF00E5FF,
                                    ).withValues(alpha: 0.16)
                                  : const Color(0xFFE0F2FE))
                            : (isDark
                                  ? const Color(
                                      0xFF10B981,
                                    ).withValues(alpha: 0.16)
                                  : const Color(0xFFDCFCE7)),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isCoach
                              ? (isDark
                                    ? const Color(
                                        0xFF00E5FF,
                                      ).withValues(alpha: 0.4)
                                    : const Color(0xFFBAE6FD))
                              : (isDark
                                    ? const Color(
                                        0xFF10B981,
                                      ).withValues(alpha: 0.4)
                                    : const Color(0xFF86EFAC)),
                        ),
                      ),
                      child: Text(
                        isCoach
                            ? 'owner.salary_sheet.role_coach_upper'.tr()
                            : 'owner.salary_sheet.role_admin_upper'.tr(),
                        style: TextStyle(
                          color: isCoach
                              ? (isDark
                                    ? const Color(0xFF00E5FF)
                                    : const Color(0xFF0284C7))
                              : (isDark
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF059669)),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      widget.phone.isNotEmpty
                          ? DisplayFormatters.formatPhoneDisplay(widget.phone)
                          : widget.loginId,
                      style: TextStyle(
                        color: isDark
                            ? Colors.white54
                            : const Color(0xFF64748B),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required bool isDark,
  }) {
    final effectiveColor = color == const Color(0xFF00E5FF)
        ? (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
        : color;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: isDark
                    ? color.withValues(alpha: 0.15)
                    : (color == const Color(0xFF00E5FF)
                          ? const Color(0xFFE0F2FE)
                          : color.withValues(alpha: 0.10)),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark
                      ? color.withValues(alpha: 0.3)
                      : (color == const Color(0xFF00E5FF)
                            ? const Color(0xFFBAE6FD)
                            : color.withValues(alpha: 0.25)),
                ),
              ),
              child: Icon(icon, color: effectiveColor, size: 16),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: TextStyle(
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: TextStyle(
            color: isDark ? Colors.white54 : const Color(0xFF64748B),
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildRateField({
    required String label,
    required IconData icon,
    required TextEditingController controller,
    required Color color,
    required String unit,
    required bool isDark,
  }) {
    final effectiveColor = color == const Color(0xFF00E5FF)
        ? (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
        : color;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? color.withValues(alpha: 0.3)
              : const Color(0xFFBAE6FD),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF003B73).withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: isDark
                  ? color.withValues(alpha: 0.14)
                  : (color == const Color(0xFF00E5FF)
                        ? const Color(0xFFE0F2FE)
                        : color.withValues(alpha: 0.10)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: effectiveColor, size: 18),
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
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.6)
                        : const Color(0xFF64748B),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    hintText: '0',
                    hintStyle: TextStyle(
                      color: isDark ? Colors.white24 : const Color(0xFF94A3B8),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: isDark
                  ? color.withValues(alpha: 0.15)
                  : (color == const Color(0xFF00E5FF)
                        ? const Color(0xFFE0F2FE)
                        : color.withValues(alpha: 0.10)),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isDark
                    ? color.withValues(alpha: 0.35)
                    : (color == const Color(0xFF00E5FF)
                          ? const Color(0xFFBAE6FD)
                          : color.withValues(alpha: 0.25)),
              ),
            ),
            child: Text(
              unit,
              style: TextStyle(
                color: effectiveColor,
                fontSize: 11,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCredentialsSection(bool isCoach, bool isDark) {
    final accentColor = isCoach
        ? (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
        : (isDark ? const Color(0xFF10B981) : const Color(0xFF059669));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? accentColor.withValues(alpha: 0.35)
              : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF003B73).withValues(alpha: 0.05),
              blurRadius: 10,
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
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(LucideIcons.keyRound, color: accentColor, size: 17),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'owner.staff.credentials_title'.tr(),
                      style: TextStyle(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'owner.staff.credentials_subtitle'.tr(),
                      style: TextStyle(
                        color: isDark
                            ? Colors.white54
                            : const Color(0xFF64748B),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'owner.staff.copy_credentials_btn'.tr(),
                onPressed: _copyCredentials,
                style: IconButton.styleFrom(
                  backgroundColor: accentColor.withValues(alpha: 0.14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: accentColor.withValues(alpha: 0.35),
                    ),
                  ),
                ),
                icon: Icon(LucideIcons.copy, size: 16, color: accentColor),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Login ID Input
          Container(
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.28)
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : const Color(0xFFCBD5E1),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(LucideIcons.userCheck, color: accentColor, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'owner.staff.login_label'.tr(),
                        style: TextStyle(
                          color: isDark
                              ? Colors.white54
                              : const Color(0xFF64748B),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      TextField(
                        controller: _loginIdController,
                        autocorrect: false,
                        style: TextStyle(
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          hintText: 'coach_login',
                          hintStyle: TextStyle(
                            color: isDark
                                ? Colors.white24
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Password Input
          Container(
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.28)
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : const Color(0xFFCBD5E1),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(LucideIcons.lock, color: accentColor, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'owner.staff.password_label'.tr(),
                        style: TextStyle(
                          color: isDark
                              ? Colors.white54
                              : const Color(0xFF64748B),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      TextField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        autocorrect: false,
                        style: TextStyle(
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: _obscurePassword ? 2.5 : 0.5,
                        ),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          hintText: '••••••',
                          hintStyle: TextStyle(
                            color: isDark
                                ? Colors.white24
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword ? LucideIcons.eyeOff : LucideIcons.eye,
                    size: 18,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Quick Actions Row
          Row(
            children: [
              Expanded(
                child: _buildCredentialActionChip(
                  icon: LucideIcons.sparkles,
                  label: 'owner.staff.generate_password_btn'.tr(),
                  color: accentColor,
                  isDark: isDark,
                  onTap: _generateRandomPassword,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildCredentialActionChip(
                  icon: LucideIcons.rotateCcw,
                  label: 'owner.staff.reset_password_1_btn'.tr(),
                  color: const Color(0xFFF59E0B),
                  isDark: isDark,
                  onTap: _resetPasswordToDefault,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: _buildCredentialActionChip(
              icon: LucideIcons.copy,
              label: 'owner.staff.copy_credentials_btn'.tr(),
              color: const Color(0xFF10B981),
              isDark: isDark,
              onTap: _copyCredentials,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCredentialActionChip({
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.14 : 0.10),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13.5, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
