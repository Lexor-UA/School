import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';

class AdminQuickActionCard extends ConsumerStatefulWidget {
  final IconData icon;
  final String label;
  final String sublabel;
  final Color accentColor;
  final List<Color>? gradientColors;
  final VoidCallback onTap;

  const AdminQuickActionCard({
    super.key,
    required this.icon,
    required this.label,
    required this.sublabel,
    required this.accentColor,
    this.gradientColors,
    required this.onTap,
  });

  @override
  ConsumerState<AdminQuickActionCard> createState() => AdminQuickActionCardState();
}

class AdminQuickActionCardState extends ConsumerState<AdminQuickActionCard> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;
    final effectiveGradient = widget.gradientColors ?? [
      widget.accentColor,
      widget.accentColor.withValues(alpha: 0.8),
    ];

    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) {
          if (!_isHovered) setState(() => _isHovered = true);
        },
        onExit: (_) {
          if (_isHovered) setState(() => _isHovered = false);
        },
        cursor: SystemMouseCursors.click,
        child: AnimatedScale(
          scale: _isPressed ? 0.95 : (_isHovered ? 1.025 : 1.0),
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _isHovered ? -2.5 : 0, 0),
          decoration: BoxDecoration(
            gradient: isDark
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      const Color(0xFF132F4C).withValues(alpha: _isHovered ? 0.92 : 0.85),
                      const Color(0xFF0B1929).withValues(alpha: _isHovered ? 0.96 : 0.90),
                    ],
                  )
                : const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFFFAFDFF),
                      Color(0xFFEEF7FF),
                    ],
                  ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _isHovered
                  ? (isDark
                      ? widget.accentColor.withValues(alpha: 0.85)
                      : const Color(0xFF7DD3FC))
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.28)
                      : Colors.white.withValues(alpha: 0.96)),
              width: _isHovered ? (isDark ? 1.2 : 1.5) : (isDark ? 1.15 : 1.5),
            ),
            boxShadow: [
              if (isDark) ...[
                // Layer 1: Deep colored base shadow
                BoxShadow(
                  color: Colors.black.withValues(alpha: _isHovered ? 0.30 : 0.18),
                  blurRadius: _isHovered ? 20 : 14,
                  offset: const Offset(0, 6),
                ),
                // Layer 2: Medium elevation shadow
                BoxShadow(
                  color: widget.accentColor.withValues(alpha: _isHovered ? 0.32 : 0.14),
                  blurRadius: 12,
                  offset: const Offset(0, 2),
                ),
              ] else ...[
                // Layer 1: Soft Sapphire Ambient Elevation
                BoxShadow(
                  color: const Color(0xFF0284C7).withValues(alpha: _isHovered ? 0.15 : 0.09),
                  blurRadius: _isHovered ? 18 : 14,
                  offset: Offset(0, _isHovered ? 5 : 4),
                ),
                // Layer 2: Crisp Specular Top Rim
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.85),
                  blurRadius: 2,
                  offset: const Offset(0, -1),
                ),
              ],
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                widget.onTap();
              },
              onHighlightChanged: (isHighlighted) {
                if (_isPressed != isHighlighted) {
                  setState(() => _isPressed = isHighlighted);
                }
              },
              borderRadius: BorderRadius.circular(18),
              splashColor: widget.accentColor.withValues(alpha: isDark ? 0.25 : 0.15),
              highlightColor: widget.accentColor.withValues(alpha: isDark ? 0.12 : 0.08),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 68),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final showChevron = constraints.maxWidth >= 195;
                      return Row(
                        children: [
                          // Vibrant Glowing Jewel Emblem — 3D gemstone badge
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: effectiveGradient,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: isDark ? 0.50 : 0.85),
                                width: isDark ? 1.2 : 1.4,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: effectiveGradient.first.withValues(alpha: _isHovered ? (isDark ? 0.65 : 0.35) : (isDark ? 0.42 : 0.25)),
                                  blurRadius: _isHovered ? 16 : (isDark ? 10 : 8),
                                  offset: Offset(0, isDark ? 3 : 2),
                                ),
                                if (!isDark)
                                  BoxShadow(
                                    color: effectiveGradient.last.withValues(alpha: 0.15),
                                    blurRadius: 6,
                                    spreadRadius: -1,
                                  ),
                              ],
                            ),
                            child: Center(
                              child: Icon(widget.icon, color: Colors.white, size: isDark ? 20 : 21),
                            ),
                          ),
                          const SizedBox(width: 9),
                          // Titles
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    widget.label,
                                    style: TextStyle(
                                      color: currentTheme.textPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.15,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.sublabel,
                                  style: TextStyle(
                                    color: isDark
                                        ? const Color(0xFFB0D4EC)
                                        : const Color(0xFF526D82),
                                    fontSize: 11,
                                    height: 1.18,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (showChevron) ...[
                            const SizedBox(width: 4),
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: _isHovered ? 0.16 : 0.08)
                                    : (_isHovered
                                        ? const Color(0xFFE0F2FE)
                                        : const Color(0xFFF0F8FF)),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.20)
                                      : (_isHovered
                                          ? const Color(0xFF7DD3FC)
                                          : const Color(0xFFBAE6FD)),
                                  width: 1.0,
                                ),
                              ),
                              child: Center(
                                child: Icon(
                                  LucideIcons.chevronRight,
                                  size: 12,
                                  color: isDark
                                      ? (_isHovered
                                          ? widget.accentColor
                                          : const Color(0xFF00E5FF).withValues(alpha: 0.75))
                                      : const Color(0xFF0284C7),
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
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

