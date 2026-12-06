import 'package:collection/collection.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/parent/models/family.dart';
import 'package:swimming_school_app/features/schedule/controllers/class_waitlist_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/shared/utils/app_snack_bar.dart';

class _WaitlistCandidate {
  final String id;
  final String name;
  final bool isParent;

  const _WaitlistCandidate({
    required this.id,
    required this.name,
    required this.isParent,
  });
}

/// Interactive waitlist join/leave pill for full group/split classes.
class ClassWaitlistButton extends ConsumerStatefulWidget {
  final GroupClass groupClass;
  final String targetChildId;
  final AppUser? user;
  final List<Child> children;
  final Family? family;
  final bool compact;
  final List<WaitlistEntry>? overrideEntries;

  const ClassWaitlistButton({
    super.key,
    required this.groupClass,
    required this.targetChildId,
    required this.user,
    required this.children,
    this.family,
    this.compact = true,
    this.overrideEntries,
  });

  @override
  ConsumerState<ClassWaitlistButton> createState() =>
      _ClassWaitlistButtonState();
}

class _ClassWaitlistButtonState extends ConsumerState<ClassWaitlistButton> {
  bool _isBusy = false;

  List<_WaitlistCandidate> _eligibleCandidates() {
    final c = widget.groupClass;
    final user = widget.user;
    final family = widget.family;
    final partnerId = user != null ? family?.getOtherParentId(user.id) : null;
    final partnerName = user != null ? family?.getOtherParentName(user.id) : null;

    final candidates = <_WaitlistCandidate>[];
    if (user != null &&
        !c.enrolledChildIds.contains(user.id) &&
        !c.isChildOnly) {
      candidates.add(
        _WaitlistCandidate(id: user.id, name: user.name, isParent: true),
      );
    }
    if (partnerId != null &&
        partnerName != null &&
        !c.enrolledChildIds.contains(partnerId) &&
        !c.isChildOnly) {
      candidates.add(
        _WaitlistCandidate(id: partnerId, name: partnerName, isParent: true),
      );
    }
    for (final ch in widget.children) {
      if (!c.enrolledChildIds.contains(ch.id) &&
          !c.isAdultOnly &&
          c.isAgeCompatible(ch.ageAt(c.startTime))) {
        candidates.add(
          _WaitlistCandidate(id: ch.id, name: ch.name, isParent: false),
        );
      }
    }
    return candidates;
  }

  Future<void> _handleTap(List<WaitlistEntry> activeForClass) async {
    if (_isBusy) return;
    final user = widget.user;
    if (user == null) return;

    if (activeForClass.isNotEmpty) {
      HapticFeedback.lightImpact();
      setState(() => _isBusy = true);
      try {
        for (final entry in activeForClass) {
          await ClassWaitlistService.leaveWaitlist(
            classId: widget.groupClass.id,
            participantId: entry.participantId,
          );
        }
        if (!mounted) return;
        AppSnackBar.showInfo(context, 'waitlist.left_toast'.tr());
      } catch (_) {
        if (!mounted) return;
        AppSnackBar.showError(context, 'common.retry'.tr());
      } finally {
        if (mounted) setState(() => _isBusy = false);
      }
      return;
    }

    final candidates = _eligibleCandidates();
    if (candidates.isEmpty) return;

    _WaitlistCandidate? chosen;
    if (widget.targetChildId != 'all') {
      chosen = candidates.firstWhereOrNull((c) => c.id == widget.targetChildId);
    }
    if (chosen == null && candidates.length == 1) {
      chosen = candidates.first;
    }

    if (chosen == null) {
      chosen = await _pickCandidate(candidates);
      if (chosen == null || !mounted) return;
    }

    HapticFeedback.mediumImpact();
    setState(() => _isBusy = true);
    try {
      await ClassWaitlistService.joinWaitlist(
        groupClass: widget.groupClass,
        userId: user.id,
        participantId: chosen.id,
        participantName: chosen.name,
      );
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'waitlist.joined_toast'.tr());
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showError(context, 'common.retry'.tr());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<_WaitlistCandidate?> _pickCandidate(
    List<_WaitlistCandidate> candidates,
  ) {
    final themeConfig = ref.read(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    final accent = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);

    return showModalBottomSheet<_WaitlistCandidate>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0A1D33) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                  : const Color(0xFFBAE6FD),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
                        : Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'waitlist.select_member_title'.tr(),
                style: TextStyle(
                  color: themeConfig.textPrimary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              ...candidates.map(
                (m) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => Navigator.of(ctx).pop(m),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : const Color(0xFFF0F9FF),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.30),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              m.isParent
                                  ? LucideIcons.user
                                  : LucideIcons.baby,
                              size: 16,
                              color: accent,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                m.name,
                                style: TextStyle(
                                  color: themeConfig.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Icon(
                              LucideIcons.chevronRight,
                              size: 16,
                              color: accent,
                            ),
                          ],
                        ),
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

  @override
  Widget build(BuildContext context) {
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    final entries =
        widget.overrideEntries ??
        (ref.watch(clientWaitlistEntriesProvider).value ??
            const <WaitlistEntry>[]);

    final matching = entries.where((e) {
      if (e.classId != widget.groupClass.id || e.status != 'waiting') {
        return false;
      }
      if (widget.targetChildId == 'all') return true;
      return e.participantId == widget.targetChildId;
    }).toList();

    final isWaiting = matching.isNotEmpty;
    final accent = isWaiting
        ? (isDark ? const Color(0xFF34D399) : const Color(0xFF059669))
        : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7));

    return GestureDetector(
      onTap: () => _handleTap(matching),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: widget.compact ? 10 : 12,
          vertical: widget.compact ? 6 : 8,
        ),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: isDark ? 0.16 : 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: accent.withValues(alpha: 0.50), width: 0.9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isBusy)
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: accent,
                ),
              )
            else
              Icon(
                isWaiting ? LucideIcons.bellRing : LucideIcons.bellPlus,
                size: 13,
                color: accent,
              ),
            const SizedBox(width: 5),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  isWaiting
                      ? 'waitlist.in_waitlist_btn'.tr()
                      : 'waitlist.notify_spot_btn'.tr(),
                  maxLines: 1,
                  style: TextStyle(
                    color: accent,
                    fontSize: widget.compact ? 11 : 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
