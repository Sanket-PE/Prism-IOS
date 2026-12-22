import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/services/chart_service.dart';
import '../../domain/entities/song.dart';
import '../blocs/player/player.dart';
import '../theme/prism_theme.dart';
import '../widgets/common/bouncing_tap_widget.dart';
import '../widgets/player/mini_player.dart';
import '../widgets/prism/prism_artwork.dart';
import '../widgets/prism/prism_chart_chip.dart';
import '../widgets/prism/prism_skeleton.dart';
import '../widgets/prism/prism_song_tile.dart';
import '../widgets/prism/prism_states.dart';

/// Full-fidelity Chart page featuring an atmospheric hero header, real
/// freshness/date metadata, Top-3 podium, in-chart search, and ranked tracks.
class ChartPage extends StatefulWidget {
  const ChartPage({super.key, required this.chart});
  final ChartDefinition chart;

  @override
  State<ChartPage> createState() => _ChartPageState();
}

class _ChartPageState extends State<ChartPage> {
  List<Song> _songs = const [];
  DateTime? _fetchedAt;
  String? _chartDate;
  String? _sourceLabel;
  bool _isStale = false;
  bool _loading = true;
  String? _error;

  bool _searchVisible = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  StreamSubscription<String>? _updatesSub;

  bool get _isFiltering => _searchQuery.trim().isNotEmpty;
  bool get _hasPodium => !_isFiltering && _songs.length >= 3;
  int get _listRankOffset => _hasPodium ? 3 : 0;

