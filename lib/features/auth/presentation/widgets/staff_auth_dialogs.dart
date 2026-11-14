import 'dart:ui';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/shared/widgets/premium_loading_indicator.dart';

InputDecoration buildAuthModalInputDecoration({
  required String hintText,
  required IconData prefixIcon,
  Widget? suffixIcon,
  Color accentColor = const Color(0xFF00E5FF),
}) {
  return InputDecoration(
    hintText: hintText,
    hintStyle: TextStyle(
      color: Colors.white.withValues(alpha: 0.38),
      fontSize: 14,
    ),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    filled: true,
    fillColor: Colors.white.withValues(alpha: 0.06),
    prefixIcon: Padding(
      padding: const EdgeInsets.only(left: 14, right: 10),
      child: Icon(
        prefixIcon,
        color: accentColor,
        size: 19,
      ),
    ),
    prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
    suffixIcon: suffixIcon,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: accentColor, width: 1.6),
    ),
  );
}

Widget buildAuthModalSubmitButton({
  required String title,
  required IconData icon,
  required bool isLoading,
  required VoidCallback onPressed,
  List<Color> accentColors = const [Color(0xFF00E5FF), Color(0xFF0072FF)],
}) {
  final bool isStaff = accentColors.isNotEmpty &&
      (accentColors.first == const Color(0xFFFFB300) ||
          accentColors.first.toARGB32() == 0xFFFFB300);

  final gradientColors = isStaff
      ? const [Color(0xFF382305), Color(0xFF1F1302)]
      : const [Color(0xFF0E3D64), Color(0xFF082038)];

  final borderColor = isStaff
      ? const Color(0xFFFFB300).withValues(alpha: 0.70)
      : const Color(0xFF00E5FF).withValues(alpha: 0.65);

  final glowColor = isStaff
      ? const Color(0xFFFFB300).withValues(alpha: 0.35)
      : const Color(0xFF00E5FF).withValues(alpha: 0.30);

  final iconColor = isStaff
      ? const Color(0xFFFFB300)
      : const Color(0xFF00E5FF);

  return Container(
    width: double.infinity,
    height: 56,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: LinearGradient(
        colors: gradientColors,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(
        color: borderColor,
        width: 1.4,
      ),
      boxShadow: [
        BoxShadow(
          color: glowColor,
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.transparent,
        shadowColor: Colors.transparent,
        padding: EdgeInsets.zero,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      onPressed: isLoading
          ? null
          : () {
              HapticFeedback.lightImpact();
              onPressed();
            },
      child: isLoading
          ? PremiumLoadingIndicator(size: 24, color: iconColor)
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: iconColor, size: 19),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        title,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: isStaff ? 0.8 : 0.5,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    ),
  );
}

void showStaffLoginModal({
  required BuildContext context,
  required WidgetRef ref,
  required void Function(BuildContext, String, {Color color}) showModalToast,
  required VoidCallback clearModalToast,
}) {
  final staffLoginController = TextEditingController();
  final staffPasswordController = TextEditingController();

  bool isStaffLoading = false;
  bool obscureStaffPassword = true;

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.78),
    isScrollControlled: true,
    builder: (modalContext) {
      return StatefulBuilder(
        builder: (BuildContext builderContext, StateSetter setModalState) {
          Future<void> submitStaffLogin() async {
            final login = staffLoginController.text.trim();
            final password = staffPasswordController.text.trim();
            if (login.isEmpty || password.isEmpty) {
              showModalToast(modalContext, 'auth.staff_fill_all_fields'.tr(), color: Colors.amber.shade800);
              return;
            }

            try {
              setModalState(() => isStaffLoading = true);
              final notifier = ref.read(authControllerProvider.notifier);

              await notifier.signInStaffWithPassword(login: login, password: password);
            } catch (e) {
              if (modalContext.mounted) {
                setModalState(() => isStaffLoading = false);
                final cleanError = AuthErrorLocalizer.localize(
                  e,
                  languageCode: modalContext.locale.languageCode,
                );
                showModalToast(modalContext, 'auth.staff_login_error'.tr(args: [cleanError]));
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
                        const Color(0xFF141F32).withValues(alpha: 0.98),
                        const Color(0xFF090E18).withValues(alpha: 0.99),
                      ],
                    ),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(34),
                    ),
                    border: Border(
                      top: BorderSide(
                        color: Colors.amber.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.amber.withValues(alpha: 0.12),
                        blurRadius: 36,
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
                          Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              margin: const EdgeInsets.only(bottom: 16),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFFFB300), Color(0xFFE65100)],
                                ),
                                borderRadius: BorderRadius.circular(2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.amber.withValues(alpha: 0.45),
                                    blurRadius: 10,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.amber.withValues(alpha: 0.15),
                                  border: Border.all(
                                    color: Colors.amber.withValues(alpha: 0.5),
                                    width: 1.2,
                                  ),
                                ),
                                child: const Icon(
                                  LucideIcons.shieldCheck,
                                  color: Color(0xFFFFB300),
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'auth.staff_portal_title'.tr(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.5,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'auth.staff_portal_subtitle'.tr(),
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(LucideIcons.x, size: 20, color: Colors.white70),
                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                                  shape: const CircleBorder(),
                                  padding: const EdgeInsets.all(7),
                                ),
                                onPressed: () => Navigator.of(modalContext).pop(),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          TextField(
                            controller: staffLoginController,
                            style: const TextStyle(color: Colors.white, fontSize: 14.5),
                            autocorrect: false,
                            textInputAction: TextInputAction.next,
                            decoration: buildAuthModalInputDecoration(
                              hintText: 'auth.staff_login_hint'.tr(),
                              prefixIcon: LucideIcons.badgeCheck,
                              accentColor: const Color(0xFFFFB300),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: staffPasswordController,
                            obscureText: obscureStaffPassword,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
                            ),
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => submitStaffLogin(),
                            decoration: buildAuthModalInputDecoration(
                              hintText: 'auth.staff_password_hint'.tr(),
                              prefixIcon: LucideIcons.keyRound,
                              accentColor: const Color(0xFFFFB300),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  obscureStaffPassword ? LucideIcons.eyeOff : LucideIcons.eye,
                                  color: Colors.white54,
                                  size: 19,
                                ),
                                onPressed: () => setModalState(() {
                                  obscureStaffPassword = !obscureStaffPassword;
                                }),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                            ),
                            child: Row(
                              children: [
                                Icon(LucideIcons.shieldCheck, size: 14, color: Colors.amber.withValues(alpha: 0.85)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'auth.staff_password_notice'.tr(),
                                    style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          buildAuthModalSubmitButton(
                            title: 'auth.staff_submit_btn'.tr(),
                            icon: LucideIcons.logIn,
                            isLoading: isStaffLoading,
                            accentColors: const [Color(0xFFFFB300), Color(0xFFE65100)],
                            onPressed: submitStaffLogin,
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
  ).whenComplete(clearModalToast);
}

