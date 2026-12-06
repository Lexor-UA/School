import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/admin/models/activity_log.dart';
import 'package:swimming_school_app/features/admin/presentation/admin_global_search_sheet.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_activity_log_sheet.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_freeze_requests_section.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_pulse_overview_section.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_quick_actions_section.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/branch_selector_pill.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/coach/presentation/qr_scanner_screen.dart';
import 'package:swimming_school_app/features/subscription/controllers/tariff_catalog_controller.dart';
import 'package:swimming_school_app/features/chat/providers/chat_providers.dart';
import 'package:swimming_school_app/features/tenancy/presentation/widgets/branch_invitation_qr_button.dart';
import 'package:swimming_school_app/features/tenancy/utils/branch_timezone_helper.dart';
import 'package:swimming_school_app/shared/widgets/animated_water_background.dart';
import 'package:swimming_school_app/shared/widgets/avatar_picker.dart';
import 'package:swimming_school_app/shared/widgets/theme_header_button.dart';
import 'package:swimming_school_app/shared/widgets/water_particles.dart';

class AdminMain extends ConsumerStatefulWidget {
  const AdminMain({super.key});

  @override
  ConsumerState<AdminMain> createState() => _AdminMainState();
}

class _AdminMainState extends ConsumerState<AdminMain> {
  @override
  Widget build(BuildContext context) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    ref.watch(tariffCatalogControllerProvider);