  List<({int rank, Song song})> get _visibleListEntries {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) {
      return [
        for (var i = _listRankOffset; i < _songs.length; i++)
          (rank: i + 1, song: _songs[i]),
      ];
    }
    return [
      for (var i = 0; i < _songs.length; i++)
        if (_songs[i].title.toLowerCase().contains(q) ||
            _songs[i].artist.toLowerCase().contains(q))
          (rank: i + 1, song: _songs[i]),
    ];
  }

  Color _getPlatformAccent(ChartSource source) {
    return switch (source) {
      ChartSource.appleMusic => PrismColors.brandApple,
      ChartSource.spotify => PrismColors.brandSpotify,
      ChartSource.youtube => PrismColors.brandYouTube,
      ChartSource.billboard => PrismColors.brandBillboard,
      ChartSource.kworb => PrismColors.dataTeal,
    };
  }

  @override
  void initState() {
    super.initState();
    _load();
    _updatesSub = ChartService.instance.updates.listen((id) {
      if (id == widget.chart.id && mounted) {
        final cached = ChartService.instance.peekCachedChart(widget.chart);
        if (cached != null) {
          setState(() {
            _songs = cached.songs;
            _fetchedAt = cached.fetchedAt;
            _chartDate = cached.chartDate;
            _sourceLabel = cached.sourceLabel;
            _isStale = cached.isStale;
            _loading = false;
            _error = null;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _updatesSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (_songs.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await ChartService.instance.getChartResult(
        widget.chart,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _songs = result.songs;
        _fetchedAt = result.fetchedAt;
        _chartDate = result.chartDate;
        _sourceLabel = result.sourceLabel;
        _isStale = result.isStale;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void _play(int songIndex) {
    if (songIndex < 0 || songIndex >= _songs.length) return;
    context.read<PlayerBloc>().add(
          PlaySongEvent(
            song: _songs[songIndex],
            queue: _songs,
            queueIndex: songIndex,
          ),
        );
  }

  void _playShuffled() {
    if (_songs.isEmpty) return;
    final shuffled = [..._songs]..shuffle();
    context.read<PlayerBloc>().add(
          PlaySongEvent(song: shuffled.first, queue: shuffled, queueIndex: 0),
        );
  }

  String _formatFreshness() {
    final parts = <String>[];
    if (_isStale) {
      parts.add('Cached (Offline)');
    } else if (_fetchedAt != null) {
      final diff = DateTime.now().difference(_fetchedAt!);
      if (diff.inMinutes < 1) {
        parts.add('Updated just now');
      } else if (diff.inHours < 1) {
        parts.add('Updated ${diff.inMinutes}m ago');
      } else {
        parts.add('Updated ${diff.inHours}h ago');
      }
    }
    if (_chartDate != null && _chartDate!.isNotEmpty) {
      parts.add(_chartDate!);
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = context.prismSpec;
    final platformAccent = _getPlatformAccent(widget.chart.source);
    final entries = _visibleListEntries;

    return Scaffold(
      bottomNavigationBar: const PrismPersistentMiniPlayer(),
      appBar: AppBar(
        title: Text(
          widget.chart.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        actions: [
          if (_songs.isNotEmpty)
            IconButton(
              tooltip: 'Filter chart',
              onPressed: () {
                setState(() {
                  _searchVisible = !_searchVisible;
                  if (!_searchVisible) {
                    _searchQuery = '';
                    _searchController.clear();
                  }
                });
              },
              icon: Icon(
                _searchVisible ? Icons.close_rounded : Icons.search_rounded,
              ),
            ),
          if (_songs.isNotEmpty)
            IconButton(
              tooltip: 'Play chart',
              onPressed: () => _play(0),
              icon: const Icon(Icons.play_arrow_rounded),
            ),
        ],
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: PrismListSkeleton(count: 8),
            )
          : _error != null
              ? PrismErrorState(
                  message: _error,
                  onRetry: () => _load(forceRefresh: true),
                )
              : _songs.isEmpty
                  ? const PrismEmptyState(
                      icon: Icons.bar_chart_rounded,
                      message: 'No chart songs are available right now.',
                    )
                  : RefreshIndicator(
                      onRefresh: () => _load(forceRefresh: true),
                      color: platformAccent,
                      child: CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        slivers: [
                          // ── Atmospheric Hero Header ─────────────────────
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                PrismSpacing.gutter,
                                PrismSpacing.xs,
                                PrismSpacing.gutter,
                                PrismSpacing.md,
                              ),
                              child: ClipRRect(
                                borderRadius:
                                    BorderRadius.circular(PrismRadius.xl),
                                child: Stack(
                                  children: [
                                    if (_songs.first.thumbnailUrl.isNotEmpty)
                                      Positioned.fill(
                                        child: ImageFiltered(
                                          imageFilter: ImageFilter.blur(
                                            sigmaX: 28,
                                            sigmaY: 28,
                                          ),
                                          child: Opacity(
                                            opacity: 0.24,
                                            child: PrismArtwork(
                                              url: _songs.first.thumbnailUrl,
                                              type: ArtworkType.album,
                                            ),
                                          ),
                                        ),
                                      ),
                                    Container(
                                      padding: const EdgeInsets.all(18),
                                      decoration: BoxDecoration(
                                        color: theme
                                            .colorScheme.surfaceContainer
                                            .withValues(alpha: 0.82),
                                        borderRadius: BorderRadius.circular(
                                          PrismRadius.xl,
                                        ),
                                        border: Border.all(
                                          color: platformAccent.withValues(
                                            alpha: 0.3,
                                          ),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  PrismRadius.md,
                                                ),
                                                child: SizedBox(
                                                  width: 96,
                                                  height: 96,
                                                  child: _songs
                                                          .first
                                                          .thumbnailUrl
                                                          .isNotEmpty
                                                      ? PrismArtwork(
                                                          url: _songs.first
                                                              .thumbnailUrl,
                                                          width: 96,
                                                          height: 96,
                                                          type:
                                                              ArtworkType.album,
                                                        )
                                                      : PrismChartChip(
                                                          type: widget
                                                              .chart.iconType,
                                                          size: 96,
                                                        ),
                                                ),
                                              ),
                                              const SizedBox(width: 14),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 8,
                                                            vertical: 3,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            color:
                                                                platformAccent
                                                                    .withValues(
                                                              alpha: 0.16,
                                                            ),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                              PrismRadius.pill,
                                                            ),
                                                          ),
                                                          child: Text(
                                                            chartSourceLabel(
                                                              widget
                                                                  .chart.source,
                                                            ),
                                                            style: PrismText
                                                                .overline(
                                                              context,
                                                            )?.copyWith(
                                                              color:
                                                                  platformAccent,
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            width: 8),
                                                        Text(
                                                          '${_songs.length} songs',
                                                          style: PrismText
                                                              .tabular(
                                                            theme.textTheme
                                                                .labelSmall
                                                                ?.copyWith(
                                                              color: theme
                                                                  .colorScheme
                                                                  .onSurfaceVariant,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 6),
                                                    Text(
                                                      widget.chart.name,
                                                      style: theme
                                                          .textTheme.titleLarge,
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      widget.chart.description,
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: theme
                                                          .textTheme.bodySmall
                                                          ?.copyWith(
                                                        color: theme.colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              color: platformAccent.withValues(
                                                alpha: 0.08,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                PrismRadius.sm,
                                              ),
                                              border: Border.all(
                                                color: platformAccent
                                                    .withValues(alpha: 0.2),
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  _isStale
                                                      ? Icons
                                                          .offline_pin_rounded
                                                      : Icons.verified_rounded,
                                                  size: 15,
                                                  color: _isStale
                                                      ? spec.warning
                                                      : platformAccent,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        _formatFreshness()
                                                                .isNotEmpty
                                                            ? _formatFreshness()
                                                            : 'Live Official Chart',
                                                        style: PrismText
                                                            .overline(
                                                          context,
                                                        )?.copyWith(
                                                          color: _isStale
                                                              ? spec.warning
                                                              : platformAccent,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        _sourceLabel ??
                                                            widget.chart
                                                                .provenance ??
                                                            'Verified live chart feed',
                                                        style: theme.textTheme
                                                            .labelSmall
                                                            ?.copyWith(
                                                          color: theme
                                                              .colorScheme
                                                              .onSurface,
                                                          height: 1.25,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 14),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: FilledButton.icon(
                                                  style:
                                                      FilledButton.styleFrom(
                                                    backgroundColor:
                                                        platformAccent,
                                                    foregroundColor:
                                                        PrismColors.onColor(
                                                      platformAccent,
                                                    ),
                                                  ),
                                                  onPressed: () => _play(0),
                                                  icon: const Icon(
                                                    Icons.play_arrow_rounded,
                                                  ),
                                                  label: const Text('Play all'),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              IconButton.filledTonal(
                                                tooltip: 'Shuffle Play',
                                                onPressed: _playShuffled,
                                                icon: const Icon(
                                                  Icons.shuffle_rounded,
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (_searchVisible) ...[
                                            const SizedBox(height: 12),
                                            TextField(
                                              controller: _searchController,
                                              autofocus: true,
                                              decoration: InputDecoration(
                                                hintText:
                                                    'Filter songs or artists...',
                                                prefixIcon: const Icon(
                                                  Icons.search_rounded,
                                                  size: 20,
                                                ),
                                                isDense: true,
                                                filled: true,
                                                fillColor: theme.colorScheme
                                                    .surfaceContainerHigh,
                                                border: OutlineInputBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                    PrismRadius.md,
                                                  ),
                                                  borderSide: BorderSide.none,
                                                ),
                                              ),
                                              onChanged: (v) => setState(
                                                  () => _searchQuery = v),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // ── Top-3 Podium ────────────────────────────────
                          if (_hasPodium)
                            SliverToBoxAdapter(
                              child: SizedBox(
                                height: 224,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  physics: const BouncingScrollPhysics(),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: PrismSpacing.gutter,
                                  ),
                                  itemCount: 3,
                                  separatorBuilder: (_, __) => const SizedBox(
                                      width: PrismSpacing.railGap),
                                  itemBuilder: (context, index) {
                                    final song = _songs[index];
                                    return BlocBuilder<PlayerBloc, PlayerState>(
                                      buildWhen: (prev, curr) =>
                                          (prev.currentSong?.id == song.id) !=
                                          (curr.currentSong?.id == song.id),
                                      builder: (context, playerState) {
                                        return _PodiumCard(
                                          song: song,
                                          rank: index + 1,
                                          accent: platformAccent,
                                          isPlaying:
                                              playerState.currentSong?.id ==
                                                  song.id,
                                          onTap: () => _play(index),
                                        );
                                      },
                                    );
                                  },
                                ),
                              ),
                            ),

                          // ── Ranked List (#4..#100 or Filtered) ──────────
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
                            sliver: SliverList.builder(
                              itemCount: entries.length,
                              itemBuilder: (context, index) {
                                final entry = entries[index];
                                final song = entry.song;
                                final rank = entry.rank;
                                final songIndex = rank - 1;

                                return BlocBuilder<PlayerBloc, PlayerState>(
                                  buildWhen: (prev, curr) =>
                                      (prev.currentSong?.id == song.id) !=
                                          (curr.currentSong?.id == song.id) ||
                                      (prev.isPlaying != curr.isPlaying &&
                                          curr.currentSong?.id == song.id),
                                  builder: (context, playerState) {
                                    return Row(
                                      children: [
                                        _buildRankBadge(
                                          theme,
                                          rank,
                                          platformAccent,
                                          song,
                                        ),
                                        Expanded(
                                          child: PrismSongTile(
                                            song: song,
                                            numbered: false,
                                            showOverflowAction: true,
                                            isPlaying:
                                                playerState.currentSong?.id ==
                                                    song.id,
                                            isPlayingPaused:
                                                !playerState.isPlaying,
                                            onTap: () => _play(songIndex),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
    );
  }

  Widget _buildRankBadge(
      ThemeData theme, int rank, Color accent, Song song) {
    Color badgeColor;
    Color textColor;

    if (rank == 1) {
      badgeColor = PrismColors.medalGold;
      textColor = PrismColors.onColor(badgeColor);
    } else if (rank == 2) {
      badgeColor = PrismColors.medalSilver;
      textColor = PrismColors.onColor(badgeColor);
    } else if (rank == 3) {
      badgeColor = PrismColors.medalBronze;
      textColor = PrismColors.onColor(badgeColor);
    } else {
      badgeColor = Colors.transparent;
      textColor = theme.colorScheme.onSurfaceVariant;
    }

    Widget? deltaWidget;
    final spec = context.prismSpec;
    final reason = song.recommendationReason ?? '';
    if (reason.contains('▲')) {
      final delta = RegExp(r'▲\s*(\d*)').firstMatch(reason)?.group(1);
      deltaWidget = Text(
        '▲${delta != null && delta.isNotEmpty ? ' $delta' : ''}',
        style: PrismText.tabular(
          PrismText.overline(context)?.copyWith(
            fontSize: 9,
            color: spec.success,
          ),
        ),
      );
    } else if (reason.contains('▼')) {
      final delta = RegExp(r'▼\s*(\d*)').firstMatch(reason)?.group(1);
      deltaWidget = Text(
        '▼${delta != null && delta.isNotEmpty ? ' $delta' : ''}',
        style: PrismText.tabular(
          PrismText.overline(context)?.copyWith(
            fontSize: 9,
            color: theme.colorScheme.error,
          ),
        ),
      );
    } else if (reason.contains('● NEW')) {
      deltaWidget = Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
        decoration: BoxDecoration(
          color: PrismColors.dataViolet.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(PrismRadius.xs),
        ),
        child: Text(
          'NEW',
          style: PrismText.overline(context)?.copyWith(
            fontSize: 8,
            color: PrismColors.dataViolet,
          ),
        ),
      );
    } else if (reason.contains('→')) {
      deltaWidget = Text(
        '→',
        style: PrismText.overline(context)?.copyWith(
          fontSize: 10,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Container(
      width: 44,
      padding: const EdgeInsets.only(left: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          rank <= 3
              ? Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: badgeColor.withValues(alpha: 0.35),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      '$rank',
                      style: PrismText.tabular(
                        PrismText.overline(context)?.copyWith(
                          fontSize: 11,
                          color: textColor,
                        ),
                      ),
                    ),
                  ),
                )
              : Text(
                  '$rank',
                  textAlign: TextAlign.center,
                  style: PrismText.tabular(
                    theme.textTheme.labelMedium?.copyWith(
                      color: textColor,
                    ),
                  ),
                ),
          if (deltaWidget != null) ...[
            const SizedBox(height: 2),
            deltaWidget,
          ],
        ],
      ),
    );
  }
}

/// Top-3 card: big artwork, medal overlay, active-playing ring, title & artist.
class _PodiumCard extends StatelessWidget {
  const _PodiumCard({
    required this.song,
    required this.rank,
    required this.accent,
    required this.isPlaying,
    required this.onTap,
  });

  final Song song;
  final int rank;
  final Color accent;
  final bool isPlaying;
  final VoidCallback onTap;

  Color get _medalColor => switch (rank) {
        1 => PrismColors.medalGold,
        2 => PrismColors.medalSilver,
        _ => PrismColors.medalBronze,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final medalColor = _medalColor;
    return BouncingTapWidget(
      onTap: onTap,
      child: SizedBox(
        width: 160,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: isPlaying
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(PrismRadius.lg),
                      border: Border.all(color: accent, width: 2),
                    )
                  : null,
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(PrismRadius.lg),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: PrismArtwork(
                        url: song.thumbnailUrl,
                        type: ArtworkType.song,
                      ),
                    ),
                  ),
                  Positioned(
                    left: PrismSpacing.sm,
                    top: PrismSpacing.sm,
                    child: Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: medalColor,
                        shape: BoxShape.circle,
                        boxShadow: const [
                          BoxShadow(
                            color: PrismColors.scrim,
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        '$rank',
                        style: PrismText.overline(context)?.copyWith(
                          fontSize: 12,
                          color: PrismColors.onColor(medalColor),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: PrismSpacing.sm,
                    top: PrismSpacing.sm,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: PrismSpacing.xs + 2,
                        vertical: PrismSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: isPlaying ? accent : PrismColors.scrim,
                        borderRadius: BorderRadius.circular(PrismRadius.xs),
                      ),
                      child: Icon(
                        isPlaying
                            ? Icons.graphic_eq_rounded
                            : Icons.play_arrow_rounded,
                        size: PrismIconSize.sm,
                        color: isPlaying
                            ? PrismColors.onColor(accent)
                            : PrismColors.onScrim,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: PrismSpacing.sm + 2),
            Text(
              song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                color: isPlaying ? accent : null,
              ),
            ),
            const SizedBox(height: PrismSpacing.xxs + 1),
            Row(
              children: [
                Icon(
                  Icons.verified_rounded,
                  size: PrismIconSize.xs - 2,
                  color: accent,
                ),
                const SizedBox(width: PrismSpacing.xs),
                Expanded(
                  child: Text(
                    song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
