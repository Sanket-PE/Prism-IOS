import 'dart:async';
import 'dart:collection';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:prism_music/core/utils/palette_generator.dart';

import '../../core/services/settings_service.dart';
import '../../core/services/visualizer_service.dart';
import '../../core/services/cast_service.dart';
import '../../core/utils/ios_support.dart';
import '../../domain/entities/song.dart';
import '../blocs/player/player_bloc.dart';
import '../blocs/player/player_event.dart';
import '../blocs/player/player_state.dart';
import '../theme/prism_theme.dart';
import '../widgets/common/adaptive_layout.dart';
import '../widgets/common/prism_streaming_error_banner.dart';
import '../widgets/dialogs/cast_device_picker_dialog.dart';
import '../widgets/player/audio_visualizer_widget.dart';
import '../widgets/player/layouts/canvas_player_layout.dart';
import '../widgets/player/layouts/cassette_player_layout.dart';
import '../widgets/player/layouts/classic_player_layout.dart';
import '../widgets/player/layouts/full_bleed_player_layout.dart';
import '../widgets/player/layouts/glass_player_layout.dart';
import '../widgets/player/layouts/karaoke_player_layout.dart';
import '../widgets/player/layouts/landscape_player_layout.dart';
import '../widgets/player/layouts/studio_player_layout.dart';
import '../widgets/player/layouts/vinyl_player_layout.dart';
import '../widgets/player/player_action_bar.dart';
import '../widgets/player/player_ambient_background.dart';
import '../widgets/player/player_artwork_section.dart';
import '../widgets/player/player_controls_section.dart';
import '../widgets/player/player_lyrics_sheet.dart';
import '../widgets/player/player_metadata_row.dart';
import '../widgets/player/player_sheets.dart';
import '../widgets/player/player_slider_widget.dart';
import '../widgets/prism/prism_sheet.dart';
import '../widgets/prism/prism_states.dart';
import 'artist_page.dart';

// Export for backward compatibility with existing tests
export '../widgets/player/layouts/vinyl_player_layout.dart'
    show AudiophileTonearm, VinylPlayerLayout;
export '../widgets/player/layouts/classic_player_layout.dart'
    show ClassicPlayerLayout;
export '../widgets/player/layouts/full_bleed_player_layout.dart'
    show FullBleedPlayerLayout;
export '../widgets/player/layouts/glass_player_layout.dart'
    show GlassPlayerLayout;
export '../widgets/player/layouts/karaoke_player_layout.dart'
    show KaraokePlayerLayout;
export '../widgets/player/layouts/landscape_player_layout.dart'
    show LandscapePlayerLayout;
export '../widgets/player/layouts/studio_player_layout.dart'
    show StudioPlayerLayout;
export '../widgets/player/player_action_bar.dart';
export '../widgets/player/player_ambient_background.dart';
export '../widgets/player/player_artwork_section.dart';
export '../widgets/player/player_controls_section.dart';
export '../widgets/player/player_metadata_row.dart';
export '../widgets/player/player_sheets.dart';
export '../widgets/player/player_slider_widget.dart';

