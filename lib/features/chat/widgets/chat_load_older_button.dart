import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Compact pill displayed at the top of paginated chat history to load older messages.
class ChatLoadOlderButton extends StatelessWidget {
  final bool isDark;
  final VoidCallback onPressed;

  const ChatLoadOlderButton({
    super.key,
    required this.isDark,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final accent = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Center(
        child: OutlinedButton.icon(
          key: const Key('chat_load_older_button'),
          onPressed: () {
            HapticFeedback.selectionClick();
            onPressed();
          },
          icon: Icon(LucideIcons.history, size: 15, color: accent),
          label: Text(
            'chat.load_older_messages'.tr(),
            style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF0C1E35),
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          style: OutlinedButton.styleFrom(
            backgroundColor: isDark
                ? const Color(0xFF0E2139).withValues(alpha: 0.90)
                : Colors.white.withValues(alpha: 0.92),
            side: BorderSide(
              color: accent.withValues(alpha: isDark ? 0.35 : 0.45),
              width: 1,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
        ),
      ),
    );
  }
}
