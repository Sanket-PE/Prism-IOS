import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/services/equalizer_service.dart';
import 'package:prism_music/presentation/widgets/equalizer/equalizer_bottom_sheet.dart';
import 'package:prism_music/presentation/widgets/equalizer/equalizer_curve_painter.dart';

class _OutOfBoundsEqualizerService extends EqualizerService {
  @override
  List<double> get bandGains => const [
        -99.0,
        99.0,
        double.nan,
        double.infinity,
        -15.0,
        14.0,
        0.0,
        3.0,
        -3.0,
        6.0,
      ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('EqCurvePainter', () {
    test('gainToY maps +12, 0, -12 symmetrically and clamps out-of-range', () {
      const height = 100.0;
      const padY = 6.0;

      expect(EqCurvePainter.gainToY(12.0, height, padY: padY), closeTo(padY, 1e-6));
      expect(EqCurvePainter.gainToY(0.0, height, padY: padY), closeTo(height / 2, 1e-6));
      expect(
        EqCurvePainter.gainToY(-12.0, height, padY: padY),
        closeTo(height - padY, 1e-6),
      );

      expect(EqCurvePainter.gainToY(99.0, height, padY: padY), closeTo(padY, 1e-6));
      expect(
        EqCurvePainter.gainToY(-99.0, height, padY: padY),
        closeTo(height - padY, 1e-6),
      );
      expect(
        EqCurvePainter.gainToY(double.nan, height, padY: padY),
        closeTo(height / 2, 1e-6),
      );
    });

    test('shouldRepaint returns true when band gain values change', () {
      final a = EqCurvePainter(
        gains: List<double>.filled(10, 0.0),
        bassBoost: 0,
        treble: 0,
        color: Colors.blue,
      );
      final bSame = EqCurvePainter(
        gains: List<double>.filled(10, 0.0),
        bassBoost: 0,
        treble: 0,
        color: Colors.blue,
      );
      final cChanged = EqCurvePainter(
        gains: [3.0, ...List<double>.filled(9, 0.0)],
        bassBoost: 0,
        treble: 0,
        color: Colors.blue,
      );

      expect(a.shouldRepaint(bSame), isFalse);
      expect(cChanged.shouldRepaint(a), isTrue);
    });
  });

  group('EqualizerBottomSheet', () {
    testWidgets(
        'renders Presets and Manual tabs, InteractiveEqualizerGraph, clamps out-of-bounds gains, and respects disableAnimations',
        (tester) async {
      final service = _OutOfBoundsEqualizerService();

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(420, 860),
            disableAnimations: true,
          ),
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: EqualizerBottomSheet(equalizerService: service),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('PRESETS'), findsOneWidget);
      expect(find.text('MANUAL'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('MANUAL'));
      await tester.pumpAndSettle();

      expect(find.byType(InteractiveEqualizerGraph), findsOneWidget);
      expect(find.byType(Slider), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
