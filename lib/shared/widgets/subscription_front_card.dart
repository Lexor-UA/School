import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/shared/widgets/interactive_3d_card.dart';

/// Premium 3D Interactive Subscription Front Card
class SubscriptionFrontCard extends ConsumerWidget {
  final Subscription? currentSub;
  final VoidCallback? onTap;
  final bool isInteractive;
  final double aspectRatio;

  const SubscriptionFrontCard({
    super.key,
    this.currentSub,
    this.onTap,
    this.isInteractive = true,
    this.aspectRatio = 1.75,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    final cardContent = _buildCardBody(context, isDark);

    if (isInteractive) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: AspectRatio(
            aspectRatio: aspectRatio,
            child: Interactive3DCard(
              onTap: onTap,
              enableHologram: false,
              borderRadius: BorderRadius.circular(24),
              shadowColor: isDark
                  ? null
                  : const Color(0xFF0369A1).withValues(alpha: 0.24),
              glowColor: isDark
                  ? null
                  : const Color(0xFF0EA5E9).withValues(alpha: 0.14),
              child: cardContent,
            ),
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: AspectRatio(aspectRatio: aspectRatio, child: cardContent),
      ),
    );
  }

  Widget _buildCardBody(BuildContext context, bool isDark) {
    final expiryFormatted = currentSub?.expiryDate != null
        ? DateFormat('dd.MM.yyyy').format(currentSub!.expiryDate!)
        : '00.00.0000';
    final ownerName = currentSub?.ownerName;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        image: const DecorationImage(
          image: AssetImage('assets/images/modern_matte_texture.jpg'),
          fit: BoxFit.cover,
          colorFilter: ColorFilter.mode(Colors.black12, BlendMode.darken),
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.28)
              : Colors.white.withValues(alpha: 0.85),
          width: isDark ? 1.2 : 1.2,
        ),
        boxShadow: isInteractive
            ? null
            : [
                BoxShadow(
                  color: isDark
                      ? const Color(0xFF003B73).withValues(alpha: 0.35)
                      : const Color(0xFF0F172A).withValues(alpha: 0.14),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color:
                      (isDark
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF0EA5E9))
                          .withValues(alpha: isDark ? 0.10 : 0.05),
                  blurRadius: 16,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Stack(
        children: [
          // Glossy Glass Reflection
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.15),
                    Colors.white.withValues(alpha: 0.0),
                    Colors.white.withValues(alpha: 0.0),
                  ],
                  stops: const [0.0, 0.4, 1.0],
                ),
              ),
            ),
          ),

          // Sweeping sheen
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child:
                  Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.0),
                              Colors.white.withValues(alpha: 0.03),
                              Colors.white.withValues(alpha: 0.09),
                              Colors.white.withValues(alpha: 0.03),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                            stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                      ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 20.0,
              vertical: 16.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top row: PREMIUM PASS badge and NFC icon
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: currentSub?.pendingApproval == true
                                  ? [
                                      const Color(0xFFD97706),
                                      const Color(0xFFF59E0B),
                                    ]
                                  : (currentSub?.isCurrentlyFrozen() == true
                                        ? const [
                                            Color(0xFF0284C7),
                                            Color(0xFF38BDF8),
                                          ]
                                        : [Colors.cyan.shade600, Colors.cyan.shade400]),
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    (currentSub?.pendingApproval == true
                                            ? Colors.amber
                                            : (currentSub?.isCurrentlyFrozen() == true
                                                  ? const Color(0xFF38BDF8)
                                                  : Colors.cyan))
                                        .withValues(alpha: 0.3),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Text(
                            currentSub == null
                                ? 'subscription.inactive_badge'.tr().toUpperCase()
                                : (currentSub?.pendingApproval == true
                                      ? 'parent.payment_under_review_short'
                                            .tr()
                                            .toUpperCase()
                                      : (currentSub?.isCurrentlyFrozen() == true
                                            ? 'freeze.card_frozen_badge'
                                                  .tr()
                                                  .toUpperCase()
                                            : 'subscription.active_pass_badge'
                                                  .tr()
                                                  .toUpperCase())),
                            maxLines: 1,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              letterSpacing: 2.0,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.1),
                      ),
                      child: const Icon(
                        LucideIcons.radio,
                        color: Colors.white70,
                        size: 20,
                      ),
                    ),
                  ],
                ),

                const Spacer(),

                // Bottom row: Valid until & Cardholder Name
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (currentSub == null)
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'subscription.no_active_pass_title'.tr(),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF0EA5E9),
                                    Color(0xFF0284C7),
                                  ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF38BDF8)
                                        .withValues(alpha: 0.35),
                                    blurRadius: 10,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Text(
                                '${'subscription.choose_pass_cta'.tr()} →',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'parent.valid_until'.tr().toUpperCase(),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 9,
                              letterSpacing: 2.0,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            expiryFormatted,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2.0,
                              shadows: [
                                Shadow(color: Colors.black45, blurRadius: 8),
                              ],
                            ),
                          ),
                        ],
                      ),
                    if (ownerName != null && ownerName.isNotEmpty)
                      Flexible(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 2, left: 12),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              ownerName.toUpperCase(),
                              maxLines: 1,
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 11,
                                letterSpacing: 1.4,
                                fontWeight: FontWeight.w800,
                                shadows: const [
                                  Shadow(color: Colors.black45, blurRadius: 8),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
