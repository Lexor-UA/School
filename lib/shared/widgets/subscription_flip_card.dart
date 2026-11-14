import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'dart:math' as math;
import 'dart:ui';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:swimming_school_app/shared/widgets/subscription_front_card.dart';
import 'package:swimming_school_app/shared/widgets/interactive_3d_card.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';

class SubscriptionFlipCard extends StatefulWidget {
  final dynamic currentSub;
  final double aspectRatio;

  const SubscriptionFlipCard({
    super.key,
    this.currentSub,
    this.aspectRatio = 1.58,
  });

  @override
  State<SubscriptionFlipCard> createState() => _SubscriptionFlipCardState();
}

class _SubscriptionFlipCardState extends State<SubscriptionFlipCard> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  bool _isFront = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _animation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutCubic),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleFlip() {
    HapticFeedback.lightImpact();
    if (_isFront) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
    setState(() {
      _isFront = !_isFront;
    });
  }

  void _showFullScreenQr(BuildContext context, String qrData) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.75),
      builder: (context) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF00E5FF).withValues(alpha: 0.35),
                      blurRadius: 32,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: QrImageView(
                  data: qrData,
                  version: QrVersions.auto,
                  size: 260.0,
                  backgroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: 24),
              TextButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(LucideIcons.x, color: Colors.white, size: 20),
                label: Text(
                  'parent.close'.tr(),
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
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
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        // 3D Perspective Matrix for the 180 flip
        final flipMatrix = Matrix4.identity()
          ..setEntry(3, 2, 0.0018)
          ..rotateY(_animation.value * math.pi);

        // Smooth elevation scale dip during the flip
        final scale = 1.0 - (0.12 * math.sin(_animation.value * math.pi));

        final isFrontSide = _animation.value < 0.5;

        return Transform(
          transform: flipMatrix,
          alignment: Alignment.center,
          child: Transform.scale(
            scale: scale,
            child: isFrontSide
                ? _buildFront()
                : Transform(
                    transform: Matrix4.identity()..rotateY(math.pi),
                    alignment: Alignment.center,
                    child: _buildBack(),
                  ),
          ),
        );
      },
    ).animate().slideY(begin: 0.08, end: 0, duration: 500.ms, curve: Curves.easeOutQuart).fadeIn();
  }

  Widget _buildFront() {
    return SubscriptionFrontCard(
      currentSub: widget.currentSub,
      isInteractive: true,
      aspectRatio: widget.aspectRatio,
      onTap: _toggleFlip,
    );
  }

  Widget _buildBack() {
    final sub = widget.currentSub;
    final now = DateTime.now();
    final bool isPendingApproval = sub != null && sub.pendingApproval == true;
    final DateTime? subExpiry = sub?.expiryDate as DateTime?;
    final int subRemaining = (sub?.remainingClasses as int?) ?? 0;
    final bool canShowQr = sub != null &&
        sub.isActive == true &&
        !isPendingApproval &&
        subRemaining > 0 &&
        (subExpiry == null || subExpiry.isAfter(now));
    final qrData = canShowQr ? 'SWIM_SUB:${sub.id}:${sub.userId}' : '';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: AspectRatio(
          aspectRatio: widget.aspectRatio,
          child: Interactive3DCard(
            enableHologram: false,
            onTap: _toggleFlip,
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                image: const DecorationImage(
                  image: AssetImage('assets/images/modern_matte_texture.jpg'),
                  fit: BoxFit.cover,
                  colorFilter: ColorFilter.mode(Colors.black54, BlendMode.darken),
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: (isPendingApproval ? const Color(0xFFF59E0B) : const Color(0xFF00E5FF))
                      .withValues(alpha: 0.28),
                  width: 1.2,
                ),
              ),
              child: Stack(
                children: [
                  // Ambient back glow
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            (isPendingApproval ? const Color(0xFFD97706) : const Color(0xFF0284C7))
                                .withValues(alpha: 0.25),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.5),
                          ],
                        ),
                      ),
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'CITY SWIM PASS',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                letterSpacing: 2.8,
                                fontWeight: FontWeight.bold,
                                shadows: [Shadow(color: Colors.black87, blurRadius: 4, offset: Offset(1, 1))],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: (canShowQr
                                        ? Colors.cyanAccent
                                        : (isPendingApproval ? const Color(0xFFF59E0B) : Colors.blueGrey))
                                    .withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: (canShowQr
                                          ? Colors.cyanAccent
                                          : (isPendingApproval ? const Color(0xFFFBBF24) : Colors.white38))
                                      .withValues(alpha: 0.45),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    canShowQr
                                        ? LucideIcons.shieldCheck
                                        : (isPendingApproval ? LucideIcons.clock : LucideIcons.lock),
                                    color: canShowQr
                                        ? Colors.cyanAccent
                                        : (isPendingApproval ? const Color(0xFFFBBF24) : Colors.white70),
                                    size: 12,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    canShowQr
                                        ? 'parent.card_verified'.tr()
                                        : (isPendingApproval
                                            ? 'parent.payment_under_review_short'.tr()
                                            : 'parent.qr_locked_badge'.tr()),
                                    style: TextStyle(
                                      color: canShowQr
                                          ? Colors.cyanAccent
                                          : (isPendingApproval ? const Color(0xFFFBBF24) : Colors.white70),
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (sub != null && sub.serviceName != null && sub.serviceName!.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              SubscriptionPackageCatalog.localizeServiceName(sub.serviceName!, context.locale.languageCode).replaceFirst(RegExp(r'^Абонемент\s+на\s+', caseSensitive: false), ''),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.3,
                                shadows: [Shadow(color: Colors.black87, blurRadius: 3, offset: Offset(1, 1))],
                              ),
                            ),
                          ),
                        ],

                        const Spacer(),

                        if (canShowQr)
                          Center(
                            child: GestureDetector(
                              onTap: () => _showFullScreenQr(context, qrData),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(15),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF00E5FF).withValues(alpha: 0.4),
                                      blurRadius: 12,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                ),
                                child: QrImageView(
                                  data: qrData,
                                  version: QrVersions.auto,
                                  size: 80.0,
                                  backgroundColor: Colors.white,
                                ),
                              ),
                            ),
                          )
                        else
                          Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: (isPendingApproval ? const Color(0xFFF59E0B) : Colors.white54)
                                      .withValues(alpha: 0.45),
                                  width: 1.1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: (isPendingApproval ? const Color(0xFFF59E0B) : Colors.black)
                                        .withValues(alpha: 0.22),
                                    blurRadius: 14,
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isPendingApproval ? LucideIcons.clock : LucideIcons.lock,
                                    color: isPendingApproval ? const Color(0xFFFBBF24) : Colors.white70,
                                    size: 24,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    isPendingApproval
                                        ? 'parent.qr_locked_pending_approval'.tr()
                                        : 'parent.qr_locked_inactive'.tr(),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: isPendingApproval ? const Color(0xFFFDE68A) : Colors.white70,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      height: 1.25,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                        const SizedBox(height: 5),
                        Center(
                          child: Text(
                            'parent.card_flip_hint'.tr(),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.55),
                              fontSize: 9,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),

                        const Spacer(),

                        Center(
                          child: Text(
                            'parent.card_ownership_disclaimer'.tr(),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.65),
                              fontSize: 8.5,
                              height: 1.25,
                              shadows: const [Shadow(color: Colors.black87, blurRadius: 3, offset: Offset(1, 1))],
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
