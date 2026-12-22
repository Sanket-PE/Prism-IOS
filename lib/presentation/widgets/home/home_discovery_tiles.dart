import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/services/chart_cover_resolver.dart';
import '../../../core/services/chart_service.dart';
import '../../../core/services/curated_playlists.dart';
import '../../theme/prism_theme.dart';
import '../common/bouncing_tap_widget.dart';
import '../prism/prism_chart_chip.dart';

/// Charts teaser with the real cover: playlist artwork for Spotify,
/// the #1 track's art elsewhere.
class HomeChartCoverTile extends StatefulWidget {
  const HomeChartCoverTile({
    super.key,
    required this.chart,
    required this.accent,
    required this.onTap,
  });

  final ChartDefinition chart;
  final Color accent;
  final VoidCallback onTap;

  @override
  State<HomeChartCoverTile> createState() => _HomeChartCoverTileState();
}

class _HomeChartCoverTileState extends State<HomeChartCoverTile> {
  String? _cover;
  ChartResult? _cached;
  bool _started = false;
  StreamSubscription<String>? _updateSub;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _refreshLocal();
    _updateSub = ChartService.instance.updates.listen((id) {
      if (id == widget.chart.id && mounted) {
        _refreshLocal();
      }
    });
    if (_cover == null) {
      _resolveCover();
    }
  }

  @override
  void didUpdateWidget(covariant HomeChartCoverTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.chart.id != oldWidget.chart.id) {
      _cover = null;
      _cached = null;
      _refreshLocal();
      if (_cover == null) {
        _resolveCover();
      }
    }
  }

  void _resolveCover() {
    final targetId = widget.chart.id;
    unawaited(
      ChartCoverResolver.resolve(widget.chart)
          .then((url) {
            if (!mounted || widget.chart.id != targetId) return;
            if (url == null || url == _cover) return;
            setState(() {
              _cover = url;
              _cached = ChartService.instance.peekCachedChart(widget.chart);
            });
          })
          .catchError((_) {}),
    );
  }

  void _refreshLocal() {
    final cover = ChartCoverResolver.peek(widget.chart);
    final cached = ChartService.instance.peekCachedChart(widget.chart);
    if (mounted) {
      setState(() {
        _cover = cover ?? _cover;
        _cached = cached;
      });
    }
  }

  @override
  void dispose() {
    if (_updateSub != null) unawaited(_updateSub!.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = context.prismSpec;
    return BouncingTapWidget(
      onTap: widget.onTap,
      child: Container(
        width: 252,
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            widget.accent.withValues(alpha: 0.14),
            theme.colorScheme.surfaceContainer,
          ),
          borderRadius: BorderRadius.circular(PrismRadius.lg),
          border: Border.all(color: spec.hairline),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(PrismRadius.lg),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_cover != null)
                CachedNetworkImage(
                  imageUrl: _cover!,
                  fit: BoxFit.cover,
                  memCacheWidth: 512,
                  fadeInDuration: PrismMotion.baseOf(context),
                  errorWidget: (_, __, ___) => const SizedBox.shrink(),
                )
              else
                Icon(
                  Icons.leaderboard_rounded,
                  size: PrismIconSize.xxl + PrismSpacing.lg,
                  color: widget.accent.withValues(alpha: 0.25),
                ),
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
              Positioned(
                left: PrismSpacing.md,
                right: PrismSpacing.md,
                bottom: PrismSpacing.md,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: widget.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: PrismSpacing.xs + 1),
                        Expanded(
                          child: Text(
                            chartSourceLabel(widget.chart.source).toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: PrismText.overline(context)?.copyWith(
                              color: PrismColors.onScrim.withValues(alpha: 0.9),
                            ),
                          ),
                        ),
                        if (_cached != null && _cached!.songs.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: PrismSpacing.xs + 2,
                              vertical: PrismSpacing.xxs,
                            ),
                            decoration: BoxDecoration(
                              color: PrismColors.scrim,
                              borderRadius: BorderRadius.circular(PrismRadius.pill),
                            ),
                            child: Text(
                              '${_cached!.songs.length}',
                              style: PrismText.tabular(
                                PrismText.overline(context)?.copyWith(
                                  color: PrismColors.onScrim,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: PrismSpacing.xxs + 1),
                    Text(
                      widget.chart.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: PrismColors.onScrim,
                      ),
                    ),
                    if (_cached != null && _cached!.songs.isNotEmpty) ...[
                      const SizedBox(height: PrismSpacing.xxs),
                      Text(
                        '#1 · ${_cached!.songs.first.title} — ${_cached!.songs.first.artist}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: PrismColors.onScrim.withValues(alpha: 0.78),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Flat mix tile for curated playlists.
class HomeCuratedMixTile extends StatelessWidget {
  const HomeCuratedMixTile({
    super.key,
    required this.playlist,
    required this.onTap,
  });

  final CuratedPlaylist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = context.prismSpec;
    return SizedBox(
      width: 168,
      child: Material(
        color: theme.colorScheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PrismRadius.lg),
          side: BorderSide(color: spec.hairline),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(PrismRadius.lg),
          child: Padding(
            padding: const EdgeInsets.all(PrismSpacing.md + 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: spec.accentSoft,
                        borderRadius: BorderRadius.circular(PrismRadius.sm),
                      ),
                      child: Icon(
                        playlist.icon,
                        size: PrismIconSize.sm + 2,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    if (playlist.seasonalTag != null) ...[
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: PrismSpacing.xs + 2,
                          vertical: PrismSpacing.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.15,
                          ),
                          borderRadius: BorderRadius.circular(PrismRadius.xs),
                          border: Border.all(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.3,
                            ),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          playlist.seasonalTag!,
                          style: PrismText.overline(context)?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const Spacer(),
                Text(
                  playlist.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: PrismSpacing.xxs),
                Text(
                  playlist.category,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Prompt tile linking to listening history.
class HomeHistoryPrompt extends StatelessWidget {
  const HomeHistoryPrompt({
    super.key,
    required this.hasHistory,
    required this.onTap,
  });

  final bool hasHistory;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PrismRadius.lg),
        side: BorderSide(color: context.prismSpec.hairline),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PrismRadius.lg),
        child: Padding(
          padding: const EdgeInsets.all(PrismSpacing.lg),
          child: Row(
            children: [
              Icon(
                Icons.history_rounded,
                size: PrismIconSize.lg,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: PrismSpacing.md),
              Expanded(
                child: Text(
                  hasHistory
                      ? 'Open your recently played songs'
                      : 'Your listening history will appear here',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
