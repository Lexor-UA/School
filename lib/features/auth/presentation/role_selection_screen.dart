import 'dart:ui';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/shared/widgets/premium_loading_indicator.dart';
import 'package:swimming_school_app/shared/widgets/premium_language_switcher.dart';
import 'package:swimming_school_app/features/auth/presentation/password_recovery_screen.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart'
    as swimming_school_app;
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/auth/presentation/widgets/staff_auth_dialogs.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/shared/widgets/legal_documents_sheet.dart';

class RoleSelectionScreen extends ConsumerStatefulWidget {
  final bool skipSplash;
  final String? initialBranchId;
  const RoleSelectionScreen({
    super.key,
    this.skipSplash = false,
    this.initialBranchId,
  });

  /// Determines whether an existing session should auto-login on cold start.
  ///
  /// - Requires a real authenticated [user] (`authState != null`).
  /// - Staff roles (`coach`, `admin`, `owner`, `superAdmin`) never use `/onboarding` and may auto-login.
  /// - Clients (`parent`) auto-login ONLY when registration was previously completed
  ///   (`needsOnboardingPref == false`, or `needsOnboardingPref == null` with a non-empty `phone`).
  static bool shouldAutoLoginOnColdStart({
    required AppUser? user,
    required bool? needsOnboardingPref,
  }) {
    if (user == null) return false;
    if (user.role != UserRole.parent) return true;
    if (needsOnboardingPref == true) return false;
    if (needsOnboardingPref == null &&
        (user.phone == null || user.phone!.trim().isEmpty)) {
      return false;
    }
    return true;
  }

  @override
  ConsumerState<RoleSelectionScreen> createState() =>
      _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends ConsumerState<RoleSelectionScreen> {
  bool _isLoading = false;
  late bool _splashFinished = widget.skipSplash;
  bool _isAuthenticatingBiometrics = false;
  final LocalAuthentication _auth = LocalAuthentication();
  OverlayEntry? _activeModalSnack;

  void _showModalToast(
    BuildContext ctx,
    String message, {
    Color color = const Color(0xFFEF4444),
  }) {
    _clearModalToast();
    if (!ctx.mounted) return;
    final overlay = Overlay.of(ctx, rootOverlay: true);
    final cleanMsg = message.replaceAll('Exception: ', '');
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (c) {
        final bottomInset = MediaQuery.of(c).viewInsets.bottom;
        return Positioned(
          bottom: bottomInset > 0 ? bottomInset + 16 : 24,
          left: 16,
          right: 16,
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Text(
                cleanMsg,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        );
      },
    );
    _activeModalSnack = entry;
    overlay.insert(entry);
    Future.delayed(const Duration(seconds: 4), () {
      if (entry == _activeModalSnack && entry.mounted) {
        entry.remove();
        _activeModalSnack = null;
      }
    });
  }

  void _clearModalToast() {
    if (_activeModalSnack?.mounted == true) {
      _activeModalSnack?.remove();
    }
    _activeModalSnack = null;
  }

  @override
  void dispose() {
    _clearModalToast();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // Pre-warm schedule controller in background so coach and parent tabs load instantly
      ref.read(scheduleControllerProvider);

      if (widget.initialBranchId != null) {
        final normalizedBranch = widget.initialBranchId!.trim().toLowerCase();
        if (normalizedBranch == 'vienna') {
          final prefs = ref.read(swimming_school_app.sharedPrefsProvider);
          final manuallyChosen =
              prefs.getBool(AuthErrorLocalizer.manualLanguagePrefKey) == true;
          if (!manuallyChosen && context.locale.languageCode != 'de') {
            await context.setLocale(const Locale('de'));
          }
        }
        if (!mounted) return;
        _showClientAuthModal(context, ref, initialTab: 1);
      }
    });

    if (widget.skipSplash) {
      return;
    }

