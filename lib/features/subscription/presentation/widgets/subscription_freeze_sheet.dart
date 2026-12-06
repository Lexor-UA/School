import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_freeze_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/shared/utils/app_snack_bar.dart';

typedef FreezeSubmitHandler =
    Future<void> Function({
      required Subscription sub,
      required String userId,
      required int requestedDays,
      String? reason,
      String? photoBase64,
    });

/// Client 1-click subscription freeze / medical leave request modal sheet.
class SubscriptionFreezeSheet extends ConsumerStatefulWidget {
  final Subscription sub;
  final String userId;
  final FreezeSubmitHandler? onSubmitOverride;

  const SubscriptionFreezeSheet({
    super.key,
    required this.sub,
    required this.userId,
    this.onSubmitOverride,
  });

  static Future<bool?> show(
    BuildContext context, {
    required Subscription sub,
    required String userId,
    FreezeSubmitHandler? onSubmitOverride,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SubscriptionFreezeSheet(
        sub: sub,
        userId: userId,
        onSubmitOverride: onSubmitOverride,
      ),
    );
  }

  @override
  ConsumerState<SubscriptionFreezeSheet> createState() =>
      _SubscriptionFreezeSheetState();
}

class _SubscriptionFreezeSheetState
    extends ConsumerState<SubscriptionFreezeSheet> {
  static const List<int> _quickDays = [3, 5, 7, 10, 14];

  final TextEditingController _reasonCtrl = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  int _days = 7;
  String? _photoBase64;
  bool _isSubmitting = false;
  String? _inlineError;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 900,
        maxHeight: 900,
        imageQuality: 60,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photoBase64 = base64Encode(bytes);
      });
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showWarning(
        context,
        'common.error'.tr(),
        bottomMargin: 24,
      );
    }
  }

  void _showPhotoSourcePicker(AppThemeConfig themeConfig) {
    final isDark = themeConfig.isDark;
    showModalBottomSheet<void>(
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
                  ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                  : const Color(0xFFBAE6FD),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                color: Colors.transparent,
                child: ListTile(
                  leading: Icon(
                    LucideIcons.camera,
                    color: isDark
                        ? const Color(0xFF38BDF8)
                        : const Color(0xFF0284C7),
                  ),
                  title: Text(
                    'avatar.take_photo'.tr(),
                    style: TextStyle(
                      color: themeConfig.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickPhoto(ImageSource.camera);
                  },
                ),
              ),
              Material(
                color: Colors.transparent,
                child: ListTile(
                  leading: Icon(
                    LucideIcons.image,
                    color: isDark
                        ? const Color(0xFF38BDF8)
                        : const Color(0xFF0284C7),
                  ),
                  title: Text(
                    'avatar.choose_gallery'.tr(),
                    style: TextStyle(
                      color: themeConfig.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickPhoto(ImageSource.gallery);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isSubmitting = true;
      _inlineError = null;
    });
    try {
      final handler =
          widget.onSubmitOverride ?? SubscriptionFreezeService.submitFreezeRequest;
      await handler(
        sub: widget.sub,
        userId: widget.userId,
        requestedDays: _days,
        reason: _reasonCtrl.text,
        photoBase64: _photoBase64,
      ).timeout(const Duration(seconds: 8));
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _inlineError = 'common.retry'.tr());
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    final accent = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 540,
              maxHeight: screenHeight * 0.90,
            ),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isDark
                      ? const [
                          Color(0xFF0B2238),
                          Color(0xFF07192C),
                          Color(0xFF04101D),
                        ]
                      : const [Colors.white, Color(0xFFF0F9FF)],
                ),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                      : const Color(0xFFBAE6FD),
                  width: 1.2,
                ),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            LucideIcons.snowflake,
                            color: accent,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'freeze.sheet_title'.tr(),
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: Icon(
                            LucideIcons.x,
                            color: themeConfig.textSecondary,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'freeze.sheet_subtitle'.tr(),
                      style: TextStyle(
                        color: themeConfig.textSecondary,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'freeze.days_label'.tr(),
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            'freeze.days_value'.tr(
                              namedArgs: {'days': '$_days'},
                            ),
                            style: TextStyle(
                              color: accent,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _quickDays.map((d) {
                        final selected = _days == d;
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _days = d);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              gradient: selected
                                  ? const LinearGradient(
                                      colors: [
                                        Color(0xFF0EA5E9),
                                        Color(0xFF0284C7),
                                      ],
                                    )
                                  : null,
                              color: selected
                                  ? null
                                  : (isDark
                                        ? Colors.white.withValues(alpha: 0.06)
                                        : const Color(0xFFF1F5F9)),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? Colors.white.withValues(alpha: 0.4)
                                    : (isDark
                                          ? Colors.white.withValues(alpha: 0.14)
                                          : const Color(0xFFCBD5E1)),
                              ),
                            ),
                            child: Text(
                              'freeze.days_value'.tr(namedArgs: {'days': '$d'}),
                              style: TextStyle(
                                color: selected
                                    ? Colors.white
                                    : themeConfig.textPrimary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 6),
                    Material(
                      color: Colors.transparent,
                      child: Slider(
                        value: _days.toDouble(),
                        min: 3,
                        max: 14,
                        divisions: 11,
                        activeColor: accent,
                        inactiveColor: accent.withValues(alpha: 0.22),
                        label: 'freeze.days_value'.tr(
                          namedArgs: {'days': '$_days'},
                        ),
                        onChanged: (v) => setState(() => _days = v.round()),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Material(
                      color: Colors.transparent,
                      child: TextField(
                        controller: _reasonCtrl,
                        maxLength: 200,
                        maxLines: 2,
                        style: TextStyle(
                          color: themeConfig.textPrimary,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          labelText: 'freeze.reason_label'.tr(),
                          hintText: 'freeze.reason_hint'.tr(),
                          labelStyle: TextStyle(
                            color: themeConfig.textSecondary,
                            fontSize: 13,
                          ),
                          hintStyle: TextStyle(
                            color: themeConfig.textSecondary.withValues(
                              alpha: 0.7,
                            ),
                            fontSize: 13,
                          ),
                          filled: true,
                          fillColor: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.16)
                                  : const Color(0xFFCBD5E1),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.16)
                                  : const Color(0xFFCBD5E1),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: accent, width: 1.4),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_photoBase64 == null)
                      Material(
                        color: Colors.transparent,
                        child: OutlinedButton.icon(
                          onPressed: () => _showPhotoSourcePicker(themeConfig),
                          icon: Icon(
                            LucideIcons.paperclip,
                            size: 16,
                            color: accent,
                          ),
                          label: Text(
                            'freeze.attach_photo_btn'.tr(),
                            style: TextStyle(
                              color: accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: accent.withValues(alpha: 0.45),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.memory(
                                base64Decode(_photoBase64!),
                                width: 48,
                                height: 48,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'freeze.photo_attached'.tr(),
                                style: TextStyle(
                                  color: themeConfig.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _photoBase64 = null),
                              child: Text(
                                'freeze.remove_photo'.tr(),
                                style: const TextStyle(
                                  color: Color(0xFFF43F5E),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 14),
                    if (_inlineError != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF43F5E).withValues(
                            alpha: isDark ? 0.16 : 0.10,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFFF43F5E).withValues(
                              alpha: 0.45,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              LucideIcons.circleAlert,
                              size: 16,
                              color: Color(0xFFF43F5E),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _inlineError!,
                                style: TextStyle(
                                  color: themeConfig.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ] else
                      const SizedBox(height: 4),
                    Material(
                      color: Colors.transparent,
                      child: SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton.icon(
                          onPressed: _isSubmitting ? null : _submit,
                          icon: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  LucideIcons.snowflake,
                                  color: Colors.white,
                                  size: 18,
                                ),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'freeze.submit_btn'.tr(),
                              maxLines: 1,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0284C7),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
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
      ),
    );
  }
}
