import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';

enum AppThemeMode {
  darkOcean,
  lightAzure,
}

class AppThemeConfig {
  final AppThemeMode id;
  final String title;
  final String subtitle;
  final String badgeText;
  final String titleKey;
  final String subKey;
  final String badgeKey;
  final bool isDark;

  // Backgrounds & Gradients
  final Color scaffoldBg;
  final List<Color> bgGradient;

  // Glassmorphic Cards & Containers
  final Color cardBg;
  final Color cardBorder;
  final Color cardShadow;
  final Color glassCardBg;

  // Typography
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  // Accents & Actions
  final Color accentPrimary;
  final Color accentSecondary;
  final List<Color> accentGradient;

  // Form elements, Chips & Modals
  final Color chipBg;
  final Color chipBorder;
  final Color inputBg;
  final Color inputBorder;
  final Color dialogBg;
  final Color dialogBorder;
  final Color dividerColor;

  // Status Badges (Juicy neon-pastel badges with high contrast)
  final Color statusActiveBadgeBg;
  final Color statusActiveBadgeText;
  final Color statusWarningBadgeBg;
  final Color statusWarningBadgeText;
  final Color statusErrorBadgeBg;
  final Color statusErrorBadgeText;
  final Color statusNeutralBadgeBg;
  final Color statusNeutralBadgeText;

  // Animated Water Painter Colors
  final Color waterBgTop;
  final Color waterBgBottom;
  final Color waterWave1;
  final Color waterWave2;
  final Color waterWave3;

  // Ambient Volumetric Glow Orbs
  final Color orb1Color;
  final Color orb2Color;
  final Color orb3Color;

  // Thematic Jewel Action Badges for Grid (6 curated colors/gradients)
  final List<List<Color>> actionCardGradients;

  // Swatch Preview colors for Switcher UI
  final List<Color> previewColors;

  const AppThemeConfig({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.badgeText,
    required this.titleKey,
    required this.subKey,
    required this.badgeKey,
    required this.isDark,
    required this.scaffoldBg,
    required this.bgGradient,
    required this.cardBg,
    required this.cardBorder,
    required this.cardShadow,
    required this.glassCardBg,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accentPrimary,
    required this.accentSecondary,
    required this.accentGradient,
    required this.chipBg,
    required this.chipBorder,
    required this.inputBg,
    required this.inputBorder,
    required this.dialogBg,
    required this.dialogBorder,
    required this.dividerColor,
    required this.statusActiveBadgeBg,
    required this.statusActiveBadgeText,
    required this.statusWarningBadgeBg,
    required this.statusWarningBadgeText,
    required this.statusErrorBadgeBg,
    required this.statusErrorBadgeText,
    required this.statusNeutralBadgeBg,
    required this.statusNeutralBadgeText,
    required this.waterBgTop,
    required this.waterBgBottom,
    required this.waterWave1,
    required this.waterWave2,
    required this.waterWave3,
    required this.orb1Color,
    required this.orb2Color,
    required this.orb3Color,
    required this.actionCardGradients,
    required this.previewColors,
  });