    Future.delayed(const Duration(milliseconds: 2600), () async {
      if (!mounted) return;
      setState(() => _splashFinished = true);

      final prefs = ref.read(swimming_school_app.sharedPrefsProvider);
      final authState = ref.read(authControllerProvider);
      final needsOnboardingPref = prefs.getBool('needsOnboarding');

      if (RoleSelectionScreen.shouldAutoLoginOnColdStart(
        user: authState,
        needsOnboardingPref: needsOnboardingPref,
      )) {
        // User WAS fully registered & authorized! Trigger Face ID / biometrics automatically
        await _authenticateWithBiometrics(
          targetRole: authState!.role,
          user: authState,
        );
      } else if (authState != null ||
          prefs.getString('userRole') != null ||
          needsOnboardingPref == true) {
        // Clean up any unfinished registration draft so Login screen stays clean
        await ref.read(authControllerProvider.notifier).logout();
      }
    });
  }

  @override
  void didUpdateWidget(covariant RoleSelectionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.skipSplash && !_splashFinished) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_splashFinished) {
          setState(() => _splashFinished = true);
        }
      });
    }
  }

  Future<void> _authenticateWithBiometrics({
    required UserRole targetRole,
    AppUser? user,
  }) async {
    if (_isAuthenticatingBiometrics) return;
    if (mounted) setState(() => _isAuthenticatingBiometrics = true);

    if (kIsWeb) {
      if (mounted) {
        setState(() => _isAuthenticatingBiometrics = false);
        _navigateBasedOnRole(targetRole, user);
      }
      return;
    }

    try {
      final canCheckBiometrics = await _auth.canCheckBiometrics;
      final isDeviceSupported = await _auth.isDeviceSupported();

      if (canCheckBiometrics || isDeviceSupported) {
        bool authenticated = false;
        try {
          authenticated = await _auth.authenticate(
            localizedReason: 'auth.biometrics_reason'.tr(),
            biometricOnly: false,
            persistAcrossBackgrounding: true,
          );
        } catch (e) {
          debugPrint('Biometric auth error during authenticate: $e');
          final errStr = e.toString().toLowerCase();
          // Only bypass if biometrics/credentials are not enrolled or unavailable on emulator/device
          if (errStr.contains('notenrolled') ||
              errStr.contains('nocredentialsset') ||
              errStr.contains('passcodenotset') ||
              errStr.contains('notavailable') ||
              errStr.contains('otheroperating') ||
              errStr.contains('missingplugin')) {
            authenticated = true;
          } else {
            authenticated = false;
          }
        }

        if (authenticated && mounted) {
          final currentUser = user ?? ref.read(authControllerProvider);
          _navigateBasedOnRole(targetRole, currentUser);
        }
      } else {
        // Device doesn't support biometrics, let them in directly
        if (mounted) {
          _navigateBasedOnRole(targetRole, user);
        }
      }
    } catch (e) {
      debugPrint('Biometric auth error: $e');
    } finally {
      if (mounted) {
        setState(() => _isAuthenticatingBiometrics = false);
      }
    }
  }

  void _navigateBasedOnRole(UserRole role, [AppUser? user]) {
    _clearModalToast();
    ScaffoldMessenger.of(context).clearSnackBars();
    final prefs = ref.read(swimming_school_app.sharedPrefsProvider);
    final needsOnboardingPref = prefs.getBool('needsOnboarding');
    final needsOnboarding =
        needsOnboardingPref == true ||
        (needsOnboardingPref == null &&
            user != null &&
            (user.phone == null || user.phone!.trim().isEmpty));

    if (role == UserRole.parent && needsOnboarding) {
      context.go('/onboarding');
      return;
    }

    switch (role) {
      case UserRole.parent:
        context.go('/parent');
        break;
      case UserRole.coach:
        context.go('/coach');
        break;
      case UserRole.admin:
        context.go('/admin');
        break;
      case UserRole.owner:
        context.go('/owner');
        break;
      case UserRole.superAdmin:
        context.go('/superadmin');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final _ = (context.locale, Localizations.maybeLocaleOf(context));
    final staffPortalLabel = 'auth.staff_portal'.tr(context: context);
    final screenHeight = MediaQuery.of(context).size.height;
    final splashOffset =
        screenHeight * 0.28; // Відступ для старту логотипу знизу екрану

    ref.listen(authControllerProvider, (previous, next) {
      if (!_splashFinished) return;

      // Only navigate from ref.listen if an external manual login occurred (e.g. from modal)
      // Do not navigate while Google Sign-In is loading (_isLoading == true), as Google Sign-In handles its own navigation on completion.
      if (next != null &&
          !_isLoading &&
          (previous == null ||
              previous.id != next.id ||
              previous.role != next.role)) {
        _clearModalToast();
        ScaffoldMessenger.of(context).clearSnackBars();
        final rootNav = Navigator.of(context, rootNavigator: true);
        if (rootNav.canPop()) {
          rootNav.pop();
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _navigateBasedOnRole(next.role, next);
          }
        });
      }
    });

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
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

            // Gradient overlay for better text readability at the bottom
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.transparent,
                    const Color(0xFF001F3F).withValues(alpha: 0.5),
                    const Color(0xFF001F3F).withValues(alpha: 0.95),
                  ],
                  stops: const [0.0, 0.4, 0.7, 1.0],
                ),
              ),
            ),

            SafeArea(
              child: Column(
                children: [
                  // Top Bar with Language Selector
                  IgnorePointer(
                    ignoring: !_splashFinished,
                    child:
                        Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20.0,
                                vertical: 12.0,
                              ),
                              child: Align(
                                alignment: Alignment.topRight,
                                child: PremiumLanguageSwitcher(
                                  onLocaleChanged: (_) {
                                    if (mounted) setState(() {});
                                  },
                                ),
                              ),
                            )
                            .animate()
                            .fadeIn(
                              delay: widget.skipSplash ? 0.ms : 2250.ms,
                              duration: widget.skipSplash ? 250.ms : 650.ms,
                              curve: Curves.easeOutCubic,
                            )
                            .slideY(
                              begin: widget.skipSplash ? 0 : -0.15,
                              end: 0,
                              delay: widget.skipSplash ? 0.ms : 2250.ms,
                              duration: widget.skipSplash ? 250.ms : 650.ms,
                              curve: Curves.easeOutCubic,
                            ),
                  ),

                  Expanded(
                    child: LayoutBuilder(
                      builder: (layoutContext, constraints) {
                        return SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24.0,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const SizedBox(height: 30),
                                  // Logo
                                  ClipRect(
                                        child: Align(
                                          alignment: Alignment.topCenter,
                                          heightFactor:
                                              0.8, // Відрізаємо нижні 20% логотипу, де написано "KYIV"
                                          child: Image.asset(
                                            'assets/images/logo_light.png',
                                            height:
                                                75, // Збільшений розмір логотипу
                                            fit: BoxFit.contain,
                                            errorBuilder:
                                                (
                                                  context,
                                                  error,
                                                  stackTrace,
                                                ) => const Text(
                                                  'CITY SWIM',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 40,
                                                    fontWeight: FontWeight.bold,
                                                    fontStyle: FontStyle.italic,
                                                  ),
                                                ),
                                          ),
                                        ),
                                      )
                                      .animate()
                                      .fadeIn(
                                        duration: widget.skipSplash
                                            ? 0.ms
                                            : 900.ms,
                                        curve: Curves.easeOutCubic,
                                      )
                                      .moveY(
                                        begin: widget.skipSplash
                                            ? 0
                                            : splashOffset,
                                        end: 0,
                                        duration: widget.skipSplash
                                            ? 0.ms
                                            : 1400.ms,
                                        delay: widget.skipSplash
                                            ? 0.ms
                                            : 1050.ms,
                                        curve: Curves.easeInOutCubic,
                                      )
                                      .scaleXY(
                                        begin: widget.skipSplash ? 1.0 : 1.35,
                                        end: 1.0,
                                        duration: widget.skipSplash
                                            ? 0.ms
                                            : 1400.ms,
                                        delay: widget.skipSplash
                                            ? 0.ms
                                            : 1050.ms,
                                        curve: Curves.easeInOutCubic,
                                      ),

                                  const SizedBox(height: 50),

                                  IgnorePointer(
                                    ignoring: !_splashFinished,
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 480,
                                      ),
                                      child: _buildStandardLoginView(context),
                                    ),
                                  ),

                                  const SizedBox(height: 20),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  // Bottom Isolated Staff Access Portal Button + Legal Footer
                  IgnorePointer(
                    ignoring: !_splashFinished,
                    child:
                        Padding(
                              padding: const EdgeInsets.fromLTRB(24, 4, 24, 10),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: Colors.white.withValues(
                                        alpha: 0.85,
                                      ),
                                      backgroundColor: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                        vertical: 9,
                                      ),
                                      minimumSize: const Size(0, 38),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(22),
                                        side: BorderSide(
                                          color: Colors.white.withValues(
                                            alpha: 0.2,
                                          ),
                                          width: 1,
                                        ),
                                      ),
                                    ),
                                    onPressed: () {
                                      HapticFeedback.lightImpact();
                                      showStaffLoginModal(
                                        context: context,
                                        ref: ref,
                                        showModalToast: _showModalToast,
                                        clearModalToast: _clearModalToast,
                                      );
                                    },
                                    icon: const Icon(
                                      LucideIcons.shieldCheck,
                                      size: 15,
                                      color: Color(0xFFFFB300),
                                    ),
                                    label: AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 180,
                                      ),
                                      transitionBuilder: (child, anim) =>
                                          FadeTransition(
                                            opacity: anim,
                                            child: child,
                                          ),
                                      child: Text(
                                        staffPortalLabel,
                                        key: ValueKey(
                                          'staff_$staffPortalLabel',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  const LegalLinksFooter(
                                    forceDarkStyle: true,
                                    showConsentPrefix: true,
                                    fontSize: 11.5,
                                  ),
                                ],
                              ),
                            )
                            .animate()
                            .fadeIn(
                              delay: widget.skipSplash ? 0.ms : 2300.ms,
                              duration: widget.skipSplash ? 250.ms : 650.ms,
                              curve: Curves.easeOutCubic,
                            )
                            .slideY(
                              begin: widget.skipSplash ? 0 : 0.25,
                              end: 0,
                              delay: widget.skipSplash ? 0.ms : 2300.ms,
                              duration: widget.skipSplash ? 250.ms : 650.ms,
                              curve: Curves.easeOutCubic,
                            ),
                  ),
                ],
              ),
            ),

            // Loading Overlay (Thematic)
            if (_isLoading)
              Positioned.fill(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: Container(
                    color: const Color(0xFF001F3F).withValues(alpha: 0.7),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const PremiumLoadingIndicator(
                            size: 80,
                            color: Color(0xFF38BDF8),
                          ),
                          const SizedBox(height: 32),
                          const Text(
                                'CITY SWIM',
                                style: TextStyle(
                                  color: Color(0xFF38BDF8),
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 4,
                                ),
                              )
                              .animate(onPlay: (c) => c.repeat(reverse: true))
                              .shimmer(duration: 1500.ms, color: Colors.white),
                        ],
                      ),
                    ),
                  ),
                ),
              ).animate().fadeIn(duration: 300.ms),
          ],
        ),
      ),
    );
  }

  Widget _buildStandardLoginView(BuildContext context) {
    final orLabel = 'auth.or'.tr(context: context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildPremiumAuthButton(
              context,
              title: 'auth.login_google'.tr(context: context),
              imageAsset: 'assets/images/google_logo.png',
              borderColor: Colors.blue.withValues(alpha: 0.5),
              onPressed: () async {
                HapticFeedback.lightImpact();
                try {
                  setState(() => _isLoading = true);
                  await ref
                      .read(authControllerProvider.notifier)
                      .signInWithGoogle();
                  if (!mounted) return;
                  final authUser = ref.read(authControllerProvider);
                  if (authUser != null) {
                    _navigateBasedOnRole(authUser.role, authUser);
                  }
                } catch (e) {
                  if (!context.mounted) return;
                  final errStr = e.toString();
                  if (errStr.contains('canceled') ||
                      errStr.contains('cancelled') ||
                      errStr.contains('sign_in_canceled')) {
                    return;
                  }
                  final localizedErr = AuthErrorLocalizer.localize(
                    e,
                    languageCode: context.locale.languageCode,
                  );
                  String friendlyMsg = 'auth.google_signin_error'.tr(
                    context: context,
                    args: [localizedErr],
                  );
                  if (errStr.contains('-1017') ||
                      errStr.contains('Connection error') ||
                      errStr.contains('org.openid.appauth.general: -5') ||
                      errStr.contains('network_error') ||
                      errStr.contains('kCFErrorDomainCFNetwork')) {
                    friendlyMsg = 'auth.google_network_error'.tr(
                      context: context,
                    );
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Row(
                        children: [
                          const Icon(
                            LucideIcons.alertTriangle,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              friendlyMsg,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                      backgroundColor: const Color(0xFFE11D48),
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      duration: const Duration(seconds: 5),
                    ),
                  );
                } finally {
                  if (mounted) setState(() => _isLoading = false);
                }
              },
            )
            .animate()
            .fadeIn(
              delay: widget.skipSplash ? 0.ms : 1850.ms,
              duration: widget.skipSplash ? 250.ms : 650.ms,
              curve: Curves.easeOutCubic,
            )
            .slideY(
              begin: widget.skipSplash ? 0 : 0.25,
              end: 0,
              delay: widget.skipSplash ? 0.ms : 1850.ms,
              duration: widget.skipSplash ? 250.ms : 650.ms,
              curve: Curves.easeOutCubic,
            ),
        const SizedBox(height: 16),

        _buildPremiumAuthButton(
              context,
              title: 'auth.login_apple'.tr(context: context),
              imageAsset: 'assets/images/apple_logo.png',
              borderColor: Colors.white.withValues(alpha: 0.5),
              backgroundColor: Colors.white.withValues(alpha: 0.04),
              onPressed: () async {
                HapticFeedback.lightImpact();
                try {
                  setState(() => _isLoading = true);
                  await ref
                      .read(authControllerProvider.notifier)
                      .signInWithApple();
                  if (!mounted) return;
                  final authUser = ref.read(authControllerProvider);
                  if (authUser != null) {
                    _navigateBasedOnRole(authUser.role, authUser);
                  }
                } catch (e) {
                  if (!context.mounted) return;
                  final errStr = e.toString();
                  if (errStr.contains('canceled') ||
                      errStr.contains('cancelled') ||
                      errStr.contains('sign_in_canceled')) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Row(
                        children: [
                          const Icon(
                            LucideIcons.alertTriangle,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'auth.apple_signin_error'.tr(
                                context: context,
                                args: [
                                  AuthErrorLocalizer.localize(
                                    e,
                                    languageCode: context.locale.languageCode,
                                  ),
                                ],
                              ),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                      backgroundColor: const Color(0xFFE11D48),
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      duration: const Duration(seconds: 4),
                    ),
                  );
                } finally {
                  if (mounted) setState(() => _isLoading = false);
                }
              },
            )
            .animate()
            .fadeIn(
              delay: widget.skipSplash ? 0.ms : 1960.ms,
              duration: widget.skipSplash ? 250.ms : 650.ms,
              curve: Curves.easeOutCubic,
            )
            .slideY(
              begin: widget.skipSplash ? 0 : 0.25,
              end: 0,
              delay: widget.skipSplash ? 0.ms : 1960.ms,
              duration: widget.skipSplash ? 250.ms : 650.ms,
              curve: Curves.easeOutCubic,
            ),

        const SizedBox(height: 24),
        Row(
              children: [
                Expanded(
                  child: Divider(color: Colors.white.withValues(alpha: 0.2)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, anim) =>
                        FadeTransition(opacity: anim, child: child),
                    child: Text(
                      orLabel,
                      key: ValueKey('or_$orLabel'),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Divider(color: Colors.white.withValues(alpha: 0.2)),
                ),
              ],
            )
            .animate()
            .fadeIn(
              delay: widget.skipSplash ? 0.ms : 2070.ms,
              duration: widget.skipSplash ? 250.ms : 600.ms,
              curve: Curves.easeOutCubic,
            )
            .slideY(
              begin: widget.skipSplash ? 0 : 0.25,
              end: 0,
              delay: widget.skipSplash ? 0.ms : 2070.ms,
              duration: widget.skipSplash ? 250.ms : 600.ms,
              curve: Curves.easeOutCubic,
            ),
        const SizedBox(height: 24),

        _buildPremiumAuthButton(
              context,
              title: 'auth.login_email'.tr(context: context),
              icon: LucideIcons.user,
              iconColor: Colors.white,
              borderColor: const Color(0xFF38BDF8).withValues(alpha: 0.5),
              backgroundColor: const Color(0xFF38BDF8).withValues(alpha: 0.05),
              onPressed: () {
                HapticFeedback.lightImpact();
                _showClientAuthModal(context, ref, initialTab: 0);
              },
            )
            .animate()
            .fadeIn(
              delay: widget.skipSplash ? 0.ms : 2180.ms,
              duration: widget.skipSplash ? 250.ms : 650.ms,
              curve: Curves.easeOutCubic,
            )
            .slideY(
              begin: widget.skipSplash ? 0 : 0.25,
              end: 0,
              delay: widget.skipSplash ? 0.ms : 2180.ms,
              duration: widget.skipSplash ? 250.ms : 650.ms,
              curve: Curves.easeOutCubic,
            ),
      ],
    );
  }

  Widget _buildPremiumAuthButton(
    BuildContext context, {
    required String title,
    IconData? icon,
    String? imageAsset,
    Color? iconColor,
    required Color borderColor,
    Color backgroundColor = Colors.transparent,
    required VoidCallback onPressed,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: borderColor.withValues(alpha: 0.1),
            blurRadius: 15,
            spreadRadius: 0,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor: backgroundColor,
              foregroundColor: Colors.white,
              side: BorderSide(color: borderColor, width: 1.5),
              minimumSize: const Size(double.infinity, 58),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            onPressed: _isLoading ? null : onPressed,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (imageAsset != null)
                  Image.asset(
                    imageAsset,
                    height: 24,
                    errorBuilder: (c, e, s) =>
                        Icon(LucideIcons.globe, color: borderColor),
                  )
                else if (icon != null)
                  Icon(icon, size: 22, color: iconColor ?? Colors.white),

                const SizedBox(width: 12),
                Flexible(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, anim) =>
                        FadeTransition(opacity: anim, child: child),
                    child: FittedBox(
                      key: ValueKey('btn_$title'),
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: Text(
                        title,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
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
    );
  }

  void _showClientAuthModal(
    BuildContext context,
    WidgetRef ref, {
    int initialTab = 0,
  }) {
    final loginController = TextEditingController();
    final loginPasswordController = TextEditingController();

    final regNameController = TextEditingController();
    final regLoginController = TextEditingController();
    final regPasswordController = TextEditingController();

    int activeTab = initialTab;
    String selectedBranchId =
        widget.initialBranchId ?? ref.read(effectiveBranchProvider).id;
    bool isModalLoading = false;
    bool obscureLoginPassword = true;
    bool obscureRegPassword = true;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.75),
      isScrollControlled: true,
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (BuildContext builderContext, StateSetter setModalState) {
            Future<void> submitLogin() async {
              final login = loginController.text.trim();
              final password = loginPasswordController.text.trim();
              if (login.isEmpty || password.isEmpty) {
                _showModalToast(
                  modalContext,
                  'auth.fill_all_login_fields'.tr(),
                  color: Colors.amber.shade800,
                );
                return;
              }

              try {
                setModalState(() => isModalLoading = true);
                final notifier = ref.read(authControllerProvider.notifier);
                await notifier.signInWithEmail(login, password);
              } catch (e) {
                if (modalContext.mounted) {
                  setModalState(() => isModalLoading = false);
                  final localizedErr = AuthErrorLocalizer.localize(
                    e,
                    languageCode: modalContext.locale.languageCode,
                  );
                  _showModalToast(
                    modalContext,
                    'auth.login_error'.tr(args: [localizedErr]),
                  );
                }
              }
            }

            Future<void> submitRegister() async {
              final name = regNameController.text.trim();
              final email = regLoginController.text.trim().toLowerCase();
              final password = regPasswordController.text.trim();

              if (name.isEmpty) {
                _showModalToast(
                  modalContext,
                  'auth.enter_full_name'.tr(),
                  color: Colors.amber.shade800,
                );
                return;
              }

              if (email.isEmpty ||
                  !email.contains('@') ||
                  !email.contains('.')) {
                _showModalToast(
                  modalContext,
                  'auth.enter_valid_email'.tr(),
                  color: Colors.amber.shade800,
                );
                return;
              }

              if (password.length < 6) {
                _showModalToast(
                  modalContext,
                  'auth.password_min_length'.tr(),
                  color: Colors.amber.shade800,
                );
                return;
              }

              try {
                setModalState(() => isModalLoading = true);
                final notifier = ref.read(authControllerProvider.notifier);
                await notifier.registerParentWithPhoneOrEmail(
                  name: name,
                  phone: email,
                  password: password,
                  branchId: selectedBranchId,
                );
              } catch (e) {
                if (modalContext.mounted) {
                  setModalState(() => isModalLoading = false);
                  final localizedErr = AuthErrorLocalizer.localize(
                    e,
                    languageCode: modalContext.locale.languageCode,
                  );
                  _showModalToast(
                    modalContext,
                    'auth.register_error'.tr(args: [localizedErr]),
                  );
                }
              }
            }

            return AnimatedPadding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(modalContext).viewInsets.bottom,
              ),
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(34),
                ),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          const Color(0xFF0D223B).withValues(alpha: 0.97),
                          const Color(0xFF06111D).withValues(alpha: 0.99),
                        ],
                      ),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(34),
                      ),
                      border: Border(
                        top: BorderSide(
                          color: const Color(
                            0xFF38BDF8,
                          ).withValues(alpha: 0.32),
                          width: 1.5,
                        ),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFF0284C7,
                          ).withValues(alpha: 0.14),
                          blurRadius: 32,
                          offset: const Offset(0, -10),
                        ),
                      ],
                    ),
                    child: SafeArea(
                      top: false,
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(22, 14, 22, 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Glowing Oceanic Drag Handle
                            Center(
                              child: Container(
                                width: 40,
                                height: 4,
                                margin: const EdgeInsets.only(bottom: 16),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF38BDF8),
                                      Color(0xFF0284C7),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(
                                        0xFF0284C7,
                                      ).withValues(alpha: 0.30),
                                      blurRadius: 8,
                                      offset: const Offset(0, 1),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // Top bar: Segmented tabs & Close button
                            Row(
                              children: [
                                Expanded(
                                  child: Container(
                                    height: 44,
                                    padding: const EdgeInsets.all(3.5),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                      borderRadius: BorderRadius.circular(22),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.14,
                                        ),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: GestureDetector(
                                            onTap: () {
                                              if (activeTab != 0) {
                                                setModalState(
                                                  () => activeTab = 0,
                                                );
                                              }
                                            },
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                milliseconds: 220,
                                              ),
                                              curve: Curves.easeOutCubic,
                                              decoration: BoxDecoration(
                                                gradient: activeTab == 0
                                                    ? const LinearGradient(
                                                        colors: [
                                                          Color(0xFF0EA5E9),
                                                          Color(0xFF0284C7),
                                                        ],
                                                      )
                                                    : null,
                                                borderRadius:
                                                    BorderRadius.circular(18),
                                                boxShadow: activeTab == 0
                                                    ? [
                                                        BoxShadow(
                                                          color:
                                                              const Color(
                                                                0xFF0284C7,
                                                              ).withValues(
                                                                alpha: 0.26,
                                                              ),
                                                          blurRadius: 8,
                                                        ),
                                                      ]
                                                    : null,
                                              ),
                                              alignment: Alignment.center,
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                    ),
                                                child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        LucideIcons.logIn,
                                                        size: 15,
                                                        color: activeTab == 0
                                                            ? Colors.white
                                                            : Colors.white60,
                                                      ),
                                                      const SizedBox(width: 5),
                                                      Text(
                                                        'auth.tab_login'.tr(),
                                                        style: TextStyle(
                                                          color: activeTab == 0
                                                              ? Colors.white
                                                              : Colors.white60,
                                                          fontSize: 13.5,
                                                          fontWeight:
                                                              activeTab == 0
                                                              ? FontWeight.bold
                                                              : FontWeight.w600,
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
                                        Expanded(
                                          child: GestureDetector(
                                            onTap: () {
                                              if (activeTab != 1) {
                                                setModalState(
                                                  () => activeTab = 1,
                                                );
                                              }
                                            },
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                milliseconds: 220,
                                              ),
                                              curve: Curves.easeOutCubic,
                                              decoration: BoxDecoration(
                                                gradient: activeTab == 1
                                                    ? const LinearGradient(
                                                        colors: [
                                                          Color(0xFF0EA5E9),
                                                          Color(0xFF0284C7),
                                                        ],
                                                      )
                                                    : null,
                                                borderRadius:
                                                    BorderRadius.circular(18),
                                                boxShadow: activeTab == 1
                                                    ? [
                                                        BoxShadow(
                                                          color:
                                                              const Color(
                                                                0xFF0284C7,
                                                              ).withValues(
                                                                alpha: 0.26,
                                                              ),
                                                          blurRadius: 8,
                                                        ),
                                                      ]
                                                    : null,
                                              ),
                                              alignment: Alignment.center,
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                    ),
                                                child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        LucideIcons.userPlus,
                                                        size: 15,
                                                        color: activeTab == 1
                                                            ? Colors.white
                                                            : Colors.white60,
                                                      ),
                                                      const SizedBox(width: 5),
                                                      Text(
                                                        'auth.tab_register'
                                                            .tr(),
                                                        style: TextStyle(
                                                          color: activeTab == 1
                                                              ? Colors.white
                                                              : Colors.white60,
                                                          fontSize: 13.5,
                                                          fontWeight:
                                                              activeTab == 1
                                                              ? FontWeight.bold
                                                              : FontWeight.w600,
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
                                const SizedBox(width: 10),
                                IconButton(
                                  icon: const Icon(
                                    LucideIcons.x,
                                    size: 20,
                                    color: Colors.white70,
                                  ),
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.white.withValues(
                                      alpha: 0.08,
                                    ),
                                    shape: const CircleBorder(),
                                    padding: const EdgeInsets.all(7),
                                  ),
                                  onPressed: () =>
                                      Navigator.of(modalContext).pop(),
                                ),
                              ],
                            ),

                            const SizedBox(height: 20),

                            // FORM BODY WITH SMOOTH SIZE & FADE ANIMATIONS
                            AnimatedSize(
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeOutCubic,
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                transitionBuilder: (child, animation) {
                                  return FadeTransition(
                                    opacity: animation,
                                    child: child,
                                  );
                                },
                                child: activeTab == 0
                                    ? KeyedSubtree(
                                        key: const ValueKey<int>(0),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            // Login, Phone, or Email
                                            TextField(
                                              controller: loginController,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 14.5,
                                              ),
                                              keyboardType: TextInputType.text,
                                              autocorrect: false,
                                              textInputAction:
                                                  TextInputAction.next,
                                              decoration: _modalInputDecoration(
                                                hintText: 'auth.email_login'
                                                    .tr(),
                                                prefixIcon: LucideIcons.user,
                                                suffixIcon:
                                                    loginController
                                                        .text
                                                        .isNotEmpty
                                                    ? IconButton(
                                                        icon: Icon(
                                                          LucideIcons.circleX,
                                                          color: Colors.white
                                                              .withValues(
                                                                alpha: 0.5,
                                                              ),
                                                          size: 18,
                                                        ),
                                                        onPressed: () {
                                                          loginController
                                                              .clear();
                                                          setModalState(() {});
                                                        },
                                                      )
                                                    : null,
                                              ),
                                              onChanged: (_) =>
                                                  setModalState(() {}),
                                            ),

                                            const SizedBox(height: 12),

                                            // Password
                                            TextField(
                                              controller:
                                                  loginPasswordController,
                                              obscureText: obscureLoginPassword,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 14.5,
                                              ),
                                              textInputAction:
                                                  TextInputAction.done,
                                              onSubmitted: (_) => submitLogin(),
                                              decoration: _modalInputDecoration(
                                                hintText: 'auth.password_hint'
                                                    .tr(),
                                                prefixIcon: LucideIcons.lock,
                                                suffixIcon: IconButton(
                                                  icon: Icon(
                                                    obscureLoginPassword
                                                        ? LucideIcons.eyeOff
                                                        : LucideIcons.eye,
                                                    color: Colors.white
                                                        .withValues(
                                                          alpha: 0.65,
                                                        ),
                                                    size: 19,
                                                  ),
                                                  onPressed: () {
                                                    setModalState(
                                                      () => obscureLoginPassword =
                                                          !obscureLoginPassword,
                                                    );
                                                  },
                                                ),
                                              ),
                                            ),

                                            const SizedBox(height: 6),

                                            // Forgot password
                                            Align(
                                              alignment: Alignment.centerRight,
                                              child: TextButton.icon(
                                                style: TextButton.styleFrom(
                                                  foregroundColor: const Color(
                                                    0xFF38BDF8,
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 4,
                                                        vertical: 2,
                                                      ),
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                ),
                                                onPressed: () {
                                                  final initialLogin =
                                                      loginController.text
                                                          .trim();
                                                  Navigator.of(
                                                    modalContext,
                                                  ).pop();
                                                  Navigator.of(context).push(
                                                    MaterialPageRoute(
                                                      builder: (_) =>
                                                          PasswordRecoveryScreen(
                                                            initialLogin:
                                                                initialLogin,
                                                          ),
                                                    ),
                                                  );
                                                },
                                                icon: const Icon(
                                                  LucideIcons.keyRound,
                                                  size: 13,
                                                ),
                                                label: Text(
                                                  'auth.forgot_password_btn'
                                                      .tr(),
                                                  style: const TextStyle(
                                                    color: Color(0xFF38BDF8),
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            ),

                                            const SizedBox(height: 14),

                                            // Login Submit Button
                                            _buildSubmitButton(
                                              title: 'auth.tab_login'.tr(),
                                              icon: LucideIcons.logIn,
                                              isLoading: isModalLoading,
                                              onPressed: submitLogin,
                                            ),
                                            const SizedBox(height: 12),
                                            const LegalLinksFooter(
                                              forceDarkStyle: true,
                                              fontSize: 11.5,
                                            ),
                                          ],
                                        ),
                                      )
                                    : KeyedSubtree(
                                        key: const ValueKey<int>(1),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            // Branch / School Location Selector
                                            Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        left: 4,
                                                        bottom: 6,
                                                      ),
                                                  child: Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      const Padding(
                                                        padding:
                                                            EdgeInsets.only(
                                                              top: 2,
                                                            ),
                                                        child: Icon(
                                                          LucideIcons.mapPin,
                                                          size: 13,
                                                          color: Color(
                                                            0xFF38BDF8,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 5),
                                                      Expanded(
                                                        child: Text(
                                                          'auth.select_training_branch'
                                                              .tr(),
                                                          style: TextStyle(
                                                            color: Colors.white
                                                                .withValues(
                                                                  alpha: 0.85,
                                                                ),
                                                            fontSize: 12.5,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            height: 1.25,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                Consumer(
                                                  builder: (context, ref, _) {
                                                    final branches = ref
                                                        .watch(
                                                          tenancyControllerProvider,
                                                        )
                                                        .availableBranches;
                                                    final useExpanded =
                                                        branches.length <= 2;

                                                    Widget buildBranchItem(
                                                      Branch b,
                                                    ) {
                                                      final isSelected =
                                                          selectedBranchId ==
                                                          b.id;
                                                      return GestureDetector(
                                                        onTap: () => setModalState(
                                                          () =>
                                                              selectedBranchId =
                                                                  b.id,
                                                        ),
                                                        child: AnimatedContainer(
                                                          duration:
                                                              const Duration(
                                                                milliseconds:
                                                                    200,
                                                              ),
                                                          padding:
                                                              const EdgeInsets.symmetric(
                                                                horizontal: 14,
                                                                vertical: 9,
                                                              ),
                                                          decoration: BoxDecoration(
                                                            gradient: isSelected
                                                                ? const LinearGradient(
                                                                    colors: [
                                                                      Color(
                                                                        0xFF0EA5E9,
                                                                      ),
                                                                      Color(
                                                                        0xFF0284C7,
                                                                      ),
                                                                    ],
                                                                  )
                                                                : null,
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  13,
                                                                ),
                                                            boxShadow:
                                                                isSelected
                                                                ? [
                                                                    BoxShadow(
                                                                      color:
                                                                          const Color(
                                                                            0xFF0284C7,
                                                                          ).withValues(
                                                                            alpha:
                                                                                0.28,
                                                                          ),
                                                                      blurRadius:
                                                                          8,
                                                                    ),
                                                                  ]
                                                                : null,
                                                          ),
                                                          child: FittedBox(
                                                            fit: BoxFit
                                                                .scaleDown,
                                                            child: Row(
                                                              mainAxisAlignment:
                                                                  MainAxisAlignment
                                                                      .center,
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                Text(
                                                                  b.flagEmoji,
                                                                  style:
                                                                      const TextStyle(
                                                                        fontSize:
                                                                            15,
                                                                      ),
                                                                ),
                                                                const SizedBox(
                                                                  width: 6,
                                                                ),
                                                                Text(
                                                                  b.localizedCity(
                                                                    context
                                                                        .locale
                                                                        .languageCode,
                                                                  ),
                                                                  style: const TextStyle(
                                                                    color: Colors
                                                                        .white,
                                                                    fontSize:
                                                                        13,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      );
                                                    }

                                                    return Container(
                                                      padding:
                                                          const EdgeInsets.all(
                                                            3.5,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: Colors.white
                                                            .withValues(
                                                              alpha: 0.08,
                                                            ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              16,
                                                            ),
                                                        border: Border.all(
                                                          color: Colors.white
                                                              .withValues(
                                                                alpha: 0.16,
                                                              ),
                                                        ),
                                                      ),
                                                      child: useExpanded
                                                          ? Row(
                                                              children: branches
                                                                  .map(
                                                                    (
                                                                      b,
                                                                    ) => Expanded(
                                                                      child:
                                                                          buildBranchItem(
                                                                            b,
                                                                          ),
                                                                    ),
                                                                  )
                                                                  .toList(),
                                                            )
                                                          : SingleChildScrollView(
                                                              scrollDirection:
                                                                  Axis.horizontal,
                                                              child: Row(
                                                                children: branches
                                                                    .map(
                                                                      (
                                                                        b,
                                                                      ) => Padding(
                                                                        padding: const EdgeInsets.symmetric(
                                                                          horizontal:
                                                                              2,
                                                                        ),
                                                                        child:
                                                                            buildBranchItem(
                                                                              b,
                                                                            ),
                                                                      ),
                                                                    )
                                                                    .toList(),
                                                              ),
                                                            ),
                                                    );
                                                  },
                                                ),
                                              ],
                                            ),

                                            const SizedBox(height: 14),

                                            // Full Name
                                            TextField(
                                              controller: regNameController,
                                              textCapitalization:
                                                  TextCapitalization.words,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 14.5,
                                              ),
                                              textInputAction:
                                                  TextInputAction.next,
                                              decoration: _modalInputDecoration(
                                                hintText: 'auth.full_name_hint'
                                                    .tr(),
                                                prefixIcon: LucideIcons.user,
                                              ),
                                            ),

                                            const SizedBox(height: 12),

                                            // Email
                                            TextField(
                                              controller: regLoginController,
                                              keyboardType:
                                                  TextInputType.emailAddress,
                                              autocorrect: false,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 14.5,
                                              ),
                                              textInputAction:
                                                  TextInputAction.next,
                                              decoration: _modalInputDecoration(
                                                hintText: 'auth.email_hint'
                                                    .tr(),
                                                prefixIcon: LucideIcons.mail,
                                                suffixIcon:
                                                    regLoginController
                                                        .text
                                                        .isNotEmpty
                                                    ? IconButton(
                                                        icon: Icon(
                                                          LucideIcons.circleX,
                                                          color: Colors.white
                                                              .withValues(
                                                                alpha: 0.5,
                                                              ),
                                                          size: 18,
                                                        ),
                                                        onPressed: () {
                                                          regLoginController
                                                              .clear();
                                                          setModalState(() {});
                                                        },
                                                      )
                                                    : null,
                                              ),
                                              onChanged: (_) =>
                                                  setModalState(() {}),
                                            ),

                                            const SizedBox(height: 12),

                                            // Password
                                            TextField(
                                              controller: regPasswordController,
                                              obscureText: obscureRegPassword,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 14.5,
                                              ),
                                              textInputAction:
                                                  TextInputAction.done,
                                              onSubmitted: (_) =>
                                                  submitRegister(),
                                              decoration: _modalInputDecoration(
                                                hintText: 'auth.password_hint'
                                                    .tr(),
                                                prefixIcon: LucideIcons.lock,
                                                suffixIcon: IconButton(
                                                  icon: Icon(
                                                    obscureRegPassword
                                                        ? LucideIcons.eyeOff
                                                        : LucideIcons.eye,
                                                    color: Colors.white
                                                        .withValues(
                                                          alpha: 0.65,
                                                        ),
                                                    size: 19,
                                                  ),
                                                  onPressed: () {
                                                    setModalState(
                                                      () => obscureRegPassword =
                                                          !obscureRegPassword,
                                                    );
                                                  },
                                                ),
                                              ),
                                            ),

                                            const SizedBox(height: 18),

                                            // Register Submit Button
                                            _buildSubmitButton(
                                              title: 'auth.register_submit_btn'
                                                  .tr(),
                                              icon: LucideIcons.userCheck,
                                              isLoading: isModalLoading,
                                              onPressed: submitRegister,
                                            ),
                                            const SizedBox(height: 12),
                                            const LegalLinksFooter(
                                              forceDarkStyle: true,
                                              fontSize: 11.5,
                                            ),
                                          ],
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
              ),
            );
          },
        );
      },
    ).whenComplete(_clearModalToast);
  }

  InputDecoration _modalInputDecoration({
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
    Color accentColor = const Color(0xFF38BDF8),
  }) {
    return buildAuthModalInputDecoration(
      hintText: hintText,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      accentColor: accentColor,
    );
  }

  Widget _buildSubmitButton({
    required String title,
    required IconData icon,
    required bool isLoading,
    required VoidCallback onPressed,
    List<Color> accentColors = const [Color(0xFF38BDF8), Color(0xFF0284C7)],
  }) {
    return buildAuthModalSubmitButton(
      title: title,
      icon: icon,
      isLoading: isLoading,
      onPressed: onPressed,
      accentColors: accentColors,
    );
  }
}
