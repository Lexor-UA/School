import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:swimming_school_app/shared/widgets/animated_water_background.dart';
import 'package:swimming_school_app/shared/widgets/water_particles.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/shared/widgets/avatar_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:swimming_school_app/features/chat/providers/chat_providers.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';

import 'add_client_sheet.dart';
import 'payment_sheet.dart';
import 'chat_sheet.dart';
import 'create_class_sheet.dart';
import 'admin_clients_screen.dart';
import 'admin_calendar_screen.dart';
import 'admin_coaches_screen.dart';
import 'admin_global_search_sheet.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_activity_log_sheet.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_quick_action_card.dart';
import 'package:swimming_school_app/features/admin/models/activity_log.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';
import 'widgets/branch_selector_pill.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';
import 'package:swimming_school_app/features/tenancy/presentation/widgets/branch_invitation_qr_button.dart';

class AdminMain extends ConsumerStatefulWidget {
  const AdminMain({super.key});

  @override
  ConsumerState<AdminMain> createState() => _AdminMainState();
}

class _AdminMainState extends ConsumerState<AdminMain> {

  @override
  Widget build(BuildContext context) {
    final currentTheme = ref.watch(appThemeControllerProvider);

    return Scaffold(
      backgroundColor: currentTheme.scaffoldBg,
      body: Stack(
        children: [
          // 1. Full-fidelity animated water ripples
          const Positioned.fill(
            child: RepaintBoundary(child: AnimatedWaterBackground()),
          ),

          // 2. Fluid aquatic gradient overlay harmonized with active theme
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: currentTheme.bgGradient,
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),

          // 3. Theme-tailored 3D animated water bubbles
          const Positioned.fill(
            child: RepaintBoundary(child: WaterParticles()),
          ),

          // 3. Ambient volumetric glow orbs for soft, eye-friendly depth
          Positioned(
            top: -40,
            right: -40,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    currentTheme.orb1Color,
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 360,
            left: -60,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    currentTheme.orb2Color,
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 120,
            right: -60,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    currentTheme.orb3Color,
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            bottom: false,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              slivers: [
                _buildAppBar(context, ref),

                // 0. Селектор філій для Owner та бейдж філії для персоналу
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20.0, 4.0, 20.0, 6.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        BranchSelectorPill(),
                        BranchInvitationQrButton(),
                      ],
                    ),
                  ),
                ),

                // Search Bar
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 4.0),
                    child: _buildSearchBar(),
                  ),
                ),

                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      // 1. Швидкі дії (3x2 ідеально збалансована сітка з 6 кнопок під пошуком)
                      _buildSectionTitle(
                        'admin.quick_actions'.tr(),
                        LucideIcons.zap,
                        currentTheme.accentPrimary,
                        gradientColors: currentTheme.accentGradient,
                      ),
                      const SizedBox(height: 10),
                      RepaintBoundary(
                        child: _buildQuickActions(context),
                      ),
                      const SizedBox(height: 18),

                      // 2. Важливі повідомлення / Неоплачені абонементи (якщо є)
                      Consumer(
                        builder: (context, ref, _) {
                          final unpaidCount = ref.watch(adminDashboardProvider.select((s) => s.unpaidSubscriptions));
                          if (unpaidCount <= 0) return const SizedBox.shrink();
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionTitle(
                                'admin.needs_attention'.tr(),
                                LucideIcons.alertTriangle,
                                const Color(0xFFF43F5E),
                                gradientColors: const [Color(0xFFFB7185), Color(0xFFE11D48)],
                                badgeText: '$unpaidCount ${'admin.debtors_short'.tr()}',
                                badgeColor: const Color(0xFFF43F5E),
                              ),
                              const SizedBox(height: 10),
                              _buildUnpaidAttentionItem(unpaidCount),
                              const SizedBox(height: 18),
                            ],
                          );
                        },
                      ),

                      // 3. Пульс клубу (Телеметрія активності басейну в реальному часі)
                      RepaintBoundary(
                        child: Consumer(
                          builder: (context, ref, _) {
                            final pulseState = ref.watch(adminDashboardProvider);
                            return _buildLivePulseBar(pulseState);
                          },
                        ),
                      ),
                      const SizedBox(height: 18),

                      // 4. Центр підтримки клієнтів (швидкий перехід до чатів)
                      Consumer(
                        builder: (context, ref, _) {
                          final unreadCount = ref.watch(unreadAdminChatBadgeProvider);
                          return _buildSupportCenterCard(unreadCount);
                        },
                      ),
                      const SizedBox(height: 20),

                      // 5. Найближче заняття з аватарками учнів
                      Consumer(
                        builder: (context, ref, _) {
                          final nearest = ref.watch(adminDashboardProvider.select((s) => s.nearestClass));
                          if (nearest == null) return const SizedBox.shrink();
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionTitle(
                                'admin.nearest_class'.tr(),
                                LucideIcons.clock,
                                currentTheme.accentPrimary,
                                gradientColors: currentTheme.accentGradient,
                                badgeText: 'admin.today'.tr(),
                                badgeColor: currentTheme.accentPrimary,
                              ),
                              const SizedBox(height: 10),
                              RepaintBoundary(
                                child: _buildNearestClass(nearest),
                              ),
                              const SizedBox(height: 20),
                            ],
                          );
                        },
                      ),

                      // Generous bottom buffer ensuring the entire screen can be scrolled comfortably above the home indicator
                      SizedBox(height: MediaQuery.of(context).padding.bottom + 64),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _capitalize(String text) {
    if (text.isEmpty) return text;
    final lower = text.toLowerCase();
    return lower[0].toUpperCase() + lower.substring(1);
  }

  Widget _buildSectionTitle(
    String title,
    IconData icon,
    Color color, {
    List<Color>? gradientColors,
    String? badgeText,
    Color? badgeColor,
    bool showTrailingLine = true,
  }) {
    final effectiveGradient = gradientColors ?? [
      color,
      color.withValues(alpha: 0.75),
    ];

    final currentTheme = ref.watch(appThemeControllerProvider);

    return Row(
      children: [
        // Glowing Jewel Emblem Squircle
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: effectiveGradient,
            ),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.45),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: effectiveGradient.first.withValues(alpha: 0.45),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: Icon(icon, color: Colors.white, size: 16),
          ),
        ),
        const SizedBox(width: 10),
        // Title Text
        Text(
          _capitalize(title),
          style: TextStyle(
            color: currentTheme.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.3,
          ),
        ),
        // Optional Capsule Badge
        if (badgeText != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
            decoration: BoxDecoration(
              color: currentTheme.isDark
                  ? (badgeColor ?? color).withValues(alpha: 0.18)
                  : Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: (badgeColor ?? color).withValues(alpha: currentTheme.isDark ? 0.40 : 0.50),
                width: 0.8,
              ),
              boxShadow: currentTheme.isDark
                  ? null
                  : [
                      BoxShadow(
                        color: (badgeColor ?? color).withValues(alpha: 0.12),
                        blurRadius: 6,
                        offset: const Offset(0, 1),
                      ),
                    ],
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                color: badgeColor ?? (currentTheme.isDark ? Colors.white.withValues(alpha: 0.90) : color),
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
        // Luminous Hairline
        if (showTrailingLine) ...[
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    currentTheme.isDark
                        ? const Color(0xFF00E5FF).withValues(alpha: 0.22)
                        : currentTheme.accentPrimary.withValues(alpha: 0.20),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAppBar(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider);
    final currentTheme = ref.watch(appThemeControllerProvider);

    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: currentTheme.isDark
                          ? null
                          : Border.all(
                              color: Colors.white,
                              width: 2.2,
                            ),
                      boxShadow: [
                        BoxShadow(
                          color: currentTheme.accentPrimary.withValues(
                            alpha: currentTheme.isDark ? 0.35 : 0.22,
                          ),
                          blurRadius: 14,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: const AvatarPicker(
                      heroTag: 'hero_avatar_Адміністраторам',
                      radius: 24,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Builder(
                          builder: (context) {
                            String displayName = user?.name.trim() ?? '';
                            final lower = displayName.toLowerCase();
                            if (displayName.isEmpty ||
                                lower == 'admin' ||
                                lower == 'адміністратор' ||
                                lower == 'роль' ||
                                lower.startsWith('адміністратор') ||
                                lower.startsWith('admin')) {
                              final lang = context.locale.languageCode;
                              displayName = (lang == 'uk' || lang == 'ru') ? 'Адмін' : 'Admin';
                            } else if (displayName.contains(' ')) {
                              final parts = displayName.split(' ');
                              if (parts.first.length >= 3) {
                                displayName = parts.first;
                              }
                            }

                            final greeting = 'admin.welcome_admin'.tr(namedArgs: {'name': displayName});

                            return FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '$greeting 👋',
                                style: TextStyle(
                                  color: currentTheme.textPrimary,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: Color(0xFF10B981),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0xFF10B981),
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'CitySwim Admin',
                                  style: TextStyle(
                                    color: currentTheme.accentSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ).animate().fadeIn(),
            ),
            // Right actions: Theme Switcher, History log & Logout buttons
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ThemeHeaderButton(size: 38),
                const SizedBox(width: 6),
                Consumer(
                  builder: (context, ref, _) {
                    final recentActions = ref.watch(adminDashboardProvider.select((s) => s.recentActions));
                    return _buildActivityLogHeaderButton(context, recentActions, currentTheme, size: 38);
                  },
                ),
                const SizedBox(width: 6),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: currentTheme.isDark
                        ? const Color(0xFFEF4444).withValues(alpha: 0.14)
                        : null,
                    gradient: currentTheme.isDark
                        ? null
                        : const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFFFFF5F6),
                              Color(0xFFFFE4E6),
                            ],
                          ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: currentTheme.isDark
                          ? const Color(0xFFEF4444).withValues(alpha: 0.35)
                          : Colors.white,
                      width: currentTheme.isDark ? 1.0 : 1.4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (currentTheme.isDark ? const Color(0xFFEF4444) : const Color(0xFFE11D48))
                            .withValues(alpha: currentTheme.isDark ? 0.18 : 0.12),
                        blurRadius: currentTheme.isDark ? 8 : 11,
                        offset: Offset(0, currentTheme.isDark ? 0 : 4),
                      ),
                    ],
                  ),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 38, height: 38),
                    icon: Icon(
                      LucideIcons.logOut,
                      color: currentTheme.isDark ? const Color(0xFFF87171) : const Color(0xFFE11D48),
                      size: 18,
                    ),
                    tooltip: 'parent.logout_short'.tr(),
                    onPressed: () async {
                      await ref.read(authControllerProvider.notifier).logout();
                      if (context.mounted) {
                        context.go('/?skipSplash=true');
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActivityLogHeaderButton(
    BuildContext context,
    List<ActivityLog> recentActions,
    AppThemeConfig currentTheme, {
    double size = 38,
  }) {
    final now = DateTime.now();
    final hasRecentToday = recentActions.any((a) =>
        a.timestamp.isAfter(now.subtract(const Duration(hours: 24))) ||
        (a.timestamp.year == now.year && a.timestamp.month == now.month && a.timestamp.day == now.day));

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: currentTheme.isDark
            ? Colors.white.withValues(alpha: 0.12)
            : null,
        gradient: currentTheme.isDark
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFAFDFF),
                  Color(0xFFE6F4FE),
                ],
              ),
        shape: BoxShape.circle,
        border: Border.all(
          color: currentTheme.isDark
              ? Colors.white.withValues(alpha: 0.20)
              : Colors.white,
          width: currentTheme.isDark ? 1.0 : 1.4,
        ),
        boxShadow: currentTheme.isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.14),
                  blurRadius: 11,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IconButton(
            padding: EdgeInsets.zero,
            constraints: BoxConstraints.tightFor(width: size, height: size),
            icon: Icon(
              LucideIcons.history,
              color: currentTheme.accentPrimary,
              size: size > 38 ? 20 : 19,
            ),
            tooltip: 'admin.recent_actions'.tr(),
            onPressed: () => _showRecentActionsSheet(context, recentActions),
          ),
          if (hasRecentToday)
            Positioned(
              top: 5,
              right: 5,
              child: Container(
                width: 7.5,
                height: 7.5,
                decoration: BoxDecoration(
                  color: currentTheme.accentPrimary,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: currentTheme.isDark ? const Color(0xFF0F1E36) : Colors.white,
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: currentTheme.accentPrimary.withValues(alpha: 0.7),
                      blurRadius: 4,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _openGlobalSearch({int initialCategoryIndex = 0}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AdminGlobalSearchSheet(initialCategoryIndex: initialCategoryIndex),
    );
  }

  Widget _buildSearchBar() {
    final currentTheme = ref.watch(appThemeControllerProvider);

    return Container(
      decoration: BoxDecoration(
        gradient: currentTheme.isDark
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF1B385C).withValues(alpha: 0.75),
                  const Color(0xFF102640).withValues(alpha: 0.80),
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
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: currentTheme.isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
              : Colors.white.withValues(alpha: 0.96),
          width: currentTheme.isDark ? 1.2 : 1.5,
        ),
        boxShadow: [
          if (currentTheme.isDark) ...[
            // Layer 1: Deep cyan-tinted shadow
            BoxShadow(
              color: const Color(0xFF003B73).withValues(alpha: 0.22),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ] else ...[
            // Premium Ice-Pearl glassmorphism shadow
            BoxShadow(
              color: const Color(0xFF0284C7).withValues(alpha: 0.10),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.85),
              blurRadius: 2,
              offset: const Offset(0, -1),
            ),
          ]
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              _openGlobalSearch(initialCategoryIndex: 0);
            },
            splashColor: currentTheme.accentPrimary.withValues(alpha: 0.1),
            highlightColor: currentTheme.accentPrimary.withValues(alpha: 0.05),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: currentTheme.isDark
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.15)
                          : const Color(0xFFE0F2FE),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: currentTheme.isDark
                            ? Colors.transparent
                            : const Color(0xFFBAE6FD),
                        width: 1.1,
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        LucideIcons.search,
                        color: currentTheme.accentPrimary,
                        size: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'admin.search_hint'.tr(),
                      style: TextStyle(
                        color: currentTheme.isDark ? const Color(0xFFB0D4EC) : const Color(0xFF475569),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        _openGlobalSearch(initialCategoryIndex: 1);
                      },
                      splashColor: currentTheme.accentPrimary.withValues(alpha: 0.2),
                      highlightColor: currentTheme.accentPrimary.withValues(alpha: 0.1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
                        decoration: BoxDecoration(
                          color: currentTheme.isDark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                              : null,
                          gradient: currentTheme.isDark
                              ? null
                              : const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xFFE8F5FF),
                                    Color(0xFFD8EEFE),
                                  ],
                                ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: currentTheme.isDark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.3)
                                : const Color(0xFFBAE6FD),
                            width: 1.1,
                          ),
                          boxShadow: currentTheme.isDark
                              ? null
                              : [
                                  BoxShadow(
                                    color: const Color(0xFF0284C7).withValues(alpha: 0.08),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.slidersHorizontal,
                              color: currentTheme.accentPrimary,
                              size: 13,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'admin.filter_btn'.tr(),
                              style: TextStyle(
                                color: currentTheme.accentPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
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
    );
  }

  String _formatPulseBeaconTitle(bool isSessionActive) {
    if (isSessionActive) {
      return 'admin.live_beacon_active'.tr();
    }
    final raw = 'admin.live_beacon_idle'.tr();
    return raw.split(RegExp(r'[\s·•\-\|\:\.]+(?:онлайн|online)', caseSensitive: false)).first.trim();
  }

  // ==========================================
  // 1. LIVE TELEMETRY STATUS BAR (HUD ІЗЮМИНКА)
  // ==========================================
  Widget _buildLivePulseBar(AdminDashboardState state) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;
    final bool isSessionActive = state.ongoingClassesCount > 0;

    // 1. Скільки активних занять зараз проводяться
    final int classesValue = state.ongoingClassesCount;

    // 2. Скільки клієнтів займаються зараз (суворо у воді)
    final int clientsValue = state.ongoingClientsCount;

    // 3. Скільки тренерів працюють прямо зараз (проводять заняття на зміні)
    final int coachesValue = state.ongoingCoachesCount;

    return Container(
      decoration: BoxDecoration(
        color: currentTheme.glassCardBg,
        gradient: isDark
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.18),
                  const Color(0xFF0284C7).withValues(alpha: 0.14),
                  const Color(0xFF031933).withValues(alpha: 0.40),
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
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.30)
              : Colors.white.withValues(alpha: 0.96),
          width: isDark ? 1.2 : 1.5,
        ),
        boxShadow: [
          if (isDark) ...[
            // Layer 1: Deep accent shadow
            BoxShadow(
              color: const Color(0xFF003B73).withValues(alpha: 0.30),
              blurRadius: 22,
              offset: const Offset(0, 7),
            ),
            BoxShadow(
              color: const Color(0xFF00B4D8).withValues(alpha: 0.15),
              blurRadius: 20,
              spreadRadius: -2,
            ),
          ] else ...[
            BoxShadow(
              color: const Color(0xFF0284C7).withValues(alpha: 0.10),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.85),
              blurRadius: 2,
              offset: const Offset(0, -1),
            ),
          ]
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Live Beacon Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          // Live breathing neon beacon
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: isSessionActive
                                  ? const Color(0xFF10B981)
                                  : (isDark ? const Color(0xFF00E5FF) : currentTheme.accentPrimary),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: (isSessionActive
                                          ? const Color(0xFF10B981)
                                          : (isDark ? const Color(0xFF00E5FF) : currentTheme.accentPrimary))
                                      .withValues(alpha: 0.85),
                                  blurRadius: 8,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _formatPulseBeaconTitle(isSessionActive),
                                style: TextStyle(
                                  color: isSessionActive
                                      ? const Color(0xFF059669)
                                      : currentTheme.textPrimary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                          ),
                          if (isSessionActive) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.20),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.40),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                'admin.live_badge'.tr(),
                                style: const TextStyle(
                                  color: Color(0xFF059669),
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.18)
                              : const Color(0xFFBAE6FD),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.activity, color: currentTheme.accentPrimary, size: 11),
                          const SizedBox(width: 4),
                          Text(
                            'admin.realtime'.tr(),
                            style: TextStyle(
                              color: isDark ? Colors.white70 : const Color(0xFF0284C7),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                if (isDark)
                  // Luminous Hairline Divider (Dark Mode only)
                  Container(
                    height: 1,
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.transparent,
                          Colors.white.withValues(alpha: 0.15),
                          const Color(0xFF38BDF8).withValues(alpha: 0.35),
                          Colors.white.withValues(alpha: 0.15),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 10),

                // 3 Telemetry Columns (Spacious, elegant high-end vertical readout)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      // 1. Активні заняття
                      Expanded(
                        child: _buildTelemetryColumn(
                          icon: LucideIcons.calendarClock,
                          gradientColors: isDark
                              ? const [Color(0xFF00E5FF), Color(0xFF0077B6)]
                              : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                          accentColor: isDark
                              ? const Color(0xFF00E5FF)
                              : const Color(0xFF0284C7),
                          title: 'admin.classes_telemetry'.tr(),
                          value: '$classesValue',
                          status: 'admin.classes_status'.tr(),
                        ),
                      ),

                      if (isDark)
                        // Vertical Divider 1
                        Container(
                          width: 1,
                          height: 48,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                const Color(0xFF00E5FF).withValues(alpha: 0.22),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        )
                      else
                        const SizedBox(width: 8),

                      // 2. Клієнти
                      Expanded(
                        child: _buildTelemetryColumn(
                          icon: LucideIcons.users,
                          gradientColors: const [Color(0xFF10B981), Color(0xFF059669)],
                          accentColor: isDark
                              ? const Color(0xFF10B981)
                              : const Color(0xFF059669),
                          title: 'admin.clients_telemetry'.tr(),
                          value: '$clientsValue',
                          status: 'admin.clients_status'.tr(),
                        ),
                      ),

                      if (isDark)
                        // Vertical Divider 2
                        Container(
                          width: 1,
                          height: 48,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                const Color(0xFF00E5FF).withValues(alpha: 0.22),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        )
                      else
                        const SizedBox(width: 8),

                      // 3. Тренери
                      Expanded(
                        child: _buildTelemetryColumn(
                          icon: LucideIcons.award,
                          gradientColors: isDark
                              ? const [Color(0xFFA855F7), Color(0xFF7C3AED)]
                              : const [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
                          accentColor: isDark
                              ? const Color(0xFFA855F7)
                              : const Color(0xFF1D4ED8),
                          title: 'admin.coaches_telemetry'.tr(),
                          value: '$coachesValue',
                          status: 'admin.coaches_status'.tr(),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Bottom Contextual Micro-Strip (Subtle Immersion Bar)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7.5),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : const Color(0xFFF0F8FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.14)
                          : const Color(0xFFBAE6FD).withValues(alpha: 0.85),
                      width: isDark ? 0.8 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isSessionActive
                            ? LucideIcons.waves
                            : (state.nearestClass != null ? LucideIcons.clock : LucideIcons.shieldCheck),
                        size: 14,
                        color: isSessionActive ? const Color(0xFF10B981) : currentTheme.accentPrimary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            isSessionActive
                                ? 'admin.in_pool_now_desc'.tr(args: [
                                    _formatCompactClassTitle(state.ongoingClasses.first),
                                    state.ongoingClientsCount.toString(),
                                  ])
                                : (state.nearestClass != null
                                    ? 'admin.nearest_class_at'.tr(args: [
                                        DateFormat('HH:mm').format(state.nearestClass!.branchStartTime),
                                        _formatCompactClassTitle(state.nearestClass!),
                                      ])
                                    : 'admin.normal_mode'.tr()),
                            style: TextStyle(
                              color: currentTheme.textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF10B981).withValues(alpha: 0.20)
                              : currentTheme.statusActiveBadgeBg,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF10B981).withValues(alpha: 0.45)
                                : currentTheme.statusActiveBadgeText.withValues(alpha: 0.35),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '●',
                              style: TextStyle(
                                color: isDark ? const Color(0xFF34D399) : currentTheme.statusActiveBadgeText,
                                fontSize: 7,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'admin.normal_badge'.tr(),
                              style: TextStyle(
                                color: isDark ? const Color(0xFF34D399) : currentTheme.statusActiveBadgeText,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }

  String _formatCompactClassTitle(GroupClass groupClass) {
    final localized = groupClass.localizedTitle(context.locale.languageCode);
    var cleaned = localized.trim();
    if (cleaned.toLowerCase().contains('доросла') || cleaned.toLowerCase().contains('дорослих')) {
      return 'admin.adult_group_short'.tr();
    }
    if (cleaned.toLowerCase().contains('дитяч') || cleaned.toLowerCase().contains('дітей')) {
      return 'admin.kids_group_short'.tr();
    }
    cleaned = cleaned.replaceFirst(
      RegExp(r'^(Групові|Індивідуальні|Персональні|Спліт)\s*(заняття|тренування)?\s*[:\-–—]?\s*(для\s+)?', caseSensitive: false),
      '',
    );
    cleaned = cleaned.replaceFirst(
      RegExp(r'^(Групове|Індивідуальне|Персональне|Спліт)\s*(заняття|тренування)?\s*[:\-–—]?\s*(для\s+)?', caseSensitive: false),
      '',
    );
    cleaned = cleaned.replaceFirst(
      RegExp(r'^(Тренування|Заняття)\s*[:\-–—]\s*(для\s+)?', caseSensitive: false),
      '',
    );
    cleaned = cleaned.trim();
    if (cleaned.isNotEmpty) {
      cleaned = cleaned[0].toUpperCase() + cleaned.substring(1);
    }
    return cleaned.isEmpty ? localized : cleaned;
  }

  String _cleanCoachDisplay(String coachName) {
    var name = coachName.trim();
    if (name.toLowerCase().startsWith('тренер ')) {
      name = name.substring(7).trim();
    } else if (name.toLowerCase().startsWith('coach ')) {
      name = name.substring(6).trim();
    }
    return name.isEmpty ? coachName : name;
  }

  Widget _buildTelemetryColumn({
    required IconData icon,
    required List<Color> gradientColors,
    required Color accentColor,
    required String title,
    required String value,
    required String status,
  }) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Squircle Jewel Icon Badge (38x38) with glowing aura
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradientColors,
            ),
            borderRadius: BorderRadius.circular(12),
            border: isDark
                ? null
                : Border.all(
                    color: Colors.white.withValues(alpha: 0.85),
                    width: 1.4,
                  ),
            boxShadow: [
              BoxShadow(
                color: gradientColors.first.withValues(alpha: isDark ? 0.45 : 0.25),
                blurRadius: isDark ? 12 : 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Center(
            child: Icon(icon, color: Colors.white, size: 19),
          ),
        ),
        const SizedBox(height: 8),

        // Big Precision Telemetry Value
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              color: isDark ? Colors.white : currentTheme.textPrimary,
              fontSize: 28,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
              height: 1.0,
              shadows: [
                if (isDark)
                  Shadow(
                    color: accentColor.withValues(alpha: 0.45),
                    blurRadius: 12,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),

        // Category Name
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            title,
            style: TextStyle(
              color: isDark ? Colors.white : currentTheme.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ),
        const SizedBox(height: 3),

        // Refined Live Status Subtitle (accent colored)
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            status,
            textAlign: TextAlign.center,
            maxLines: 1,
            style: TextStyle(
              color: accentColor,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ],
    );

    if (isDark) return content;

    // In Light Mode, wrap each metric in a sculpted Ice-Azure Satin mini-card
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF0F8FF),
            Color(0xFFE2F1FE),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFBAE6FD).withValues(alpha: 0.90),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.90),
            blurRadius: 2,
            offset: const Offset(0, -1),
          ),
          BoxShadow(
            color: const Color(0xFF0284C7).withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: content,
    );
  }


  // ==========================================
  // 2. ЦЕНТР ПІДТРИМКИ КЛІЄНТІВ (КРИШТАЛЕВА АЕРО-КАРТКА)
  // ==========================================
  Widget _buildSupportCenterCard(int unreadCount) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;
    final bool hasUnread = unreadCount > 0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
            onTap: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (context) => const ChatSheet(),
              );
            },
            borderRadius: BorderRadius.circular(22),
            splashColor: const Color(0xFF38BDF8).withValues(alpha: 0.20),
            highlightColor: const Color(0xFF38BDF8).withValues(alpha: 0.08),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                gradient: isDark
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withValues(alpha: hasUnread ? 0.24 : 0.16),
                          Colors.white.withValues(alpha: hasUnread ? 0.12 : 0.06),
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
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: isDark
                      ? (hasUnread
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.85)
                          : Colors.white.withValues(alpha: 0.28))
                      : Colors.white.withValues(alpha: 0.96),
                  width: isDark ? 1.2 : 1.5,
                ),
                boxShadow: [
                  if (isDark) ...[
                    // Layer 1: Deep accent elevation
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.20),
                      blurRadius: 16,
                      offset: const Offset(0, 5),
                    ),
                    if (hasUnread)
                      BoxShadow(
                        color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                        blurRadius: 18,
                        offset: const Offset(0, 2),
                      ),
                  ] else ...[
                    BoxShadow(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.10),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                    BoxShadow(
                      color: Colors.white.withValues(alpha: 0.85),
                      blurRadius: 2,
                      offset: const Offset(0, -1),
                    ),
                  ]
                ],
              ),
              child: Row(
                children: [
                  // Glowing Squircle badge with headset icon
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: isDark
                            ? const [
                                Color(0xFF00D2FF),
                                Color(0xFF0077B6),
                              ]
                            : const [
                                Color(0xFF0EA5E9),
                                Color(0xFF0284C7),
                              ],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: isDark
                          ? null
                          : Border.all(
                              color: Colors.white.withValues(alpha: 0.85),
                              width: 1.4,
                            ),
                      boxShadow: [
                        BoxShadow(
                          color: isDark
                              ? const Color(0xFF00B4D8).withValues(alpha: 0.45)
                              : const Color(0xFF0284C7).withValues(alpha: 0.25),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Icon(LucideIcons.headset, color: Colors.white, size: 22),
                        if (hasUnread)
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF43F5E),
                                shape: BoxShape.circle,
                                border: isDark
                                    ? null
                                    : Border.all(
                                        color: Colors.white,
                                        width: 1.4,
                                      ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0xFFF43F5E),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),

                  // Title and subtitle
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'admin.support_center'.tr(),
                          style: TextStyle(
                            color: currentTheme.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          hasUnread
                              ? 'admin.new_messages_count'.tr(args: [unreadCount.toString()])
                              : 'admin.quick_answers'.tr(),
                          style: TextStyle(
                            color: isDark ? const Color(0xFFB0D4EC) : const Color(0xFF475569),
                            fontSize: 12,
                            fontWeight: hasUnread ? FontWeight.w600 : FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 10),

                  // Right badge or arrow
                  if (hasUnread)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isDark
                                  ? const [Color(0xFF00E5FF), Color(0xFF0077B6)]
                                  : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: isDark
                                ? null
                                : Border.all(
                                    color: Colors.white.withValues(alpha: 0.90),
                                    width: 1.4,
                                  ),
                            boxShadow: [
                              BoxShadow(
                                color: isDark
                                    ? const Color(0xFF00B4D8).withValues(alpha: 0.5)
                                    : const Color(0xFF0284C7).withValues(alpha: 0.25),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: Text(
                            '+$unreadCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        if (!isDark) ...[
                          const SizedBox(width: 8),
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F8FF),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFBAE6FD),
                                width: 1.0,
                              ),
                            ),
                            child: const Center(
                              child: Icon(
                                LucideIcons.chevronRight,
                                color: Color(0xFF0284C7),
                                size: 15,
                              ),
                            ),
                          ),
                        ],
                      ],
                    )
                  else
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : const Color(0xFFF0F8FF),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.20)
                              : const Color(0xFFBAE6FD),
                        ),
                        boxShadow: isDark
                            ? null
                            : [
                                BoxShadow(
                                  color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                                  blurRadius: 6,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                      ),
                      child: Center(
                        child: Icon(
                          LucideIcons.chevronRight,
                          color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                          size: 18,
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

  Widget _buildUnpaidAttentionItem(int unpaidCount) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (context) => const PaymentSheet(initialTabIndex: 1),
              );
            },
            borderRadius: BorderRadius.circular(18),
            splashColor: const Color(0xFFF43F5E).withValues(alpha: 0.20),
            highlightColor: const Color(0xFFF43F5E).withValues(alpha: 0.08),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                gradient: isDark
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF2A0F1D),
                          Color(0xFF1E0E24),
                          Color(0xFF0F1E32),
                        ],
                      )
                    : const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFFFAFDFF),
                          Color(0xFFFFF5F6),
                        ],
                      ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFFF43F5E).withValues(alpha: 0.40)
                      : Colors.white.withValues(alpha: 0.96),
                  width: isDark ? 1.2 : 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isDark ? const Color(0xFFF43F5E) : const Color(0xFFE11D48))
                        .withValues(alpha: isDark ? 0.28 : 0.09),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF43F5E), Color(0xFFE11D48)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: isDark ? 0.45 : 0.85),
                        width: isDark ? 1.2 : 1.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFF43F5E).withValues(alpha: isDark ? 0.45 : 0.26),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Icon(LucideIcons.creditCard, color: Colors.white, size: 18),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 2.5),
                              margin: const EdgeInsets.only(right: 8),
                              decoration: BoxDecoration(
                                color: isDark ? null : const Color(0xFFFFE4E6),
                                gradient: isDark
                                    ? const LinearGradient(
                                        colors: [Color(0xFFF43F5E), Color(0xFFE11D48)],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      )
                                    : null,
                                borderRadius: BorderRadius.circular(6),
                                border: isDark
                                    ? null
                                    : Border.all(
                                        color: const Color(0xFFFECDD3),
                                        width: 1.0,
                                      ),
                                boxShadow: isDark
                                    ? const [
                                        BoxShadow(
                                          color: Color(0x66F43F5E),
                                          blurRadius: 6,
                                          offset: Offset(0, 1.5),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Text(
                                'admin.attention'.tr(),
                                style: TextStyle(
                                  color: isDark ? Colors.white : const Color(0xFFE11D48),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.7,
                                ),
                              ),
                            ),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  unpaidCount == 1
                                      ? 'admin.unpaid_subs_one'.tr()
                                      : (unpaidCount >= 2 && unpaidCount <= 4)
                                          ? 'admin.unpaid_subs_few'.tr(namedArgs: {'count': '$unpaidCount'})
                                          : 'admin.unpaid_subs_many'.tr(namedArgs: {'count': '$unpaidCount'}),
                                  style: TextStyle(
                                    color: isDark ? Colors.white : const Color(0xFF881337),
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'admin.awaiting_payment_desc'.tr(),
                          style: TextStyle(
                            color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                            fontSize: 12,
                            fontWeight: isDark ? FontWeight.normal : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: isDark ? 32 : 28,
                    height: isDark ? 32 : 28,
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.14)
                          : const Color(0xFFFFF1F2),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.25)
                            : const Color(0xFFFECDD3),
                        width: 1.0,
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        LucideIcons.chevronRight,
                        color: isDark ? Colors.white : const Color(0xFFE11D48),
                        size: isDark ? 17 : 15,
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

  // ==========================================
  // 3. ШВИДКІ ДІЇ (КРИШТАЛЕВИЙ BENTO-БЛОК ДІЙ)
  // ==========================================
  Widget _buildQuickActions(BuildContext context) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final gradients = currentTheme.actionCardGradients;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 620;
        final columns = isWide ? 3 : 2;
        const spacing = 8.0;
        final itemWidth = (constraints.maxWidth - (spacing * (columns - 1))) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            SizedBox(
              width: itemWidth,
              child: AdminQuickActionCard(
                icon: LucideIcons.users,
                label: _capitalize('admin.create'.tr()),
                sublabel: 'admin.sub_group'.tr(),
                accentColor: gradients[0].first,
                gradientColors: gradients[0],
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => const CreateClassSheet(),
                  );
                },
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: AdminQuickActionCard(
                icon: LucideIcons.calendar,
                label: _capitalize('admin.calendar'.tr()),
                sublabel: 'admin.sub_schedule'.tr(),
                accentColor: gradients[1].first,
                gradientColors: gradients[1],
                onTap: () {
                  _pushSmoothRoute(context, const AdminCalendarScreen());
                },
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: AdminQuickActionCard(
                icon: LucideIcons.users,
                label: _capitalize('admin.clients_menu'.tr()),
                sublabel: 'admin.sub_base'.tr(),
                accentColor: gradients[2].first,
                gradientColors: gradients[2],
                onTap: () {
                  _pushSmoothRoute(context, const AdminClientsScreen());
                },
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: AdminQuickActionCard(
                icon: LucideIcons.userPlus,
                label: _capitalize('admin.new_client'.tr()),
                sublabel: 'admin.sub_profile'.tr(),
                accentColor: gradients[3].first,
                gradientColors: gradients[3],
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => const AddClientSheet(),
                  );
                },
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: AdminQuickActionCard(
                icon: LucideIcons.award,
                label: _capitalize('admin.coaches_menu'.tr()),
                sublabel: 'admin.sub_team'.tr(),
                accentColor: gradients[4].first,
                gradientColors: gradients[4],
                onTap: () {
                  _pushSmoothRoute(context, const AdminCoachesScreen());
                },
              ),
            ),
            // 6-та кнопка: Оплата / Каса
            SizedBox(
              width: itemWidth,
              child: AdminQuickActionCard(
                icon: LucideIcons.creditCard,
                label: _capitalize('admin.payment'.tr()),
                sublabel: 'admin.sub_cash'.tr(),
                accentColor: gradients[5].first,
                gradientColors: gradients[5],
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => const PaymentSheet(),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  String _formatStudentsCount(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) {
      return 'admin.students_count_one'.tr(namedArgs: {'count': '$count'});
    } else if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
      return 'admin.students_count_few'.tr(namedArgs: {'count': '$count'});
    } else {
      return 'admin.students_count_many'.tr(namedArgs: {'count': '$count'});
    }
  }

  // ==========================================
  // 4. НАЙБЛИЖЧЕ ЗАНЯТТЯ З АВАТАРКАМИ УЧНІВ
  // ==========================================
  Widget _buildNearestClass(GroupClass nearest) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;
    final timeFormat = DateFormat('HH:mm');
    final startTimeStr = timeFormat.format(nearest.startTime);
    final endTimeStr = timeFormat.format(nearest.endTime);
    final occupancy = nearest.enrolledChildIds.length;
    final maxCapacity = nearest.maxCapacity;
    final percent = maxCapacity > 0 ? (occupancy / maxCapacity).clamp(0.0, 1.0) : 0.0;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: currentTheme.glassCardBg,
        gradient: isDark
            ? const LinearGradient(
                colors: [Color(0xFF003B73), Color(0xFF006DAE), Color(0xFF00B4D8)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white,
                  Color(0xFFF0F9FF),
                ],
              ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.25)
              : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
        boxShadow: [
          if (isDark) ...[
            // Layer 1: Deep accent shadow
            BoxShadow(
              color: const Color(0xFF003B73).withValues(alpha: 0.40),
              blurRadius: 22,
              offset: const Offset(0, 7),
            ),
          ] else ...[
            BoxShadow(
              color: const Color(0xFF0284C7).withValues(alpha: 0.08),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ]
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Row: Time + Compact Category Badge
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.20)
                            : const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.35)
                              : const Color(0xFFBAE6FD),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.clock, color: isDark ? Colors.white : currentTheme.accentPrimary, size: 14),
                          const SizedBox(width: 6),
                          Text(
                            '$startTimeStr – $endTimeStr',
                            style: TextStyle(
                              color: isDark ? Colors.white : currentTheme.accentPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.25)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.40)
                                : const Color(0xFFBAE6FD),
                            width: 0.9,
                          ),
                          boxShadow: isDark
                              ? null
                              : [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 6,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _formatCompactClassTitle(nearest),
                            style: TextStyle(
                              color: isDark ? Colors.white : currentTheme.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Location and Coach (Adaptive Wrap with zero ellipsis!)
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.14)
                            : const Color(0xFFE0F2FE).withValues(alpha: 0.60),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.25)
                              : const Color(0xFFBAE6FD),
                          width: 0.8,
                        ),
                        boxShadow: isDark
                            ? null
                            : [
                                BoxShadow(
                                  color: const Color(0xFF0284C7).withValues(alpha: 0.04),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.mapPin,
                            color: isDark ? Colors.white : currentTheme.accentPrimary,
                            size: 13.5,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            nearest.lane.isNotEmpty
                                ? BranchConfig.translatePoolOrLane(nearest.lane, context.locale.languageCode)
                                : 'admin.all_lanes'.tr(),
                            style: TextStyle(
                              color: isDark ? Colors.white : currentTheme.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.14)
                            : const Color(0xFFE0F2FE).withValues(alpha: 0.60),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.25)
                              : const Color(0xFFBAE6FD),
                          width: 0.8,
                        ),
                        boxShadow: isDark
                            ? null
                            : [
                                BoxShadow(
                                  color: const Color(0xFF0284C7).withValues(alpha: 0.04),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.user,
                            color: isDark ? Colors.white70 : currentTheme.accentPrimary,
                            size: 13.5,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${'admin.class_coach'.tr()}: ${_cleanCoachDisplay(nearest.coachName)}',
                            style: TextStyle(
                              color: isDark ? Colors.white : currentTheme.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Capacity Bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'admin.group_occupancy_label'.tr(),
                      style: TextStyle(
                        color: isDark ? Colors.white.withValues(alpha: 0.8) : const Color(0xFF475569),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      '$occupancy / ${_formatStudentsCount(maxCapacity)}',
                      style: TextStyle(
                        color: isDark ? Colors.white : currentTheme.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                // Premium gradient progress bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.14) : const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: percent,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isDark
                                ? const [Color(0xFF00E5FF), Color(0xFF0284C7)]
                                : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                          ),
                          borderRadius: BorderRadius.circular(7),
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? const Color(0xFF00E5FF).withValues(alpha: 0.40)
                                  : const Color(0xFF0284C7).withValues(alpha: 0.20),
                              blurRadius: 6,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Student Facepile (Аватарки учнів, що підтягуються від клієнта)
                if (nearest.enrolledChildIds.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _buildEnrolledFacepile(nearest.enrolledChildIds, isDark),
                      const SizedBox(width: 10),
                      Text(
                        '${'admin.enrolled_swimmers'.tr()} (${nearest.enrolledChildIds.length})',
                        style: TextStyle(
                          color: isDark ? Colors.white.withValues(alpha: 0.9) : currentTheme.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 18),

                // Sapphire VIP CTA Button: Відкрити в розкладі
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: isDark
                            ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                            : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF00E5FF)
                            : Colors.white.withValues(alpha: 0.80),
                        width: 1.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: isDark
                              ? const Color(0xFF00E5FF).withValues(alpha: 0.28)
                              : const Color(0xFF0284C7).withValues(alpha: 0.22),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          _pushSmoothRoute(context, const AdminCalendarScreen());
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              LucideIcons.calendar,
                              size: 18,
                              color: isDark ? const Color(0xFF00E5FF) : Colors.white,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'admin.open_in_schedule'.tr(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                                color: Colors.white,
                                letterSpacing: 0.3,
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
          ),
        ),
      );
  }

  Widget _buildEnrolledFacepile(List<String> childIds, bool isDark) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final displayIds = childIds.take(4).toList();
    final remainingCount = childIds.length - displayIds.length;

    return SizedBox(
      height: 32,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < displayIds.length; i++)
            Transform.translate(
              offset: Offset(i * -8.0, 0),
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: isDark ? const Color(0xFF003B73) : Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: (isDark ? Colors.black : currentTheme.cardShadow).withValues(alpha: 0.20),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: _StudentFacepileAvatar(
                  childId: displayIds[i],
                  isDark: isDark,
                  gradient: currentTheme.actionCardGradients[displayIds[i].hashCode.abs() % currentTheme.actionCardGradients.length],
                ),
              ),
            ),
          if (remainingCount > 0)
            Transform.translate(
              offset: Offset(displayIds.length * -8.0, 0),
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.25) : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: isDark ? const Color(0xFF003B73) : Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    '+$remainingCount',
                    style: TextStyle(
                      color: isDark ? Colors.white : const Color(0xFF475569),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }



  void _pushSmoothRoute(BuildContext context, Widget page) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (context, animation, secondaryAnimation) => RepaintBoundary(child: page),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.0, 0.03),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  // ==========================================
  // ІСТОРІЯ ОСТАННІХ ДІЙ (MODAL BOTTOM SHEET)
  // ==========================================
  void _showRecentActionsSheet(BuildContext context, List<ActivityLog> actions) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AdminActivityLogSheet(actions: actions),
    );
  }
}

