import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';

import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/parent/models/family.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/subscription/controllers/tariff_catalog_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/admin/presentation/client_management/widgets/client_children_section.dart';
import 'package:swimming_school_app/features/admin/presentation/client_management/widgets/client_subscriptions_section.dart';
import 'package:swimming_school_app/features/admin/presentation/client_management/widgets/client_header.dart';
import 'package:swimming_school_app/features/admin/presentation/client_management/widgets/client_discounts_section.dart';
import 'package:swimming_school_app/features/admin/presentation/client_management/widgets/client_branch_selector.dart';
import 'package:swimming_school_app/features/admin/presentation/client_management/widgets/client_credentials_form.dart';
import 'package:swimming_school_app/features/admin/presentation/client_management/widgets/client_family_section.dart';
import 'package:swimming_school_app/features/admin/presentation/client_management/widgets/client_classes_section.dart';
import 'package:swimming_school_app/shared/utils/password_security_helper.dart';

class EditClientSheet extends ConsumerStatefulWidget {
  final String clientId;
  final String initialName;
  final String initialPhone;
  final int? initialAge;
  final String initialLoginId;
  final String? initialPassword;
  final String? initialBranchId;

  const EditClientSheet({
    super.key,
    required this.clientId,
    required this.initialName,
    required this.initialPhone,
    this.initialAge,
    required this.initialLoginId,
    this.initialPassword,
    this.initialBranchId,
  });

  @override
  ConsumerState<EditClientSheet> createState() => _EditClientSheetState();
}

class _EditClientSheetState extends ConsumerState<EditClientSheet> {
  static const String _hashedPasswordPlaceholder = '••••••';

  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _ageController;
  late TextEditingController _loginIdController;
  late TextEditingController _passwordController;
  late String _selectedBranchId;
  String? _loadedBranchId;
  bool _isLoading = false;
  String? _errorMessage;
  bool _isSuccess = false;

