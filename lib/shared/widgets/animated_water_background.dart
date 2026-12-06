import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';

class AnimatedWaterBackground extends ConsumerStatefulWidget {
  const AnimatedWaterBackground({super.key});

  @override
  ConsumerState<AnimatedWaterBackground> createState() => _AnimatedWaterBackgroundState();
}

class _AnimatedWaterBackgroundState extends ConsumerState<AnimatedWaterBackground> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  Animation<double>? _secondaryAnimation;
  final _WaterReusablePaths _reusablePaths = _WaterReusablePaths();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    final newSecondary = route?.secondaryAnimation;
    if (_secondaryAnimation != newSecondary) {
      _secondaryAnimation?.removeStatusListener(_onSecondaryStatusChanged);
      _secondaryAnimation = newSecondary;
      _secondaryAnimation?.addStatusListener(_onSecondaryStatusChanged);
    }
    _updateTickerState();
  }

  void _onSecondaryStatusChanged(AnimationStatus status) {
    _updateTickerState();
  }

  void _updateTickerState() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    final secondaryStatus = _secondaryAnimation?.status;
    // Pause immediately as soon as another screen or modal bottom sheet begins covering this route.
    final isRouteActive = (route?.isCurrent ?? true) &&
        (secondaryStatus == null || secondaryStatus == AnimationStatus.dismissed);
    final shouldAnimate = tickerEnabled && isRouteActive;

    if (!shouldAnimate && _controller.isAnimating) {
      _controller.stop();
    } else if (shouldAnimate && !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _secondaryAnimation?.removeStatusListener(_onSecondaryStatusChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(appThemeControllerProvider);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return CustomPaint(
            painter: _WaterPainter(_controller.value, theme, _reusablePaths),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _WaterReusablePaths {
  final Path path1 = Path();
  final Path path2 = Path();
  final Path path3 = Path();
  final Path crestPath1 = Path();
  final Path crestPath2 = Path();
  final Path crestPath3 = Path();

  void resetAll() {
    path1.reset();
    path2.reset();
    path3.reset();
    crestPath1.reset();
    crestPath2.reset();
    crestPath3.reset();
  }
}

class _WaterPainter extends CustomPainter {
  final double animationValue;
  final AppThemeConfig theme;
  final _WaterReusablePaths paths;

  static const Rect _unitRayShaderRect = Rect.fromLTRB(-1.0, -1.0, 1.0, 1.0);
  static const Rect _unitRayDrawRect = Rect.fromLTRB(-1.0, 0.0, 1.0, 1.0);

  _WaterPainter(this.animationValue, this.theme, this.paths);

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    final bool isDark = theme.isDark;
    final bool isLight = !isDark;
    final double phase = animationValue * 2 * math.pi;

    // 1. Base deep oceanic canvas background
    final Paint backgroundPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          theme.waterBgTop,
          theme.waterBgBottom,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, backgroundPaint);

    // 2. Ambient caustic subsurface light beam (Sunbeams / Volumetric Depth)
    final Paint sunlightPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.0, -0.65),
        radius: 1.25,
        colors: [
          (isLight ? const Color(0xFFFFFFFF) : const Color(0xFF38BDF8)).withValues(alpha: isLight ? 0.42 : 0.09),
          (isLight ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)).withValues(alpha: isLight ? 0.12 : 0.04),
          Colors.transparent,
        ],
        stops: const [0.0, 0.42, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, sunlightPaint);


    paths.resetAll();
    final path1 = paths.path1;
    final path2 = paths.path2;
    final path3 = paths.path3;

    final crestPath1 = paths.crestPath1;
    final crestPath2 = paths.crestPath2;
    final crestPath3 = paths.crestPath3;

    // Wave baseline heights — balanced for depth & screen presence
    final y1 = size.height * (isLight ? 0.34 : 0.44);
    final y2 = size.height * (isLight ? 0.47 : 0.56);
    final y3 = size.height * (isLight ? 0.60 : 0.70);

    // Amplitudes for dual-harmonic hydrodynamics (Calm & delicate oceanic presence)
    final amp1 = isLight ? 22.0 : 18.0;
    final amp2 = isLight ? 28.0 : 24.0;
    final amp3 = isLight ? 34.0 : 28.0;

    path1.moveTo(0, size.height);
    path2.moveTo(0, size.height);
    path3.moveTo(0, size.height);

    path1.lineTo(0, y1);
    path2.lineTo(0, y2);
    path3.lineTo(0, y3);

    bool first = true;
    const double step = 6.0;
    for (double x = 0; x <= size.width + step; x += step) {
      final double clampedX = x.clamp(0.0, size.width);
      final double nx = clampedX / size.width;

      // Wave 1: Slow, deep oceanic swell with subtle rolling counter-wave
      final double h1 = y1 +
          math.sin((nx * 1.6 * math.pi) + phase) * (amp1 * 0.78) +
          math.cos((nx * 3.2 * math.pi) - phase) * (amp1 * 0.22);
      path1.lineTo(clampedX, h1);

      // Wave 2: Harmonic mid-depth tide
      final double h2 = y2 +
          math.cos((nx * 2.0 * math.pi) + phase) * (amp2 * 0.72) +
          math.sin((nx * 4.0 * math.pi) + (phase * 2)) * (amp2 * 0.28);
      path2.lineTo(clampedX, h2);

      // Wave 3: Expressive surface counter-current
      final double h3 = y3 +
          math.sin((nx * 2.4 * math.pi) - phase) * (amp3 * 0.74) +
          math.cos((nx * 4.8 * math.pi) + (phase * 2)) * (amp3 * 0.26);
      path3.lineTo(clampedX, h3);

      if (first) {
        crestPath1.moveTo(clampedX, h1);
        crestPath2.moveTo(clampedX, h2);
        crestPath3.moveTo(clampedX, h3);
        first = false;
      } else {
        crestPath1.lineTo(clampedX, h1);
        crestPath2.lineTo(clampedX, h2);
        crestPath3.lineTo(clampedX, h3);
      }
    }

    path1.lineTo(size.width, size.height);
    path2.lineTo(size.width, size.height);
    path3.lineTo(size.width, size.height);

    path1.close();
    path2.close();
    path3.close();

    // 4. Wave Shaders
    // Wave 1 (Deepest):
    final Rect waveRect1 = Rect.fromLTWH(0, y1 - amp1, size.width, size.height - (y1 - amp1));
    final Paint wavePaint1 = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? [
                const Color(0xFF0284C7).withValues(alpha: 0.32),
                const Color(0xFF003B73).withValues(alpha: 0.50),
                const Color(0xFF001B3A).withValues(alpha: 0.78),
              ]
            : [
                const Color(0xFF7DD3FC).withValues(alpha: 0.18),
                const Color(0xFF38BDF8).withValues(alpha: 0.14),
                const Color(0xFF0EA5E9).withValues(alpha: 0.10),
              ],
        stops: const [0.0, 0.40, 1.0],
      ).createShader(waveRect1);

    // Wave 2 (Mid-depth):
    final Rect waveRect2 = Rect.fromLTWH(0, y2 - amp2, size.width, size.height - (y2 - amp2));
    final Paint wavePaint2 = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? [
                const Color(0xFF38BDF8).withValues(alpha: 0.16),
                const Color(0xFF0369A1).withValues(alpha: 0.44),
                const Color(0xFF05182D).withValues(alpha: 0.80),
              ]
            : [
                const Color(0xFF38BDF8).withValues(alpha: 0.14),
                const Color(0xFF0EA5E9).withValues(alpha: 0.10),
                const Color(0xFF0284C7).withValues(alpha: 0.07),
              ],
        stops: const [0.0, 0.35, 1.0],
      ).createShader(waveRect2);

    // Wave 3 (Foreground swell):
    final Rect waveRect3 = Rect.fromLTWH(0, y3 - amp3, size.width, size.height - (y3 - amp3));
    final Paint wavePaint3 = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? [
                const Color(0xFF0EA5E9).withValues(alpha: 0.22),
                const Color(0xFF062542).withValues(alpha: 0.52),
                const Color(0xFF041224).withValues(alpha: 0.72),
              ]
            : [
                const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                const Color(0xFF0284C7).withValues(alpha: 0.09),
                const Color(0xFF0369A1).withValues(alpha: 0.07),
              ],
        stops: const [0.0, 0.30, 1.0],
      ).createShader(waveRect3);

    // Draw Wave 1
    canvas.drawPath(path1, wavePaint1);
    final Shader crestShader1 = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        (isLight ? Colors.white : const Color(0xFF38BDF8)).withValues(alpha: 0.04),
        (isLight ? Colors.white : const Color(0xFF38BDF8)).withValues(alpha: isLight ? 0.20 : 0.16),
        (isLight ? Colors.white : const Color(0xFF38BDF8)).withValues(alpha: 0.04),
      ],
    ).createShader(waveRect1);
    final Paint softCrest1 = Paint()
      ..shader = crestShader1
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = isLight ? 1.4 : 2.0;
    canvas.drawPath(crestPath1, softCrest1);

    // Draw Wave 2
    canvas.drawPath(path2, wavePaint2);
    final Shader crestShader2 = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        (isLight ? Colors.white : const Color(0xFF0EA5E9)).withValues(alpha: 0.04),
        (isLight ? Colors.white : const Color(0xFF38BDF8)).withValues(alpha: isLight ? 0.16 : 0.20),
        (isLight ? Colors.white : const Color(0xFF0EA5E9)).withValues(alpha: 0.04),
      ],
    ).createShader(waveRect2);
    final Paint softCrest2 = Paint()
      ..shader = crestShader2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = isLight ? 1.4 : 2.2;
    canvas.drawPath(crestPath2, softCrest2);

    // Draw Wave 3 (Foreground swell)
    canvas.drawPath(path3, wavePaint3);
    final Shader crestShader3 = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        (isLight ? Colors.white : const Color(0xFF0284C7)).withValues(alpha: 0.04),
        (isLight ? const Color(0xFFE0F2FE) : const Color(0xFF38BDF8)).withValues(alpha: isLight ? 0.14 : 0.24),
        (isLight ? Colors.white : const Color(0xFF0284C7)).withValues(alpha: 0.04),
      ],
    ).createShader(waveRect3);
    final Paint softCrest3 = Paint()
      ..shader = crestShader3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = isLight ? 1.5 : 2.4;
    canvas.drawPath(crestPath3, softCrest3);

    // 5. Diagonal Volumetric God Rays (Hardware-feathered elliptical shaders — zero offscreen blur passes)
    final double sunOriginX = size.width * 0.72;
    final double sunOriginY = -size.height * 0.08;
    final double length = size.height * 1.45;

    const rayAngles = [-0.64, -0.42, -0.20, 0.04];
    final rayWidths = [size.width * 0.28, size.width * 0.36, size.width * 0.32, size.width * 0.26];
    final Color rayCoreColor = isLight ? const Color(0xFF7DD3FC) : const Color(0xFF38BDF8);
    final Color rayMidColor = isLight ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final Paint rayPaint = Paint()
      ..blendMode = isDark ? BlendMode.plus : BlendMode.srcOver;

    canvas.save();
    canvas.clipRect(rect);

    for (int r = 0; r < rayAngles.length; r++) {
      // Exact integer harmonic phase shift (smooth continuous 360 loop)
      final double rayOffset = r * (math.pi / 2);
      final double rAlpha = (isLight ? 0.075 : 0.045) +
          math.sin(phase + rayOffset) * (isLight ? 0.020 : 0.015);
      final double angle = rayAngles[r] + math.sin(phase + rayOffset) * 0.035;
      final double halfWidth = rayWidths[r] * (0.85 + math.cos(phase * 2 + rayOffset) * 0.15);
      final double featheredHalfWidth = halfWidth + 42.0;

      final double coreAlpha = (rAlpha * (isLight ? 1.10 : 1.10)).clamp(0.0, 1.0);
      final double midAlpha = (rAlpha * (isLight ? 0.52 : 0.68)).clamp(0.0, 1.0);
      final double softEdgeAlpha = (rAlpha * (isLight ? 0.16 : 0.22)).clamp(0.0, 1.0);

      rayPaint.shader = RadialGradient(
        center: const Alignment(0.0, 0.12),
        radius: 0.44,
        colors: [
          rayCoreColor.withValues(alpha: coreAlpha),
          rayMidColor.withValues(alpha: midAlpha),
          rayMidColor.withValues(alpha: softEdgeAlpha),
          Colors.transparent,
        ],
        stops: const [0.0, 0.38, 0.72, 1.0],
      ).createShader(_unitRayShaderRect);

      canvas.save();
      canvas.translate(sunOriginX, sunOriginY);
      canvas.rotate(-angle);
      canvas.scale(featheredHalfWidth, length);
      canvas.drawRect(_unitRayDrawRect, rayPaint);
      canvas.restore();
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WaterPainter oldDelegate) {
    return oldDelegate.animationValue != animationValue || oldDelegate.theme.id != theme.id;
  }
}
