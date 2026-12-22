import 'package:flutter/material.dart';

import '../../../../domain/entities/song.dart';
import '../../../blocs/player/player_state.dart';
import '../../../theme/prism_theme.dart';
import '../../prism/prism_artwork.dart';
import '../../prism/prism_glass_surface.dart';
import '../player_action_bar.dart';
import '../player_controls_section.dart';
import '../player_lyrics_sheet.dart';
import '../player_metadata_row.dart';
import '../player_slider_widget.dart';

/// Full-bleed edge-to-edge Canvas layout with floating frosted glass transport
/// capsule and instant lyrics overlay toggle.
class CanvasPlayerLayout extends StatelessWidget {
  const CanvasPlayerLayout({
    super.key,
    required this.song,
    required this.state,
    required this.dominantColor,
    required this.showLyrics,
    required this.onToggleLyrics,
    required this.onArtistTap,
    required this.onProvenanceTap,
  });

  final Song song;
  final PlayerState state;
  final Color? dominantColor;
  final bool showLyrics;
  final VoidCallback onToggleLyrics;
  final ValueChanged<String> onArtistTap;
  final VoidCallback onProvenanceTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PrismSpacing.gutter,
        PrismSpacing.sm,
        PrismSpacing.gutter,
        PrismSpacing.md,
      ),
      child: Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(PrismRadius.xl),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PrismArtwork(
                    url: song.thumbnailUrl,
                    fit: BoxFit.cover,
                    borderRadius: PrismRadius.xl,
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          theme.colorScheme.surface.withValues(alpha: 0.35),
                          theme.colorScheme.surface.withValues(alpha: 0.92),
                        ],
                        stops: const [0.35, 0.72, 1.0],
                      ),
                    ),
                  ),
                  if (showLyrics)
                    ColoredBox(
                      color: theme.colorScheme.surface.withValues(alpha: 0.78),
                      child: PlayerLyricsView(
                        key: ValueKey('canvas_lyrics_${song.id}'),
                        song: song,
                      ),
                    )
                  else
                    Positioned(
                      left: PrismSpacing.md,
                      right: PrismSpacing.md,
                      bottom: PrismSpacing.md,
                      child: PlayerMetadataRow(
                        song: song,
                        streamInfo: state.currentStreamInfo,
                        onArtistTap: onArtistTap,
                        onProvenanceTap: onProvenanceTap,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: PrismSpacing.md),
          PrismGlassSurface(
            borderRadius: BorderRadius.circular(PrismRadius.xl),
            padding: const EdgeInsets.fromLTRB(
              PrismSpacing.md,
              PrismSpacing.sm,
              PrismSpacing.md,
              PrismSpacing.sm,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const PlayerSliderWidget(),
                const SizedBox(height: PrismSpacing.xs),
                PlayerControlsSection(state: state),
                const SizedBox(height: PrismSpacing.xs),
                PlayerActionBar(
                  song: song,
                  state: state,
                  showLyrics: showLyrics,
                  onToggleLyrics: onToggleLyrics,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
