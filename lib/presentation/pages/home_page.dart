import 'dart:async';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/player/player_bloc.dart';
import '../blocs/player/player_event.dart';
import '../blocs/player/player_state.dart';
import '../blocs/search/search.dart';
import '../blocs/theme/theme.dart';
import '../theme/prism_theme.dart';
import '../widgets/desktop/desktop_sidebar.dart';
import '../widgets/desktop/keyboard_shortcut_layer.dart';
import '../widgets/library/import/p2p_playlist_import_sheet.dart';
import '../widgets/player/mini_player.dart';
import '../widgets/prism/prism_artwork.dart';
import '../widgets/prism/prism_glass_surface.dart';
import '../widgets/common/adaptive_layout.dart';
import '../widgets/common/offline_banner.dart';
import '../widgets/dialogs/prism_update_dialog.dart';
import '../../core/di/injection.dart';
import '../../core/error/exceptions.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/stream_loader_service.dart';
import '../../core/services/instance_health_service.dart';
import '../../core/services/offline_mode_service.dart';
import '../../core/services/deep_link_service.dart';
import '../../core/services/desktop_media_controls_service.dart';
import '../../core/services/desktop_window_service.dart';
import '../widgets/prism/prism_sheet.dart';
import 'charts_hub_page.dart';
import 'home_tab.dart';
import 'library_tab.dart';
import 'search_page.dart';


