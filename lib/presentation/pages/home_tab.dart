import 'dart:async';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/di/injection.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/chart_service.dart';
import '../../core/services/curated_playlists.dart';
import '../../core/services/daily_mix_service.dart';
import '../../core/services/recommendation_service.dart';
import '../../core/services/settings_service.dart';
import '../../domain/entities/album.dart';
import '../../domain/entities/song.dart';
import '../../domain/repositories/music_repository.dart';
import '../blocs/library/library.dart';
import '../blocs/player/player.dart';
import '../theme/prism_theme.dart';
import '../widgets/common/shell_insets.dart';
import '../widgets/home/home_discovery_tiles.dart';
import '../widgets/home/home_hero_card.dart';
import '../widgets/home/home_mood_filter_bar.dart';
import '../widgets/home/home_mood_matcher.dart';
import '../widgets/home/home_pinned_playlists_rail.dart';
import '../widgets/home/home_sections_sheet.dart';
import '../widgets/home/home_smart_rules_rail.dart';
import '../widgets/home/home_top_bar.dart';
import '../widgets/home/prism_update_capsule.dart';
import '../widgets/prism/prism_daily_mix_card.dart';
import '../widgets/prism/prism_media_card.dart';
import '../widgets/prism/prism_section_header.dart';
import '../widgets/prism/prism_skeleton.dart';
import '../widgets/prism/prism_song_tile.dart';
import '../widgets/prism/prism_states.dart';
import 'album_page.dart';
import 'chart_page.dart';
import 'charts_hub_page.dart';
import 'curated_playlist_page.dart';
import 'daily_mix_page.dart';
import 'downloads_page.dart';
import 'genre_browse_page.dart';
import 'liked_songs_page.dart';
import 'recently_played_page.dart';
import 'settings_page.dart';
import 'stats_page.dart';