/// Full-screen immersive player. Artwork colour drives the ambient
/// background; controls stay quiet and centred.
class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key});

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  static const int _maxPaletteCacheEntries = 60;
  static final LinkedHashMap<String, Color?> _paletteCache =
      LinkedHashMap<String, Color?>();
  Color? _dominantColor;
  bool _showLyrics = false;
  String? _lastSongId;
  int _colorExtractionGen = 0;
  double _dragOffsetY = 0.0;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    final currentSong = context.read<PlayerBloc>().state.currentSong;
    if (currentSong != null) {
      unawaited(_extractDominantColor(currentSong));
    }
  }

  @override
  void dispose() {
    final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    final isTabletDevice = view != null &&
        (view.physicalSize.shortestSide / (view.devicePixelRatio > 0 ? view.devicePixelRatio : 1)) >= 600.0;
    if (!isTabletDevice) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
    super.dispose();
  }

  void _openArtistPage(String artistName) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ArtistPage(artistName: artistName)),
    );
  }

  Future<void> _extractDominantColor(Song song) async {
    final songId = song.playableId;
    if (songId == _lastSongId) return;
    _lastSongId = songId;

    if (_paletteCache.containsKey(songId)) {
      final cached = _paletteCache.remove(songId);
      _paletteCache[songId] = cached;
      if (mounted) setState(() => _dominantColor = cached);
      return;
    }

    final imageUrl = song.thumbnailUrl;
    if (imageUrl.isEmpty) {
      if (mounted) setState(() => _dominantColor = null);
      return;
    }

    final gen = ++_colorExtractionGen;
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        CachedNetworkImageProvider(imageUrl),
      );
      if (!mounted || gen != _colorExtractionGen) return;
      final extracted = palette.dominantColor?.color ??
          palette.vibrantColor?.color ??
          palette.mutedColor?.color;
      if (_paletteCache.length >= _maxPaletteCacheEntries) {
        _paletteCache.remove(_paletteCache.keys.first);
      }
      _paletteCache[songId] = extracted;
      setState(() => _dominantColor = extracted);
    } catch (_) {
      if (mounted && gen == _colorExtractionGen) {
        setState(() => _dominantColor = null);
      }
    }
  }

  Color _effectiveAccent(ThemeData theme) {
    final raw = _dominantColor;
    if (raw == null) return theme.colorScheme.primary;
    return PaletteColor.ensureAccessibleForeground(
      raw,
      theme.colorScheme.surface,
      minContrast: 4.5,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<PlayerBloc, PlayerState>(
      listenWhen: (prev, curr) =>
          prev.currentSong?.playableId != curr.currentSong?.playableId ||
          (curr.playbackNotification != null &&
              curr.playbackNotification != prev.playbackNotification),
      listener: (context, state) {
        if (state.playbackNotification != null) {
          showPrismToast(context, state.playbackNotification!);
        }
        if (state.currentSong != null) {
          unawaited(_extractDominantColor(state.currentSong!));
        }
      },
      buildWhen: (prev, curr) {
        return prev.currentSong?.playableId != curr.currentSong?.playableId ||
            prev.status != curr.status ||
            prev.loadingStage != curr.loadingStage ||
            prev.isVideoMode != curr.isVideoMode ||
            prev.videoStreamInfo != curr.videoStreamInfo ||
            prev.isVideoBuffering != curr.isVideoBuffering ||
            prev.isCrossfading != curr.isCrossfading ||
            prev.currentStreamInfo != curr.currentStreamInfo ||
            prev.errorMessage != curr.errorMessage ||
            prev.hasVideoAvailable != curr.hasVideoAvailable ||
            prev.audioQuality != curr.audioQuality ||
            prev.repeatMode != curr.repeatMode ||
            prev.isShuffleEnabled != curr.isShuffleEnabled ||
            prev.playbackSpeed != curr.playbackSpeed ||
            prev.sleepTimerEnd != curr.sleepTimerEnd ||
            prev.sleepTimerEndOfTrack != curr.sleepTimerEndOfTrack;
      },
      builder: (context, state) {
        final song = state.currentSong;
        if (song == null) {
          return Scaffold(
            body: SafeArea(
              child: Stack(
                children: [
                  const PrismEmptyState(
                    icon: Icons.music_note_rounded,
                    message: 'No song playing',
                  ),
                  Positioned(
                    top: PrismSpacing.xs,
                    left: PrismSpacing.xs,
                    child: IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Close',
                      icon: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: PrismIconSize.lg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final theme = Theme.of(context);
        final isTablet = MediaQuery.sizeOf(context).width > 600;
        final style = SettingsService.instance.playerUiStyle;

        return Scaffold(
          extendBodyBehindAppBar: true,
          body: Stack(
            children: [
              RepaintBoundary(
                child: PlayerAmbientBackground(
                  dominantColor: _dominantColor,
                  isPlaying: state.status == PlayerStatus.playing,
                ),
              ),
              AnimatedContainer(
                duration: _dragOffsetY == 0
                    ? PrismMotion.fastOf(context)
                    : Duration.zero,
                curve: PrismMotion.curve,
                transform: Matrix4.translationValues(0, _dragOffsetY, 0),
                child: SafeArea(
                  child: Column(
                    children: [
                      _buildHeader(context, theme, song),
                      if (state.errorMessage != null &&
                          state.status == PlayerStatus.error)
                        _buildErrorBanner(context, theme, song, state),
                      ..._buildLayoutBody(context, theme, song, state, style, isTablet),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildLayoutBody(
    BuildContext context,
    ThemeData theme,
    Song song,
    PlayerState state,
    PlayerUiStyle style,
    bool isTablet,
  ) {
    void onToggleLyrics() => setState(() => _showLyrics = !_showLyrics);
    void onProvenanceTap() => showPlayerStreamDetailsSheet(
          context,
          song,
          state.currentStreamInfo,
        );

    if (AdaptiveBreakpoints.isLandscape(context) ||
        (AdaptiveBreakpoints.isTablet(context) &&
            MediaQuery.sizeOf(context).aspectRatio > 1.1)) {
      return [
        Expanded(
          child: LandscapePlayerLayout(
            song: song,
            state: state,
            dominantColor: _dominantColor,
            showLyrics: _showLyrics,
            onToggleLyrics: onToggleLyrics,
            onArtistTap: _openArtistPage,
            onProvenanceTap: onProvenanceTap,
          ),
        ),
      ];
    }

    switch (style) {
      case PlayerUiStyle.classic:
        return [
          Expanded(
            child: ClassicPlayerLayout(
              song: song,
              state: state,
              showLyrics: _showLyrics,
              onToggleLyrics: onToggleLyrics,
              onArtistTap: _openArtistPage,
              onProvenanceTap: onProvenanceTap,
            ),
          ),
        ];
      case PlayerUiStyle.vinyl:
        return [
          Expanded(
            child: VinylPlayerLayout(
              song: song,
              state: state,
              showLyrics: _showLyrics,
              onToggleLyrics: onToggleLyrics,
              onArtistTap: _openArtistPage,
              onProvenanceTap: onProvenanceTap,
            ),
          ),
        ];
      case PlayerUiStyle.glass:
        return [
          Expanded(
            child: GlassPlayerLayout(
              song: song,
              state: state,
              dominantColor: _dominantColor,
              showLyrics: _showLyrics,
              onToggleLyrics: onToggleLyrics,
              onArtistTap: _openArtistPage,
              onProvenanceTap: onProvenanceTap,
            ),
          ),
        ];
      case PlayerUiStyle.fullBleed:
        return [
          Expanded(
            child: FullBleedPlayerLayout(
              song: song,
              state: state,
              dominantColor: _dominantColor,
              showLyrics: _showLyrics,
              onToggleLyrics: onToggleLyrics,
              onArtistTap: _openArtistPage,
              onProvenanceTap: onProvenanceTap,
            ),
          ),
        ];
      case PlayerUiStyle.studio:
        return [
          Expanded(
            child: StudioPlayerLayout(
              song: song,
              state: state,
              dominantColor: _dominantColor,
              showLyrics: _showLyrics,
              onToggleLyrics: onToggleLyrics,
              onArtistTap: _openArtistPage,
              onProvenanceTap: onProvenanceTap,
            ),
          ),
        ];
      case PlayerUiStyle.karaoke:
        return [
          Expanded(
            child: KaraokePlayerLayout(
              song: song,
              state: state,
              dominantColor: _dominantColor,
              lyricsText: null,
              onExitKaraoke: () async {
                await SettingsService.instance
                    .setPlayerUiStyle(PlayerUiStyle.modern);
                if (mounted) setState(() {});
              },
            ),
          ),
        ];
      case PlayerUiStyle.canvas:
        return [
          Expanded(
            child: CanvasPlayerLayout(
              song: song,
              state: state,
              dominantColor: _dominantColor,
              showLyrics: _showLyrics,
              onToggleLyrics: onToggleLyrics,
              onArtistTap: _openArtistPage,
              onProvenanceTap: onProvenanceTap,
            ),
          ),
        ];
      case PlayerUiStyle.cassette:
        return [
          Expanded(
            child: CassettePlayerLayout(
              song: song,
              state: state,
              dominantColor: _dominantColor,
              showLyrics: _showLyrics,
              onToggleLyrics: onToggleLyrics,
              onArtistTap: _openArtistPage,
              onProvenanceTap: onProvenanceTap,
            ),
          ),
        ];
      case PlayerUiStyle.modern:
        final accent = _effectiveAccent(theme);
        return [
          Expanded(
            child: AnimatedSwitcher(
              duration: PrismMotion.baseOf(context),
              child: _showLyrics
                  ? PlayerLyricsView(
                      key: ValueKey('lyrics_${song.id}'),
                      song: song,
                    )
                  : SingleChildScrollView(
                      key: const ValueKey('artwork'),
                      physics: const BouncingScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: 0,
                          maxWidth: isTablet ? 500 : double.infinity,
                        ),
                        child: Column(
                          children: [
                            const SizedBox(height: 12),
                            RepaintBoundary(
                              child: PlayerArtworkSection(
                                song: song,
                                dominantColor: _dominantColor,
                                loadingStage: state.loadingStage,
                              ),
                            ),
                            const SizedBox(height: 28),
                            PlayerMetadataRow(
                              song: song,
                              streamInfo: state.currentStreamInfo,
                              onArtistTap: _openArtistPage,
                              onProvenanceTap: onProvenanceTap,
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
            child: state.isLoading &&
                    state.loadingStage != PlayerLoadingStage.none
                ? SizedBox(
                    height: 32,
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.square(
                            dimension: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: accent,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            state.loadingStage.displayLabel,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : AudioVisualizerWidget(
                    isPlaying: state.status == PlayerStatus.playing,
                    dominantColor: _dominantColor,
                    height: 32,
                  ),
          ),
          const SizedBox(height: 4),
          const PlayerSliderWidget(),
          const SizedBox(height: 12),
          PlayerControlsSection(state: state),
          const SizedBox(height: 8),
          PlayerActionBar(
            song: song,
            state: state,
            showLyrics: _showLyrics,
            onToggleLyrics: onToggleLyrics,
          ),
          const SizedBox(height: 18),
        ];
    }
  }

  Widget _buildHeader(BuildContext context, ThemeData theme, Song song) {
    final accent = _effectiveAccent(theme);

    Widget buildTitle({CrossAxisAlignment alignment = CrossAxisAlignment.center}) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: alignment,
        children: [
          Text(
            _showLyrics ? 'LYRICS' : 'NOW PLAYING',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              letterSpacing: 1.6,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface.withValues(alpha: .55),
            ),
          ),
          const SizedBox(height: 3),
          Container(
            width: 28,
            height: 2,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(1),
              color: accent,
            ),
          ),
        ],
      );
    }

    Widget buildActions(VisualDensity density) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: density,
            onPressed: () async {
              await VisualizerService.instance.cycleStyle();
              if (context.mounted) setState(() {});
            },
            tooltip: 'Visualizer: ${VisualizerService.instance.style.label}',
            icon: Icon(
              VisualizerService.instance.style == VisualizerStyle.off
                  ? Icons.graphic_eq_outlined
                  : Icons.graphic_eq_rounded,
              color: VisualizerService.instance.style != VisualizerStyle.off
                  ? accent
                  : null,
            ),
          ),
          // Speaker discovery uses multicast, which iOS only allows with an
          // entitlement Apple grants on request. AirPlay covers this instead.
          if (!IosSupport.isIos)
            StreamBuilder<CastState>(
              stream: CastService.instance.stateStream,
              initialData: CastService.instance.state,
              builder: (context, _) {
                final isCasting = CastService.instance.isCasting;
                return IconButton(
                  visualDensity: density,
                  onPressed: () => showCastDevicePickerDialog(context),
                  tooltip: isCasting
                      ? 'Casting to ${CastService.instance.currentDevice?.name}'
                      : 'Cast audio to speaker',
                  icon: Icon(
                    isCasting
                        ? Icons.cast_connected_rounded
                        : Icons.cast_rounded,
                    color: isCasting ? accent : null,
                  ),
                );
              },
            ),
          if (!IosSupport.isIos)
            IconButton(
              visualDensity: density,
              onPressed: () => showPlayerEqualizerSheet(context),
              tooltip: 'Equalizer',
              icon: const Icon(Icons.equalizer_rounded),
            ),
          IconButton(
            visualDensity: density,
            onPressed: () => showPlayerOptionsMenu(context, song),
            tooltip: 'More',
            icon: const Icon(Icons.more_vert_rounded),
          ),
        ],
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragUpdate: (details) {
        setState(() {
          _dragOffsetY = (_dragOffsetY + details.delta.dy).clamp(0.0, 260.0);
        });
      },
      onVerticalDragEnd: (details) {
        if (_dragOffsetY > 96 || (details.primaryVelocity ?? 0) > 520) {
          PrismHaptics.selection();
          Navigator.of(context).pop();
        } else {
          setState(() => _dragOffsetY = 0.0);
        }
      },
      onVerticalDragCancel: () => setState(() => _dragOffsetY = 0.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(PrismRadius.pill),
                color: theme.colorScheme.onSurface.withValues(alpha: 0.24),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final density = width < 380
                    ? VisualDensity.compact
                    : VisualDensity.standard;
                final closeBtn = IconButton(
                  visualDensity: density,
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: 'Close',
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 26),
                );
                final actions = buildActions(density);

                if (width >= 400) {
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: closeBtn,
                      ),
                      buildTitle(),
                      Align(
                        alignment: Alignment.centerRight,
                        child: actions,
                      ),
                    ],
                  );
                }

                return Row(
                  children: [
                    closeBtn,
                    Expanded(
                      child: buildTitle(alignment: CrossAxisAlignment.start),
                    ),
                    actions,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(
    BuildContext context,
    ThemeData theme,
    Song song,
    PlayerState state,
  ) {
    return PrismStreamingErrorBanner(
      errorMessage: state.errorMessage!,
      onRetry: () {
        context.read<PlayerBloc>().add(
              PlaySongEvent(
                song: song,
                queue: state.queue,
                queueIndex: state.queueIndex,
              ),
            );
      },
    );
  }
}
