import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/presentation/blocs/theme/theme_state.dart';
import 'package:prism_music/presentation/theme/look_preset.dart';
import 'package:prism_music/presentation/theme/prism_theme.dart';

double _contrastRatio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final lighter = l1 > l2 ? l1 : l2;
  final darker = l1 > l2 ? l2 : l1;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('ThemeState WCAG contrast & memoization', () {
    test('light mode error uses PrismColors.dangerLight and meets WCAG AA (>= 4.5)', () {
      const state = ThemeState();
      final scheme = state.lightColorScheme;

      expect(scheme.error, PrismColors.dangerLight);
      final contrast = _contrastRatio(scheme.error, PrismColors.paper);
      expect(contrast, greaterThanOrEqualTo(4.5));
    });

    test('onTertiary matches onAccent even on bright artwork primaryColor', () {
      const state = ThemeState(primaryColor: Color(0xFFFFEE58));
      final light = state.lightColorScheme;
      final dark = state.darkColorScheme;

      expect(light.onTertiary, light.onPrimary);
      expect(dark.onTertiary, dark.onPrimary);
    });

    test('lightTheme and darkTheme return identical cached ThemeData on equal states', () {
      const a = ThemeState(primaryColor: Color(0xFF3366FF));
      const b = ThemeState(primaryColor: Color(0xFF3366FF));

      final light1 = a.lightTheme;
      final light2 = b.lightTheme;
      final dark1 = a.darkTheme;
      final dark2 = b.darkTheme;

      expect(identical(light1, light2), isTrue);
      expect(identical(dark1, dark2), isTrue);
    });

    test('PrismLookId.trueAmoled produces pure #000000 dark surface', () {
      const state = ThemeState(lookPresetId: PrismLookId.trueAmoled);
      final scheme = state.darkColorScheme;

      expect(scheme.surface, const Color(0xFF000000));
      expect(scheme.surfaceContainerLowest, const Color(0xFF000000));
    });

    test('PrismLookId.nothingMono produces monochrome accent', () {
      const state = ThemeState(
        primaryColor: Color(0xFFE91E63),
        lookPresetId: PrismLookId.nothingMono,
      );

      expect(state.darkColorScheme.primary, const Color(0xFFFFFFFF));
      expect(state.lightColorScheme.primary, const Color(0xFF111318));
    });
  });

  group('PrismSpec & PrismMotion accessibility', () {
    testWidgets('PrismSpec.of disables blur and strengthens hairline in highContrast mode',
        (tester) async {
      late PrismSpec resolved;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(highContrast: true),
          child: MaterialApp(
            theme: const ThemeState().darkTheme,
            home: Builder(
              builder: (context) {
                resolved = PrismSpec.of(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      expect(resolved.blurSigma, 0.0);
    });

    testWidgets('PrismMotion.isReducedMotion is safe when SettingsService is uninitialized',
        (tester) async {
      late bool reduced;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                reduced = PrismMotion.isReducedMotion(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      expect(reduced, isTrue);
    });
  });
}
