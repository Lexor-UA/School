import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/admin/presentation/chat_sheet.dart';
import 'package:swimming_school_app/features/admin/presentation/payment_sheet.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';

String formatAdminCompactClassTitle(BuildContext context, GroupClass groupClass) {
  final localized = groupClass.localizedTitle(context.locale.languageCode);
  var cleaned = localized.trim();
  if (cleaned.toLowerCase().contains('доросла') || cleaned.toLowerCase().contains('дорослих')) {
    return 'admin.adult_group_short'.tr();
  }
  if (cleaned.toLowerCase().contains('дитяч') || cleaned.toLowerCase().contains('дітей')) {
    return 'admin.kids_group_short'.tr();
  }
  cleaned = cleaned.replaceFirst(
    RegExp(
      r'^(Групові|Індивідуальні|Персональні|Спліт)\s*(заняття|тренування)?\s*[:\-–—]?\s*(для\s+)?',
      caseSensitive: false,
    ),
    '',
  );
  cleaned = cleaned.replaceFirst(
    RegExp(
      r'^(Групове|Індивідуальне|Персональне|Спліт)\s*(заняття|тренування)?\s*[:\-–—]?\s*(для\s+)?',
      caseSensitive: false,
    ),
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

class AdminLivePulseBar extends ConsumerWidget {
  final AdminDashboardState state;

  const AdminLivePulseBar({super.key, required this.state});

  String _formatPulseBeaconTitle(bool isSessionActive) {
    if (isSessionActive) {
      return 'admin.live_beacon_active'.tr();
    }
    final raw = 'admin.live_beacon_idle'.tr();
    return raw.split(RegExp(r'[\s·•\-\|\:\.]+(?:онлайн|online)', caseSensitive: false)).first.trim();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentTheme = ref.watch(appThemeControllerProvider);
    final isDark = currentTheme.isDark;
    final bool isSessionActive = state.ongoingClassesCount > 0;
    final int classesValue = state.ongoingClassesCount;
    final int clientsValue = state.ongoingClientsCount;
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
          color: isDark ? Colors.white.withValues(alpha: 0.30) : Colors.white.withValues(alpha: 0.96),
          width: isDark ? 1.2 : 1.5,
        ),
        boxShadow: [
          if (isDark) ...[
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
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
                                color: isSessionActive ? const Color(0xFF059669) : currentTheme.textPrimary,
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
                      color: isDark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.18) : const Color(0xFFBAE6FD),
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
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildTelemetryColumn(
                        currentTheme: currentTheme,
                        icon: LucideIcons.calendarClock,
                        gradientColors: isDark
                            ? const [Color(0xFF00E5FF), Color(0xFF0077B6)]
                            : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                        accentColor: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                        title: 'admin.classes_telemetry'.tr(),
                        value: '$classesValue',
                        status: 'admin.classes_status'.tr(),
                      ),
                    ),
                    if (isDark)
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
                    Expanded(
                      child: _buildTelemetryColumn(
                        currentTheme: currentTheme,
                        icon: LucideIcons.users,
                        gradientColors: const [Color(0xFF10B981), Color(0xFF059669)],
                        accentColor: isDark ? const Color(0xFF10B981) : const Color(0xFF059669),
                        title: 'admin.clients_telemetry'.tr(),
                        value: '$clientsValue',
                        status: 'admin.clients_status'.tr(),
                      ),
                    ),
                    if (isDark)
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
                    Expanded(
                      child: _buildTelemetryColumn(
                        currentTheme: currentTheme,
                        icon: LucideIcons.award,
                        gradientColors: isDark
                            ? const [Color(0xFFA855F7), Color(0xFF7C3AED)]
                            : const [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
                        accentColor: isDark ? const Color(0xFFA855F7) : const Color(0xFF1D4ED8),
                        title: 'admin.coaches_telemetry'.tr(),
                        value: '$coachesValue',
                        status: 'admin.coaches_status'.tr(),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7.5),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF0F8FF),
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
                                  formatAdminCompactClassTitle(context, state.ongoingClasses.first),
                                  state.ongoingClientsCount.toString(),
                                ])
                              : (state.nearestClass != null
                                  ? 'admin.nearest_class_at'.tr(args: [
                                      DateFormat('HH:mm').format(state.nearestClass!.branchStartTime),
                                      formatAdminCompactClassTitle(context, state.nearestClass!),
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

  Widget _buildTelemetryColumn({
    required AppThemeConfig currentTheme,
    required IconData icon,
    required List<Color> gradientColors,
    required Color accentColor,
    required String title,
    required String value,
    required String status,
  }) {
    final isDark = currentTheme.isDark;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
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
}

class AdminSupportCenterCard extends ConsumerWidget {
  final int unreadCount;

  const AdminSupportCenterCard({super.key, required this.unreadCount});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? const [Color(0xFF00D2FF), Color(0xFF0077B6)]
                          : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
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
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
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
                      color: isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFF0F8FF),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.20) : const Color(0xFFBAE6FD),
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
}

class AdminUnpaidAttentionItem extends ConsumerWidget {
  final int unpaidCount;

  const AdminUnpaidAttentionItem({super.key, required this.unpaidCount});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                    color: isDark ? Colors.white.withValues(alpha: 0.14) : const Color(0xFFFFF1F2),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark ? Colors.white.withValues(alpha: 0.25) : const Color(0xFFFECDD3),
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
}

