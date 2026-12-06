import 'dart:math' as math;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/shared/utils/decoded_image_cache.dart';

class AvatarPicker extends ConsumerStatefulWidget {
  final double radius;
  final String heroTag;

  final bool showCameraIcon;

  const AvatarPicker({
    super.key,
    required this.heroTag,
    this.radius = 50.0,
    this.showCameraIcon = true,
  });

  static bool isCustomAvatarUrl(String? url) {
    if (url == null || url.trim().isEmpty) return false;
    final trimmed = url.trim();
    if (trimmed.contains('ui-avatars.com') ||
        trimmed.contains('example.com') ||
        trimmed.contains('pravatar.cc') ||
        trimmed.contains('dicebear.com') ||
        trimmed.contains('picsum.photos')) {
      return false;
    }
    return trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('data:image') ||
        trimmed.startsWith('assets/');
  }

  static ImageProvider? resolveImageProvider(
    String? avatarUrl, {
    Uint8List? avatarBytes,
  }) {
    return DecodedImageCache.resolveProvider(
      avatarUrl,
      directBytes: avatarBytes,
    );
  }

  @override
  ConsumerState<AvatarPicker> createState() => _AvatarPickerState();
}

class _AvatarPickerState extends ConsumerState<AvatarPicker> {
  final ImagePicker _picker = ImagePicker();
  bool _hasImageError = false;
  String? _lastAvatarSource;

