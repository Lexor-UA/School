import 'package:flutter/material.dart';

enum SkeletonCardVariant { directory, schedule, payout, chat }

/// Compact horizontal pill placeholder used inside horizontal filter/chip rows.
class PremiumChipSkeleton extends StatefulWidget {
  final bool isDark;
  final double width;
  final double height;

  const PremiumChipSkeleton({
    super.key,
    required this.isDark,
    this.width = 96,
    this.height = 36,
  });

  @override
  State<PremiumChipSkeleton> createState() => _PremiumChipSkeletonState();
}

class _PremiumChipSkeletonState extends State<PremiumChipSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (enabled && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!enabled && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return _ShimmerSurfaceBox(
            isDark: widget.isDark,
            width: widget.width,
            height: widget.height,
            borderRadius: BorderRadius.circular(widget.height / 2),
            progress: _controller.value,
          );
        },
      ),
    );
  }
}

/// Zero-blur, TickerMode-aware shimmer skeleton list for initial async states.
class PremiumListSkeleton extends StatefulWidget {
  final bool isDark;
  final int itemCount;
  final SkeletonCardVariant variant;
  final EdgeInsetsGeometry padding;
  final bool scrollable;

  const PremiumListSkeleton({
    super.key,
    required this.isDark,
    this.itemCount = 4,
    this.variant = SkeletonCardVariant.directory,
    this.padding = const EdgeInsets.fromLTRB(20, 8, 20, 24),
    this.scrollable = true,
  });

  @override
  State<PremiumListSkeleton> createState() => _PremiumListSkeletonState();
}

class _PremiumListSkeletonState extends State<PremiumListSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (enabled && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!enabled && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final progress = _controller.value;
          if (widget.scrollable) {
            return ListView.separated(
              physics: const NeverScrollableScrollPhysics(),
              shrinkWrap: true,
              padding: widget.padding,
              itemCount: widget.itemCount,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _buildItem(index, progress),
            );
          }

          return Padding(
            padding: widget.padding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < widget.itemCount; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  _buildItem(i, progress),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildItem(int index, double progress) {
    switch (widget.variant) {
      case SkeletonCardVariant.directory:
        return _buildCardShell(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _ShimmerSurfaceBox(
                    isDark: widget.isDark,
                    width: 46,
                    height: 46,
                    borderRadius: BorderRadius.circular(23),
                    progress: progress,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ShimmerSurfaceBox(
                          isDark: widget.isDark,
                          width: 150,
                          height: 14,
                          progress: progress,
                        ),
                        const SizedBox(height: 8),
                        _ShimmerSurfaceBox(
                          isDark: widget.isDark,
                          width: 105,
                          height: 11,
                          progress: progress,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _ShimmerSurfaceBox(
                    isDark: widget.isDark,
                    width: 64,
                    height: 24,
                    borderRadius: BorderRadius.circular(12),
                    progress: progress,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(
                height: 1,
                color: widget.isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFBAE6FD).withValues(alpha: 0.60),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _ShimmerSurfaceBox(
                    isDark: widget.isDark,
                    width: 94,
                    height: 24,
                    borderRadius: BorderRadius.circular(12),
                    progress: progress,
                  ),
                  const SizedBox(width: 8),
                  _ShimmerSurfaceBox(
                    isDark: widget.isDark,
                    width: 78,
                    height: 24,
                    borderRadius: BorderRadius.circular(12),
                    progress: progress,
                  ),
                ],
              ),
            ],
          ),
        );

      case SkeletonCardVariant.schedule:
        return _buildCardShell(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _ShimmerSurfaceBox(
                    isDark: widget.isDark,
                    width: 84,
                    height: 24,
                    borderRadius: BorderRadius.circular(12),
                    progress: progress,
                  ),
                  _ShimmerSurfaceBox(
                    isDark: widget.isDark,
                    width: 68,
                    height: 22,
                    borderRadius: BorderRadius.circular(11),
                    progress: progress,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _ShimmerSurfaceBox(
                isDark: widget.isDark,
                width: 180,
                height: 16,
                progress: progress,
              ),
              const SizedBox(height: 8),
              _ShimmerSurfaceBox(
                isDark: widget.isDark,
                width: 130,
                height: 12,
                progress: progress,
              ),
              const SizedBox(height: 14),
              _ShimmerSurfaceBox(
                isDark: widget.isDark,
                width: double.infinity,
                height: 40,
                borderRadius: BorderRadius.circular(14),
                progress: progress,
              ),
            ],
          ),
        );

      case SkeletonCardVariant.payout:
        if (index == 0) {
          return _buildCardShell(
            height: 88,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _ShimmerSurfaceBox(
                  isDark: widget.isDark,
                  width: 140,
                  height: 12,
                  progress: progress,
                ),
                const SizedBox(height: 10),
                _ShimmerSurfaceBox(
                  isDark: widget.isDark,
                  width: 190,
                  height: 22,
                  progress: progress,
                ),
              ],
            ),
          );
        }
        return _buildCardShell(
          child: Row(
            children: [
              _ShimmerSurfaceBox(
                isDark: widget.isDark,
                width: 44,
                height: 44,
                borderRadius: BorderRadius.circular(22),
                progress: progress,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ShimmerSurfaceBox(
                      isDark: widget.isDark,
                      width: 125,
                      height: 14,
                      progress: progress,
                    ),
                    const SizedBox(height: 7),
                    _ShimmerSurfaceBox(
                      isDark: widget.isDark,
                      width: 90,
                      height: 11,
                      progress: progress,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _ShimmerSurfaceBox(
                isDark: widget.isDark,
                width: 76,
                height: 28,
                borderRadius: BorderRadius.circular(14),
                progress: progress,
              ),
            ],
          ),
        );

      case SkeletonCardVariant.chat:
        final isRight = index.isOdd;
        return Align(
          alignment: isRight ? Alignment.centerRight : Alignment.centerLeft,
          child: _ShimmerSurfaceBox(
            isDark: widget.isDark,
            width: isRight ? 175 : 210,
            height: isRight ? 46 : 58,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(20),
              topRight: const Radius.circular(20),
              bottomLeft: Radius.circular(isRight ? 20 : 4),
              bottomRight: Radius.circular(isRight ? 4 : 20),
            ),
            progress: progress,
          ),
        );
    }
  }

  Widget _buildCardShell({required Widget child, double? height}) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: widget.isDark
            ? const Color(0xFF0E1B2E).withValues(alpha: 0.88)
            : const Color(0xFFF6FAFF).withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: widget.isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.16)
              : const Color(0xFFBAE6FD),
          width: 1,
        ),
      ),
      child: child,
    );
  }
}

class _ShimmerSurfaceBox extends StatelessWidget {
  final bool isDark;
  final double? width;
  final double height;
  final BorderRadius borderRadius;
  final double progress;

  const _ShimmerSurfaceBox({
    required this.isDark,
    this.width,
    required this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(10)),
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final base = isDark ? const Color(0xFF0E2139) : const Color(0xFFE4F2FE);
    final highlight =
        isDark ? const Color(0xFF1A3658) : const Color(0xFFFFFFFF);
    final slide = (progress * 3.0) - 1.5;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: Alignment(slide - 1.0, -0.2),
          end: Alignment(slide + 1.0, 0.2),
          colors: [base, highlight, base],
        ),
      ),
    );
  }
}
