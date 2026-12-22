import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/utils/palette_generator.dart';

class _FailingImageProvider extends ImageProvider<_FailingImageProvider> {
  const _FailingImageProvider();

  @override
  Future<_FailingImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<_FailingImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _FailingImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      Future<ImageInfo>.error(StateError('Simulated image load failure')),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PaletteGenerator optimization & safety', () {
    test('fromByteData produces matching vibrant/dominant colors via Isolate.run and custom filter fallback', () async {
      // Build a 32x32 RGBA image with dominant deep purple and vibrant cyan accent
      const int w = 32;
      const int h = 32;
      final bytes = Uint8List(w * h * 4);
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final int idx = (y * w + x) * 4;
          if (y < 24) {
            // Deep purple (#3B1E6E)
            bytes[idx] = 0x3B;
            bytes[idx + 1] = 0x1E;
            bytes[idx + 2] = 0x6E;
            bytes[idx + 3] = 0xFF;
          } else {
            // Vibrant cyan (#00D4FF)
            bytes[idx] = 0x00;
            bytes[idx + 1] = 0xD4;
            bytes[idx + 2] = 0xFF;
            bytes[idx + 3] = 0xFF;
          }
        }
      }

      final encoded = EncodedImage(
        ByteData.sublistView(bytes),
        width: w,
        height: h,
      );

      final isolatePalette = await PaletteGenerator.fromByteData(encoded);
      final customFilterPalette = await PaletteGenerator.fromByteData(
        encoded,
        filters: [(hsl) => avoidRedBlackWhitePaletteFilter(hsl)],
      );

      expect(isolatePalette.dominantColor, isNotNull);
      expect(customFilterPalette.dominantColor, isNotNull);
      expect(
        isolatePalette.paletteColors.length,
        equals(customFilterPalette.paletteColors.length),
      );
      // Dominant swatch should be close to deep purple
      final dom = isolatePalette.dominantColor!.color;
      expect(dom.blue, greaterThan(dom.green));
    });

    test('fromImageProvider rejects immediately on image error instead of waiting 15s', () async {
      final sw = Stopwatch()..start();
      await expectLater(
        PaletteGenerator.fromImageProvider(
          const _FailingImageProvider(),
          timeout: const Duration(seconds: 15),
        ),
        throwsA(isA<StateError>()),
      );
      sw.stop();
      expect(sw.elapsedMilliseconds, lessThan(2000));
    });

    test('PaletteColor.ensureAccessibleForeground meets >= 4.5 WCAG AA contrast', () {
      const backgrounds = [
        ui.Color(0xFF121218), // dark
        ui.Color(0xFFFAFAFA), // bright
        ui.Color(0xFF8B7BFF), // mid-tone saturated
      ];
      const preferred = ui.Color(0xFF7C6AE6);

      for (final bg in backgrounds) {
        final fg = PaletteColor.ensureAccessibleForeground(preferred, bg);
        expect(
          PaletteColor.calculateContrast(fg, bg),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  });
}
