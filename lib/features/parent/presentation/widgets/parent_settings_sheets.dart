import 'dart:math' as math;
import 'dart:ui';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/chat/providers/chat_providers.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/parent_notifications_controller.dart';
import 'package:swimming_school_app/features/parent/presentation/family_management_sheet.dart';
import 'package:swimming_school_app/features/parent/presentation/widgets/client_dialogs_sheet.dart';
import 'package:swimming_school_app/features/parent/presentation/widgets/parent_family_access_section.dart';
import 'package:swimming_school_app/shared/widgets/premium_language_switcher.dart';

class ParentGroupedSettingsCard extends ConsumerWidget {
  final AppUser? user;
  final bool isDark;
  final Color textColor;
  final Color subColor;
  final bool isCompact;

  const ParentGroupedSettingsCard({
    super.key,
    required this.user,
    required this.isDark,
    required this.textColor,
    required this.subColor,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clientUnread = user != null ? ref.watch(clientUnreadBadgeProvider(user!.id)) : 0;

    return Container(
      decoration: ProfileStyleConfig.cardDecoration(isDark, radius: 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Push-сповіщення (Direct Switch Toggle)
          _buildPushNotificationRow(
            ref: ref,
            isDark: isDark,
            textColor: textColor,
            subColor: subColor,
            isCompact: isCompact,
          ),
          _buildDivider(),
          // Row 2: Family Account Tile
          _buildGroupedItem(
            icon: LucideIcons.heartHandshake,
            gradientColors: isDark
                ? const [Color(0xFF10B981), Color(0xFF059669)]
                : const [Color(0xFF14B8A6), Color(0xFF0D9488)],
            title: 'parent.family_account'.tr(),
            subtitle: ref.watch(familyStreamProvider).value?.isPaired == true
                ? 'parent.shared_access_active'.tr()
                : 'parent.connect_spouse'.tr(),
            textColor: textColor,
            subColor: subColor,
            isDark: isDark,
            isCompact: isCompact,
            onTap: () => FamilyManagementSheet.show(context),
          ),
          _buildDivider(),
          // Row 3: Messages & Support Chat
          _buildGroupedItem(
            icon: LucideIcons.messageSquare,
            gradientColors: isDark
                ? const [Color(0xFF38BDF8), Color(0xFF0284C7)]
                : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
            title: 'parent.messages_and_support'.tr(),
            subtitle: 'parent.chat_admin_coach'.tr(),
            textColor: textColor,
            subColor: subColor,
            isDark: isDark,
            isCompact: isCompact,
            trailingWidget: clientUnread > 0
                ? Container(
                    height: isDark ? null : (isCompact ? 24 : 26),
                    constraints: isDark ? null : BoxConstraints(minWidth: isCompact ? 24 : 26),
                    padding: EdgeInsets.symmetric(horizontal: isDark ? 8 : 7, vertical: isDark ? 3 : 0),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? const [Color(0xFF00E5FF), Color(0xFF0284C7)]
                            : const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(isDark ? 10 : 13),
                      border: isDark
                          ? null
                          : Border.all(
                              color: Colors.white,
                              width: 1.2,
                            ),
                      boxShadow: [
                        BoxShadow(
                          color: isDark
                              ? const Color(0xFF00E5FF).withValues(alpha: 0.45)
                              : const Color(0xFF0284C7).withValues(alpha: 0.28),
                          blurRadius: 6,
                          offset: isDark ? Offset.zero : const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Center(
                      widthFactor: 1.0,
                      child: Text(
                        '$clientUnread',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  )
                : null,
            onTap: () => showClientDialogsSheet(context),
          ),
          _buildDivider(),
          // Row 4: Branch Location (Locked upon registration)
          _buildGroupedItem(
            icon: LucideIcons.mapPin,
            gradientColors: isDark
                ? const [Color(0xFF00E5FF), Color(0xFF0284C7)]
                : const [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
            title: 'parent.branch_and_location'.tr(),
            subtitle: user?.branchId == 'vienna'
                ? 'parent.branch_vienna'.tr()
                : 'parent.branch_kyiv'.tr(),
            textColor: textColor,
            subColor: subColor,
            isDark: isDark,
            isCompact: isCompact,
            showChevron: false,
            trailingWidget: Container(
              padding: EdgeInsets.symmetric(horizontal: isCompact ? 8.5 : 10, vertical: isCompact ? 4 : 5),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? [
                          const Color(0xFF00E5FF).withValues(alpha: 0.16),
                          const Color(0xFF0284C7).withValues(alpha: 0.10),
                        ]
                      : const [
                          Color(0xFFE0F2FE),
                          Color(0xFFBAE6FD),
                        ],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF00E5FF).withValues(
                          alpha: currentProfileVariant == ProfileStyleVariant.originalClassic ? 0.45 : 0.65,
                        )
                      : const Color(0xFF7DD3FC),
                  width: 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
                        .withValues(alpha: isDark ? 0.18 : 0.10),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7))
                          .withValues(alpha: 0.20),
                    ),
                    child: Icon(
                      LucideIcons.lock,
                      size: isCompact ? 9 : 10,
                      color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                    ),
                  ),
                  const SizedBox(width: 4.5),
                  Text(
                    'parent.pinned'.tr(),
                    style: TextStyle(
                      fontSize: isCompact ? 11.0 : 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                      color: ProfileStyleConfig.statusBadgeTextColor(isDark, const Color(0xFF00E5FF)),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(
                    LucideIcons.info,
                    size: isCompact ? 11 : 12,
                    color: (isDark
                            ? (currentProfileVariant == ProfileStyleVariant.originalClassic
                                ? const Color(0xFF00E5FF)
                                : Colors.white)
                            : const Color(0xFF0284C7))
                        .withValues(alpha: 0.7),
                  ),
                ],
              ),
            ),
            onTap: () {
              HapticFeedback.lightImpact();
              _showBranchInfoSheet(context, ref, isDark, user?.branchId ?? 'kyiv');
            },
          ),
          _buildDivider(),
          // Row 4: App Language Switcher
          _buildLanguageSwitcherRow(context),
        ],
      ),
    );
  }

