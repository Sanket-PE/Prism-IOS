import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/prism_theme.dart';

/// GPU-friendly animated 3-orb radial mesh gradient backdrop driven by
/// artwork accent colours. Automatically pauses its ticker when playback is
/// paused or when platform/user reduced-motion is enabled.
class MeshBackdrop extends StatefulWidget {
  const MeshBackdrop({
    super.key,
    required this.dominantColor,
    this.isPlaying = false,
  });

  final Color? dominantColor;
  final bool isPlaying;

  @override
  State<MeshBackdrop> createState() => _MeshBackdropState();
}

class _MeshBackdropState extends State<MeshBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    );
  }

  void _syncPlaybackTicker(bool reduceMotion) {
    if (widget.isPlaying && !reduceMotion) {
      if (!_controller.isAnimating) {
        unawaited(_controller.repeat());
      }
    } else {
      _controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPlaybackTicker(PrismMotion.isReducedMotion(context));
  }

  @override
  void didUpdateWidget(covariant MeshBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying != oldWidget.isPlaying) {
      _syncPlaybackTicker(PrismMotion.isReducedMotion(context));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final reduceMotion = PrismMotion.isReducedMotion(context);
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final targetPrimary = widget.dominantColor ?? theme.colorScheme.primary;
    final tertiary = theme.colorScheme.tertiary;
    final surface = theme.colorScheme.surface;

    return RepaintBoundary(
      child: TickerMode(
        enabled: widget.isPlaying && !reduceMotion,
        child: TweenAnimationBuilder<Color?>(
          duration:
              reduceMotion ? Duration.zero : const Duration(milliseconds: 650),
          curve: PrismMotion.curve,
          tween: ColorTween(end: targetPrimary),
          builder: (context, animatedPrimary, _) {
            final primary = animatedPrimary ?? targetPrimary;
            final hslPrimary = HSLColor.fromColor(primary);
            final secondary = hslPrimary
                .withHue((hslPrimary.hue + 48) % 360)
                .toColor();

            return AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                return CustomPaint(
                  painter: _MeshBackdropPainter(
                    progress: _controller.value,
                    primary: primary,
                    secondary: secondary,
                    tertiary: tertiary,
                    surface: surface,
                    isDark: isDark,
                    highContrast: highContrast,
                  ),
                  child: const SizedBox.expand(),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _MeshBackdropPainter extends CustomPainter {
  const _MeshBackdropPainter({
    required this.progress,
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.surface,
    required this.isDark,
    required this.highContrast,
  });

  final double progress;
  final Color primary;
  final Color secondary;
  final Color tertiary;
  final Color surface;
  final bool isDark;
  final bool highContrast;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = surface);

    if (size.isEmpty) return;

    final t = progress * 2 * math.pi;
    final alphaScale = highContrast ? 0.5 : 1.0;

    _paintOrb(
      canvas,
      size,
      centerFrac: Offset(
        0.25 + 0.14 * math.cos(t),
        0.22 + 0.12 * math.sin(t),
      ),
      radiusFrac: 1.05,
      color: primary.withValues(alpha: (isDark ? 0.34 : 0.18) * alphaScale),
    );
    _paintOrb(
      canvas,
      size,
      centerFrac: Offset(
        0.78 + 0.12 * math.sin(t * 0.8),
        0.38 + 0.15 * math.cos(t * 0.8),
      ),
      radiusFrac: 0.95,
      color: secondary.withValues(alpha: (isDark ? 0.24 : 0.14) * alphaScale),
    );
    _paintOrb(
      canvas,
      size,
      centerFrac: Offset(
        0.45 + 0.16 * math.cos(t * 0.6 + 1.4),
        0.78 + 0.10 * math.sin(t * 0.6 + 1.4),
      ),
      radiusFrac: 0.90,
      color: tertiary.withValues(alpha: (isDark ? 0.18 : 0.10) * alphaScale),
    );

    // Subtle bottom readability scrim for transport controls and lyrics.
    final scrimPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.transparent,
          surface.withValues(alpha: isDark ? 0.55 : 0.35),
        ],
        stops: const [0.35, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, scrimPaint);
  }

  void _paintOrb(
    Canvas canvas,
    Size size, {
    required Offset centerFrac,
    required double radiusFrac,
    required Color color,
  }) {
    final center = Offset(size.width * centerFrac.dx, size.height * centerFrac.dy);
    final radius = size.longestSide * radiusFrac * 0.5;
    if (radius <= 0) return;

    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [color, color.withValues(alpha: 0)],
      ).createShader(rect);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _MeshBackdropPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.primary != primary ||
        oldDelegate.secondary != secondary ||
        oldDelegate.tertiary != tertiary ||
        oldDelegate.surface != surface ||
        oldDelegate.isDark != isDark ||
        oldDelegate.highContrast != highContrast;
  }
}
