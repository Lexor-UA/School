import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/admin/presentation/add_client_sheet.dart';
import 'package:swimming_school_app/features/admin/presentation/admin_calendar_screen.dart';
import 'package:swimming_school_app/features/admin/presentation/admin_clients_screen.dart';
import 'package:swimming_school_app/features/admin/presentation/admin_coaches_screen.dart';
import 'package:swimming_school_app/features/admin/presentation/create_class_sheet.dart';
import 'package:swimming_school_app/features/admin/presentation/payment_sheet.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_pulse_overview_section.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/admin_quick_action_card.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';

class AdminQuickActionsGrid extends ConsumerWidget {
  final void Function(BuildContext context, Widget page) onPushSmoothRoute;

  const AdminQuickActionsGrid({
    super.key,
    required this.onPushSmoothRoute,
  });

  String _capitalize(String text) {
    if (text.isEmpty) return text;
    final lower = text.toLowerCase();
    return lower[0].toUpperCase() + lower.substring(1);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                  onPushSmoothRoute(context, const AdminCalendarScreen());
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
                  onPushSmoothRoute(context, const AdminClientsScreen());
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
                  onPushSmoothRoute(context, const AdminCoachesScreen());
                },
              ),
            ),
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
}

class AdminNearestClassCard extends ConsumerWidget {
  final GroupClass nearest;
  final void Function(BuildContext context, Widget page) onPushSmoothRoute;

  const AdminNearestClassCard({
    super.key,
    required this.nearest,
    required this.onPushSmoothRoute,
  });

  String _cleanCoachDisplay(String coachName) {
    var name = coachName.trim();
    if (name.toLowerCase().startsWith('тренер ')) {
      name = name.substring(7).trim();
    } else if (name.toLowerCase().startsWith('coach ')) {
      name = name.substring(6).trim();
    }
    return name.isEmpty ? coachName : name;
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          color: isDark ? Colors.white.withValues(alpha: 0.25) : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
        boxShadow: [
          if (isDark) ...[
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.20) : const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.35) : const Color(0xFFBAE6FD),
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
                        color: isDark ? Colors.white.withValues(alpha: 0.25) : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDark ? Colors.white.withValues(alpha: 0.40) : const Color(0xFFBAE6FD),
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
                          formatAdminCompactClassTitle(context, nearest),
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
                        color: isDark ? Colors.white.withValues(alpha: 0.25) : const Color(0xFFBAE6FD),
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
                        color: isDark ? Colors.white.withValues(alpha: 0.25) : const Color(0xFFBAE6FD),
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
              if (nearest.enrolledChildIds.isNotEmpty) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    _buildEnrolledFacepile(currentTheme, nearest.enrolledChildIds, isDark),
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
                      color: isDark ? const Color(0xFF00E5FF) : Colors.white.withValues(alpha: 0.80),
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
                        onPushSmoothRoute(context, const AdminCalendarScreen());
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

  Widget _buildEnrolledFacepile(AppThemeConfig currentTheme, List<String> childIds, bool isDark) {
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
                  gradient: currentTheme
                      .actionCardGradients[displayIds[i].hashCode.abs() % currentTheme.actionCardGradients.length],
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