  Widget _buildLanguageSwitcherRow(BuildContext context) {
    final activeLang = AppLanguageOption.fromLanguageCode(
      context.locale.languageCode,
    );
    return _buildGroupedItem(
      icon: LucideIcons.globe,
      gradientColors: isDark
          ? const [Color(0xFF6366F1), Color(0xFF4F46E5)]
          : const [Color(0xFF818CF8), Color(0xFF6366F1)],
      title: 'parent.app_language_title'.tr(),
      subtitle: 'parent.app_language_subtitle'.tr(),
      textColor: textColor,
      subColor: subColor,
      isDark: isDark,
      isCompact: isCompact,
      trailingWidget: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 8 : 9.5,
          vertical: isCompact ? 3.5 : 4.5,
        ),
        decoration: BoxDecoration(
          color: (isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5))
              .withValues(alpha: isDark ? 0.18 : 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: (isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5))
                .withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LanguageFlagMedallion(
              languageCode: activeLang.locale.languageCode,
              size: isCompact ? 16 : 18,
              isHighlighted: true,
            ),
            const SizedBox(width: 6),
            Text(
              activeLang.displayCode,
              style: TextStyle(
                fontSize: isCompact ? 11.5 : 12,
                fontWeight: FontWeight.w800,
                color: isDark ? Colors.white : const Color(0xFF3730A3),
              ),
            ),
          ],
        ),
      ),
      onTap: () {
        HapticFeedback.lightImpact();
        _showLanguagePickerSheet(context);
      },
    );
  }

  void _showLanguagePickerSheet(BuildContext hostContext) {
    final currentCode = hostContext.locale.languageCode;
    showModalBottomSheet(
      context: hostContext,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 16,
              bottom: math.max(MediaQuery.of(ctx).padding.bottom, 16) + 12,
            ),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0A192F).withValues(alpha: 0.96)
                  : Colors.white.withValues(alpha: 0.97),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(
                color: Colors.white.withValues(alpha: isDark ? 0.16 : 0.6),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: (isDark ? Colors.white : Colors.black)
                        .withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'parent.app_language_title'.tr(),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 12),
                ...AppLanguageOption.supportedOptions.map((opt) {
                  final selected = opt.locale.languageCode == currentCode;
                  return ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    tileColor: selected
                        ? (isDark
                                ? const Color(0xFF00E5FF)
                                : const Color(0xFF0284C7))
                            .withValues(alpha: 0.14)
                        : null,
                    leading: LanguageFlagMedallion(
                      languageCode: opt.locale.languageCode,
                      size: 26,
                      isHighlighted: selected,
                    ),
                    title: Text(
                      opt.nativeName,
                      style: TextStyle(
                        color: textColor,
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    trailing: selected
                        ? Icon(
                            LucideIcons.check,
                            size: 18,
                            color: isDark
                                ? const Color(0xFF00E5FF)
                                : const Color(0xFF0284C7),
                          )
                        : null,
                    onTap: () async {
                      HapticFeedback.mediumImpact();
                      Navigator.of(ctx).pop();
                      try {
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setBool(
                          AuthErrorLocalizer.manualLanguagePrefKey,
                          true,
                        );
                      } catch (_) {}
                      if (hostContext.mounted &&
                          opt.locale.languageCode != currentCode) {
                        await hostContext.setLocale(opt.locale);
                      }
                    },
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDivider() {
    return Padding(
      padding: const EdgeInsets.only(left: 64, right: 16),
      child: Container(
        height: 1,
        decoration: isDark
            ? BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF00E5FF).withValues(alpha: 0.16),
                    Colors.transparent,
                  ],
                ),
              )
            : BoxDecoration(
                color: const Color(0xFFBAE6FD).withValues(alpha: 0.70),
              ),
      ),
    );
  }

  void _showBranchInfoSheet(BuildContext hostContext, WidgetRef ref, bool isDark, String branchId) {
    showModalBottomSheet(
      context: hostContext,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final currentUser = ref.watch(authControllerProvider);
          final activeBranchId = currentUser?.branchId ?? branchId;

          return ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 16,
                  bottom: math.max(MediaQuery.of(ctx).padding.bottom, 20) + 16,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      isDark ? const Color(0xFF0F1E32).withValues(alpha: 0.97) : Colors.white.withValues(alpha: 0.97),
                      isDark ? const Color(0xFF070E1A).withValues(alpha: 0.99) : const Color(0xFFF1F5F9).withValues(alpha: 0.98),
                    ],
                  ),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.6),
                    width: 1.2,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Top drag handle with close button row
                    Row(
                      children: [
                        const SizedBox(width: 34),
                        Expanded(
                          child: Center(
                            child: Container(
                              width: 44,
                              height: 4,
                              decoration: BoxDecoration(
                                color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            LucideIcons.x,
                            color: isDark ? Colors.white54 : Colors.black45,
                            size: 20,
                          ),
                          tooltip: 'admin.close'.tr(),
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            Navigator.pop(ctx);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Header Icon Badge
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: isDark
                              ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                              : const [Color(0xFFE0F2FE), Color(0xFFBAE6FD)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF00E5FF).withValues(alpha: 0.65)
                              : const Color(0xFF0284C7).withValues(alpha: 0.35),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: isDark
                                ? const Color(0xFF00E5FF).withValues(alpha: 0.28)
                                : const Color(0xFF0284C7).withValues(alpha: 0.12),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Icon(
                          LucideIcons.mapPin,
                          size: 26,
                          color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Title
                    Text(
                      'parent.branch_and_location'.tr(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'parent.pinned_branch_desc'.tr(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white60 : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Current Branch Card (Informational only)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF0E3D64).withValues(alpha: 0.5)
                            : const Color(0xFFE0F2FE).withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.8) : const Color(0xFF38BDF8),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: isDark
                                ? const Color(0xFF00E5FF).withValues(alpha: 0.2)
                                : const Color(0xFF0284C7).withValues(alpha: 0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Text(activeBranchId == 'vienna' ? '🇦🇹' : '🇺🇦', style: const TextStyle(fontSize: 28)),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  activeBranchId == 'vienna'
                                      ? 'CitySwim ${ctx.locale.languageCode == 'de' ? 'Wien' : (ctx.locale.languageCode == 'uk' ? 'Відень' : (ctx.locale.languageCode == 'ru' ? 'Вена' : 'Vienna'))}'
                                      : 'CitySwim ${ctx.locale.languageCode == 'de' ? 'Kiew' : (ctx.locale.languageCode == 'uk' ? 'Київ' : (ctx.locale.languageCode == 'ru' ? 'Киев' : 'Kyiv'))}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  activeBranchId == 'vienna'
                                      ? 'parent.branch_vienna_details'.tr()
                                      : 'parent.branch_kyiv_details'.tr(),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? Colors.white70 : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF00E5FF).withValues(alpha: 0.2)
                                  : const Color(0xFF0284C7).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF00E5FF).withValues(alpha: 0.6)
                                    : const Color(0xFF0284C7).withValues(alpha: 0.4),
                                width: 1.0,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.lock,
                                  size: 12,
                                  color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'parent.pinned'.tr(),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? const Color(0xFF00E5FF) : const Color(0xFF0284C7),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Info Card
                    Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0D2137).withValues(alpha: 0.65) : const Color(0xFFF0F9FF),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? const Color(0xFF00E5FF).withValues(alpha: 0.18) : const Color(0xFFBAE6FD),
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF00E5FF).withValues(alpha: 0.12),
                            ),
                            child: Icon(
                              LucideIcons.shieldAlert,
                              size: 16,
                              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'parent.branch_isolation_notice'.tr(),
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.4,
                                color: isDark ? Colors.white.withValues(alpha: 0.75) : const Color(0xFF334155),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Contact Admin Button
                    ElevatedButton.icon(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(ctx).pop();
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (hostContext.mounted) {
                            showClientDialogsSheet(hostContext);
                          }
                        });
                      },
                      icon: const Icon(
                        LucideIcons.messageSquare,
                        size: 16,
                        color: Colors.white,
                      ),
                      label: Text(
                        'parent.contact_admin_btn'.tr(),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildGroupedItem({
    required IconData icon,
    required List<Color> gradientColors,
    required String title,
    required String subtitle,
    required Color textColor,
    required Color subColor,
    required bool isDark,
    Widget? trailingWidget,
    bool showChevron = true,
    bool isCompact = false,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: isCompact ? 9.0 : 12.5),
          child: Row(
            children: [
              Container(
                width: isCompact ? 33 : 36,
                height: isCompact ? 33 : 36,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: gradientColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(isCompact ? 9 : 10),
                  border: isDark
                      ? null
                      : Border.all(
                          color: Colors.white.withValues(alpha: 0.55),
                          width: 1.2,
                        ),
                  boxShadow: [
                    BoxShadow(
                      color: gradientColors.first.withValues(alpha: isDark ? 0.35 : 0.28),
                      blurRadius: isCompact ? 6 : 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(icon, color: Colors.white, size: isCompact ? 16.5 : 18),
                ),
              ),
              SizedBox(width: isCompact ? 11 : 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: isCompact ? 14.5 : 15.5,
                          color: textColor,
                          letterSpacing: -0.1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 1.5),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: isCompact ? 11.8 : 12.5,
                          color: ProfileStyleConfig.subtitleColor(isDark, subColor),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (trailingWidget != null) ...[
                trailingWidget,
                if (showChevron) SizedBox(width: isCompact ? 4 : 6),
              ],
              if (showChevron)
                isDark
                    ? Icon(
                        LucideIcons.chevronRight,
                        size: isCompact ? 15 : 16,
                        color: currentProfileVariant == ProfileStyleVariant.originalClassic
                            ? const Color(0xFFB0D4EC).withValues(alpha: 0.7)
                            : Colors.white.withValues(alpha: 0.7),
                      )
                    : Container(
                        width: isCompact ? 24 : 26,
                        height: isCompact ? 24 : 26,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0F2FE),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFBAE6FD),
                            width: 1.0,
                          ),
                        ),
                        child: Center(
                          child: Icon(
                            LucideIcons.chevronRight,
                            size: isCompact ? 13.5 : 14.5,
                            color: const Color(0xFF0284C7),
                          ),
                        ),
                      ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPushNotificationRow({
    required WidgetRef ref,
    required bool isDark,
    required Color textColor,
    required Color subColor,
    bool isCompact = false,
  }) {
    final pushEnabled = ref.watch(pushNotificationsEnabledProvider);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: isCompact ? 8.5 : 12),
      child: Row(
        children: [
          Container(
            width: isCompact ? 33 : 36,
            height: isCompact ? 33 : 36,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [Color(0xFF10B981), Color(0xFF059669)]
                    : const [Color(0xFF38BDF8), Color(0xFF0284C7)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(isCompact ? 9 : 10),
              border: isDark
                  ? null
                  : Border.all(
                      color: Colors.white.withValues(alpha: 0.55),
                      width: 1.2,
                    ),
              boxShadow: [
                BoxShadow(
                  color: (isDark ? const Color(0xFF10B981) : const Color(0xFF0284C7))
                      .withValues(alpha: isDark ? 0.30 : 0.26),
                  blurRadius: isCompact ? 6 : 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                LucideIcons.bell,
                color: Colors.white,
                size: isCompact ? 16.5 : 18,
              ),
            ),
          ),
          SizedBox(width: isCompact ? 11 : 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'parent.push_notifications'.tr(),
                    style: TextStyle(
                      color: textColor,
                      fontSize: isCompact ? 14.5 : 15.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                const SizedBox(height: 1.5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'parent.training_reminders'.tr(),
                    style: TextStyle(
                      color: ProfileStyleConfig.subtitleColor(isDark, subColor),
                      fontSize: isCompact ? 11.8 : 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: isCompact ? 0.85 : 0.90,
            child: Switch(
              value: pushEnabled,
              onChanged: (v) {
                ref.read(pushNotificationsEnabledProvider.notifier).toggle(v);
              },
              activeThumbColor: Colors.white,
              activeTrackColor: isDark ? const Color(0xFF0284C7) : const Color(0xFF0EA5E9),
              inactiveThumbColor: isDark ? const Color(0xFF94A3B8) : Colors.white,
              inactiveTrackColor: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
              trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
            ),
          ),
        ],
      ),
    );
  }
}