/// App shell: tabbed content with a floating navigation pill and the
/// persistent mini player above it.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.tabBuilders,
    this.initialIndex = 0,
    this.enableUpdateCheck,
  });

  /// Optional custom tab builders, primarily used for testing or modular shells.
  /// If null, [defaultTabBuilders] are used.
  final List<WidgetBuilder>? tabBuilders;

  /// Initial tab index to select on mount (0: Home, 1: Search, 2: Charts, 3: Library).
  final int initialIndex;

  /// Whether to check for updates on mount. Defaults to true when using [defaultTabBuilders].
  final bool? enableUpdateCheck;

  static final List<WidgetBuilder> defaultTabBuilders = [
    (_) => const HomeTab(),
    (_) => const SearchPage(embedded: true),
    (_) => const ChartsHubPage(embedded: true),
    (_) => const LibraryTab(),
  ];

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  late int _currentIndex;
  late final Set<int> _visitedTabs;
  final Map<int, Widget> _cachedTabWidgets = {};
  Timer? _updateCheckTimer;
  bool _isUpdateDialogShowing = false;
  bool _showDesktopQueue = true;
  String? _lastDynamicColorSongId;
  StreamSubscription<void>? _offlineTransitionSub;
  StreamSubscription<GeoRestrictionException>? _geoRestrictionSub;
  StreamSubscription<ParsedDeepLink>? _deepLinkSub;

  bool get _shouldCheckUpdates =>
      widget.enableUpdateCheck ?? (widget.tabBuilders == null);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentIndex = widget.initialIndex;
    _visitedTabs = {widget.initialIndex};
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_shouldCheckUpdates) {
        _checkUpdateOnLaunch();
        if (getIt.isRegistered<InstanceHealthService>()) {
          getIt<InstanceHealthService>().startBackgroundHealthProbes();
        }
      }
    });

    if (getIt.isRegistered<StreamLoaderService>()) {
      _geoRestrictionSub = getIt<StreamLoaderService>()
          .onGeoRestrictionDetected
          .listen((geoEx) {
        if (!mounted) return;
        showPrismToast(
          context,
          '${geoEx.provider} audio is geo-restricted in your region. Switched to alternative audio.',
        );
      });
    }

    _offlineTransitionSub =
        OfflineModeService.instance.onSwitchedToOffline.listen((_) {
      if (!mounted) return;
      if (_currentIndex == 0 || _currentIndex == 2) {
        setState(() {
          _currentIndex = 3;
          _visitedTabs.add(3);
        });
        showPrismToast(
          context,
          'Offline mode active — switched to local library',
        );
      }
    });

    if (getIt.isRegistered<DeepLinkService>()) {
      final deepLinkService = getIt<DeepLinkService>();
      unawaited(deepLinkService.initialize());
      _deepLinkSub = deepLinkService.linkStream.listen((parsed) {
        if (!mounted) return;
        if (parsed.type == DeepLinkType.song) {
          showPrismToast(
            context,
            'Playing shared song${parsed.title != null ? ': ${parsed.title}' : ''}',
          );
        } else if (parsed.type == DeepLinkType.playlist) {
          if (parsed.id == 'p2p') {
            unawaited(
              P2PPlaylistImportSheet.show(context, initialData: parsed.raw),
            );
          } else {
            showPrismToast(
              context,
              'Opening shared playlist${parsed.title != null ? ': ${parsed.title}' : ''}',
            );
          }
        } else if (parsed.type == DeepLinkType.search &&
            parsed.query != null &&
            parsed.query!.isNotEmpty) {
          _onTabSelect(1);
          context.read<SearchBloc>().add(SearchQueryEvent(query: parsed.query!));
        }
      });
    }

    DesktopMediaControlsService.instance.initialize(
      onPlay: () {
        if (!mounted) return;
        context.read<PlayerBloc>().add(const ResumeEvent());
      },
      onPause: () {
        if (!mounted) return;
        context.read<PlayerBloc>().add(const PauseEvent());
      },
      onNext: () {
        if (!mounted) return;
        context.read<PlayerBloc>().add(const NextEvent());
      },
      onPrevious: () {
        if (!mounted) return;
        context.read<PlayerBloc>().add(const PreviousEvent());
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_deepLinkSub != null) unawaited(_deepLinkSub!.cancel());
    if (_offlineTransitionSub != null) unawaited(_offlineTransitionSub!.cancel());
    if (_geoRestrictionSub != null) unawaited(_geoRestrictionSub!.cancel());
    _updateCheckTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _shouldCheckUpdates) {
      AppUpdateService.instance.onAppResumedAfterInstall();
      _checkUpdateOnLaunch(delay: const Duration(milliseconds: 600));
    }
  }

  void _checkUpdateOnLaunch({Duration delay = const Duration(milliseconds: 1500)}) {
    if (!mounted || !_shouldCheckUpdates || _isUpdateDialogShowing) return;
    _updateCheckTimer?.cancel();
    _updateCheckTimer = Timer(delay, () async {
      if (!mounted || _isUpdateDialogShowing) return;

      final info = await AppUpdateService.instance.checkForUpdate();
      if (!mounted || info == null || !info.hasUpdate || _isUpdateDialogShowing) {
        return;
      }

      // Do not show if dismissed in this app session
      if (AppUpdateService.instance.isDismissed(info.latestVersion)) return;

      _isUpdateDialogShowing = true;
      try {
        await PrismUpdateDialog.show(context, info);
      } finally {
        _isUpdateDialogShowing = false;
      }
    });
  }

  void _onTabSelect(int index) {
    if (_currentIndex == index && _visitedTabs.contains(index)) return;
    setState(() {
      _currentIndex = index;
      _visitedTabs.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final builders = widget.tabBuilders ?? HomePage.defaultTabBuilders;
    final isTablet = AdaptiveBreakpoints.isTablet(context);

    final contentStack = Stack(
      children: [
        // Subtle single-hue tint at the top; otherwise flat surface.
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  scheme.primary.withValues(alpha: 0.04),
                  scheme.surface,
                  scheme.surface,
                ],
                stops: const [0, 0.22, 1],
              ),
            ),
          ),
        ),
        IndexedStack(
          index: _currentIndex,
          children: [
            for (var i = 0; i < builders.length; i++)
              _visitedTabs.contains(i)
                  ? TickerMode(
                      enabled: _currentIndex == i,
                      child: _cachedTabWidgets.putIfAbsent(
                        i,
                        () => builders[i](context),
                      ),
                    )
                  : const SizedBox.shrink(),
          ],
        ),
      ],
    );

    if (isTablet) {
      final isWideDesktop = AdaptiveBreakpoints.isWideDesktop(context);
      return KeyboardShortcutLayer(
        onFocusSearch: () => _onTabSelect(1),
        child: Scaffold(
          extendBody: false,
          body: BlocListener<PlayerBloc, PlayerState>(
            listenWhen: (prev, next) =>
                prev.currentSong?.playableId != next.currentSong?.playableId ||
                prev.isPlaying != next.isPlaying ||
                (next.playbackNotification != null &&
                    next.playbackNotification != prev.playbackNotification),
            listener: (context, state) {
              if (state.playbackNotification != null) {
                showPrismToast(context, state.playbackNotification!);
              }
              final song = state.currentSong;
              DesktopWindowService.instance.updateWindowTitle(
                song: song,
                isPlaying: state.isPlaying,
              );
              if (song != null) {
                DesktopMediaControlsService.instance.updateNowPlaying(
                  song: song,
                  isPlaying: state.isPlaying,
                );
                if (song.playableId != _lastDynamicColorSongId) {
                  _lastDynamicColorSongId = song.playableId;
                  if (song.thumbnailUrl.isNotEmpty) {
                    context.read<ThemeBloc>().add(
                      UpdateDynamicColorEvent(imageUrl: song.thumbnailUrl),
                    );
                  }
                }
              }
            },
            child: Row(
              children: [
                DesktopSidebar(
                  currentIndex: _currentIndex,
                  onSelect: _onTabSelect,
                  showQueueToggle: isWideDesktop,
                  isQueueOpen: _showDesktopQueue,
                  onToggleQueue: () =>
                      setState(() => _showDesktopQueue = !_showDesktopQueue),
                ),
                const VerticalDivider(thickness: 1, width: 1),
                Expanded(
                  child: Column(
                    children: [
                      OfflineBanner(
                        onTap: () => _onTabSelect(3),
                      ),
                      Expanded(child: contentStack),
                      BlocBuilder<PlayerBloc, PlayerState>(
                        buildWhen: (prev, curr) =>
                            (prev.currentSong == null) !=
                            (curr.currentSong == null),
                        builder: (context, state) {
                          if (state.currentSong == null) {
                            return const SizedBox.shrink();
                          }
                          return const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: PrismSpacing.lg,
                              vertical: PrismSpacing.sm,
                            ),
                            child: MiniPlayer(),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                if (isWideDesktop && _showDesktopQueue)
                  BlocBuilder<PlayerBloc, PlayerState>(
                    buildWhen: (p, c) =>
                        p.queue != c.queue || p.queueIndex != c.queueIndex,
                    builder: (context, state) {
                      if (state.queue.isEmpty) return const SizedBox.shrink();
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const VerticalDivider(thickness: 1, width: 1),
                          SizedBox(
                            width: 300,
                            child: _DesktopQueuePanel(state: state),
                          ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      extendBody: false,
      body: BlocListener<PlayerBloc, PlayerState>(
        listenWhen: (prev, next) =>
            prev.currentSong?.playableId != next.currentSong?.playableId ||
            (next.playbackNotification != null &&
                next.playbackNotification != prev.playbackNotification),
        listener: (context, state) {
          if (state.playbackNotification != null) {
            showPrismToast(context, state.playbackNotification!);
          }
          // App-wide dynamic accent: retint the chrome from artwork.
          final song = state.currentSong;
          if (song != null && song.thumbnailUrl.isNotEmpty) {
            context.read<ThemeBloc>().add(
              UpdateDynamicColorEvent(imageUrl: song.thumbnailUrl),
            );
          }
        },
        child: contentStack,
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OfflineBanner(
              onTap: () => _onTabSelect(3),
            ),
            BlocBuilder<PlayerBloc, PlayerState>(
              buildWhen: (prev, curr) =>
                  (prev.currentSong == null) != (curr.currentSong == null),
              builder: (context, state) {
                if (state.currentSong == null) return const SizedBox.shrink();
                return const Padding(
                  padding: EdgeInsets.only(bottom: PrismSpacing.xs + 2),
                  child: MiniPlayer(),
                );
              },
            ),
            _PrismNavBar(
              currentIndex: _currentIndex,
              onSelect: _onTabSelect,
            ),
          ],
        ),
      ),
    );
  }
}

class _PrismNavBar extends StatelessWidget {
  const _PrismNavBar({required this.currentIndex, required this.onSelect});

  final int currentIndex;
  final ValueChanged<int> onSelect;

  static const _items = [
    (icon: Icons.home_rounded, selected: Icons.home_rounded, label: 'Home'),
    (icon: Icons.search_rounded, selected: Icons.search_rounded, label: 'Search'),
    (
      icon: Icons.bar_chart_rounded,
      selected: Icons.leaderboard_rounded,
      label: 'Charts',
    ),
    (
      icon: Icons.library_music_rounded,
      selected: Icons.library_music_rounded,
      label: 'Library',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final spec = context.prismSpec;

    // Spatial Liquid-Glass floating dock: detached from the screen edge,
    // with frosted blur and top specular edge.
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PrismSpacing.lg,
        PrismSpacing.xs,
        PrismSpacing.lg,
        PrismSpacing.sm,
      ),
      child: PrismGlassSurface(
        borderRadius: BorderRadius.circular(PrismRadius.pill),
        padding: const EdgeInsets.symmetric(
          horizontal: PrismSpacing.sm,
          vertical: PrismSpacing.xs + 2,
        ),
        child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(_items.length, (i) {
          final item = _items[i];
          final isSelected = i == currentIndex;
          return Expanded(
            child: Semantics(
              button: true,
              selected: isSelected,
              label: '${item.label} tab',
              child: Tooltip(
                message: item.label,
                child: FocusableActionDetector(
                  actions: {
                    ActivateIntent: CallbackAction<ActivateIntent>(
                      onInvoke: (_) => onSelect(i),
                    ),
                  },
                  child: InkWell(
                    onTap: () {
                      PrismHaptics.selection();
                      onSelect(i);
                    },
                    borderRadius: BorderRadius.circular(PrismRadius.pill),
                    child: AnimatedContainer(
                      duration: PrismMotion.baseOf(context),
                      curve: PrismMotion.curve,
                      constraints: const BoxConstraints(minHeight: 48),
                      decoration: BoxDecoration(
                        color:
                            isSelected ? spec.accentSoft : Colors.transparent,
                        borderRadius: BorderRadius.circular(PrismRadius.pill),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isSelected ? item.selected : item.icon,
                            size: PrismIconSize.lg,
                            color: isSelected
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: PrismSpacing.xxs),
                          Text(
                            item.label,
                            maxLines: 1,
                            style: PrismText.overline(context)?.copyWith(
                                  color: isSelected
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    ),
    );
  }
}

class _DesktopQueuePanel extends StatelessWidget {
  const _DesktopQueuePanel({required this.state});

  final PlayerState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final spec = context.prismSpec;

    return ColoredBox(
      color: scheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PrismSpacing.lg,
              PrismSpacing.xl,
              PrismSpacing.lg,
              PrismSpacing.md,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.queue_music_rounded,
                  size: PrismIconSize.md,
                  color: scheme.primary,
                ),
                const SizedBox(width: PrismSpacing.sm),
                Expanded(
                  child: Text(
                    'Up Next',
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${state.queue.length}',
                  style: PrismText.tabular(
                    theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(
                horizontal: PrismSpacing.sm,
                vertical: PrismSpacing.sm,
              ),
              itemCount: state.queue.length,
              itemBuilder: (context, i) {
                final song = state.queue[i];
                final isCurrent = i == state.queueIndex;
                return Padding(
                  padding: const EdgeInsets.only(bottom: PrismSpacing.xxs),
                  child: Material(
                    color: isCurrent ? spec.accentSoft : Colors.transparent,
                    borderRadius: BorderRadius.circular(PrismRadius.md),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(PrismRadius.md),
                      onTap: () {
                        PrismHaptics.selection();
                        context.read<PlayerBloc>().add(
                              PlaySongEvent(
                                song: song,
                                queue: state.queue,
                                queueIndex: i,
                              ),
                            );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: PrismSpacing.sm,
                          vertical: PrismSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            SizedBox.square(
                              dimension: 40,
                              child: PrismArtwork(
                                url: song.thumbnailUrl,
                                borderRadius: PrismRadius.xs,
                              ),
                            ),
                            const SizedBox(width: PrismSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    song.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: isCurrent
                                          ? scheme.primary
                                          : scheme.onSurface,
                                      fontWeight: isCurrent
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                  Text(
                                    song.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

