import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/parent/controllers/children_controller.dart';
import 'package:swimming_school_app/features/parent/models/family.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/parent/presentation/edit_child_sheet.dart';
import 'package:swimming_school_app/features/parent/presentation/family_qr_scanner_dialog.dart';

class FamilyManagementSheet extends ConsumerStatefulWidget {
  const FamilyManagementSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (context) => const FamilyManagementSheet(),
    );
  }

  @override
  ConsumerState<FamilyManagementSheet> createState() => _FamilyManagementSheetState();
}

class _FamilyManagementSheetState extends ConsumerState<FamilyManagementSheet> {
  final TextEditingController _codeController = TextEditingController();
  bool _isLoading = false;
  bool _showQrCode = false;
  String? _errorMessage;
  Family? _resolvedFamily;
  bool _isInitializingCode = true;
  String? _codeLoadError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureFamilyInitialized();
    });
  }

  Future<void> _ensureFamilyInitialized({bool forceRefresh = false}) async {
    if (!mounted) return;
    if (!forceRefresh) {
      final streamFamily = ref.read(familyStreamProvider).value;
      if (streamFamily != null && streamFamily.inviteCode.trim().isNotEmpty) {
        setState(() {
          _resolvedFamily = streamFamily;
          _isInitializingCode = false;
          _codeLoadError = null;
        });
        return;
      }
    }
    setState(() {
      _isInitializingCode = true;
      _codeLoadError = null;
    });
    try {
      final family = await ref.read(familyControllerProvider).getOrCreateFamily();
      if (!mounted) return;
      setState(() {
        _resolvedFamily = family;
        _isInitializingCode = false;
        _codeLoadError = null;
      });
    } catch (e) {
      debugPrint('Failed to initialize family code: $e');
      if (!mounted) return;
      setState(() {
        _isInitializingCode = false;
        _codeLoadError = 'family.load_code_error'.tr();
      });
    }
  }

  String _effectiveParentIdFor(Family? family, String fallbackId) {
    final user = ref.read(authControllerProvider);
    if (user == null) return fallbackId;
    final candidates =
        ref.read(familyControllerProvider).resolveCandidateParentIds(user);
    if (family != null) {
      for (final c in candidates) {
        if (family.parentIds.contains(c)) return c;
      }
    }
    return candidates.isNotEmpty ? candidates.first : fallbackId;
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(LucideIcons.check, color: Color(0xFF34D399), size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text('family.code_copied'.tr(args: [text]))),
          ],
        ),
        backgroundColor: const Color(0xFF0F1E32),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }


  Future<void> _submitJoinCode() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() => _errorMessage = 'family.enter_family_code_err'.tr());
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final error = await ref.read(familyControllerProvider).joinFamily(code);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (error != null) {
      setState(() => _errorMessage = error);
    } else {
      HapticFeedback.heavyImpact();
      _codeController.clear();
      final latestCached = ref.read(familyControllerProvider).cachedFamily;
      if (latestCached != null) {
        setState(() {
          _resolvedFamily = latestCached;
          _codeLoadError = null;
          _isInitializingCode = false;
        });
      }
      ref.invalidate(familyStreamProvider);
      ref.invalidate(childrenControllerProvider);
      if (latestCached == null || !latestCached.isPaired) {
        await _ensureFamilyInitialized(forceRefresh: true);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(LucideIcons.heartHandshake, color: Color(0xFF34D399), size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text('family.accounts_linked_success'.tr())),
            ],
          ),
          backgroundColor: const Color(0xFF064E3B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openQrScanner() async {
    final scannedCode = await FamilyQrScannerDialog.show(context);
    if (scannedCode != null && scannedCode.isNotEmpty) {
      _codeController.text = scannedCode;
      _submitJoinCode();
    }
  }

  Future<void> _confirmUnlink(Family family) async {
    final isDark = ref.read(appThemeControllerProvider).isDark;
    final user = ref.read(authControllerProvider);
    final myEffectiveId = _effectiveParentIdFor(family, user?.id ?? '');
    final partnerName = family.getOtherParentName(myEffectiveId) ?? 'parent.partner'.tr();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF0F1E32) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(LucideIcons.alertTriangle, color: Color(0xFFE11D48), size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text('family.unlink_account_title'.tr(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18))),
          ],
        ),
        content: Text(
          'family.unlink_account_confirm'.tr(args: [partnerName]),
          style: TextStyle(color: isDark ? Colors.white70 : Colors.black87),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('common.cancel'.tr()),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE11D48),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('family.unlink_btn'.tr(), style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isLoading = true);
      await ref.read(familyControllerProvider).leaveOrUnlinkFamily();
      if (mounted) {
        setState(() {
          _isLoading = false;
          _resolvedFamily = null;
          _showQrCode = false;
        });
        ref.invalidate(familyStreamProvider);
        ref.invalidate(childrenControllerProvider);
        _ensureFamilyInitialized(forceRefresh: true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('family.unlinked_msg'.tr()),
            backgroundColor: const Color(0xFF1E293B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    final user = ref.watch(authControllerProvider);
    final familyAsync = ref.watch(familyStreamProvider);
    final childrenAsync = ref.watch(childrenControllerProvider);
    final children = childrenAsync.value ?? [];

    final streamFamily = familyAsync.value;
    final cachedFamily = ref.read(familyControllerProvider).cachedFamily;
    final Family? family = (_resolvedFamily != null &&
            _resolvedFamily!.isPaired &&
            !(streamFamily?.isPaired ?? false))
        ? _resolvedFamily
        : ((streamFamily != null && streamFamily.inviteCode.trim().isNotEmpty)
            ? streamFamily
            : (_resolvedFamily ?? cachedFamily ?? streamFamily));
    final isPaired = family?.isPaired ?? false;
    final resolvedInviteCode =
        (family != null && family.inviteCode.trim().isNotEmpty)
            ? family.inviteCode.trim()
            : null;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      padding: EdgeInsets.only(
        top: 16,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            math.max(MediaQuery.of(context).padding.bottom, 24),
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F1E32) : Colors.white,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            isDark ? const Color(0xFF0F1E32) : Colors.white,
            isDark ? const Color(0xFF070E1A) : const Color(0xFFF1F5F9),
          ],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(
          color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.35) : const Color(0xFFCBD5E1),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.70 : 0.25),
            blurRadius: 36,
            offset: const Offset(0, -8),
          ),
          if (isDark)
            BoxShadow(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.12),
              blurRadius: 24,
              offset: const Offset(0, -2),
            ),
        ],
      ),
      child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top drag indicator
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isDark
                                  ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                  : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                            ),
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: isDark
                                    ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                                    : const Color(0xFF0284C7).withValues(alpha: 0.22),
                                blurRadius: 10,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(LucideIcons.users, color: Colors.white, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'parent.family_account'.tr(),
                                style: TextStyle(
                                  color: isDark ? Colors.white : Colors.black,
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                isPaired ? 'parent.family_joint_management'.tr() : 'parent.family_connect_partner'.tr(),
                                style: TextStyle(
                                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      LucideIcons.x,
                      color: isDark ? Colors.white54 : Colors.black45,
                      size: 20,
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),

              Flexible(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Status Banner
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isPaired
                                ? [
                                    const Color(0xFF10B981).withValues(alpha: isDark ? 0.22 : 0.12),
                                    const Color(0xFF059669).withValues(alpha: isDark ? 0.10 : 0.05),
                                  ]
                                : [
                                    const Color(0xFF0284C7).withValues(alpha: isDark ? 0.22 : 0.12),
                                    const Color(0xFF0369A1).withValues(alpha: isDark ? 0.10 : 0.05),
                                  ],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isPaired
                                ? const Color(0xFF10B981).withValues(alpha: 0.4)
                                : const Color(0xFF0284C7).withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isPaired ? LucideIcons.checkCircle2 : LucideIcons.info,
                              color: isPaired
                                  ? (isDark ? const Color(0xFF10B981) : const Color(0xFF059669))
                                  : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isPaired ? 'parent.family_linked_intro'.tr() : 'parent.family_connect_intro'.tr(),
                                style: TextStyle(
                                  color: isDark ? Colors.white : Colors.black87,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      if (isPaired && family != null) ...[
                        // Paired Family Card
                        _buildPairedCard(
                          context,
                          family,
                          _effectiveParentIdFor(family, user?.id ?? ''),
                          isDark,
                        ),
                        const SizedBox(height: 18),

                        // Shared Children List
                        _buildChildrenSection(children, isDark),
                        const SizedBox(height: 24),

                        // Unlink Button
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.redAccent,
                              side: const BorderSide(color: Colors.redAccent, width: 1.2),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            onPressed: _isLoading ? null : () => _confirmUnlink(family),
                            icon: const Icon(LucideIcons.userMinus, size: 18),
                            label: Text(
                              'family.unlink_second_account_btn'.tr(),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                            ),
                          ),
                        ),
                      ] else ...[
                        // Unpaired View: 1) My Invite Code
                        _buildInviteCodeCard(
                          inviteCode: resolvedInviteCode,
                          isInitializing: _isInitializingCode,
                          loadError: _codeLoadError,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 18),

                        // Divider with OR
                        Row(
                          children: [
                            Expanded(
                              child: Divider(
                                color: isDark ? Colors.white12 : Colors.black12,
                                thickness: 1,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Text(
                                'parent.or_divider'.tr(),
                                style: TextStyle(
                                  color: isDark ? Colors.white38 : Colors.black38,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Divider(
                                color: isDark ? Colors.white12 : Colors.black12,
                                thickness: 1,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // 2) Join Existing Family
                        _buildJoinCodeCard(isDark),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }

  Widget _buildPairedCard(BuildContext context, Family family, String currentUserId, bool isDark) {
    final user = ref.watch(authControllerProvider);
    final currentUserName = (user?.name != null && user!.name.trim().isNotEmpty)
        ? user.name.trim()
        : (family.parentNames[currentUserId]?.trim().isNotEmpty == true
            ? family.parentNames[currentUserId]!.trim()
            : 'family.you_badge'.tr());
    final currentUserPhone = (user?.phone != null && user!.phone!.trim().isNotEmpty)
        ? user.phone!.trim()
        : (family.parentPhones[currentUserId]?.trim() ?? '');
    final partnerName = family.getOtherParentName(currentUserId) ?? 'family.second_parent'.tr();
    final partnerPhone = family.getOtherParentPhone(currentUserId) ?? '';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: isDark ? 0.05 : 0.60),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.35 : 0.25),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.heartHandshake, color: Color(0xFF10B981), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'family.family_parents_title'.tr(),
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Current User Tile
          _buildParentTile(
            name: currentUserName,
            phone: currentUserPhone,
            roleBadge: 'family.you_badge'.tr(),
            badgeColor: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
            isDark: isDark,
          ),
          const SizedBox(height: 10),

          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.link2, size: 12, color: isDark ? const Color(0xFF10B981) : const Color(0xFF059669)),
                  const SizedBox(width: 4),
                  Text(
                    'family.shared_access_badge'.tr(),
                    style: TextStyle(color: isDark ? const Color(0xFF10B981) : const Color(0xFF059669), fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Partner Tile
          _buildParentTile(
            name: partnerName,
            phone: partnerPhone,
            roleBadge: 'parent.partner'.tr(),
            badgeColor: isDark ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED),
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildParentTile({
    required String name,
    required String phone,
    required String roleBadge,
    required Color badgeColor,
    required bool isDark,
  }) {
    final cleanName = name.trim().isNotEmpty ? name.trim() : 'auth.user_fallback'.tr();
    final initialLetter = cleanName.characters.isNotEmpty
        ? cleanName.characters.first.toUpperCase()
        : 'U';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: badgeColor.withValues(alpha: 0.25),
            child: Text(
              initialLetter,
              style: TextStyle(color: badgeColor, fontWeight: FontWeight.bold, fontSize: 14),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cleanName,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (phone.isNotEmpty)
                  Text(
                    phone,
                    style: TextStyle(
                      color: isDark ? Colors.white54 : Colors.black54,
                      fontSize: 11.5,
                    ),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: badgeColor.withValues(alpha: 0.4), width: 0.8),
            ),
            child: Text(
              roleBadge,
              style: TextStyle(color: badgeColor, fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChildrenSection(List<Child> children, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(LucideIcons.baby, color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'family.shared_children_count'.tr(args: [children.length.toString()]),
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (children.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: isDark ? 0.04 : 0.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Text(
                'family.no_children_added_yet'.tr(),
                style: TextStyle(color: isDark ? Colors.white54 : Colors.black54, fontSize: 12.5),
              ),
            ),
          )
        else
          Column(
            children: children.map((child) {
              final rawChildColor = Color(int.tryParse(child.colorHex) ?? 0xFF38BDF8);
              final childColor = isDark
                  ? rawChildColor
                  : AppThemeConfig.lightAzure.adaptColorForTheme(rawChildColor);
              final age = child.currentAge;
              final ageFormatted = age != null ? ' (${formatAgeUk(age, context.locale.languageCode)})' : '';
              final displayName = '${child.name}$ageFormatted';

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: isDark ? 0.04 : 0.6),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: childColor.withValues(alpha: isDark ? 0.35 : 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: childColor,
                      child: Text(
                        child.name.trim().characters.isNotEmpty
                            ? child.name.trim().characters.first.toUpperCase()
                            : '?',
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        displayName,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    const Icon(LucideIcons.check, color: Color(0xFF10B981), size: 16),
                  ],
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  Widget _buildInviteCodeCard({
    required String? inviteCode,
    required bool isInitializing,
    required String? loadError,
    required bool isDark,
  }) {
    final hasValidCode = inviteCode != null && inviteCode.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: isDark ? 0.05 : 0.65),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.35) : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'parent.family_your_code'.tr(),
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (hasValidCode) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => setState(() => _showQrCode = !_showQrCode),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _showQrCode ? LucideIcons.eyeOff : LucideIcons.qrCode,
                        size: 14,
                        color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _showQrCode ? 'parent.family_hide_qr'.tr() : 'parent.family_show_qr'.tr(),
                        style: TextStyle(
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'parent.family_send_code_desc'.tr(),
            style: TextStyle(
              color: isDark ? Colors.white60 : Colors.black54,
              fontSize: 12,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 14),

          // Code Display Box
          if (!hasValidCode && loadError != null && !isInitializing)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: isDark ? 0.12 : 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.redAccent.withValues(alpha: 0.45),
                  width: 1.2,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.alertCircle, color: Colors.redAccent, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          loadError,
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                        side: BorderSide(
                          color: isDark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.55)
                              : const Color(0xFF0284C7).withValues(alpha: 0.55),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _ensureFamilyInitialized(forceRefresh: true),
                      icon: const Icon(LucideIcons.refreshCw, size: 14),
                      label: Text(
                        'family.retry_btn'.tr(),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? [
                          const Color(0xFF38BDF8).withValues(alpha: 0.16),
                          const Color(0xFF0284C7).withValues(alpha: 0.10),
                        ]
                      : [
                          const Color(0xFFE0F2FE),
                          const Color(0xFFBAE6FD),
                        ],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.5) : const Color(0xFF38BDF8),
                  width: 1.2,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: hasValidCode
                        ? FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              inviteCode,
                              style: TextStyle(
                                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 2,
                                fontFamily: 'monospace',
                              ),
                            ),
                          )
                        : Row(
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'common.loading'.tr(),
                                  style: TextStyle(
                                    color: isDark ? Colors.white70 : const Color(0xFF0369A1),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(width: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Opacity(
                      opacity: hasValidCode ? 1.0 : 0.45,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: isDark
                                ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                                : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                          ),
                          border: Border.all(
                            color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.65) : Colors.white.withValues(alpha: 0.4),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: 0.20),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            disabledBackgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: Colors.white,
                            disabledForegroundColor: Colors.white70,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            elevation: 0,
                          ),
                          onPressed: hasValidCode ? () => _copyToClipboard(inviteCode) : null,
                          icon: Icon(LucideIcons.copy, size: 15, color: isDark ? const Color(0xFF38BDF8) : Colors.white),
                          label: Text(
                            'parent.copy'.tr(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Optional QR Code Box
          if (hasValidCode && _showQrCode) ...[
            const SizedBox(height: 16),
            Center(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: QrImageView(
                  data: inviteCode,
                  version: QrVersions.auto,
                  size: 150,
                  backgroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildJoinCodeCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: isDark ? 0.05 : 0.65),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.25) : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'parent.family_join_title'.tr(),
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  HapticFeedback.lightImpact();
                  _openQrScanner();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.scanLine,
                        size: 14,
                        color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'parent.family_scan_qr'.tr(),
                        style: TextStyle(
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'parent.family_enter_code_desc'.tr(),
            style: TextStyle(
              color: isDark ? Colors.white60 : Colors.black54,
              fontSize: 12,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 14),

          // Code Input Field
          TextField(
            controller: _codeController,
            textCapitalization: TextCapitalization.characters,
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
            ),
            decoration: InputDecoration(
              hintText: 'parent.family_code_hint'.tr(),
              hintStyle: TextStyle(
                color: isDark ? Colors.white38 : Colors.black38,
                fontSize: 13,
                letterSpacing: 0,
              ),
              prefixIcon: Icon(
                LucideIcons.keyRound,
                size: 18,
                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  LucideIcons.scanLine,
                  size: 20,
                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                ),
                tooltip: 'parent.family_scan_qr'.tr(),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _openQrScanner();
                },
              ),
              filled: true,
              fillColor: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: isDark ? Colors.white12 : const Color(0xFFCBD5E1)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: isDark ? Colors.white12 : const Color(0xFFCBD5E1)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7), width: 1.5),
              ),
            ),
          ),

          if (_errorMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              _errorMessage!,
              style: const TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 14),

          // Submit Button (Sapphire CTA)
          Container(
            width: double.infinity,
            height: 52,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [Color(0xFF0E3D64), Color(0xFF082038)]
                    : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? const Color(0xFF38BDF8).withValues(alpha: 0.65) : Colors.white.withValues(alpha: 0.40),
                width: 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                      : const Color(0xFF0284C7).withValues(alpha: 0.20),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ElevatedButton(
              onPressed: _isLoading
                  ? null
                  : () {
                      HapticFeedback.lightImpact();
                      _submitJoinCode();
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: Colors.white,
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: _isLoading
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        color: isDark ? const Color(0xFF38BDF8) : Colors.white,
                        strokeWidth: 2.2,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(LucideIcons.userCheck, size: 19, color: isDark ? const Color(0xFF38BDF8) : Colors.white),
                        const SizedBox(width: 8),
                        Text(
                          'parent.family_link_accounts'.tr(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

}
