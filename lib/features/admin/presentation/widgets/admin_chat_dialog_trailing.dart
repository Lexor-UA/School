import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/features/chat/models/chat_dialog.dart';

class AdminChatDialogTrailing extends StatelessWidget {
  final ChatDialog dialog;
  final bool isDark;
  final bool isCoachClient;
  final bool isUnread;
  final bool isRecovery;
  final bool isCoach;

  const AdminChatDialogTrailing({
    super.key,
    required this.dialog,
    required this.isDark,
    required this.isCoachClient,
    required this.isUnread,
    required this.isRecovery,
    required this.isCoach,
  });

  @override
  Widget build(BuildContext context) {
    if (isCoachClient) {
      return Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dialog.childName != null && dialog.childName!.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                margin: const EdgeInsets.only(right: 5),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  dialog.childName!,
                  style: TextStyle(
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFFA855F7).withValues(alpha: 0.22)
                    : const Color(0xFFF3E8FF),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFFA855F7).withValues(alpha: 0.60)
                      : const Color(0xFFD8B4FE),
                  width: 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFA855F7).withValues(alpha: isDark ? 0.25 : 0.15),
                    blurRadius: 6,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.eye,
                    size: 11,
                    color: isDark ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE),
                  ),
                  const SizedBox(width: 4.5),
                  Text(
                    'admin_chat.monitoring_badge'.tr(),
                    style: TextStyle(
                      color: isDark ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (isUnread) {
      return Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isRecovery
                  ? const [Color(0xFFF59E0B), Color(0xFFD97706)]
                  : (isCoach
                      ? const [Color(0xFF10B981), Color(0xFF059669)]
                      : (isDark
                          ? const [Color(0xFF00D2FF), Color(0xFF0077B6)]
                          : const [Color(0xFF0284C7), Color(0xFF0369A1)])),
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: (isRecovery
                        ? const Color(0xFFF59E0B)
                        : (isCoach
                            ? const Color(0xFF10B981)
                            : (isDark ? const Color(0xFF00D2FF) : const Color(0xFF0284C7))))
                    .withValues(alpha: isDark ? 0.45 : 0.25),
                blurRadius: 6,
              ),
            ],
          ),
          child: Text(
            '${dialog.unreadAdminCount}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF0F9FF),
          shape: BoxShape.circle,
          border: Border.all(
            color: isDark ? Colors.white12 : const Color(0xFFBAE6FD),
            width: 1,
          ),
        ),
        child: Center(
          child: Icon(
            LucideIcons.chevronRight,
            color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
            size: 13,
          ),
        ),
      ),
    );
  }
}
