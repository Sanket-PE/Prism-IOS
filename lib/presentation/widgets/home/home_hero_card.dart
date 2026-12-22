import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/utils/ios_support.dart';
import '../../../domain/entities/song.dart';
import '../../theme/prism_theme.dart';

/// Featured hero card on Home with high-contrast scrim controls.
class HomeHeroCard extends StatelessWidget {
  const HomeHeroCard({
    super.key,
    required this.song,
    required this.isLoading,
    required this.onPlay,
    required this.onShuffle,
  });

  final Song? song;
  final bool isLoading;
  final VoidCallback? onPlay;
  final VoidCallback? onShuffle;

  static String _authenticBadge(Song song) {
    switch (song.source) {
      case MusicSource.local:
        return 'Offline';
      case MusicSource.jiosaavn:
        return 'JioSaavn · 320 kbps AAC';
      case MusicSource.youtube:
      case MusicSource.youtubeMusic:
        return IosSupport.youtubeQualityLabel;
      case MusicSource.spotify:
        return 'Spotify · Matched';
      case MusicSource.appleMusic:
        return 'Apple Music · Matched';
      case MusicSource.unknown:
        return 'Verified Audio';
    }
  }

  Widget _placeholder(ThemeData theme) {
    return Container(
      color: theme.colorScheme.surfaceContainerHigh,
      alignment: Alignment.center,
      child: Icon(
        Icons.music_note_rounded,
        size: PrismIconSize.xl + PrismSpacing.sm,
        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onPlay,
      child: Container(
        height: 240,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(PrismRadius.lg),
          color: theme.colorScheme.surfaceContainerHigh,
          border: Border.all(color: context.prismSpec.hairline),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (song?.thumbnailUrl.isNotEmpty ?? false)
              CachedNetworkImage(
                imageUrl: song!.thumbnailUrl,
                fit: BoxFit.cover,
                memCacheWidth: 720,
                errorWidget: (_, __, ___) => _placeholder(theme),
              )
            else
              _placeholder(theme),
            // Scrim: dark at the bottom-left where the text sits.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                  colors: [
                    PrismColors.scrimHeavy,
                    PrismColors.scrim,
                    Colors.transparent,
                  ],
                  stops: [0, .55, 1],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: PrismSpacing.lg,
                vertical: PrismSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (song != null)
                    Text(
                      _authenticBadge(song!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PrismText.overline(context)?.copyWith(
                        color: PrismColors.onScrim.withValues(alpha: 0.85),
                      ),
                    ),
                  const Spacer(),
                  Text(
                    song == null
                        ? (isLoading
                            ? 'Finding music for you…'
                            : 'Find your next favourite')
                        : song!.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: PrismColors.onScrim,
                    ),
                  ),
                  const SizedBox(height: PrismSpacing.xxs),
                  Text(
                    song?.artist ?? 'Search millions of songs',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: PrismColors.onScrim.withValues(alpha: .80),
                    ),
                  ),
                  const SizedBox(height: PrismSpacing.sm + 2),
                  Row(
                    children: [
                      FilledButton.icon(
                        onPressed: onPlay,
                        icon: const Icon(
                          Icons.play_arrow_rounded,
                          size: PrismIconSize.md,
                        ),
                        label: const Text('Play'),
                        style: FilledButton.styleFrom(
                          backgroundColor: PrismColors.onScrim,
                          foregroundColor: PrismColors.ink,
                          padding: const EdgeInsets.symmetric(
                            horizontal: PrismSpacing.md + 2,
                            vertical: PrismSpacing.xs + 2,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const SizedBox(width: PrismSpacing.sm),
                      _HeroIconButton(
                        icon: Icons.shuffle_rounded,
                        tooltip: 'Shuffle all',
                        onPressed: onShuffle,
                      ),
                    ],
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

/// Translucent white icon button used on the dark hero scrim.
class _HeroIconButton extends StatelessWidget {
  const _HeroIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: PrismColors.onScrim.withValues(alpha: .18),
        shape: CircleBorder(
          side: BorderSide(color: PrismColors.onScrim.withValues(alpha: 0.24)),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 48,
            child: Icon(
              icon,
              color: PrismColors.onScrim,
              size: PrismIconSize.md,
            ),
          ),
        ),
      ),
    );
  }
}

/// Utility strip straight under the hero: the four destinations people
/// actually open, as one row of quiet tiles.
class HomeQuickAccessStrip extends StatelessWidget {
  const HomeQuickAccessStrip({
    super.key,
    required this.likedCount,
    required this.downloadCount,
    required this.onOpenLiked,
    required this.onOpenDownloads,
    required this.onOpenRecent,
    required this.onOpenStats,
  });

  final int likedCount;
  final int downloadCount;
  final VoidCallback onOpenLiked;
  final VoidCallback onOpenDownloads;
  final VoidCallback onOpenRecent;
  final VoidCallback onOpenStats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = context.prismSpec;
    final tiles = [
      (
        icon: Icons.favorite_rounded,
        label: 'Liked',
        meta: '$likedCount songs',
        onTap: onOpenLiked,
      ),
      (
        icon: Icons.download_rounded,
        label: 'Offline',
        meta: '$downloadCount saved',
        onTap: onOpenDownloads,
      ),
      (
        icon: Icons.history_rounded,
        label: 'Recent',
        meta: 'History',
        onTap: onOpenRecent,
      ),
      (
        icon: Icons.leaderboard_rounded,
        label: 'Stats',
        meta: 'Rotation',
        onTap: onOpenStats,
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: PrismSpacing.sm),
          Expanded(
            child: Material(
              color: theme.colorScheme.surfaceContainer,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(PrismRadius.md),
                side: BorderSide(color: spec.hairline),
              ),
              child: InkWell(
                onTap: () {
                  PrismHaptics.selection();
                  tiles[i].onTap();
                },
                borderRadius: BorderRadius.circular(PrismRadius.md),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: PrismSpacing.sm + 2,
                    vertical: PrismSpacing.sm + 2,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        tiles[i].icon,
                        size: PrismIconSize.md,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: PrismSpacing.xs + 2),
                      Text(
                        tiles[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge,
                      ),
                      Text(
                        tiles[i].meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PrismText.tabular(
                          theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