/// Artwork-led Home surface: calm chrome, artwork carries the colour.
class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab>
    with AutomaticKeepAliveClientMixin {
  final _settings = SettingsService.instance;
  HomeMoodFilter _activeMood = HomeMoodFilter.all;
  List<Song> _songs = const [];
  List<Song> _recommended = const [];
  List<Album> _newAlbums = const [];
  bool _loading = true;
  bool _loadingRecs = false;
  String? _error;
  AppUpdateInfo? _updateInfo;

  (int, String?, int, int, String?)? _dailyMixCacheKey;
  List<DailyMix> _cachedDailyMixes = const [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_loadRecommendations());
    unawaited(_loadNewAlbums());
    unawaited(_checkAppUpdate());
  }

  Future<void> _checkAppUpdate({bool force = false}) async {
    try {
      final info = await AppUpdateService.instance.checkForUpdate(force: force);
      if (mounted) {
        setState(() {
          _updateInfo = (info != null &&
                  info.hasUpdate &&
                  !AppUpdateService.instance.isDismissed(info.latestVersion))
              ? info
              : null;
        });
      }
    } catch (_) {}
  }

  Future<void> _refreshAll() => Future.wait([
        _load(),
        _loadRecommendations(),
        _loadNewAlbums(),
        _checkAppUpdate(force: true),
      ]);

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      await _settings.initialize();
      final result = await getIt<MusicRepository>().getTrending(
        limit: 24,
        region: _settings.countryCode,
      );
      if (!mounted) return;
      result.fold(
        (failure) => setState(() {
          _error = failure.message;
          _loading = false;
        }),
        (songs) => setState(() {
          _songs = songs
              .where((song) => song.duration.inSeconds >= 60)
              .toList();
          _loading = false;
        }),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  /// Personalised picks. Loads independently of trending so a slow
  /// recommendation fetch never blocks the main feed; empty on failure.
  Future<void> _loadRecommendations() async {
    if (mounted) {
      setState(() => _loadingRecs = true);
    }
    try {
      final songs = await getIt<RecommendationService>().getRecommendations(
        limit: 12,
      );
      if (!mounted) return;
      setState(() {
        _recommended = songs;
        _loadingRecs = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingRecs = false);
    }
  }

  Future<void> _loadNewAlbums() async {
    try {
      final result = await getIt<MusicRepository>().getNewReleases(limit: 12);
      if (!mounted) return;
      result.fold(
        (_) {}, // Albums are a bonus rail; silently omit on failure.
        (albums) => setState(() => _newAlbums = albums),
      );
    } catch (_) {}
  }

  void _play(Song song, {int index = 0, List<Song>? queue}) {
    context.read<PlayerBloc>().add(
          PlaySongEvent(song: song, queue: queue ?? _songs, queueIndex: index),
        );
  }

  List<DailyMix> _dailyMixesFor(LibraryState library) {
    final key = (
      library.recentlyPlayed.length,
      library.recentlyPlayed.firstOrNull?.playableId,
      library.likedSongs.length,
      _songs.length,
      _songs.firstOrNull?.playableId,
    );
    if (_dailyMixCacheKey == key) {
      return _cachedDailyMixes;
    }
    _dailyMixCacheKey = key;
    _cachedDailyMixes = DailyMixService.instance.generateDailyMixes(
      history: library.recentlyPlayed,
      likedSongs: library.likedSongs,
      seedTracks: _songs,
    );
    return _cachedDailyMixes;
  }

  String get _recommendationSubtitle =>
      getIt<RecommendationService>().mode == RecommendationMode.discover
          ? 'Discover something new'
          : 'Because of what you play';

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _refreshAll,
        child: CustomScrollView(
          key: const PageStorageKey('prism_home'),
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                PrismSpacing.gutter,
                PrismSpacing.lg,
                PrismSpacing.md,
                0,
              ),
              sliver: SliverToBoxAdapter(
                child: HomeTopBar(
                  onSettings: _openSettings,
                  onCustomize: _openCustomizeSections,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: HomeGreetingHeader(
                showPhase: _settings.isHomeSectionEnabled(
                  HomeSectionId.livingPhase,
                ),
              ),
            ),
            BlocBuilder<LibraryBloc, LibraryState>(
              buildWhen: (prev, curr) =>
                  prev.recentlyPlayed != curr.recentlyPlayed ||
                  prev.likedSongs != curr.likedSongs ||
                  prev.downloads != curr.downloads ||
                  prev.playlists != curr.playlists,
              builder: (context, library) {
                if (_loading) {
                  return SliverMainAxisGroup(
                    slivers: [
                      if (_settings.isHomeSectionEnabled(HomeSectionId.moodChips))
                        SliverPadding(
                          padding: const EdgeInsets.only(
                            top: PrismSpacing.md,
                            bottom: PrismSpacing.xs,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: HomeMoodFilterBar(
                              selected: _activeMood,
                              onSelect: (m) => setState(() => _activeMood = m),
                            ),
                          ),
                        ),
                      if (_settings.isHomeSectionEnabled(HomeSectionId.hero))
                        const SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            PrismSpacing.gutter,
                            PrismSpacing.lg,
                            PrismSpacing.gutter,
                            0,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: _Entrance(
                              child: HomeHeroCard(
                                song: null,
                                isLoading: true,
                                onPlay: null,
                                onShuffle: null,
                              ),
                            ),
                          ),
                        ),
                      const SliverToBoxAdapter(
                        child: PrismSectionHeader(title: 'Recommended for you'),
                      ),
                      const SliverToBoxAdapter(child: PrismRailSkeleton()),
                      const SliverToBoxAdapter(
                        child: PrismSectionHeader(title: 'Trending now'),
                      ),
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: PrismSpacing.gutter,
                          ),
                          child: PrismListSkeleton(count: 4),
                        ),
                      ),
                      SliverPadding(
                        padding: EdgeInsets.only(
                          bottom: ShellInsets.mainShellBottomPadding(context),
                        ),
                      ),
                    ],
                  );
                }

                if (_error != null) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: PrismErrorState(
                      title: 'Could not load home feed',
                      message: _error,
                      onRetry: _load,
                    ),
                  );
                }

                final sectionSlivers = <Widget>[
                  SliverToBoxAdapter(
                    child: ValueListenableBuilder<AppUpdateInfo?>(
                      valueListenable: AppUpdateService.instance.latestUpdate,
                      builder: (context, notifierInfo, _) {
                        final effectiveUpdate = notifierInfo ?? _updateInfo;
                        if (effectiveUpdate == null ||
                            !effectiveUpdate.hasUpdate ||
                            AppUpdateService.instance
                                .isDismissed(effectiveUpdate.latestVersion)) {
                          return const SizedBox.shrink();
                        }
                        return PrismUpdateCapsule(
                          updateInfo: effectiveUpdate,
                          onDismiss: () {
                            AppUpdateService.instance
                                .dismissVersion(effectiveUpdate.latestVersion);
                            setState(() => _updateInfo = null);
                          },
                        );
                      },
                    ),
                  ),
                ];

                for (final sectionId in _settings.homeSectionsOrder) {
                  if (!_settings.isHomeSectionEnabled(sectionId)) continue;
                  final sliver = _buildSectionSliver(sectionId, library);
                  if (sliver != null) {
                    sectionSlivers.add(sliver);
                  }
                }

                return SliverMainAxisGroup(
                  slivers: [
                    ...sectionSlivers,
                    SliverPadding(
                      padding: EdgeInsets.only(
                        bottom: ShellInsets.mainShellBottomPadding(context),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget? _buildSectionSliver(HomeSectionId sectionId, LibraryState library) {
    switch (sectionId) {
      case HomeSectionId.moodChips:
        return SliverPadding(
          padding: const EdgeInsets.only(
            top: PrismSpacing.md,
            bottom: PrismSpacing.xs,
          ),
          sliver: SliverToBoxAdapter(
            child: HomeMoodFilterBar(
              selected: _activeMood,
              onSelect: (mood) => setState(() => _activeMood = mood),
            ),
          ),
        );

      case HomeSectionId.hero:
        final fromHistory = library.recentlyPlayed.isNotEmpty;
        final song = fromHistory
            ? library.recentlyPlayed.first
            : (_songs.isEmpty ? null : _songs.first);
        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: PrismSpacing.gutter),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Entrance(
                  child: HomeHeroCard(
                    song: song,
                    isLoading: false,
                    onPlay: song == null
                        ? null
                        : () {
                            if (fromHistory) {
                              _play(
                                song,
                                queue: library.recentlyPlayed,
                                index: 0,
                              );
                            } else {
                              _play(song, queue: _songs, index: 0);
                            }
                          },
                    onShuffle:
                        (fromHistory ? library.recentlyPlayed : _songs).isEmpty
                            ? null
                            : () {
                                final source = fromHistory
                                    ? library.recentlyPlayed
                                    : _songs;
                                final shuffled = [...source]..shuffle();
                                _play(
                                  shuffled.first,
                                  queue: shuffled,
                                  index: 0,
                                );
                              },
                  ),
                ),
                const SizedBox(height: PrismSpacing.lg),
                HomeQuickAccessStrip(
                  likedCount: library.likedSongs.length,
                  downloadCount: library.downloads.length,
                  onOpenLiked: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const LikedSongsPage()),
                  ),
                  onOpenDownloads: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DownloadsPage()),
                  ),
                  onOpenRecent: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const RecentlyPlayedPage(),
                    ),
                  ),
                  onOpenStats: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const StatsPage()),
                  ),
                ),
              ],
            ),
          ),
        );

      case HomeSectionId.livingPhase:
        // Rendered by the greeting header at the top of the page.
        return null;

      case HomeSectionId.dailyMixes:
        final mixes = _dailyMixesFor(library);
        if (mixes.isEmpty) return null;
        return _sliverSection(
          title: 'Made for you',
          subtitle: 'Made on your phone from what you play',
          child: SizedBox(
            height: 232,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(
                horizontal: PrismSpacing.gutter,
              ),
              scrollDirection: Axis.horizontal,
              itemCount: mixes.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: PrismSpacing.railGap),
              itemBuilder: (context, index) {
                final mix = mixes[index];
                return PrismDailyMixCard(
                  mix: mix,
                  width: 172,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => DailyMixPage(mix: mix)),
                  ),
                );
              },
            ),
          ),
        );

      case HomeSectionId.pinnedPlaylists:
        final pinnedPlaylists = library.playlists
            .where((p) => _settings.pinnedPlaylistIds.contains(p.id))
            .toList();
        if (pinnedPlaylists.isEmpty) return null;
        return SliverToBoxAdapter(
          child: HomePinnedPlaylistsRail(
            pinnedIds: _settings.pinnedPlaylistIds,
          ),
        );

      case HomeSectionId.jumpBackIn:
        final heroSong = library.recentlyPlayed.isNotEmpty
            ? library.recentlyPlayed.first
            : (_songs.isEmpty ? null : _songs.first);
        final continueSongs = library.recentlyPlayed
            .where((s) => s.id != heroSong?.id)
            .take(10)
            .toList();
        if (continueSongs.isEmpty) return null;
        return _sliverSection(
          title: 'Jump back in',
          subtitle: 'Continue listening from your recent tracks',
          child: SizedBox(
            height: 190,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(
                horizontal: PrismSpacing.gutter,
              ),
              scrollDirection: Axis.horizontal,
              itemCount: continueSongs.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: PrismSpacing.railGap),
              itemBuilder: (_, index) {
                final song = continueSongs[index];
                return PrismMediaCard(
                  url: song.thumbnailUrl,
                  title: song.title,
                  subtitle: song.artist,
                  onTap: () {
                    final qIdx = library.recentlyPlayed
                        .indexWhere((s) => s.id == song.id);
                    _play(
                      song,
                      index: qIdx >= 0 ? qIdx : 0,
                      queue: library.recentlyPlayed,
                    );
                  },
                );
              },
            ),
          ),
        );

      case HomeSectionId.recommended:
        if (_loadingRecs) {
          return const SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: PrismSectionHeader(title: 'Recommended for you'),
              ),
              SliverToBoxAdapter(child: PrismRailSkeleton()),
            ],
          );
        }
        final displayRecs = filterSongsByMood(_recommended, _activeMood);
        if (displayRecs.isEmpty) return null;
        return _sliverSection(
          title: 'Recommended for you',
          subtitle: _activeMood != HomeMoodFilter.all
              ? '${_activeMood.label} picks · $_recommendationSubtitle'
              : _recommendationSubtitle,
          child: SizedBox(
            height: 194,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(
                horizontal: PrismSpacing.gutter,
              ),
              scrollDirection: Axis.horizontal,
              itemCount: displayRecs.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: PrismSpacing.railGap),
              itemBuilder: (_, index) {
                final song = displayRecs[index];
                return PrismMediaCard(
                  url: song.thumbnailUrl,
                  title: song.title,
                  subtitle: song.artist,
                  onTap: () => _play(song, index: index, queue: displayRecs),
                );
              },
            ),
          ),
        );

      case HomeSectionId.newAlbums:
        if (_newAlbums.isEmpty) return null;
        return _sliverSection(
          title: 'From your artists',
          subtitle: 'Albums to dig into from your rotation',
          child: SizedBox(
            height: 194,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(
                horizontal: PrismSpacing.gutter,
              ),
              scrollDirection: Axis.horizontal,
              itemCount: _newAlbums.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: PrismSpacing.railGap),
              itemBuilder: (_, index) {
                final album = _newAlbums[index];
                return PrismMediaCard(
                  url: album.thumbnails.high ??
                      album.thumbnails.medium ??
                      '',
                  title: album.title,
                  subtitle: album.artist,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => AlbumPage(album: album)),
                  ),
                );
              },
            ),
          ),
        );

      case HomeSectionId.trending:
        final fromHistory = library.recentlyPlayed.isNotEmpty;
        final startIndex = fromHistory ? 0 : 1;
        final displayTrending = _songs.skip(startIndex).take(8).toList();
        if (displayTrending.isEmpty) return null;
        return _sliverSection(
          title: 'Trending now',
          subtitle: 'Trending in ${_settings.selectedCountry.name}',
          actionLabel: 'Refresh',
          onAction: _load,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: PrismSpacing.md),
            child: Column(
              children: [
                for (var i = 0; i < displayTrending.length; i++)
                  PrismSongTile(
                    song: displayTrending[i],
                    index: startIndex + i,
                    numbered: true,
                    onTap: () => _play(displayTrending[i], index: startIndex + i),
                  ),
              ],
            ),
          ),
        );

      case HomeSectionId.charts:
        final charts = ChartService.getAvailableCharts(
          _settings.countryCode,
          _settings.selectedCountry.name,
          preferredLanguages: _settings.preferredLanguages,
        );
        final featuredCharts = <ChartDefinition>[];
        for (final source in ChartSource.values) {
          final match = charts.where((c) => c.source == source).firstOrNull;
          if (match != null) featuredCharts.add(match);
        }
        return _sliverSection(
          title: 'Top charts',
          subtitle: 'What everyone is playing',
          actionLabel: 'See all',
          onAction: _openCharts,
          child: SizedBox(
            height: 150,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(
                horizontal: PrismSpacing.gutter,
              ),
              scrollDirection: Axis.horizontal,
              itemCount: featuredCharts.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: PrismSpacing.railGap),
              itemBuilder: (context, index) {
                final chart = featuredCharts[index];
                return HomeChartCoverTile(
                  chart: chart,
                  accent: switch (chart.source) {
                    ChartSource.appleMusic => PrismColors.brandApple,
                    ChartSource.spotify => PrismColors.brandSpotify,
                    ChartSource.youtube => PrismColors.brandYouTube,
                    ChartSource.billboard => PrismColors.brandBillboard,
                    ChartSource.kworb => PrismColors.dataTeal,
                  },
                  onTap: () => _pushChart(chart),
                );
              },
            ),
          ),
        );

      case HomeSectionId.likedThisMonth:
        return const SliverToBoxAdapter(
          child: HomeLikedThisMonthRail(),
        );

      case HomeSectionId.unplayedDownloads:
        return const SliverToBoxAdapter(
          child: HomeUnplayedDownloadsRail(),
        );

      case HomeSectionId.curatedMoods:
        final curated = filterCuratedPlaylistsByMood(
          CuratedPlaylists.all,
          _activeMood,
        );
        if (curated.isEmpty) return null;
        return _sliverSection(
          title: 'Made for your mood',
          subtitle: _activeMood != HomeMoodFilter.all
              ? '${_activeMood.label} mixes'
              : 'Start a mix and keep it moving',
          actionLabel: 'Browse all',
          onAction: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const GenreBrowsePage()),
          ),
          child: SizedBox(
            height: 116,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(
                horizontal: PrismSpacing.gutter,
              ),
              scrollDirection: Axis.horizontal,
              itemCount: curated.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: PrismSpacing.railGap),
              itemBuilder: (context, index) {
                final playlist = curated[index];
                return HomeCuratedMixTile(
                  playlist: playlist,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => CuratedPlaylistPage(playlist: playlist),
                    ),
                  ),
                );
              },
            ),
          ),
        );

      case HomeSectionId.historyPrompt:
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            PrismSpacing.gutter,
            PrismSpacing.xl,
            PrismSpacing.gutter,
            PrismSpacing.xxxl,
          ),
          sliver: SliverToBoxAdapter(
            child: HomeHistoryPrompt(
              hasHistory: library.recentlyPlayed.isNotEmpty,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RecentlyPlayedPage()),
              ),
            ),
          ),
        );
    }
  }

  void _pushChart(ChartDefinition chart) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ChartPage(chart: chart)),
    );
  }

  void _openCharts() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ChartsHubPage()),
    );
  }

  SliverPadding _sliverSection({
    required String title,
    required Widget child,
    String? subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      SliverPadding(
        padding: const EdgeInsets.only(top: PrismSpacing.sm),
        sliver: SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: PrismSectionHeader(
                title: title,
                actionLabel: actionLabel,
                onAction: onAction,
              ),
            ),
            if (subtitle != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    PrismSpacing.gutter,
                    0,
                    PrismSpacing.gutter,
                    PrismSpacing.md,
                  ),
                  child: Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
              )
            else
              const SliverToBoxAdapter(child: SizedBox(height: PrismSpacing.xxs)),
            SliverToBoxAdapter(child: child),
          ],
        ),
      );

  Future<void> _openSettings() async {
    final prevCountry = _settings.countryCode;
    final prevLangs = List<String>.from(_settings.preferredLanguages);
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsPage()),
    );
    if (!mounted) return;
    final regionChanged = _settings.countryCode != prevCountry ||
        prevLangs.join(',') != _settings.preferredLanguages.join(',');
    setState(() {});
    if (regionChanged) {
      unawaited(_load());
    }
  }

  void _openCustomizeSections() {
    HomeSectionsCustomizerSheet.show(
      context,
      onChanged: () => setState(() {}),
    );
  }
}

class _Entrance extends StatelessWidget {
  const _Entrance({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: PrismMotion.slowOf(context),
      curve: PrismMotion.curve,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