  Future<void> _pickImage([ImageSource source = ImageSource.gallery]) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 400,
        maxHeight: 400,
        imageQuality: 85,
      );
      if (image != null) {
        final Uint8List bytes = await image.readAsBytes();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('avatar.uploading'.tr()), duration: const Duration(seconds: 1)),
          );
        }
        ref.read(authControllerProvider.notifier).updateAvatar(
          bytes,
          onSuccess: () {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('avatar.uploaded_success'.tr()), backgroundColor: Colors.green),
              );
            }
          },
          onError: (error) {
            debugPrint('Avatar save error: $error');
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('common.retry'.tr()),
                  backgroundColor: const Color(0xFFE11D48),
                ),
              );
            }
          }
        );
      }
    } catch (e) {
      debugPrint('Avatar pick error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('avatar.pick_error'.tr()),
            backgroundColor: const Color(0xFFE11D48),
          ),
        );
      }
    }
  }

  void _showOptions() {
    final user = ref.read(authControllerProvider);
    final fbUser = Firebase.apps.isNotEmpty ? FirebaseAuth.instance.currentUser : null;
    final hasCustomAvatar = AvatarPicker.isCustomAvatarUrl(user?.avatarUrl) ||
        user?.avatarBytes != null ||
        AvatarPicker.isCustomAvatarUrl(fbUser?.photoURL);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final bottomInset = MediaQuery.of(ctx).padding.bottom;

        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          child: Container(
              padding: EdgeInsets.fromLTRB(20, 14, 20, math.max(bottomInset, 16) + 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isDark
                      ? [
                          const Color(0xFF0E2139).withValues(alpha: 0.98),
                          const Color(0xFF071321).withValues(alpha: 0.99),
                        ]
                      : [
                          Colors.white.withValues(alpha: 0.99),
                          const Color(0xFFF0F9FF).withValues(alpha: 0.98),
                        ],
                ),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.18) : const Color(0xFFBAE6FD),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.10 : 0.08),
                    blurRadius: 24,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. Draggable handle bar
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.35)
                            : const Color(0xFF94A3B8),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),

                  // 2. Header
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: isDark
                                ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.55),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.25 : 0.20),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(
                            LucideIcons.camera,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'avatar.title'.tr(),
                              style: TextStyle(
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'avatar.subtitle'.tr(),
                              style: TextStyle(
                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Close button
                      Container(
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.12)
                              : Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.20)
                                : const Color(0xFFBAE6FD),
                          ),
                          boxShadow: isDark
                              ? null
                              : [
                                  BoxShadow(
                                    color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                        ),
                        child: IconButton(
                          icon: Icon(
                            LucideIcons.x,
                            color: isDark ? Colors.white : const Color(0xFF334155),
                            size: 18,
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            Navigator.pop(ctx);
                          },
                          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 3. VIP Action Card 0: Зробити фото камерою
                  if (!kIsWeb) ...[
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const Key('avatar_take_photo_option'),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.pop(ctx);
                          _pickImage(ImageSource.camera);
                        },
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: isDark
                                  ? [
                                      const Color(0xFF0E3D64).withValues(alpha: 0.72),
                                      const Color(0xFF082038).withValues(alpha: 0.88),
                                    ]
                                  : [
                                      const Color(0xFFE0F2FE),
                                      const Color(0xFFF0F9FF),
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.42)
                                  : const Color(0xFFBAE6FD),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF0284C7).withValues(alpha: isDark ? 0.16 : 0.08),
                                blurRadius: 10,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: isDark
                                        ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                        : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(13),
                                  boxShadow: [
                                    BoxShadow(
                                      color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.25 : 0.20),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                                child: const Center(
                                  child: Icon(
                                    LucideIcons.camera,
                                    color: Colors.white,
                                    size: 21,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'avatar.take_photo'.tr(),
                                      style: TextStyle(
                                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.1,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'avatar.take_photo_sub'.tr(),
                                      style: TextStyle(
                                        color: isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                LucideIcons.chevronRight,
                                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF94A3B8),
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // 3. VIP Action Card 1: Обрати з галереї
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: const Key('avatar_choose_gallery_option'),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.pop(ctx);
                        _pickImage(ImageSource.gallery);
                      },
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: isDark
                                ? [
                                    const Color(0xFF0E3D64).withValues(alpha: 0.70),
                                    const Color(0xFF082038).withValues(alpha: 0.85),
                                  ]
                                : [
                                    const Color(0xFFE0F2FE),
                                    const Color(0xFFF0F9FF),
                                  ],
                          ),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.35)
                                : const Color(0xFFBAE6FD),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0284C7).withValues(alpha: isDark ? 0.16 : 0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: isDark
                                      ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                      : const [Color(0xFF0284C7), Color(0xFF0369A1)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(13),
                                boxShadow: [
                                  BoxShadow(
                                    color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.25 : 0.20),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                              child: const Center(
                                child: Icon(
                                  LucideIcons.imagePlus,
                                  color: Colors.white,
                                  size: 21,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'avatar.choose_gallery'.tr(),
                                    style: TextStyle(
                                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.1,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'avatar.choose_gallery_sub'.tr(),
                                    style: TextStyle(
                                      color: isDark ? const Color(0xFFB0D4EC) : const Color(0xFF64748B),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              LucideIcons.chevronRight,
                              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF94A3B8),
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // 4. VIP Action Card 2: Видалити фото (якщо встановлено)
                  if (hasCustomAvatar) ...[
                    const SizedBox(height: 12),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.pop(ctx);
                          ref.read(authControllerProvider.notifier).deleteAvatar();
                        },
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: isDark
                                  ? [
                                      const Color(0xFF450A0A).withValues(alpha: 0.50),
                                      const Color(0xFF1E0707).withValues(alpha: 0.70),
                                    ]
                                  : [
                                      const Color(0xFFFEF2F2),
                                      const Color(0xFFFFF1F2),
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFFEF4444).withValues(alpha: 0.40)
                                  : const Color(0xFFFECDD3),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.15 : 0.06),
                                blurRadius: 10,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFFEF4444), Color(0xFFDC2626)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(13),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFFEF4444).withValues(alpha: 0.35),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                                child: const Center(
                                  child: Icon(
                                    LucideIcons.trash2,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'avatar.remove_photo'.tr(),
                                      style: const TextStyle(
                                        color: Color(0xFFEF4444),
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.1,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'avatar.remove_photo_sub'.tr(),
                                      style: TextStyle(
                                        color: isDark ? const Color(0xFFFCA5A5).withValues(alpha: 0.8) : const Color(0xFF991B1B).withValues(alpha: 0.7),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                LucideIcons.chevronRight,
                                color: const Color(0xFFEF4444).withValues(alpha: 0.6),
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider);
    final fbUser = Firebase.apps.isNotEmpty ? FirebaseAuth.instance.currentUser : null;

    final effectiveName = (user?.name != null && user!.name.trim().isNotEmpty && user.name != 'New User')
        ? user.name.trim()
        : (fbUser?.displayName?.trim().isNotEmpty == true
            ? fbUser!.displayName!.trim()
            : 'common.user'.tr());

    final effectiveAvatarUrl = (user?.avatarUrl != null && user!.avatarUrl.isNotEmpty)
        ? user.avatarUrl
        : (fbUser?.photoURL != null && fbUser!.photoURL!.isNotEmpty
            ? fbUser.photoURL!
            : '');

    final avatarSourceKey = '${user?.avatarBytes != null}_$effectiveAvatarUrl';
    if (_lastAvatarSource != avatarSourceKey) {
      _lastAvatarSource = avatarSourceKey;
      _hasImageError = false;
    }

    final ImageProvider? imageProvider = _hasImageError
        ? null
        : DecodedImageCache.resolveProvider(
            effectiveAvatarUrl,
            directBytes: user?.avatarBytes,
            cacheWidth: 240,
          );

    final isDark = ref.watch(appThemeControllerProvider).isDark;
    final diameter = widget.radius * 2;
    final fallbackChild = effectiveName.trim().isNotEmpty &&
            effectiveName.trim() != 'User'
        ? Text(
            effectiveName.trim().characters.first.toUpperCase(),
            style: TextStyle(
              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
              fontWeight: FontWeight.bold,
              fontSize: widget.radius * 0.75,
            ),
          )
        : Icon(
            LucideIcons.user,
            size: widget.radius * 0.9,
            color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
          );

    return GestureDetector(
      onTap: widget.showCameraIcon ? _showOptions : null,
      child: Hero(
        tag: widget.heroTag,
        child: Stack(
          alignment: Alignment.bottomRight,
          children: [
            SizedBox(
              width: diameter,
              height: diameter,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircleAvatar(
                    radius: widget.radius,
                    backgroundColor: isDark
                        ? const Color(0xFF0F1E32)
                        : const Color(0xFFE0F2FE),
                    child: fallbackChild,
                  ),
                  if (imageProvider != null)
                    ClipOval(
                      child: Image(
                        image: imageProvider,
                        width: diameter,
                        height: diameter,
                        fit: BoxFit.cover,
                        frameBuilder: (ctx, child, frame, wasSyncLoaded) {
                          if (wasSyncLoaded || frame != null) {
                            return child;
                          }
                          return const SizedBox.shrink();
                        },
                        errorBuilder: (ctx, error, stackTrace) {
                          debugPrint(
                            'AvatarPicker: image load bypassed for $effectiveAvatarUrl: $error',
                          );
                          if (mounted && !_hasImageError) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted && !_hasImageError) {
                                setState(() {
                                  _hasImageError = true;
                                });
                              }
                            });
                          }
                          return const SizedBox.shrink();
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (widget.showCameraIcon)
              Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0EA5E9) : const Color(0xFF0284C7),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark ? const Color(0xFF030D1B) : Colors.white,
                    width: 2.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isDark ? 0.30 : 0.25),
                      blurRadius: 6,
                    ),
                  ],
                ),
                padding: EdgeInsets.all(widget.radius <= 30 ? 3.5 : 5.5),
                child: Icon(
                  Icons.camera_alt,
                  color: Colors.white,
                  size: widget.radius <= 30 ? 11 : 15,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
