import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../theme/prism_theme.dart';

/// Smooth 10-band EQ curve painter symmetric around `0 dB` across `[-12, +12] dB`.
class EqCurvePainter extends CustomPainter {
  const EqCurvePainter({
    required this.gains,
    required this.bassBoost,
    required this.treble,
    required this.color,
    this.showNodes = false,
    this.activeBandIndex,
    this.padY = 6.0,
    this.padX = 0.0,
  });

  final List<double>? gains;
  final double bassBoost;
  final double treble;
  final Color color;
  final bool showNodes;
  final int? activeBandIndex;
  final double padY;
  final double padX;

  static const int bandCount = 10;

  /// Maps a gain in `[-12.0, +12.0]` dB to a vertical canvas coordinate where
  /// `0.0 dB` is always at `height / 2`.
  static double gainToY(double db, double height, {double padY = 6.0}) {
    final safeDb = db.isFinite ? db.clamp(-12.0, 12.0) : 0.0;
    final normalized = (safeDb + 12.0) / 24.0;
    final usable = (height - padY * 2).clamp(0.0, double.infinity);
    return (height - padY) - normalized * usable;
  }

  /// Inverse of [gainToY], mapping a vertical coordinate back to `[-12, +12]` dB.
  static double yToGain(double y, double height, {double padY = 6.0}) {
    final usable = (height - padY * 2).clamp(1.0, double.infinity);
    final normalized = ((height - padY) - y) / usable;
    return (normalized * 24.0 - 12.0).clamp(-12.0, 12.0);
  }

