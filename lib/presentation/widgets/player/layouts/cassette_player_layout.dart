import 'dart:math' as math;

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

/// Tactile retro cassette deck player layout with dual rotating tape reels
/// gated by playback state and reduced motion.
class CassettePlayerLayout extends StatefulWidget {
  const CassettePlayerLayout({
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
  State<CassettePlayerLayout> createState() => _CassettePlayerLayoutState();
}

class _CassettePlayerLayoutState extends State<CassettePlayerLayout>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reelController;

  bool get _shouldSpin => widget.state.status == PlayerStatus.playing;

  @override
  void initState() {
    super.initState();
    _reelController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
    if (_shouldSpin) _reelController.repeat();
  }

  @override
  void didUpdateWidget(covariant CassettePlayerLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shouldSpin != (oldWidget.state.status == PlayerStatus.playing)) {
      if (_shouldSpin) {
        _reelController.repeat();
      } else {
        _reelController.stop(canceled: false);
      }
    }
  }

  @override
  void dispose() {
    _reelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = context.prismSpec;
    final accent = widget.dominantColor ?? theme.colorScheme.primary;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PrismSpacing.gutter),
      child: Column(
        children: [
          Expanded(
            child: widget.showLyrics
                ? PlayerLyricsView(
                    key: ValueKey('cassette_lyrics_${widget.song.id}'),
                    song: widget.song,
                  )
                : Center(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PrismGlassSurface(
                            borderRadius: BorderRadius.circular(PrismRadius.lg),
                            padding: const EdgeInsets.all(PrismSpacing.lg),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    SizedBox.square(
                                      dimension: 52,
                                      child: PrismArtwork(
                                        url: widget.song.thumbnailUrl,
                                        borderRadius: PrismRadius.sm,
                                      ),
                                    ),
                                    const SizedBox(width: PrismSpacing.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'TYPE IV · METAL BIAS',
                                            style: PrismText.overline(context)?.copyWith(
                                              color: accent,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            widget.song.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleMedium,
                                          ),
                                          Text(
                                            widget.song.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall?.copyWith(
                                              color: theme.colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: PrismSpacing.lg),
                                Container(
                                  height: 84,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: PrismSpacing.xl,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.surfaceContainerLowest,
                                    borderRadius: BorderRadius.circular(PrismRadius.md),
                                    border: Border.all(color: spec.hairline),
                                  ),
                                  child: TickerMode(
                                    enabled: _shouldSpin && !reduceMotion,
                                    child: AnimatedBuilder(
                                      animation: _reelController,
                                      builder: (context, _) {
                                        final angle = _reelController.value * 2 * math.pi;
                                        return Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            _TapeSpool(angle: angle, accent: accent),
                                            Expanded(
                                              child: Container(
                                                height: 28,
                                                margin: const EdgeInsets.symmetric(
                                                  horizontal: PrismSpacing.md,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: theme.colorScheme.surface,
                                                  borderRadius: BorderRadius.circular(
                                                    PrismRadius.xs,
                                                  ),
                                                  border: Border.all(
                                                    color: spec.hairline,
                                                  ),
                                                ),
                                                child: Center(
                                                  child: Text(
                                                    _shouldSpin ? 'PLAYING' : 'PAUSED',
                                                    style: PrismText.overline(context),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            _TapeSpool(angle: angle, accent: accent),
                                          ],
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: PrismSpacing.lg),
                          PlayerMetadataRow(
                            song: widget.song,
                            streamInfo: widget.state.currentStreamInfo,
                            onArtistTap: widget.onArtistTap,
                            onProvenanceTap: widget.onProvenanceTap,
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          const PlayerSliderWidget(),
          const SizedBox(height: PrismSpacing.sm),
          PlayerControlsSection(state: widget.state),
          const SizedBox(height: PrismSpacing.xs),
          PlayerActionBar(
            song: widget.song,
            state: widget.state,
            showLyrics: widget.showLyrics,
            onToggleLyrics: widget.onToggleLyrics,
          ),
          const SizedBox(height: PrismSpacing.md),
        ],
      ),
    );
  }
}

class _TapeSpool extends StatelessWidget {
  const _TapeSpool({required this.angle, required this.accent});

  final double angle;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: theme.colorScheme.surfaceContainerHigh,
          border: Border.all(color: accent.withValues(alpha: 0.7), width: 2),
        ),
        child: Icon(
          Icons.settings_rounded,
          size: PrismIconSize.lg,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
