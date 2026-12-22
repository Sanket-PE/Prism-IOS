import 'package:flutter/material.dart';

/// Exportable visual look presets inspired by Yigder/Prism `.prismlook` packs.
enum PrismLookId {
  obsidianLiquid('Obsidian Liquid', 'Deep ink with frosted specular glass'),
  trueAmoled('True AMOLED', 'Pure pitch-black canvas for OLED displays'),
  warmPaper('Warm Paper', 'Editorial alabaster surfaces & crisp ink'),
  nothingMono('Nothing Mono', 'High-contrast monochrome minimal geometry'),
  vibrantCanvas('Vibrant Canvas', 'Elevated blur & expressive accent tinting');

  const PrismLookId(this.title, this.subtitle);

  final String title;
  final String subtitle;
}

@immutable
class PrismLookPreset {
  const PrismLookPreset({
    required this.id,
    required this.preferredBrightness,
    required this.pureBlackBackground,
    required this.glassOpacity,
    required this.blurSigma,
    required this.cornerScale,
    required this.monochromeAccent,
  });

  final PrismLookId id;
  final Brightness? preferredBrightness;
  final bool pureBlackBackground;
  final double glassOpacity;
  final double blurSigma;
  final double cornerScale;
  final bool monochromeAccent;

  static PrismLookPreset fromId(PrismLookId id) {
    switch (id) {
      case PrismLookId.obsidianLiquid:
        return const PrismLookPreset(
          id: PrismLookId.obsidianLiquid,
          preferredBrightness: Brightness.dark,
          pureBlackBackground: false,
          glassOpacity: 0.72,
          blurSigma: 20.0,
          cornerScale: 1.0,
          monochromeAccent: false,
        );
      case PrismLookId.trueAmoled:
        return const PrismLookPreset(
          id: PrismLookId.trueAmoled,
          preferredBrightness: Brightness.dark,
          pureBlackBackground: true,
          glassOpacity: 0.68,
          blurSigma: 18.0,
          cornerScale: 1.0,
          monochromeAccent: false,
        );
      case PrismLookId.warmPaper:
        return const PrismLookPreset(
          id: PrismLookId.warmPaper,
          preferredBrightness: Brightness.light,
          pureBlackBackground: false,
          glassOpacity: 0.78,
          blurSigma: 20.0,
          cornerScale: 1.0,
          monochromeAccent: false,
        );
      case PrismLookId.nothingMono:
        return const PrismLookPreset(
          id: PrismLookId.nothingMono,
          preferredBrightness: Brightness.dark,
          pureBlackBackground: true,
          glassOpacity: 0.85,
          blurSigma: 12.0,
          cornerScale: 0.85,
          monochromeAccent: true,
        );
      case PrismLookId.vibrantCanvas:
        return const PrismLookPreset(
          id: PrismLookId.vibrantCanvas,
          preferredBrightness: null,
          pureBlackBackground: false,
          glassOpacity: 0.64,
          blurSigma: 24.0,
          cornerScale: 1.15,
          monochromeAccent: false,
        );
    }
  }
}

