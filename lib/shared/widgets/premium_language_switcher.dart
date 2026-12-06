import 'dart:math' as math;
import 'dart:ui';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';

/// Metadata for a supported app language.
class AppLanguageOption {
  final Locale locale;
  final String displayCode; // 'UA', 'DE', 'EN', 'RU'
  final String nativeName;

  const AppLanguageOption({
    required this.locale,
    required this.displayCode,
    required this.nativeName,
  });

  static const List<AppLanguageOption> supportedOptions = [
    AppLanguageOption(
      locale: Locale('uk'),
      displayCode: 'UA',
      nativeName: 'Українська',
    ),
    AppLanguageOption(
      locale: Locale('de'),
      displayCode: 'DE',
      nativeName: 'Deutsch',
    ),
    AppLanguageOption(
      locale: Locale('en'),
      displayCode: 'EN',
      nativeName: 'English',
    ),
    AppLanguageOption(
      locale: Locale('ru'),
      displayCode: 'RU',
      nativeName: 'Русский',
    ),
  ];

  static AppLanguageOption fromLanguageCode(String code) {
    final normalized = code.trim().toLowerCase();
    for (final item in supportedOptions) {
      if (item.locale.languageCode == normalized) {
        return item;
      }
    }
    return supportedOptions.first;
  }
}

/// Crisp vector-rendered circular enamel flag medallion with a 3D glass rim.
/// Avoids platform-dependent flag emoji rendering issues across iOS, Android, and Web.
class LanguageFlagMedallion extends StatelessWidget {
  final String languageCode;
  final double size;
  final bool isHighlighted;

  const LanguageFlagMedallion({
    super.key,
    required this.languageCode,
    this.size = 20,
    this.isHighlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: isHighlighted
                ? const Color(0xFF38BDF8).withValues(alpha: 0.42)
                : Colors.black.withValues(alpha: 0.35),
            blurRadius: isHighlighted ? 8 : 4,
            offset: Offset(0, isHighlighted ? 0 : 1.5),
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipOval(
            child: CustomPaint(
              painter: _FlagVectorPainter(languageCode.toLowerCase()),
            ),
          ),
          // Subtle spherical glass gloss & crystal bezel
          IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.34),
                    Colors.white.withValues(alpha: 0.05),
                    Colors.black.withValues(alpha: 0.16),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
                border: Border.all(
                  color: isHighlighted
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.90)
                      : Colors.white.withValues(alpha: 0.48),
                  width: 1.15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlagVectorPainter extends CustomPainter {
  final String code;

  const _FlagVectorPainter(this.code);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()..isAntiAlias = true;

    switch (code) {
      case 'de':
        paint.color = const Color(0xFF111827);
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h / 3 + 0.5), paint);
        paint.color = const Color(0xFFE11D48);
        canvas.drawRect(Rect.fromLTWH(0, h / 3, w, h / 3 + 0.5), paint);
        paint.color = const Color(0xFFFACC15);
        canvas.drawRect(Rect.fromLTWH(0, (h * 2) / 3, w, h / 3), paint);
        break;

      case 'en':
        // Crisp geometric Union Jack
        paint.color = const Color(0xFF012169);
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), paint);

        final diagWhite = Paint()
          ..color = Colors.white
          ..strokeWidth = w * 0.20
          ..isAntiAlias = true;
        canvas.drawLine(Offset.zero, Offset(w, h), diagWhite);
        canvas.drawLine(Offset(w, 0), Offset(0, h), diagWhite);

        final diagRed = Paint()
          ..color = const Color(0xFFC8102E)
          ..strokeWidth = w * 0.09
          ..isAntiAlias = true;
        canvas.drawLine(Offset.zero, Offset(w, h), diagRed);
        canvas.drawLine(Offset(w, 0), Offset(0, h), diagRed);

        paint.color = Colors.white;
        canvas.drawRect(Rect.fromLTWH(0, h * 0.34, w, h * 0.32), paint);
        canvas.drawRect(Rect.fromLTWH(w * 0.34, 0, w * 0.32, h), paint);

        paint.color = const Color(0xFFC8102E);
        canvas.drawRect(Rect.fromLTWH(0, h * 0.41, w, h * 0.18), paint);
        canvas.drawRect(Rect.fromLTWH(w * 0.41, 0, w * 0.18, h), paint);
        break;

      case 'ru':
        paint.color = const Color(0xFFF8FAFC);
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h / 3 + 0.5), paint);
        paint.color = const Color(0xFF2563EB);
        canvas.drawRect(Rect.fromLTWH(0, h / 3, w, h / 3 + 0.5), paint);
        paint.color = const Color(0xFFDC2626);
        canvas.drawRect(Rect.fromLTWH(0, (h * 2) / 3, w, h / 3), paint);
        break;

      case 'uk':
      default:
        paint.color = const Color(0xFF005BBB);
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h * 0.52), paint);
        paint.color = const Color(0xFFFFD500);
        canvas.drawRect(Rect.fromLTWH(0, h * 0.50, w, h * 0.50), paint);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _FlagVectorPainter oldDelegate) {
    return oldDelegate.code != code;
  }
}

