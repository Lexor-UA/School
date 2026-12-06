import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_nav_bar/google_nav_bar.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_home_tab.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_calendar_tab.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_subscription_tab.dart';
import 'package:swimming_school_app/features/parent/presentation/parent_profile_tab.dart';
import 'package:swimming_school_app/shared/widgets/animated_water_background.dart';
import 'package:swimming_school_app/shared/widgets/water_particles.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/router/app_router.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';

class ParentTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setTab(int index) {
    state = index;
  }
}

final parentTabProvider = NotifierProvider<ParentTabNotifier, int>(ParentTabNotifier.new);

class ParentMain extends ConsumerStatefulWidget {
  const ParentMain({super.key});

  @override
  ConsumerState<ParentMain> createState() => _ParentMainState();
}

class _ParentMainState extends ConsumerState<ParentMain> {
  final List<Widget> _tabs = const [
    ParentHomeTab(),
    ParentCalendarTab(),
    ParentSubscriptionTab(),
    ParentProfileTab(),
  ];

  @override
  Widget build(BuildContext context) {
    ref.listen<AppUser?>(authControllerProvider, (previous, next) {
      if (next == null && mounted) {
        ref.read(goRouterProvider).go('/?skipSplash=true');
      }
    });

    final selectedIndex = ref.watch(parentTabProvider);
    final themeConfig = ref.watch(appThemeControllerProvider);

    return Scaffold(
      extendBody: true,
      backgroundColor: themeConfig.scaffoldBg,
      body: SizedBox.expand(
        child: Stack(
          children: [
            const Positioned.fill(
              child: RepaintBoundary(child: AnimatedWaterBackground()),
            ),
            // Fluid transition overlay
            Positioned.fill(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeInOut,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: themeConfig.bgGradient,
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),
            // Theme-tailored 3D animated water bubbles
            const Positioned.fill(
              child: RepaintBoundary(child: WaterParticles()),
            ),
            SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: IndexedStack(
                    index: selectedIndex,
                    children: [
                      for (int i = 0; i < _tabs.length; i++)
                        TickerMode(
                          enabled: selectedIndex == i,
                          child: RepaintBoundary(child: _tabs[i]),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Center(
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Container(
          margin: const EdgeInsets.only(left: 16, right: 16, bottom: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(32),
            boxShadow: themeConfig.isDark
                ? [
                    // Ambient ocean cyan aura
                    BoxShadow(
                      color: themeConfig.accentPrimary.withValues(alpha: 0.12),
                      blurRadius: 24,
                      spreadRadius: -1,
                      offset: const Offset(0, 6),
                    ),
                    // Deep solid ocean lift
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.65),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.18),
                      blurRadius: 28,
                      spreadRadius: -1,
                      offset: const Offset(0, 8),
                    ),
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.08),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                // 100% solid & opaque background - zero transparency
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: themeConfig.isDark
                      ? const [
                          Color(0xFF0E2C4D),
                          Color(0xFF07192C),
                        ]
                      : const [
                          Color(0xFFFAFDFF),
                          Color(0xFFEEF7FF),
                          Color(0xFFE2F0FE),
                        ],
                ),
                border: Border.all(
                  color: themeConfig.isDark
                      ? themeConfig.accentPrimary.withValues(alpha: 0.22)
                      : Colors.white,
                  width: themeConfig.isDark ? 1.1 : 1.5,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              child: GNav(
                rippleColor: themeConfig.accentPrimary.withValues(alpha: 0.12),
                hoverColor: themeConfig.accentPrimary.withValues(alpha: 0.10),
                gap: 6,
                activeColor: Colors.white,
                iconSize: 20,
                textStyle: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12.0,
                  color: Colors.white,
                  letterSpacing: 0.2,
                ),
                tabBorderRadius: 20,
                tabActiveBorder: Border.all(
                  color: themeConfig.isDark
                      ? themeConfig.accentPrimary.withValues(alpha: 0.35)
                      : const Color(0xFF0284C7).withValues(alpha: 0.25),
                  width: 1.0,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                duration: const Duration(milliseconds: 300),
                tabBackgroundGradient: themeConfig.isDark
                    ? null
                    : const LinearGradient(
                        colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                tabBackgroundColor: themeConfig.isDark
                    ? themeConfig.accentPrimary.withValues(alpha: 0.30)
                    : const Color(0xFF0284C7),
                color: themeConfig.isDark ? Colors.white60 : const Color(0xFF334E68),
                tabs: [
                  GButton(icon: LucideIcons.home, text: 'parent.tab_home'.tr()),
                  GButton(icon: LucideIcons.calendarDays, text: 'parent.tab_calendar'.tr()),
                  GButton(icon: LucideIcons.creditCard, text: 'parent.tab_pass'.tr()),
                  GButton(icon: LucideIcons.user, text: 'parent.tab_profile'.tr()),
                ],
                selectedIndex: selectedIndex,
                onTabChange: (i) {
                  ref.read(parentTabProvider.notifier).setTab(i);
                },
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
