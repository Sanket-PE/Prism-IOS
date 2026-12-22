import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../../domain/entities/song.dart';
import '../../../blocs/player/player_state.dart';
import '../player_action_bar.dart';
import '../player_controls_section.dart';
import '../player_lyrics_sheet.dart';
import '../player_metadata_row.dart';
import '../waveform_scrubber.dart';
import '../../../theme/prism_theme.dart';

/// Frosted glass player layout with single optimized blur layer, light-mode
/// contrast tokens, and full lyrics toggle parity.
class GlassPlayerLayout extends StatelessWidget {
  final Song song;
  final PlayerState state;
  final Color? dominantColor;
  final bool showLyrics;
  final VoidCallback onToggleLyrics;
  final ValueChanged<String> onArtistTap;
  final VoidCallback onProvenanceTap;

  const GlassPlayerLayout({
    super.key,
    required this.song,
    required this.state,
    this.dominantColor,
    required this.showLyrics,
    required this.onToggleLyrics,
    required this.onArtistTap,
    required this.onProvenanceTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = dominantColor ?? theme.colorScheme.primary;
    final cardFill = isDark
        ? PrismColors.onScrim.withValues(alpha: 0.08)
        : theme.colorScheme.surface.withValues(alpha: 0.72);
    final cardBorder = isDark
        ? PrismColors.onScrim.withValues(alpha: 0.15)
        : theme.colorScheme.outlineVariant;

    if (showLyrics) {
      return Column(
        children: [
          Expanded(
            child: PlayerLyricsView(
              key: ValueKey('glass_lyrics_${song.id}'),
              song: song,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                WaveformScrubber(dominantColor: accent),
                const SizedBox(height: 8),
                PlayerControlsSection(state: state),
                const SizedBox(height: 4),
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
      );
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
        child: Column(
          children: [
            // Single GPU BackdropFilter layer on the glass artwork frame
            ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardFill,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: cardBorder, width: 1.2),
                  ),
                  child: AspectRatio(
                    aspectRatio: 1.0,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (song.thumbnails.best != null)
                            CachedNetworkImage(
                              imageUrl: song.thumbnails.best!,
                              fit: BoxFit.cover,
                            )
                          else
                            Container(
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const Icon(Icons.music_note_rounded, size: 80),
                            ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  PrismColors.scrim.withValues(alpha: 0.35),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Metadata Card (uses translucent fill without redundant GPU blur)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: cardFill,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: cardBorder, width: 1.0),
              ),
              child: PlayerMetadataRow(
                song: song,
                streamInfo: state.currentStreamInfo,
                onArtistTap: onArtistTap,
                onProvenanceTap: onProvenanceTap,
              ),
            ),
            const SizedBox(height: 16),

            // 48-Bar Waveform Scrubber
            WaveformScrubber(
              dominantColor: accent,
            ),
            const SizedBox(height: 16),

            // Translucent Control Deck (uses translucent fill without redundant GPU blur)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: cardFill,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: cardBorder, width: 1.2),
              ),
              child: Column(
                children: [
                  PlayerControlsSection(state: state),
                  const SizedBox(height: 8),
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
      ),
    );
  }
}
