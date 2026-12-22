import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/presentation/blocs/theme/theme_state.dart';
import 'package:prism_music/presentation/theme/prism_theme.dart';

double _channelLuminance(int channel8) {
  final c = channel8 / 255.0;
  return c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

double _relativeLuminance(Color color) {
  final r = _channelLuminance((color.r * 255.0).round());
  final g = _channelLuminance((color.g * 255.0).round());
  final b = _channelLuminance((color.b * 255.0).round());
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('WCAG 2.1 contrast guarantees', () {
    test('Light Paper and Dark Obsidian themes meet AA text contrast', () {
      const state = ThemeState();
      for (final theme in [state.lightTheme, state.darkTheme]) {
        final cs = theme.colorScheme;
        expect(
          _contrastRatio(cs.onSurface, cs.surface),
          greaterThanOrEqualTo(4.5),
          reason: '${theme.brightness}: onSurface vs surface',
        );
        expect(
          _contrastRatio(cs.onSurfaceVariant, cs.surface),
          greaterThanOrEqualTo(4.5),
          reason: '${theme.brightness}: onSurfaceVariant vs surface',
        );
        expect(
          _contrastRatio(cs.onPrimary, cs.primary),
          greaterThanOrEqualTo(4.5),
          reason: '${theme.brightness}: onPrimary vs primary',
        );
      }
    });

    test('PrismColors.onColor maintains >= 4.5 contrast on medals and brand hues', () {
      const colors = [
        PrismColors.brandApple,
        PrismColors.brandSpotify,
        PrismColors.brandYouTube,
        PrismColors.brandBillboard,
        PrismColors.brandLastfm,
        PrismColors.medalGold,
        PrismColors.medalSilver,
        PrismColors.medalBronze,
      ];
      for (final bg in colors) {
        final fg = PrismColors.onColor(bg);
        expect(
          _contrastRatio(fg, bg),
          greaterThanOrEqualTo(4.5),
          reason: 'onColor contrast failed for $bg',
        );
      }
    });
  });
}