  List<Map<String, dynamic>> get _services {
    ref.watch(tariffCatalogControllerProvider);
    final effectiveBranch = ref.watch(effectiveBranchProvider);
    final targetBranchId = _selectedBranchId.trim().isNotEmpty
        ? _selectedBranchId.trim()
        : effectiveBranch.id;
    return SubscriptionPackageCatalog.getServicesMapForBranch(
      targetBranchId,
    );
  }

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _phoneController = TextEditingController(text: widget.initialPhone);
    _ageController = TextEditingController(
      text: widget.initialAge?.toString() ?? '',
    );
    _loginIdController = TextEditingController(text: widget.initialLoginId);
    final rawInitialPassword = (widget.initialPassword ?? '').trim();
    _passwordController = TextEditingController(
      text: (rawInitialPassword.isEmpty ||
              rawInitialPassword == _hashedPasswordPlaceholder ||
              PasswordSecurityHelper.isHashed(rawInitialPassword))
          ? _hashedPasswordPlaceholder
          : rawInitialPassword,
    );
    _loadedBranchId = widget.initialBranchId;
    _selectedBranchId = widget.initialBranchId ?? 'kyiv';
    if (widget.initialBranchId == null || widget.initialAge == null) {
      _hydrateClientMetadata();
    }
  }

  Future<void> _hydrateClientMetadata() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.clientId)
          .get();
      if (!doc.exists || !mounted) return;
      final data = doc.data() ?? const <String, dynamic>{};
      final docBranchId = (data['branchId'] as String?)?.trim();
      final docAge = (data['age'] as num?)?.toInt();
      setState(() {
        if (docBranchId != null && docBranchId.isNotEmpty) {
          _loadedBranchId = docBranchId;
          if (widget.initialBranchId == null) {
            _selectedBranchId = docBranchId;
          }
        }
        if (widget.initialAge == null &&
            docAge != null &&
            _ageController.text.trim().isEmpty) {
          _ageController.text = docAge.toString();
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _ageController.dispose();
    _loginIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() async {
    if (_nameController.text.trim().isEmpty ||
        _phoneController.text.trim().isEmpty ||
        _loginIdController.text.trim().isEmpty ||
        _passwordController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'admin.fill_all_fields_incl_password'.tr());
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final baselineBranchId = _loadedBranchId ?? widget.initialBranchId;
      final branchChanged =
          baselineBranchId != null &&
          baselineBranchId != _selectedBranchId;

      if (branchChanged) {
        final familySnap = await FirebaseFirestore.instance
            .collection('families')
            .where('parentIds', arrayContains: widget.clientId)
            .limit(1)
            .get();
        final List<String> userIdsToCheck = [widget.clientId];
        if (familySnap.docs.isNotEmpty) {
          final fData = familySnap.docs.first.data();
          final pIds = (fData['parentIds'] as List?)
              ?.map((e) => e.toString())
              .toList();
          if (pIds != null && pIds.isNotEmpty) {
            userIdsToCheck.addAll(pIds);
          }
        }

        final subsSnap = await FirebaseFirestore.instance
            .collection('subscriptions')
            .where('userId', whereIn: userIdsToCheck.toSet().toList())
            .get();
        final hasActive = subsSnap.docs.any((d) {
          final data = d.data();
          return (data['isActive'] as bool? ?? false) &&
              (data['remainingClasses'] as int? ?? 0) > 0;
        });

        if (hasActive) {
          setState(() {
            _isLoading = false;
            _errorMessage =
                'admin.branch_change_reset_subs_error'.tr();
          });
          return;
        }
      }

      final age = int.tryParse(_ageController.text.trim());
      final enteredPassword = _passwordController.text.trim();
      final keptMaskedPassword = enteredPassword == _hashedPasswordPlaceholder;
      final updateData = <String, dynamic>{
        'name': _nameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'loginId': _loginIdController.text.trim(),
        'branchId': _selectedBranchId,
        'branchIds': [_selectedBranchId],
      };
      if (age != null) {
        updateData['age'] = age;
      }

      await ref.read(authControllerProvider.notifier).syncCurrentAuthUserDoc();

      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.clientId)
          .set(updateData, SetOptions(merge: true))
          .timeout(const Duration(seconds: 15));

      await AuthGatewayClient.manageCredentials(
        targetUserId: widget.clientId,
        loginId: _loginIdController.text.trim(),
        password: keptMaskedPassword ? null : enteredPassword,
        role: 'parent',
        branchId: _selectedBranchId,
        branchIds: [_selectedBranchId],
      );

      if (branchChanged) {
        final familySnap = await FirebaseFirestore.instance
            .collection('families')
            .where('parentIds', arrayContains: widget.clientId)
            .get();
        final familyUserIds = <String>{widget.clientId};
        for (final doc in familySnap.docs) {
          final pIds = (doc.data()['parentIds'] as List?)?.map((e) => e.toString()) ?? const [];
          familyUserIds.addAll(pIds);
          await doc.reference.update({'branchId': _selectedBranchId});
        }
        final childrenSnap = await FirebaseFirestore.instance
            .collection('children')
            .where('parentId', whereIn: familyUserIds.toList())
            .get();
        for (final doc in childrenSnap.docs) {
          await doc.reference.update({'branchId': _selectedBranchId});
        }
      }

      if (mounted) {
        final admin = ref.read(authControllerProvider);
        if (admin != null) {
          final branchNote = branchChanged
              ? ' (${'admin.log_branch_changed_to'.tr(namedArgs: {'branch': _selectedBranchId == 'vienna' ? '${'branches.vienna_short'.tr()} 🇦🇹' : '${'branches.kyiv_short'.tr()} 🇺🇦'})})'
              : '';
          await logAdminAction(
            '${'admin.log_client_updated'.tr(namedArgs: {'client': _nameController.text.trim()})}$branchNote',
            admin.id,
            branchId: _selectedBranchId,
          );
        }

        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _isSuccess = true;
        });

        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) {
            Navigator.pop(context);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        String msg = e.toString();
        if (e is TimeoutException || msg.contains('TimeoutException')) {
          msg =
              'common.server_timeout_error'.tr();
        }
        setState(() {
          _isLoading = false;
          _errorMessage = msg;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final maxHeight = mediaQuery.size.height * 0.90;
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [
                  const Color(0xFF0F1E32).withValues(alpha: 0.96),
                  const Color(0xFF070E1A).withValues(alpha: 0.98),
                ]
              : [
                  Colors.white.withValues(alpha: 0.98),
                  const Color(0xFFF0F9FF).withValues(alpha: 0.98),
                ],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.18)
              : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? const Color(0xFF003B73).withValues(alpha: 0.35)
                : const Color(0xFF0284C7).withValues(alpha: 0.12),
            blurRadius: 30,
            offset: const Offset(0, -6),
          ),
          BoxShadow(
            color: const Color(
              0xFF38BDF8,
            ).withValues(alpha: isDark ? 0.20 : 0.08),
            blurRadius: 28,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Fixed Header (outside scroll view, full drag & dismiss zone)
              ClientHeader(isDark: isDark),

              // Scrollable Content
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(
                    bottom:
                        max(
                          mediaQuery.viewInsets.bottom,
                          mediaQuery.padding.bottom,
                        ) +
                        24,
                    left: 24,
                    right: 24,
                    top: 16,
                  ),
                  child: _isSuccess
                      ? _buildSuccessState(isDark: isDark)
                      : _buildFormState(isDark: isDark),
                ),
              ),
            ],
          ),
      ),
    );
  }

  Widget _buildFormState({required bool isDark}) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('families')
          .where('parentIds', arrayContains: widget.clientId)
          .snapshots(),
      builder: (context, familySnapshot) {
        Family? family;
        List<String> parentIds = [widget.clientId];
        if (familySnapshot.hasData && familySnapshot.data!.docs.isNotEmpty) {
          final doc = familySnapshot.data!.docs.first;
          family = Family.fromJson({
            'id': doc.id,
            ...doc.data() as Map<String, dynamic>,
          });
          if (family.parentIds.isNotEmpty) {
            parentIds = family.parentIds;
          }
        }

        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('subscriptions')
              .where('userId', whereIn: parentIds)
              .snapshots(),
          builder: (context, subSnapshot) {
            final userSubs = <Subscription>[];
            if (subSnapshot.hasData) {
              for (final doc in subSnapshot.data!.docs) {
                try {
                  final data = Map<String, dynamic>.from(doc.data() as Map);
                  data['id'] = doc.id;
                  if (data['expiryDate'] is Timestamp) {
                    data['expiryDate'] = (data['expiryDate'] as Timestamp)
                        .toDate()
                        .toIso8601String();
                  }
                  userSubs.add(Subscription.fromJson(data));
                } catch (_) {}
              }
            } else {
              userSubs.addAll(
                ref
                    .watch(subscriptionControllerProvider)
                    .where((s) => parentIds.contains(s.userId)),
              );
            }

            final hasActiveSubs = userSubs.any(
              (s) => s.isActive && s.remainingClasses > 0,
            );

            return Column(
              children: [
                _buildTextField(
                  controller: _nameController,
                  label: 'admin.add_client_name_hint'.tr(),
                  icon: LucideIcons.user,
                  isDark: isDark,
                ).animate().fadeIn(delay: 100.ms).slideX(begin: -0.1),
                const SizedBox(height: 16),

                _buildTextField(
                  controller: _phoneController,
                  label: 'admin.add_client_phone_hint'.tr(),
                  icon: LucideIcons.phone,
                  keyboardType: TextInputType.phone,
                  isDark: isDark,
                ).animate().fadeIn(delay: 200.ms).slideX(begin: -0.1),
                const SizedBox(height: 16),

                _buildTextField(
                  controller: _ageController,
                  label: 'admin.client_age_years_label'.tr(),
                  icon: LucideIcons.calendar,
                  keyboardType: TextInputType.number,
                  isDark: isDark,
                ).animate().fadeIn(delay: 250.ms).slideX(begin: -0.1),
                const SizedBox(height: 16),

                _buildTextField(
                  controller: _loginIdController,
                  label: 'admin.clients_login_label'.tr(),
                  icon: LucideIcons.key,
                  isDark: isDark,
                ).animate().fadeIn(delay: 300.ms).slideX(begin: -0.1),
                const SizedBox(height: 16),

                // Password & Access Management Section
                ClientCredentialsForm(
                  passwordController: _passwordController,
                  loginIdController: _loginIdController,
                  isDark: isDark,
                ).animate().fadeIn(delay: 350.ms).slideX(begin: -0.1),
                const SizedBox(height: 24),

                // Branch Assignment Section
                ClientBranchSelector(
                  selectedBranchId: _selectedBranchId,
                  onBranchChanged: (id) {
                    final origBranch =
                        _loadedBranchId ?? widget.initialBranchId ?? 'kyiv';
                    if (id != origBranch && hasActiveSubs) {
                      setState(() {
                        _errorMessage =
                            'admin.branch_change_reset_subs_error'.tr();
                      });
                      return;
                    }
                    setState(() {
                      _selectedBranchId = id;
                      _errorMessage = null;
                    });
                  },
                  isDark: isDark,
                ).animate().fadeIn(delay: 355.ms).slideX(begin: -0.1),
            const SizedBox(height: 32),

            // FAMILY ACCOUNT SECTION
            ClientFamilySection(
              clientId: widget.clientId,
              clientName: widget.initialName,
              initialBranchId: _selectedBranchId,
              family: family,
              parentIds: parentIds,
              isDark: isDark,
            ).animate().fadeIn(delay: 360.ms),
            const SizedBox(height: 32),

            // CHILDREN MANAGEMENT
            ClientChildrenSection(
              clientId: widget.clientId,
              clientName: widget.initialName,
              isDark: isDark,
              parentIds: parentIds,
              family: family,
            ).animate().fadeIn(delay: 380.ms),
            const SizedBox(height: 32),

            ClientSubscriptionsSection(
              clientId: widget.clientId,
              clientName: widget.initialName,
              clientAge: widget.initialAge,
              isDark: isDark,
              parentIds: parentIds,
              family: family,
              userSubs: userSubs,
              services: _services,
            ),

            const SizedBox(height: 32),
            // PERSONAL SUBSCRIPTION DISCOUNTS
            ClientDiscountsSection(
              clientId: widget.clientId,
              clientName: widget.initialName,
              clientAge: widget.initialAge,
              isDark: isDark,
              parentIds: parentIds,
              family: family,
              services: _services,
            ).animate().fadeIn(delay: 370.ms),

            const SizedBox(height: 32),
            ClientClassesSection(
              clientId: widget.clientId,
              clientName: widget.initialName,
              isDark: isDark,
              parentIds: parentIds,
              family: family,
            ),
            const SizedBox(height: 32),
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
                  '${'common.error'.tr()}: $_errorMessage',
                  style: const TextStyle(color: Colors.redAccent, fontSize: 14),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Submit Button (VisionOS Oceanic Gradient)
            Container(
                  width: double.infinity,
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? const [Color(0xFF00D2FF), Color(0xFF0077B6)]
                          : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.40),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (isDark ? const Color(0xFF00B4D8) : const Color(0xFF0284C7))
                            .withValues(alpha: isDark ? 0.40 : 0.25),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _isLoading ? null : _submit,
                      borderRadius: BorderRadius.circular(16),
                      child: Center(
                        child: _isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.2,
                                ),
                              )
                            : Text(
                                'admin.add_client_save_btn'.tr(),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    ),
                  ),
                )
                .animate()
                .fadeIn(delay: 400.ms)
                .scale(begin: const Offset(0.95, 0.95)),
            const SizedBox(height: 40),
          ],
        );
          },
        );
      },
    );
  }

  Widget _buildSuccessState({required bool isDark}) {
    final displayText = 'admin.edit_client_success'.tr();
    return Column(
      children: [
        const Icon(
          LucideIcons.checkCircle,
          color: Color(0xFF10B981),
          size: 64,
        ).animate().scale().fadeIn(),
        const SizedBox(height: 24),
        Text(
          displayText,
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ).animate().fadeIn(delay: 200.ms),
        const SizedBox(height: 40),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required bool isDark,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      style: TextStyle(
        color: isDark ? Colors.white : const Color(0xFF0F172A),
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
      ),
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: isDark
              ? Colors.white.withValues(alpha: 0.5)
              : const Color(0xFF64748B),
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        prefixIcon: Icon(
          icon,
          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
          size: 18,
        ),
        filled: true,
        fillColor: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : const Color(0xFFF8FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.15)
                : const Color(0xFFBAE6FD),
            width: 1.2,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.15)
                : const Color(0xFFBAE6FD),
            width: 1.2,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
            width: 1.5,
          ),
        ),
      ),
    );
  }
}
