import 'dart:ui';

import 'package:flutter/material.dart';

import '../../theme/prism_theme.dart';

/// Spatial frosted glass container with specular hairline edge and adaptive blur.
class PrismGlassSurface extends StatelessWidget {
  const PrismGlassSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.fillOpacity,
    this.enableBlur = true,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double? fillOpacity;
  final bool enableBlur;

  @override
  Widget build(BuildContext context) {
    final spec = context.prismSpec;
    final radius = borderRadius ?? BorderRadius.circular(PrismRadius.xl);
    final sigma = (enableBlur && !PrismMotion.isReducedMotion(context))
        ? spec.blurSigma
        : 0.0;
    final fillColor = fillOpacity != null
        ? spec.glassFill.withValues(alpha: fillOpacity!)
        : spec.glassFill;

    final inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: radius,
        border: Border.all(
          color: spec.glassHighlight,
          width: 0.8,
        ),
      ),
      child: child,
    );

    if (sigma <= 0.0) {
      return ClipRRect(borderRadius: radius, child: inner);
    }

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: inner,
      ),
    );
  }
}