  List<double> get _values {
    if (gains != null && gains!.length == bandCount) {
      return [
        for (final g in gains!) g.isFinite ? g.clamp(-12.0, 12.0) : 0.0,
      ];
    }
    final b = (bassBoost.isFinite ? bassBoost.clamp(0.0, 1.0) : 0.0) * 12.0;
    final t = (treble.isFinite ? treble.clamp(0.0, 1.0) : 0.0) * 12.0;
    return [
      b,
      b * 0.85,
      b * 0.55,
      (b + t) / 2 * 0.4,
      0.0,
      0.0,
      t * 0.5,
      t * 0.8,
      t,
      t * 0.9,
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final values = _values;
    final n = values.length;
    final centerY = size.height / 2;
    final usableWidth = (size.width - padX * 2).clamp(1.0, double.infinity);
    final step = usableWidth / (n - 1);

    // Subtle 0 dB reference centerline
    canvas.drawLine(
      Offset(padX, centerY),
      Offset(size.width - padX, centerY),
      Paint()
        ..color = color.withValues(alpha: 0.22)
        ..strokeWidth = 1.0,
    );

    if (showNodes) {
      final guidePaint = Paint()
        ..color = color.withValues(alpha: 0.10)
        ..strokeWidth = 1.0;
      for (var i = 0; i < n; i++) {
        final x = padX + i * step;
        canvas.drawLine(
          Offset(x, padY),
          Offset(x, size.height - padY),
          guidePaint,
        );
      }
    }

    final points = <Offset>[
      for (var i = 0; i < n; i++)
        Offset(
          padX + i * step,
          gainToY(values[i], size.height, padY: padY),
        ),
    ];

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    final fillPath = Path()
      ..moveTo(points.first.dx, centerY)
      ..lineTo(points.first.dx, points.first.dy);

    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final midX = (a.dx + b.dx) / 2;
      final midY = (a.dy + b.dy) / 2;
      linePath.quadraticBezierTo(a.dx, a.dy, midX, midY);
      fillPath.quadraticBezierTo(a.dx, a.dy, midX, midY);
    }
    linePath.lineTo(points.last.dx, points.last.dy);
    fillPath
      ..lineTo(points.last.dx, points.last.dy)
      ..lineTo(points.last.dx, centerY)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.26),
            color.withValues(alpha: 0.08),
            color.withValues(alpha: 0.22),
          ],
        ).createShader(Offset.zero & size)
        ..style = PaintingStyle.fill,
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    if (showNodes) {
      for (var i = 0; i < points.length; i++) {
        final pt = points[i];
        final isActive = i == activeBandIndex;
        if (isActive) {
          canvas.drawCircle(
            pt,
            10,
            Paint()..color = color.withValues(alpha: 0.24),
          );
        }
        canvas.drawCircle(
          pt,
          isActive ? 5.5 : 3.5,
          Paint()..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(EqCurvePainter oldDelegate) =>
      !listEquals(oldDelegate.gains, gains) ||
      oldDelegate.bassBoost != bassBoost ||
      oldDelegate.treble != treble ||
      oldDelegate.color != color ||
      oldDelegate.showNodes != showNodes ||
      oldDelegate.activeBandIndex != activeBandIndex ||
      oldDelegate.padY != padY ||
      oldDelegate.padX != padX;
}

/// Interactive 10-band Bézier EQ frequency-response graph.
class InteractiveEqualizerGraph extends StatefulWidget {
  const InteractiveEqualizerGraph({
    super.key,
    required this.gains,
    required this.onBandChanged,
    required this.onChangeEnd,
  });

  final List<double> gains;
  final void Function(int bandIndex, double db) onBandChanged;
  final VoidCallback onChangeEnd;

  @override
  State<InteractiveEqualizerGraph> createState() =>
      _InteractiveEqualizerGraphState();
}

class _InteractiveEqualizerGraphState extends State<InteractiveEqualizerGraph> {
  int? _activeBand;
  bool _wasSnappedZero = false;

  static const double _padX = 12.0;
  static const double _padY = 12.0;

  void _handlePointer(Offset localPos, Size size) {
    final usableWidth = (size.width - _padX * 2).clamp(1.0, double.infinity);
    final step = usableWidth / (EqCurvePainter.bandCount - 1);
    final rawBand = ((localPos.dx - _padX) / step).round();
    final bandIndex = rawBand.clamp(0, EqCurvePainter.bandCount - 1);

    var db = EqCurvePainter.yToGain(localPos.dy, size.height, padY: _padY);
    final snapped = db.abs() <= 0.4;
    if (snapped) {
      db = 0.0;
      if (!_wasSnappedZero) {
        PrismHaptics.selection();
      }
    }
    _wasSnappedZero = snapped;

    if (_activeBand != bandIndex) {
      setState(() => _activeBand = bandIndex);
    }
    widget.onBandChanged(bandIndex, db);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final labelStyle = PrismText.tabular(
      theme.textTheme.labelSmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    );

    return Container(
      height: 124,
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(PrismRadius.md),
        border: Border.all(color: context.prismSpec.hairline),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) =>
                      _handlePointer(details.localPosition, size),
                  onTapUp: (_) {
                    setState(() => _activeBand = null);
                    widget.onChangeEnd();
                  },
                  onPanStart: (details) =>
                      _handlePointer(details.localPosition, size),
                  onPanUpdate: (details) =>
                      _handlePointer(details.localPosition, size),
                  onPanEnd: (_) {
                    setState(() => _activeBand = null);
                    widget.onChangeEnd();
                  },
                  onPanCancel: () => setState(() => _activeBand = null),
                  child: CustomPaint(
                    painter: EqCurvePainter(
                      gains: widget.gains,
                      bassBoost: 0,
                      treble: 0,
                      color: scheme.primary,
                      showNodes: true,
                      activeBandIndex: _activeBand,
                      padX: _padX,
                      padY: _padY,
                    ),
                    child: const SizedBox.expand(),
                  ),
                );
              },
            ),
          ),
          Positioned(
            left: PrismSpacing.sm,
            top: PrismSpacing.xs,
            bottom: PrismSpacing.xs,
            child: IgnorePointer(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('+12 dB', style: labelStyle),
                  Text('0 dB', style: labelStyle),
                  Text('-12 dB', style: labelStyle),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