    return Scaffold(
      backgroundColor: currentTheme.scaffoldBg,
      body: Stack(
        children: [
          const Positioned.fill(
            child: RepaintBoundary(child: AnimatedWaterBackground()),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: currentTheme.bgGradient,
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                      ),
                    ),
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
                  ],
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(child: WaterParticles()),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              slivers: [
                _buildAppBar(context, ref),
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
                      _buildSectionTitle(
                        'admin.quick_actions'.tr(),
                        LucideIcons.zap,
                        currentTheme.accentPrimary,
                        gradientColors: currentTheme.accentGradient,
                      ),
                      const SizedBox(height: 10),
                      RepaintBoundary(
                        child: AdminQuickActionsGrid(
                          onPushSmoothRoute: _pushSmoothRoute,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Consumer(
                        builder: (context, ref, _) {
                          final unpaidCount =
                              ref.watch(adminDashboardProvider.select((s) => s.unpaidSubscriptions));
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
                              AdminUnpaidAttentionItem(unpaidCount: unpaidCount),
                              const SizedBox(height: 18),
                            ],
                          );
                        },
                      ),
                      const AdminFreezeRequestsSection(),
                      RepaintBoundary(
                        child: Consumer(
                          builder: (context, ref, _) {
                            final pulseState = ref.watch(adminDashboardProvider);
                            return AdminLivePulseBar(state: pulseState);
                          },
                        ),
                      ),
                      const SizedBox(height: 18),
                      Consumer(
                        builder: (context, ref, _) {
                          final unreadCount = ref.watch(unreadAdminChatBadgeProvider);
                          return AdminSupportCenterCard(unreadCount: unreadCount);
                        },
                      ),
                      const SizedBox(height: 20),
                      Consumer(
                        builder: (context, ref, _) {
                          final nearest = ref.watch(adminDashboardProvider.select((s) => s.nearestClass));
                          if (nearest == null) return const SizedBox.shrink();
                          final effectiveTz = nearest.timezone.isNotEmpty
                              ? nearest.timezone
                              : nearest.branchId;
                          final branchNow = BranchTimezoneHelper.toBranchLocalTime(
                            DateTime.now().toUtc(),
                            effectiveTz,
                          );
                          final nearestLocal = BranchTimezoneHelper.toBranchLocalTime(
                            nearest.startTime,
                            effectiveTz,
                          );
                          final todayDate = DateTime(branchNow.year, branchNow.month, branchNow.day);
                          final nearestDate = DateTime(
                            nearestLocal.year,
                            nearestLocal.month,
                            nearestLocal.day,
                          );
                          final diffDays = nearestDate.difference(todayDate).inDays;
                          final String badgeLabel;
                          if (diffDays == 0) {
                            badgeLabel = 'admin.today'.tr();
                          } else if (diffDays == 1) {
                            badgeLabel = 'common.tomorrow'.tr();
                          } else {
                            badgeLabel = DateFormat('d MMM', context.locale.languageCode)
                                .format(nearestLocal);
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionTitle(
                                'admin.nearest_class'.tr(),
                                LucideIcons.clock,
                                currentTheme.accentPrimary,
                                gradientColors: currentTheme.accentGradient,
                                badgeText: badgeLabel,
                                badgeColor: currentTheme.accentPrimary,
                              ),
                              const SizedBox(height: 10),
                              RepaintBoundary(
                                child: AdminNearestClassCard(
                                  nearest: nearest,
                                  onPushSmoothRoute: _pushSmoothRoute,
                                ),
                              ),
                              const SizedBox(height: 20),
                            ],
                          );
                        },
                      ),
                      SizedBox(height: MediaQuery.of(context).padding.bottom + 64),
                    ]),
                  ),
                ),
              ],
            ),
              ),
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
    final effectiveGradient = gradientColors ?? [color, color.withValues(alpha: 0.75)];
    final currentTheme = ref.watch(appThemeControllerProvider);

    return Row(
      children: [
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
        Flexible(
          flex: 0,
          child: Text(
            _capitalize(title),
            maxLines: 1,
            style: TextStyle(
              color: currentTheme.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.3,
            ),
          ),
        ),
        if (badgeText != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: currentTheme.isDark
                  ? (badgeColor ?? color).withValues(alpha: 0.24)
                  : Colors.white.withValues(alpha: 0.90),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: (badgeColor ?? color).withValues(alpha: currentTheme.isDark ? 0.55 : 0.50),
                width: 0.9,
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
                color: currentTheme.isDark
                    ? (badgeColor == const Color(0xFFF43F5E)
                        ? const Color(0xFFFF8DA1)
                        : Colors.white)
                    : (badgeColor ?? color),
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
        if (showTrailingLine) ...[
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    currentTheme.isDark
                        ? currentTheme.accentPrimary.withValues(alpha: 0.18)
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
                                lower.startsWith('адмін') ||
                                lower.startsWith('админ') ||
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
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildQrCheckInHeaderButton(context, currentTheme, size: 38),
                const SizedBox(width: 6),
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
                    color: currentTheme.isDark ? const Color(0xFFEF4444).withValues(alpha: 0.14) : null,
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
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: currentTheme.isDark ? const Color(0xFF0F1E32) : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                              color: currentTheme.isDark
                                  ? const Color(0xFFEF4444).withValues(alpha: 0.45)
                                  : const Color(0xFFFECACA),
                            ),
                          ),
                          title: Text(
                            'parent.logout_confirm_title'.tr(),
                            style: TextStyle(
                              color: currentTheme.isDark ? Colors.white : const Color(0xFF0F172A),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          content: Text(
                            'parent.logout_confirm_message'.tr(),
                            style: TextStyle(
                              color: currentTheme.isDark ? Colors.white70 : const Color(0xFF475569),
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: Text(
                                'parent.cancel'.tr(),
                                style: TextStyle(
                                  color: currentTheme.isDark ? Colors.white60 : const Color(0xFF0284C7),
                                ),
                              ),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.redAccent,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () async {
                                final authNotifier = ref.read(authControllerProvider.notifier);
                                final router = GoRouter.of(context);
                                Navigator.pop(ctx);
                                await authNotifier.logout();
                                if (context.mounted) {
                                  router.go('/?skipSplash=true');
                                }
                              },
                              child: Text(
                                'parent.logout_short'.tr(),
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      );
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

  BoxDecoration _headerCircleButtonDecoration(AppThemeConfig currentTheme) {
    return BoxDecoration(
      color: currentTheme.isDark ? Colors.white.withValues(alpha: 0.12) : null,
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
        color: currentTheme.isDark ? Colors.white.withValues(alpha: 0.20) : Colors.white,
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
    );
  }

  Widget _buildQrCheckInHeaderButton(
    BuildContext context,
    AppThemeConfig currentTheme, {
    double size = 38,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: _headerCircleButtonDecoration(currentTheme),
      child: IconButton(
        padding: EdgeInsets.zero,
        constraints: BoxConstraints.tightFor(width: size, height: size),
        icon: Icon(
          LucideIcons.scanLine,
          color: currentTheme.accentPrimary,
          size: size > 38 ? 20 : 18,
        ),
        tooltip: 'admin.qr_checkin_tooltip'.tr(),
        onPressed: () {
          HapticFeedback.lightImpact();
          _pushSmoothRoute(context, const QrScannerScreen());
        },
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
      decoration: _headerCircleButtonDecoration(currentTheme),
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
            BoxShadow(
              color: const Color(0xFF003B73).withValues(alpha: 0.22),
              blurRadius: 18,
              offset: const Offset(0, 6),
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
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
                      color: currentTheme.isDark ? Colors.transparent : const Color(0xFFBAE6FD),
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
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'admin.search_hint'.tr(),
                      style: TextStyle(
                        color: currentTheme.isDark ? const Color(0xFFB0D4EC) : const Color(0xFF475569),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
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
                        color: currentTheme.isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.12) : null,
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

  void _showRecentActionsSheet(BuildContext context, List<ActivityLog> actions) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AdminActivityLogSheet(actions: actions),
    );
  }
}