class _ChildAvatarCacheItem {
  final String initials;
  final String? avatarUrl;
  const _ChildAvatarCacheItem({required this.initials, this.avatarUrl});
}

class _StudentFacepileAvatar extends StatefulWidget {
  final String childId;
  final bool isDark;
  final List<Color> gradient;

  const _StudentFacepileAvatar({
    required this.childId,
    required this.isDark,
    required this.gradient,
  });

  static final Map<String, _ChildAvatarCacheItem> _cache = {};

  @override
  State<_StudentFacepileAvatar> createState() => _StudentFacepileAvatarState();
}

class _StudentFacepileAvatarState extends State<_StudentFacepileAvatar> {
  @override
  void initState() {
    super.initState();
    _resolveAvatar();
  }

  Future<void> _resolveAvatar() async {
    if (_StudentFacepileAvatar._cache.containsKey(widget.childId)) return;
    try {
      var doc = await FirebaseFirestore.instance.collection('children').doc(widget.childId).get();
      if (!doc.exists) {
        doc = await FirebaseFirestore.instance.collection('users').doc(widget.childId).get();
      }
      if (doc.exists && mounted) {
        final data = doc.data();
        final rawName = (data?['name'] as String?)?.trim() ?? '';
        final cleanName = (rawName.isEmpty || rawName.toLowerCase() == 'user')
            ? 'common.student_default'.tr()
            : rawName;
        final parts = cleanName.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
        final initials = parts.length >= 2
            ? '${parts[0][0]}${parts[1][0]}'.toUpperCase()
            : (cleanName.length >= 2 ? cleanName.substring(0, 2).toUpperCase() : cleanName.toUpperCase());
        final avatarUrl = data?['avatarUrl'] as String?;

        _StudentFacepileAvatar._cache[widget.childId] = _ChildAvatarCacheItem(
          initials: initials,
          avatarUrl: avatarUrl,
        );
        if (mounted) setState(() {});
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cached = _StudentFacepileAvatar._cache[widget.childId];
    final initials = cached?.initials ?? 'У';
    final avatarUrl = cached?.avatarUrl;

    if (avatarUrl != null &&
        avatarUrl.isNotEmpty &&
        avatarUrl.startsWith('http') &&
        !avatarUrl.contains('ui-avatars.com')) {
      return CircleAvatar(
        radius: 13,
        backgroundImage: NetworkImage(avatarUrl),
        backgroundColor: Colors.white24,
      );
    }

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: widget.gradient,
        ),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          initials,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
      ),
    );
  }
}