/// Cyber-Luxe / iOS 18 Glass Language Switcher Pill + Anchored Floating Popover.
class PremiumLanguageSwitcher extends StatefulWidget {
  final ValueChanged<Locale>? onLocaleChanged;

  const PremiumLanguageSwitcher({
    super.key,
    this.onLocaleChanged,
  });

  @override
  State<PremiumLanguageSwitcher> createState() => _PremiumLanguageSwitcherState();
}

class _PremiumLanguageSwitcherState extends State<PremiumLanguageSwitcher> {
  final GlobalKey _pillKey = GlobalKey();
  bool _isPressed = false;
  bool _isHovered = false;
  bool _isMenuOpen = false;

  Future<void> _openLanguagePopover() async {
    if (_isMenuOpen || !mounted) return;
    HapticFeedback.selectionClick();

    final renderBox = _pillKey.currentContext?.findRenderObject() as RenderBox?;
    final overlayBox =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;

    final switcherContext = context;
    final currentOption = AppLanguageOption.fromLanguageCode(
      switcherContext.locale.languageCode,
    );

    setState(() => _isMenuOpen = true);

    bool appliedImmediately = false;

    final selectedOption = await showGeneralDialog<AppLanguageOption>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0xFF020814).withValues(alpha: 0.28),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogCtx, animation, secondaryAnimation) {
        final dialogSize = MediaQuery.sizeOf(dialogCtx);
        final containerWidth = overlayBox?.size.width ?? dialogSize.width;
        final maxCardWidth = math.min(238.0, containerWidth - 32.0);

        double topOffset = MediaQuery.paddingOf(dialogCtx).top + 58;
        double rightOffset = 16.0;

        if (renderBox != null && renderBox.hasSize && renderBox.attached) {
          final pos = renderBox.localToGlobal(Offset.zero, ancestor: overlayBox);
          topOffset = math.max(12.0, pos.dy + renderBox.size.height + 10);
          final rawRight = containerWidth - (pos.dx + renderBox.size.width);
          final maxRight = math.max(16.0, containerWidth - maxCardWidth - 16.0);
          rightOffset = rawRight.clamp(16.0, maxRight);
        }

        final curvedScale = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        final curvedFade = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );

        return SafeArea(
          top: false,
          child: Stack(
            children: [
              Positioned(
                top: topOffset,
                right: rightOffset,
                width: maxCardWidth,
                child: FadeTransition(
                  opacity: curvedFade,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.88, end: 1.0).animate(curvedScale),
                    alignment: Alignment.topRight,
                    child: _LanguagePopoverCard(
                      currentOption: currentOption,
                      onSelected: (opt) async {
                        appliedImmediately = true;
                        final prevCode = switcherContext.mounted
                            ? switcherContext.locale.languageCode
                            : currentOption.locale.languageCode;
                        Navigator.of(dialogCtx).pop(opt);

                        if (opt.locale.languageCode != prevCode &&
                            switcherContext.mounted) {
                          HapticFeedback.mediumImpact();
                          await switcherContext.setLocale(opt.locale);
                          if (mounted) {
                            setState(() {});
                            widget.onLocaleChanged?.call(opt.locale);
                          }
                        }

                        try {
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setBool(
                            AuthErrorLocalizer.manualLanguagePrefKey,
                            true,
                          );
                        } catch (_) {}
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
      transitionBuilder: (dialogCtx, animation, secondaryAnimation, child) => child,
    );

    if (!mounted) return;
    setState(() => _isMenuOpen = false);

    if (selectedOption != null && !appliedImmediately) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(AuthErrorLocalizer.manualLanguagePrefKey, true);
      } catch (_) {}

      if (!mounted) return;
      if (selectedOption.locale.languageCode != context.locale.languageCode) {
        HapticFeedback.mediumImpact();
        await context.setLocale(selectedOption.locale);
        if (mounted) {
          widget.onLocaleChanged?.call(selectedOption.locale);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeOption = AppLanguageOption.fromLanguageCode(
      context.locale.languageCode,
    );
    final isActiveGlow = _isMenuOpen || _isHovered;

    return Semantics(
      button: true,
      label: '${'auth.choose_language'.tr(context: context)}: ${activeOption.nativeName}',
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: _pillKey,
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapCancel: () => setState(() => _isPressed = false),
          onTapUp: (_) {
            setState(() => _isPressed = false);
            _openLanguagePopover();
          },
          child: AnimatedScale(
            scale: _isPressed ? 0.93 : (_isHovered ? 1.03 : 1.0),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF020814).withValues(alpha: 0.52),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                  BoxShadow(
                    color: const Color(0xFF38BDF8).withValues(
                      alpha: isActiveGlow ? 0.30 : 0.14,
                    ),
                    blurRadius: isActiveGlow ? 16 : 10,
                    spreadRadius: isActiveGlow ? 1.0 : 0.0,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.fromLTRB(8, 6, 11, 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          const Color(0xFF0D2B4E).withValues(alpha: 0.90),
                          const Color(0xFF061529).withValues(alpha: 0.93),
                        ],
                      ),
                      border: Border.all(
                        color: isActiveGlow
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.92)
                            : const Color(0xFF7DD3FC).withValues(alpha: 0.48),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          transitionBuilder: (child, anim) => ScaleTransition(
                            scale: anim,
                            child: FadeTransition(opacity: anim, child: child),
                          ),
                          child: LanguageFlagMedallion(
                            key: ValueKey('flag_${activeOption.displayCode}'),
                            languageCode: activeOption.locale.languageCode,
                            size: 21,
                            isHighlighted: isActiveGlow,
                          ),
                        ),
                        const SizedBox(width: 8),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.25),
                                end: Offset.zero,
                              ).animate(anim),
                              child: child,
                            ),
                          ),
                          child: Text(
                            activeOption.displayCode,
                            key: ValueKey('code_${activeOption.displayCode}'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              height: 1.1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        AnimatedRotation(
                          turns: _isMenuOpen ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: Icon(
                            LucideIcons.chevronDown,
                            size: 14,
                            color: isActiveGlow
                                ? const Color(0xFF38BDF8)
                                : const Color(0xFFBAE6FD),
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
      ),
    );
  }
}

class _LanguagePopoverCard extends StatelessWidget {
  final AppLanguageOption currentOption;
  final ValueChanged<AppLanguageOption> onSelected;

  const _LanguagePopoverCard({
    required this.currentOption,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF020814).withValues(alpha: 0.68),
              blurRadius: 28,
              offset: const Offset(0, 14),
            ),
            BoxShadow(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.16),
              blurRadius: 20,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    const Color(0xFF0D2747).withValues(alpha: 0.95),
                    const Color(0xFF051121).withValues(alpha: 0.97),
                  ],
                ),
                border: Border.all(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.42),
                  width: 1.2,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 9),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.globe,
                          size: 13,
                          color: Color(0xFF38BDF8),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'auth.choose_language'.tr(),
                            style: const TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    height: 1,
                    margin: const EdgeInsets.only(bottom: 8, left: 4, right: 4),
                    color: Colors.white.withValues(alpha: 0.09),
                  ),
                  ...AppLanguageOption.supportedOptions.map((option) {
                    final isSelected =
                        option.locale.languageCode == currentOption.locale.languageCode;
                    return Padding(
                      padding: EdgeInsets.only(
                        bottom: option == AppLanguageOption.supportedOptions.last ? 0 : 5,
                      ),
                      child: _LanguagePopoverTile(
                        option: option,
                        isSelected: isSelected,
                        onTap: () => onSelected(option),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LanguagePopoverTile extends StatelessWidget {
  final AppLanguageOption option;
  final bool isSelected;
  final VoidCallback onTap;

  const _LanguagePopoverTile({
    required this.option,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: isSelected
                ? LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      const Color(0xFF38BDF8).withValues(alpha: 0.18),
                      const Color(0xFF0284C7).withValues(alpha: 0.12),
                    ],
                  )
                : null,
            color: isSelected ? null : Colors.white.withValues(alpha: 0.03),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.62)
                  : Colors.white.withValues(alpha: 0.07),
              width: isSelected ? 1.15 : 0.9,
            ),
          ),
          child: Row(
            children: [
              LanguageFlagMedallion(
                languageCode: option.locale.languageCode,
                size: 23,
                isHighlighted: isSelected,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  option.nativeName,
                  style: TextStyle(
                    color: isSelected ? Colors.white : const Color(0xFFE2E8F0),
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.22)
                      : Colors.white.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF38BDF8).withValues(alpha: 0.55)
                        : Colors.white.withValues(alpha: 0.12),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      option.displayCode,
                      style: TextStyle(
                        color: isSelected
                            ? const Color(0xFF38BDF8)
                            : const Color(0xFF94A3B8),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                    if (isSelected) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        LucideIcons.check,
                        size: 11.5,
                        color: Color(0xFF38BDF8),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
