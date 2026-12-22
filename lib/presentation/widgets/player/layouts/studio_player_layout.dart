import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../../domain/entities/song.dart';
import '../../../blocs/player/player_state.dart';
import '../audio_visualizer_widget.dart';
import '../player_action_bar.dart';
import '../player_controls_section.dart';
import '../player_lyrics_sheet.dart';
import '../waveform_scrubber.dart';

/// Studio Reference layout with audio visualizer, honest stream diagnostics,
/// lyrics toggle parity, and precision controls.
class StudioPlayerLayout extends StatelessWidget {
  final Song song;
  final PlayerState state;
  final Color? dominantColor;
  final bool showLyrics;
  final VoidCallback onToggleLyrics;
  final ValueChanged<String> onArtistTap;
  final VoidCallback onProvenanceTap;

  const StudioPlayerLayout({
    super.key,
    required this.song,
    required this.state,
    this.dominantColor,
    required this.showLyrics,
    required this.onToggleLyrics,
    required this.onArtistTap,
    required this.onProvenanceTap,
  });

  String _formatStreamLabel() {
    final streamInfo = state.currentStreamInfo;
    if (streamInfo == null) return 'AUDIO MONITOR  •  STREAMING';
    final parts = <String>['AUDIO MONITOR'];
    final codec = streamInfo.codec.trim().toUpperCase();
    if (codec.isNotEmpty) parts.add(codec);
    if (streamInfo.bitrate > 0) parts.add('${streamInfo.bitrate} KBPS');
    return parts.join('  •  ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = dominantColor ?? theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;

    if (showLyrics) {
      return Column(
        children: [
          Expanded(
            child: PlayerLyricsView(
              key: ValueKey('studio_lyrics_${song.id}'),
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
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
        child: Column(
          children: [
            // Honest Stream Diagnostic Pill
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onProvenanceTap,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.black45
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark
                        ? Colors.white24
                        : theme.colorScheme.outlineVariant,
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: state.currentStreamInfo != null
                            ? (isDark ? Colors.greenAccent : Colors.green.shade700)
                            : theme.colorScheme.outline,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _formatStreamLabel(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          letterSpacing: 0.8,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? Colors.white70
                              : theme.colorScheme.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Artwork & Spectrum Display
            Row(
              children: [
                Expanded(
                  flex: 5,
                  child: AspectRatio(
                    aspectRatio: 1.0,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: song.thumbnails.best != null
                          ? CachedNetworkImage(
                              imageUrl: song.thumbnails.best!,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const Icon(Icons.album_rounded, size: 64),
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      GestureDetector(
                        onTap: () => onArtistTap(song.artist),
                        child: Text(
                          song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      AudioVisualizerWidget(
                        isPlaying: state.status == PlayerStatus.playing,
                        dominantColor: accent,
                        height: 48,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Precision 48-bar Waveform Scrubber
            WaveformScrubber(
              dominantColor: accent,
            ),
            const SizedBox(height: 16),

            // Transport Deck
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
    );
  }
}
