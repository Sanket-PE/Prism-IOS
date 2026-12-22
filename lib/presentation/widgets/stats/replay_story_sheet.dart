import 'package:flutter/material.dart';

import '../../../domain/entities/listening_stats.dart';
import '../../theme/prism_theme.dart';
import '../prism/prism_artwork.dart';
import '../prism/prism_glass_surface.dart';

/// Interactive 4-slide Prism Replay Story modal showcasing top artist,
/// top track, listening volume, and peak hour of day.
class ReplayStorySheet extends StatefulWidget {
  const ReplayStorySheet({
    super.key,
    required this.stats,
    required this.entries,
  });

  final ListeningStats stats;
  final List<HistoryEntry> entries;

  static Future<void> show(
    BuildContext context, {
    required ListeningStats stats,
    required List<HistoryEntry> entries,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: PrismColors.scrim.withValues(alpha: 0.9),
      builder: (_) => ReplayStorySheet(stats: stats, entries: entries),
    );
  }

  @override
  State<ReplayStorySheet> createState() => _ReplayStorySheetState();
}

class _ReplayStorySheetState extends State<ReplayStorySheet> {
  final PageController _pageController = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  int _peakHour() {
    if (widget.entries.isEmpty) return 20;
    final counts = List<int>.filled(24, 0);
    for (final entry in widget.entries) {
      counts[entry.playedAt.hour]++;
    }
    var bestHour = 0;
    for (var h = 1; h < 24; h++) {
      if (counts[h] > counts[bestHour]) bestHour = h;
    }
    return bestHour;
  }

  String _formatHour(int hour) {
    final period = hour >= 12 ? 'PM' : 'AM';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    return '$h12:00 $period';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = widget.stats;
    final peakHour = _peakHour();
    final topSong = stats.mostPlayedSong;

    final slides = <Widget>[
      _ReplaySlide(
        overline: 'PRISM REPLAY',
        title: '${stats.totalPlays} Plays',
        subtitle:
            'Across ${stats.uniqueSongs} unique tracks in your rotation.',
        icon: Icons.auto_awesome_rounded,
      ),
      _ReplaySlide(
        overline: 'TOP ARTIST',
        title: stats.topArtist ?? 'Various Artists',
        subtitle: 'Your most-visited artist in this listening cycle.',
        icon: Icons.person_rounded,
      ),
      _ReplaySlide(
        overline: 'MOST PLAYED TRACK',
        title: topSong?.title ?? 'Keep Listening',
        subtitle: topSong?.artist ?? 'Play more songs to unlock your #1 track.',
        artworkUrl: topSong?.thumbnailUrl,
        icon: Icons.music_note_rounded,
      ),
      _ReplaySlide(
        overline: 'PEAK LISTENING HOUR',
        title: _formatHour(peakHour),
        subtitle: 'Your golden hour for hitting play.',
        icon: Icons.schedule_rounded,
      ),
    ];

    return Dialog.fullscreen(
      backgroundColor: theme.colorScheme.surface,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(PrismSpacing.gutter),
          child: Column(
            children: [
              Row(
                children: [
                  for (var i = 0; i < slides.length; i++)
                    Expanded(
                      child: Container(
                        height: 3,
                        margin: EdgeInsets.only(
                          right: i == slides.length - 1 ? 0 : PrismSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(PrismRadius.pill),
                          color: i <= _page
                              ? theme.colorScheme.primary
                              : theme.colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                  const SizedBox(width: PrismSpacing.md),
                  IconButton(
                    tooltip: 'Close Replay',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  onPageChanged: (idx) => setState(() => _page = idx),
                  children: slides,
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: _page > 0
                        ? () => _pageController.previousPage(
                              duration: PrismMotion.base,
                              curve: Curves.easeOutCubic,
                            )
                        : null,
                    child: const Text('Back'),
                  ),
                  FilledButton(
                    onPressed: () {
                      if (_page < slides.length - 1) {
                        _pageController.nextPage(
                          duration: PrismMotion.base,
                          curve: Curves.easeOutCubic,
                        );
                      } else {
                        Navigator.of(context).pop();
                      }
                    },
                    child: Text(_page < slides.length - 1 ? 'Next' : 'Done'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReplaySlide extends StatelessWidget {
  const _ReplaySlide({
    required this.overline,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.artworkUrl,
  });

  final String overline;
  final String title;
  final String subtitle;
  final IconData icon;
  final String? artworkUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: PrismGlassSurface(
        borderRadius: BorderRadius.circular(PrismRadius.xl),
        padding: const EdgeInsets.all(PrismSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (artworkUrl != null && artworkUrl!.isNotEmpty)
              SizedBox.square(
                dimension: 140,
                child: PrismArtwork(
                  url: artworkUrl!,
                  borderRadius: PrismRadius.lg,
                ),
              )
            else
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.prismSpec.accentSoft,
                ),
                child: Icon(
                  icon,
                  size: PrismIconSize.xl,
                  color: theme.colorScheme.primary,
                ),
              ),
            const SizedBox(height: PrismSpacing.xl),
            Text(
              overline,
              style: PrismText.overline(context)?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: PrismSpacing.sm),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: PrismSpacing.sm),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
