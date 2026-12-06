import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/theme.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_invitation_service.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _ChildEntry {
  final TextEditingController nameController;
  final TextEditingController ageController;
  final FocusNode nameFocusNode;
  final FocusNode ageFocusNode;

  _ChildEntry({String? name, String? age})
    : nameController = TextEditingController(text: name),
      ageController = TextEditingController(text: age),
      nameFocusNode = FocusNode(),
      ageFocusNode = FocusNode();

  void dispose() {
    nameController.dispose();
    ageController.dispose();
    nameFocusNode.dispose();
    ageFocusNode.dispose();
  }
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  final _ageController = TextEditingController();
  final _nameFocusNode = FocusNode();
  final _phoneFocusNode = FocusNode();
  final _ageFocusNode = FocusNode();
  final List<_ChildEntry> _children = [];

  late String _selectedBranchId;
  bool _isAdultOnly = true;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authControllerProvider);
    final fbUser = Firebase.apps.isNotEmpty
        ? FirebaseAuth.instance.currentUser
        : null;

    _selectedBranchId = (user?.branchId != null && user!.branchId.isNotEmpty)
        ? user.branchId
        : 'kyiv';

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (user?.branchId == null || user!.branchId.isEmpty)) {
        final currentEffective = ref.read(effectiveBranchProvider).id;
        if (_selectedBranchId != currentEffective) {
          setState(() {
            _selectedBranchId = currentEffective;
          });
        }
      }
    });

    final initialName =
        (user?.name != null &&
            user!.name.trim().isNotEmpty &&
            user.name != 'New User')
        ? user.name.trim()
        : (fbUser?.displayName?.trim().isNotEmpty == true
              ? fbUser!.displayName!.trim()
              : '');

    _nameController = TextEditingController(text: initialName);
    _phoneController = TextEditingController(text: user?.phone ?? '');
    _children.add(_ChildEntry());
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _ageController.dispose();
    _nameFocusNode.dispose();
    _phoneFocusNode.dispose();
    _ageFocusNode.dispose();
    for (var child in _children) {
      child.dispose();
    }
    super.dispose();
  }

  void _addChild() {
    setState(() {
      _children.add(_ChildEntry());
    });
  }

  void _removeChild(int index) {
    setState(() {
      _children[index].dispose();
      _children.removeAt(index);
    });
  }

  Future<void> _submit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_formKey.currentState!.validate()) return;

    final clientAge = int.tryParse(_ageController.text.trim());
    final childrenData = _isAdultOnly
        ? null
        : _children
              .where((c) => c.nameController.text.trim().isNotEmpty)
              .map(
                (c) => {
                  'name': c.nameController.text.trim(),
                  'age': int.tryParse(c.ageController.text.trim()),
                },
              )
              .toList();

    setState(() => _isLoading = true);

    try {
      await ref
          .read(authControllerProvider.notifier)
          .completeOnboarding(
            _nameController.text.trim(),
            _phoneController.text.trim(),
            branchId: _selectedBranchId,
            age: clientAge,
            isAdultOnly: _isAdultOnly,
            children: childrenData != null && childrenData.isNotEmpty
                ? childrenData
                : null,
          );
      final updatedBranchId =
          ref.read(authControllerProvider)?.branchId ?? _selectedBranchId;
      if (updatedBranchId.trim().isNotEmpty) {
        await ref
            .read(tenancyControllerProvider.notifier)
            .selectBranch(updatedBranchId.trim());
      }
      if (mounted) {
        context.go('/parent');
      }
    } catch (e) {
      if (mounted) {
        final cleanError = AuthErrorLocalizer.localize(
          e,
          languageCode: context.locale.languageCode,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'onboarding.registration_error'.tr(args: [cleanError]),
            ),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Subscribe directly to EasyLocalization and Localizations scope so route rebuilds immediately on locale changes
    final _ = (context.locale, Localizations.maybeLocaleOf(context));
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background Image
          Image.asset(
            'assets/images/new_background.jpg',
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) =>
                Container(color: const Color(0xFF003B73)),
          ),
          // Gradient overlay
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  const Color(0xFF001F3F).withValues(alpha: 0.8),
                  const Color(0xFF001F3F).withValues(alpha: 0.96),
                ],
                stops: const [0.0, 0.45, 1.0],
              ),
            ),
          ),
          SafeArea(
            child: Stack(
              children: [
                Center(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20.0,
                      vertical: 24.0,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(30),
                        child: Container(
                          padding: const EdgeInsets.all(26),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF0C223C,
                            ).withValues(alpha: 0.95),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(
                              color: const Color(
                                0xFF38BDF8,
                              ).withValues(alpha: 0.3),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFF38BDF8,
                                ).withValues(alpha: 0.12),
                                blurRadius: 30,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                      'onboarding.welcome'.tr(),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 30,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 1.5,
                                      ),
                                    )
                                    .animate()
                                    .fadeIn(duration: 500.ms)
                                    .slideY(begin: -0.2, end: 0),
                                const SizedBox(height: 6),
                                Text(
                                  'onboarding.tell_about_yourself'.tr(),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.72),
                                    fontSize: 14.5,
                                  ),
                                ).animate().fadeIn(
                                  delay: 150.ms,
                                  duration: 500.ms,
                                ),
                                const SizedBox(height: 22),

                                // Branch Selector (VisionOS Glassmorphic Cards)
                                _buildBranchSelector().animate().fadeIn(
                                  delay: 180.ms,
                                  duration: 400.ms,
                                ),
                                const SizedBox(height: 20),

                                // Adult vs Children Segmented Switcher
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.15,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: GestureDetector(
                                          onTap: () => setState(
                                            () => _isAdultOnly = true,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              gradient: _isAdultOnly
                                                  ? const LinearGradient(
                                                      colors: [
                                                        Color(0xFF38BDF8),
                                                        Color(0xFF0072FF),
                                                      ],
                                                    )
                                                  : null,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            alignment: Alignment.center,
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                  ),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Icon(
                                                    LucideIcons.user,
                                                    size: 16,
                                                    color: _isAdultOnly
                                                        ? Colors.white
                                                        : Colors.white70,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Flexible(
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(
                                                        'onboarding.i_swim_myself'
                                                            .tr(),
                                                        style: TextStyle(
                                                          color: _isAdultOnly
                                                              ? Colors.white
                                                              : Colors.white70,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 13,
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
                                      Expanded(
                                        child: GestureDetector(
                                          onTap: () => setState(
                                            () => _isAdultOnly = false,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              gradient: !_isAdultOnly
                                                  ? const LinearGradient(
                                                      colors: [
                                                        Color(0xFF38BDF8),
                                                        Color(0xFF0072FF),
                                                      ],
                                                    )
                                                  : null,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            alignment: Alignment.center,
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                  ),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Icon(
                                                    LucideIcons.baby,
                                                    size: 16,
                                                    color: !_isAdultOnly
                                                        ? Colors.white
                                                        : Colors.white70,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Flexible(
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(
                                                        'onboarding.for_my_children'
                                                            .tr(),
                                                        style: TextStyle(
                                                          color: !_isAdultOnly
                                                              ? Colors.white
                                                              : Colors.white70,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 13,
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
                                    ],
                                  ),
                                ).animate().fadeIn(
                                  delay: 200.ms,
                                  duration: 400.ms,
                                ),

                                const SizedBox(height: 20),

                                _buildTextField(
                                  controller: _nameController,
                                  focusNode: _nameFocusNode,
                                  icon: LucideIcons.user,
                                  hint: 'onboarding.name_hint'.tr(),
                                  textInputAction: TextInputAction.next,
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                      ? 'onboarding.name_error'.tr()
                                      : null,
                                ),

                                const SizedBox(height: 14),

                                _buildTextField(
                                  controller: _phoneController,
                                  focusNode: _phoneFocusNode,
                                  icon: LucideIcons.phone,
                                  hint: 'onboarding.phone_hint'.tr(),
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: false,
                                        signed: false,
                                      ),
                                  textInputAction: TextInputAction.next,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(15),
                                  ],
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                      ? 'onboarding.phone_error'.tr()
                                      : null,
                                ),

                                const SizedBox(height: 14),

                                _buildTextField(
                                  controller: _ageController,
                                  focusNode: _ageFocusNode,
                                  icon: LucideIcons.calendar,
                                  hint: 'onboarding.age_hint'.tr(),
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: false,
                                        signed: false,
                                      ),
                                  textInputAction: TextInputAction.done,
                                  onFieldSubmitted: (_) => FocusManager
                                      .instance
                                      .primaryFocus
                                      ?.unfocus(),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(3),
                                  ],
                                  validator: (v) {
                                    if (v == null || v.trim().isEmpty) {
                                      return 'onboarding.age_error'.tr();
                                    }
                                    final age = int.tryParse(v.trim());
                                    if (age == null || age < 16 || age > 110) {
                                      return age != null && age < 16
                                          ? 'onboarding.age_min_16_error'.tr()
                                          : 'onboarding.age_error'.tr();
                                    }
                                    return null;
                                  },
                                ),

                                const SizedBox(height: 22),

                                // Children Section or Adult Note
                                if (_isAdultOnly) ...[
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.05,
                                      ),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: const Color(
                                          0xFF38BDF8,
                                        ).withValues(alpha: 0.3),
                                        width: 1.2,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: const Color(
                                              0xFF38BDF8,
                                            ).withValues(alpha: 0.15),
                                          ),
                                          child: const Icon(
                                            LucideIcons.sparkles,
                                            color: Color(0xFF38BDF8),
                                            size: 22,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'onboarding.adult_swimmer_title'
                                                    .tr(),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                'onboarding.adult_swimmer_desc'
                                                    .tr(),
                                                style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ).animate().fadeIn(duration: 400.ms),
                                ] else ...[
                                  Row(
                                    children: [
                                      const Icon(
                                        LucideIcons.baby,
                                        color: Color(0xFF38BDF8),
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'onboarding.children_title'.tr(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  ...List.generate(_children.length, (index) {
                                    final child = _children[index];
                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 14),
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.05,
                                        ),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: const Color(
                                            0xFF38BDF8,
                                          ).withValues(alpha: 0.25),
                                          width: 1,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                'onboarding.child_index'.tr(
                                                  args: ['${index + 1}'],
                                                ),
                                                style: const TextStyle(
                                                  color: Color(0xFF38BDF8),
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13.5,
                                                ),
                                              ),
                                              if (_children.length > 1)
                                                IconButton(
                                                  icon: const Icon(
                                                    LucideIcons.trash2,
                                                    color: Colors.redAccent,
                                                    size: 18,
                                                  ),
                                                  padding: EdgeInsets.zero,
                                                  constraints:
                                                      const BoxConstraints(),
                                                  onPressed: () =>
                                                      _removeChild(index),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          _buildTextField(
                                            controller: child.nameController,
                                            focusNode: child.nameFocusNode,
                                            icon: LucideIcons.baby,
                                            hint: 'onboarding.child_name_hint'
                                                .tr(),
                                            textInputAction:
                                                TextInputAction.next,
                                            validator: (v) =>
                                                v == null || v.trim().isEmpty
                                                ? 'onboarding.child_name_error'
                                                      .tr()
                                                : null,
                                          ),
                                          const SizedBox(height: 10),
                                          _buildTextField(
                                            controller: child.ageController,
                                            focusNode: child.ageFocusNode,
                                            icon: LucideIcons.calendarDays,
                                            hint: 'onboarding.child_age_hint'
                                                .tr(),
                                            keyboardType:
                                                const TextInputType.numberWithOptions(
                                                  decimal: false,
                                                  signed: false,
                                                ),
                                            textInputAction:
                                                TextInputAction.done,
                                            onFieldSubmitted: (_) =>
                                                FocusManager
                                                    .instance
                                                    .primaryFocus
                                                    ?.unfocus(),
                                            inputFormatters: [
                                              FilteringTextInputFormatter
                                                  .digitsOnly,
                                              LengthLimitingTextInputFormatter(
                                                2,
                                              ),
                                            ],
                                            validator: (v) {
                                              if (v == null ||
                                                  v.trim().isEmpty) {
                                                return 'onboarding.child_age_error'
                                                    .tr();
                                              }
                                              final a = int.tryParse(v.trim());
                                              if (a == null ||
                                                  a < 1 ||
                                                  a > 15) {
                                                return a != null && a > 15
                                                    ? 'onboarding.child_age_max_15_error'
                                                          .tr()
                                                    : 'onboarding.child_age_range_error'
                                                          .tr();
                                              }
                                              return null;
                                            },
                                          ),
                                        ],
                                      ),
                                    );
                                  }),

                                  // Add Child Button
                                  Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: _addChild,
                                      borderRadius: BorderRadius.circular(16),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                          horizontal: 16,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.06,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          border: Border.all(
                                            color: const Color(
                                              0xFF38BDF8,
                                            ).withValues(alpha: 0.35),
                                            width: 1.1,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            const Icon(
                                              LucideIcons.plus,
                                              color: Color(0xFF38BDF8),
                                              size: 18,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              'onboarding.add_more_child_btn'
                                                  .tr()
                                                  .replaceFirst(
                                                    RegExp(r'^\+\s*'),
                                                    '',
                                                  ),
                                              style: const TextStyle(
                                                color: Color(0xFF38BDF8),
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],

                                const SizedBox(height: 28),

                                // Submit Button
                                Container(
                                  height: 54,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF38BDF8),
                                        Color(0xFF0072FF),
                                      ],
                                      begin: Alignment.centerLeft,
                                      end: Alignment.centerRight,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(
                                          0xFF38BDF8,
                                        ).withValues(alpha: 0.4),
                                        blurRadius: 18,
                                        offset: const Offset(0, 5),
                                      ),
                                    ],
                                  ),
                                  child: ElevatedButton(
                                    onPressed: _isLoading ? null : _submit,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                    ),
                                    child: _isLoading
                                        ? const SizedBox(
                                            height: 22,
                                            width: 22,
                                            child: CircularProgressIndicator(
                                              color: Colors.white,
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              'onboarding.complete_registration'
                                                  .tr(),
                                              maxLines: 1,
                                              style: const TextStyle(
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.bold,
                                                letterSpacing: 1,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                  ),
                                ).animate().fadeIn(
                                  delay: 450.ms,
                                  duration: 400.ms,
                                ),
                                const SizedBox(height: 14),
                                OutlinedButton.icon(
                                  onPressed: _isLoading ? null : _showClaimExistingCardDialog,
                                  icon: const Icon(
                                    LucideIcons.creditCard,
                                    size: 17,
                                    color: Color(0xFF38BDF8),
                                  ),
                                  label: Text(
                                    'onboarding.claim_card_btn'.tr(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFF7DD3FC),
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    side: BorderSide(
                                      color: const Color(0xFF38BDF8).withValues(alpha: 0.45),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 16,
                  left: 16,
                  child: IconButton(
                    icon: const Icon(
                      LucideIcons.arrowLeft,
                      color: Colors.white,
                      size: 28,
                    ),
                    onPressed: () async {
                      final router = GoRouter.of(context);
                      await ref.read(authControllerProvider.notifier).logout();
                      if (mounted) router.go('/?skipSplash=true');
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBranchSelector() {
    final tenancyState = ref.watch(tenancyControllerProvider);
    final branches = tenancyState.availableBranches;
    final lang = context.locale.languageCode;

    Widget buildCardForBranch(dynamic b) {
      final String id = b.id as String;
      final bool isKyiv = id == 'kyiv';
      final bool isVienna = id == 'vienna';
      final invDetails = (!isKyiv && !isVienna)
          ? BranchInvitationService.getInvitationDetails(id)
          : null;
      return _buildBranchCard(
        id: id,
        flag: b.flagEmoji as String,
        city: isKyiv
            ? 'onboarding.city_kyiv'.tr()
            : (isVienna
                  ? 'onboarding.city_vienna'.tr()
                  : b.localizedCity(lang) as String),
        pool: '',
        address: isKyiv
            ? 'onboarding.address_kyiv'.tr()
            : (isVienna
                  ? 'In der Au 2–4'
                  : (invDetails?.address ?? b.city as String)),
        subAddress: isKyiv
            ? 'onboarding.city_kyiv'.tr()
            : (isVienna ? 'Klosterneuburg' : (b.city as String)),
        currencyBadge: '${b.currencySymbol} ${b.currency}',
        isSelected: _selectedBranchId == id,
        onTap: () => setState(() => _selectedBranchId = id),
      );
    }

    final List<Widget> rows = [];
    for (int i = 0; i < branches.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 10));
      if (i + 1 < branches.length) {
        rows.add(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: buildCardForBranch(branches[i])),
                const SizedBox(width: 10),
                Expanded(child: buildCardForBranch(branches[i + 1])),
              ],
            ),
          ),
        );
      } else {
        rows.add(buildCardForBranch(branches[i]));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(
            children: [
              const Icon(
                LucideIcons.mapPin,
                size: 14,
                color: Color(0xFF38BDF8),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'onboarding.branch_and_pool_label'.tr(),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ],
          ),
        ),
        ...rows,
      ],
    );
  }

  Widget _buildBranchCard({
    required String id,
    required String flag,
    required String city,
    required String pool,
    required String address,
    String? subAddress,
    required String currencyBadge,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          gradient: isSelected
              ? const LinearGradient(
                  colors: [Color(0xFF0C3B6E), Color(0xFF042042)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.06),
                    Colors.white.withValues(alpha: 0.02),
                  ],
                ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF38BDF8)
                : Colors.white.withValues(alpha: 0.15),
            width: isSelected ? 1.6 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.28),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Text(flag, style: const TextStyle(fontSize: 19)),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              city,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected
                            ? const Color(0xFF38BDF8)
                            : Colors.transparent,
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF38BDF8)
                              : Colors.white38,
                          width: 1.5,
                        ),
                      ),
                      child: isSelected
                          ? const Icon(
                              LucideIcons.check,
                              size: 12,
                              color: Color(0xFF001F3F),
                            )
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (pool.isNotEmpty) ...[
                  Text(
                    pool,
                    style: TextStyle(
                      color: isSelected
                          ? const Color(0xFF38BDF8)
                          : Colors.white70,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    address,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w400,
                      height: 1.25,
                    ),
                  ),
                ] else ...[
                  Text(
                    address,
                    style: TextStyle(
                      color: isSelected
                          ? const Color(0xFF38BDF8)
                          : Colors.white.withValues(alpha: 0.90),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subAddress ?? city,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w400,
                      height: 1.25,
                    ),
                  ),
                ],
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.15)
                      : Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  currencyBadge,
                  style: TextStyle(
                    color: isSelected
                        ? const Color(0xFF38BDF8)
                        : Colors.white60,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showClaimExistingCardDialog() async {
    final loginCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    bool isClaiming = false;
    bool obscure = true;
    String? errMsg;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF0C223C),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: BorderSide(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.45),
                ),
              ),
              title: Text(
                'onboarding.claim_card_title'.tr(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'onboarding.claim_card_subtitle'.tr(),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: loginCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'onboarding.claim_card_login_hint'.tr(),
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.08),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: passCtrl,
                      obscureText: obscure,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'onboarding.claim_card_password_hint'.tr(),
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.08),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscure ? LucideIcons.eyeOff : LucideIcons.eye,
                            color: Colors.white60,
                            size: 18,
                          ),
                          onPressed: () => setDialogState(() => obscure = !obscure),
                        ),
                      ),
                    ),
                    if (errMsg != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        errMsg!,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isClaiming ? null : () => Navigator.of(dialogCtx).pop(),
                  child: Text(
                    'common.cancel'.tr(),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: isClaiming
                      ? null
                      : () async {
                          final login = loginCtrl.text.trim();
                          final password = passCtrl.text.trim();
                          if (login.isEmpty || password.isEmpty) {
                            setDialogState(() {
                              errMsg = 'onboarding.claim_card_fill_error'.tr();
                            });
                            return;
                          }
                          setDialogState(() {
                            isClaiming = true;
                            errMsg = null;
                          });
                          try {
                            final claimedUser = await ref
                                .read(authControllerProvider.notifier)
                                .claimExistingClientProfile(
                                  login: login,
                                  password: password,
                                );
                            if (claimedUser.branchId.trim().isNotEmpty) {
                              await ref
                                  .read(tenancyControllerProvider.notifier)
                                  .selectBranch(claimedUser.branchId.trim());
                            }
                            if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('onboarding.claim_card_success'.tr()),
                                  backgroundColor: const Color(0xFF10B981),
                                ),
                              );
                              context.go('/parent');
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              setDialogState(() {
                                isClaiming = false;
                                errMsg = AuthErrorLocalizer.localize(
                                  e,
                                  languageCode: context.locale.languageCode,
                                );
                              });
                            }
                          }
                        },
                  child: isClaiming
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text('onboarding.claim_card_submit'.tr()),
                ),
              ],
            );
          },
        );
      },
    );
    loginCtrl.dispose();
    passCtrl.dispose();
  }

  Widget _buildTextField({
    required TextEditingController controller,
    FocusNode? focusNode,
    required IconData icon,
    required String hint,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    void Function(String)? onFieldSubmitted,
    Widget? suffixIcon,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onFieldSubmitted: onFieldSubmitted,
      inputFormatters: inputFormatters,
      validator: validator,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          color: Colors.white.withValues(alpha: 0.5),
          fontSize: 14,
        ),
        prefixIcon: Icon(icon, color: Colors.white70, size: 20),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 42,
          minHeight: 42,
        ),
        suffixIcon: suffixIcon,
        suffixIconConstraints: const BoxConstraints(
          minWidth: 40,
          minHeight: 40,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        isDense: true,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.1),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppTheme.primaryBlue, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.redAccent, width: 2),
        ),
      ),
    );
  }
}