  ThemeData toThemeData() {
    final base = isDark ? ThemeData.dark() : ThemeData.light();
    final brightness = isDark ? Brightness.dark : Brightness.light;

    return ThemeData(
      brightness: brightness,
      primaryColor: accentPrimary,
      scaffoldBackgroundColor: scaffoldBg,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: accentPrimary,
        onPrimary: Colors.white,
        secondary: accentSecondary,
        onSecondary: Colors.white,
        error: const Color(0xFFE11D48),
        onError: Colors.white,
        surface: cardBg,
        onSurface: textPrimary,
      ),
      textTheme: GoogleFonts.poppinsTextTheme(base.textTheme).copyWith(
        displayLarge: GoogleFonts.poppins(color: textPrimary, fontSize: 32, fontWeight: FontWeight.bold),
        headlineMedium: GoogleFonts.poppins(color: textPrimary, fontSize: 24, fontWeight: FontWeight.w700),
        titleLarge: GoogleFonts.poppins(color: textPrimary, fontSize: 20, fontWeight: FontWeight.w600),
        bodyLarge: GoogleFonts.poppins(color: textPrimary, fontSize: 16),
        bodyMedium: GoogleFonts.poppins(color: textSecondary, fontSize: 14),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: textPrimary),
      ),
      cardTheme: CardThemeData(
        color: cardBg,
        elevation: isDark ? 8 : 4,
        shadowColor: cardShadow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: cardBorder, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accentPrimary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
          elevation: 4,
          shadowColor: cardShadow,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        constraints: BoxConstraints(maxWidth: 560),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
        },
      ),
    );
  }

  /// Harmonizes bright/neon accent or member colors for comfortable reading in Light Mode,
  /// while returning the exact original color untouched in Dark Mode.
  Color adaptColorForTheme(Color raw) {
    if (isDark) return raw;
    final v = raw.toARGB32();
    if (v == 0xFF00E5FF || v == 0xFF00D2FF || v == 0xFF00F2FE || v == 0xFF18FFFF || v == 0xFF00B4D8 || v == 0xFF38BDF8 || v == 0xFF0EA5E9) {
      return const Color(0xFF0284C7);
    }
    if (v == 0xFF00E676 || v == 0xFF69F0AE || v == 0xFF34D399 || v == 0xFF6EE7B7 || v == 0xFF10B981) {
      return const Color(0xFF059669);
    }
    if (v == 0xFF2DD4BF || v == 0xFF14B8A6 || v == 0xFF06B6D4) {
      return const Color(0xFF0D9488);
    }
    if (v == 0xFFFFD740 || v == 0xFFFFAB40 || v == 0xFFFBBF24 || v == 0xFFF59E0B || v == 0xFFFFB300) {
      return const Color(0xFFD97706);
    }
    if (v == 0xFFFF3366 || v == 0xFFFF2A55 || v == 0xFFFF4081 || v == 0xFFF43F5E || v == 0xFFFB7185 || v == 0xFFEC4899) {
      return const Color(0xFFE11D48);
    }
    if (v == 0xFFE040FB || v == 0xFFA855F7 || v == 0xFFC084FC || v == 0xFFA78BFA) {
      return const Color(0xFF7C3AED);
    }
    return raw;
  }

  // Preset 1: Deep Ocean Dark (The Standard Dark)
  static final AppThemeConfig darkOcean = AppThemeConfig(
    id: AppThemeMode.darkOcean,
    title: 'Океанічна ніч',
    subtitle: 'Фірмова темна тема з неоновими океанічними акцентами',
    badgeText: 'Темна',
    titleKey: 'theme_dark_ocean_title',
    subKey: 'theme_dark_ocean_sub',
    badgeKey: 'theme_badge_dark',
    isDark: true,
    scaffoldBg: const Color(0xFF071321),
    bgGradient: [
      const Color(0xFF0284C7).withValues(alpha: 0.08),
      const Color(0xFF0369A1).withValues(alpha: 0.06),
      const Color(0xFF091322).withValues(alpha: 0.82),
    ],
    cardBg: const Color(0xFF0E1B2E).withValues(alpha: 0.84),
    cardBorder: Colors.white.withValues(alpha: 0.12),
    cardShadow: const Color(0xFF020813).withValues(alpha: 0.42),
    glassCardBg: const Color(0xFF0E1B2E).withValues(alpha: 0.78),
    textPrimary: Colors.white,
    textSecondary: Colors.white70,
    textMuted: Colors.white38,
    accentPrimary: const Color(0xFF38BDF8),
    accentSecondary: const Color(0xFF0EA5E9),
    accentGradient: const [Color(0xFF38BDF8), Color(0xFF0284C7)],
    chipBg: Colors.white.withValues(alpha: 0.08),
    chipBorder: Colors.white.withValues(alpha: 0.16),
    inputBg: Colors.white.withValues(alpha: 0.07),
    inputBorder: Colors.white.withValues(alpha: 0.16),
    dialogBg: const Color(0xFF0B1B30),
    dialogBorder: Colors.white.withValues(alpha: 0.16),
    dividerColor: Colors.white.withValues(alpha: 0.10),
    statusActiveBadgeBg: const Color(0xFF10B981).withValues(alpha: 0.14),
    statusActiveBadgeText: const Color(0xFF34D399),
    statusWarningBadgeBg: const Color(0xFFF59E0B).withValues(alpha: 0.14),
    statusWarningBadgeText: const Color(0xFFFBBF24),
    statusErrorBadgeBg: const Color(0xFFE11D48).withValues(alpha: 0.14),
    statusErrorBadgeText: const Color(0xFFFB7185),
    statusNeutralBadgeBg: Colors.white.withValues(alpha: 0.10),
    statusNeutralBadgeText: Colors.white70,
    waterBgTop: const Color(0xFF072340),
    waterBgBottom: const Color(0xFF041224),
    waterWave1: const Color(0xFF0284C7).withValues(alpha: 0.16),
    waterWave2: const Color(0xFF0369A1).withValues(alpha: 0.22),
    waterWave3: const Color(0xFF061A30).withValues(alpha: 0.90),
    orb1Color: const Color(0xFF0EA5E9).withValues(alpha: 0.10),
    orb2Color: const Color(0xFF0284C7).withValues(alpha: 0.08),
    orb3Color: const Color(0xFF6366F1).withValues(alpha: 0.07),
    actionCardGradients: const [
      [Color(0xFF10B981), Color(0xFF059669)], // Створити
      [Color(0xFF38BDF8), Color(0xFF0284C7)], // Календар
      [Color(0xFF818CF8), Color(0xFF6366F1)], // Клієнти
      [Color(0xFF0EA5E9), Color(0xFF0369A1)], // Новий клієнт
      [Color(0xFF6366F1), Color(0xFF4338CA)], // Тренери
      [Color(0xFFF59E0B), Color(0xFFD97706)], // Оплата
    ],
    previewColors: const [Color(0xFF071321), Color(0xFF38BDF8), Color(0xFF0284C7), Color(0xFF0E1B2E)],
  );

  // Preset 2: Ocean Pearl (Light 1 — Crystal Lagoon & Ice-Pearl Glass)
  static final AppThemeConfig lightAzure = AppThemeConfig(
    id: AppThemeMode.lightAzure,
    title: 'Океанічна Перлина',
    subtitle: 'Розкішний світлий дизайн з ефектом скла та живою водою.',
    badgeText: 'Світла',
    titleKey: 'theme_light_pearl_title',
    subKey: 'theme_light_pearl_sub',
    badgeKey: 'theme_badge_light',
    isDark: false,
    scaffoldBg: const Color(0xFFEAF5FF), // Silky Aqua-Pearl Canvas (soft, soothing, non-glaring)
    bgGradient: [
      const Color(0xFF38BDF8).withValues(alpha: 0.06),
      const Color(0xFF0EA5E9).withValues(alpha: 0.05),
      const Color(0xFF0284C7).withValues(alpha: 0.08),
    ],
    cardBg: const Color(0xFFF6FAFF).withValues(alpha: 0.94), // Ice-Pearl Satin Glass
    cardBorder: Colors.white.withValues(alpha: 0.96), // Specular white glass highlight rim
    cardShadow: const Color(0xFF0F172A).withValues(alpha: 0.07), // Soft sapphire ambient elevation shadow
    glassCardBg: const Color(0xFFF0F8FF).withValues(alpha: 0.90), // Translucent ice-pearl glass
    textPrimary: const Color(0xFF0C1E35), // Deep Oceanic Slate Navy
    textSecondary: const Color(0xFF334E68), // Rich Maritime Slate
    textMuted: const Color(0xFF627D98), // Soft Maritime Muted
    accentPrimary: const Color(0xFF0284C7), // Noble Sapphire Azure
    accentSecondary: const Color(0xFF0D9488), // Calm Deep Teal
    accentGradient: const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
    chipBg: const Color(0xFFF0F8FF).withValues(alpha: 0.92),
    chipBorder: const Color(0xFFBAE6FD),
    inputBg: const Color(0xFFF4F9FF).withValues(alpha: 0.95),
    inputBorder: const Color(0xFF93C5FD),
    dialogBg: const Color(0xFFF5FAFF),
    dialogBorder: Colors.white,
    dividerColor: const Color(0xFFBAE6FD).withValues(alpha: 0.65),
    statusActiveBadgeBg: const Color(0xFF10B981).withValues(alpha: 0.15),
    statusActiveBadgeText: const Color(0xFF047857),
    statusWarningBadgeBg: const Color(0xFFF59E0B).withValues(alpha: 0.15),
    statusWarningBadgeText: const Color(0xFFB45309),
    statusErrorBadgeBg: const Color(0xFFE11D48).withValues(alpha: 0.14),
    statusErrorBadgeText: const Color(0xFFBE123C),
    statusNeutralBadgeBg: const Color(0xFFE0F2FE),
    statusNeutralBadgeText: const Color(0xFF0369A1),
    // Silky Aqua-Pearl water background with gentle, harmonious waves
    waterBgTop: const Color(0xFFEEF7FF),
    waterBgBottom: const Color(0xFFD2EAFE),
    waterWave1: const Color(0xFF38BDF8).withValues(alpha: 0.14),
    waterWave2: const Color(0xFF0EA5E9).withValues(alpha: 0.11),
    waterWave3: const Color(0xFF0284C7).withValues(alpha: 0.09),
    orb1Color: const Color(0xFF38BDF8).withValues(alpha: 0.14),
    orb2Color: const Color(0xFF7DD3FC).withValues(alpha: 0.12),
    orb3Color: const Color(0xFF2DD4BF).withValues(alpha: 0.10),
    actionCardGradients: const [
      [Color(0xFF10B981), Color(0xFF059669)], // Emerald
      [Color(0xFF0EA5E9), Color(0xFF0284C7)], // Sky Sapphire
      [Color(0xFF6366F1), Color(0xFF4F46E5)], // Royal Indigo-Sapphire
      [Color(0xFF06B6D4), Color(0xFF0891B2)], // Ocean Cyan-Teal
      [Color(0xFF3B82F6), Color(0xFF1D4ED8)], // Royal Sapphire
      [Color(0xFF14B8A6), Color(0xFF0D9488)], // Deep Teal-Aqua
    ],
    previewColors: const [Color(0xFFDCEFFE), Color(0xFF0EA5E9), Color(0xFF0284C7), Color(0xFF0C1E35)],
  );

  static AppThemeConfig fromMode(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.darkOcean:
        return darkOcean;
      case AppThemeMode.lightAzure:
        return lightAzure;
    }
  }

  static List<AppThemeConfig> get allPresets => [
    darkOcean,
    lightAzure,
  ];
}

class AppThemeController extends Notifier<AppThemeConfig> {
  static const _prefsKey = 'selected_app_theme_mode';

  @override
  AppThemeConfig build() {
    final prefs = ref.watch(sharedPrefsProvider);
    final savedModeStr = prefs.getString(_prefsKey);
    if (savedModeStr != null) {
      try {
        final mode = AppThemeMode.values.firstWhere(
          (e) => e.name == savedModeStr,
          orElse: () => savedModeStr.contains('light')
              ? AppThemeMode.lightAzure
              : AppThemeMode.darkOcean,
        );
        return AppThemeConfig.fromMode(mode);
      } catch (_) {}
    }
    return AppThemeConfig.darkOcean;
  }

  Future<void> setTheme(AppThemeMode mode) async {
    final config = AppThemeConfig.fromMode(mode);
    state = config;
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setString(_prefsKey, mode.name);
  }
}

final appThemeControllerProvider = NotifierProvider<AppThemeController, AppThemeConfig>(() {
  return AppThemeController();
});
