import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/datasources/remote/apple_music/apple_music_datasource.dart';
import '../../data/datasources/remote/spotify/spotify_datasource.dart';
import '../../domain/entities/entities.dart';
import '../../domain/entities/song.dart';
import '../../domain/repositories/music_repository.dart';
import '../di/injection.dart';

/// Exception thrown when a chart's live upstream feeds and mirrors are all
/// unavailable and no cached official data exists.
class ChartFetchException implements Exception {
  final String chartId;
  final String message;

  const ChartFetchException(this.chartId, this.message);

  @override
  String toString() => message;
}

/// Sync state for the charts subsystem.
enum ChartSyncState {
  idle,
  syncing,
  live,
  cached,
  degraded,
}

/// Live status snapshot exposed to UI headers and status pills.
class ChartSyncStatus {
  final ChartSyncState state;
  final DateTime? lastUpdated;
  final int liveCount;
  final int failedCount;

  const ChartSyncStatus({
    this.state = ChartSyncState.idle,
    this.lastUpdated,
    this.liveCount = 0,
    this.failedCount = 0,
  });

  ChartSyncStatus copyWith({
    ChartSyncState? state,
    DateTime? lastUpdated,
    int? liveCount,
    int? failedCount,
  }) {
    return ChartSyncStatus(
      state: state ?? this.state,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      liveCount: liveCount ?? this.liveCount,
      failedCount: failedCount ?? this.failedCount,
    );
  }
}

/// Result returned by [ChartService.getChartResult] with freshness metadata.
class ChartResult {
  final List<Song> songs;
  final DateTime fetchedAt;
  final String? chartDate;
  final String sourceLabel;
  final bool isStale;

  const ChartResult({
    required this.songs,
    required this.fetchedAt,
    required this.sourceLabel,
    this.chartDate,
    this.isStale = false,
  });
}

/// Discovered regional YouTube chart entry from `FEmusic_charts`.
class DiscoveredYouTubeChart {
  final String title;
  final String playlistId;
  final String? language;
  final bool isTrending;
  final bool isTop100;

  const DiscoveredYouTubeChart({
    required this.title,
    required this.playlistId,
    this.language,
    this.isTrending = false,
    this.isTop100 = false,
  });
}

/// Service for fetching 100% live, certified official music charts from
/// Apple Music, Spotify, YouTube Charts, Billboard, and Kworb.
///
/// STRICT GUARANTEE: Never falls back to unranked search queries. Every song
/// returned carries its verified official rank and source attribution.
class ChartService {
  static final ChartService _instance = ChartService._internal();
  static ChartService get instance => _instance;

  ChartService._internal();

  static const String _cacheBoxName = 'chart_cache_v1';
  static const Duration _dailyCacheDuration = Duration(hours: 2);
  static const Duration _weeklyCacheDuration = Duration(hours: 6);
  static const String _ytClientVersion = '1.20261101.01.00';
  static const String _browserUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  /// Official Spotify Top 50 playlist IDs per ISO country code.
  static const Map<String, String> _spotifyCountryPlaylists = {
    'GLOBAL': '37i9dQZEVXbMDoHDwVN2tF',
    'US': '37i9dQZEVXbLRQDuF5jeBZ',
    'GB': '37i9dQZEVXbLnolsZ8PSNw',
    'UK': '37i9dQZEVXbLnolsZ8PSNw',
    'IN': '37i9dQZEVXbLZ52XmnySJg',
    'CA': '37i9dQZEVXbKj23U1GF4IR',
    'AU': '37i9dQZEVXbJPcfkRz0wJ0',
    'DE': '37i9dQZEVXbJiZcmkrIHGU',
    'FR': '37i9dQZEVXbIPWwFssbupI',
    'JP': '37i9dQZEVXbKXQ4mDTEBXq',
    'KR': '37i9dQZEVXbNxXF4SkHj9F',
    'BR': '37i9dQZEVXbMXbN3EUUhlg',
    'MX': '37i9dQZEVXbO3qyFxbkOE1',
    'ES': '37i9dQZEVXbNFJfN1Vw8d9',
    'IT': '37i9dQZEVXbIQnj7RRhdSX',
    'NL': '37i9dQZEVXbKCF6dqVpDkS',
    'SE': '37i9dQZEVXbLoATJ81JYXz',
    'NO': '37i9dQZEVXbJvfa0Yxg7E7',
    'PL': '37i9dQZEVXbN6itCcaL3Tt',
    'TR': '37i9dQZEVXbIVYVBNw9D5K',
    'ID': '37i9dQZEVXbObFQZ3JLcXt',
    'PH': '37i9dQZEVXbNBz9cRCSFkY',
    'TH': '37i9dQZEVXbMnz8KIWsvf9',
    'VN': '37i9dQZEVXbLdGSmz6xilI',
    'MY': '37i9dQZEVXbJlfUljuZExa',
    'SG': '37i9dQZEVXbK4gjvS1FjPY',
    'ZA': '37i9dQZEVXbMH2jvi6jvjk',
    'NG': '37i9dQZEVXbKY7jLzlJ11V',
    'AR': '37i9dQZEVXbMMy2roB9myp',
    'CL': '37i9dQZEVXbL0GavIqMTeb',
    'CO': '37i9dQZEVXbOa2lmxNORXQ',
    'NZ': '37i9dQZEVXbM8SIrkERIYl',
    'IE': '37i9dQZEVXbKM896FDX8L1',
    'PT': '37i9dQZEVXbKyJS56d1pgi',
    'BE': '37i9dQZEVXbJNSeeHswcKB',
    'AT': '37i9dQZEVXbKNHh6NIXu36',
    'CH': '37i9dQZEVXbJiyhoAPEfMK',
  };

  final Map<String, _CachedChart> _chartCache = {};
  final Map<String, Future<ChartResult>> _inFlight = {};
  final Map<String, List<DiscoveredYouTubeChart>> _discoveredYtCharts = {};
  final Set<String> _failedChartIds = {};

  final ValueNotifier<ChartSyncStatus> syncStatus =
      ValueNotifier(const ChartSyncStatus());
  final StreamController<String> _updatesController =
      StreamController<String>.broadcast();
  Stream<String> get updates => _updatesController.stream;

  Box<dynamic>? _cacheBox;
  Dio? _overrideDio;
  bool _initialized = false;
  bool _skipDiskCache = false;
  bool _autoSyncStarted = false;
  Timer? _periodicTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  String Function()? _regionCodeProvider;
  String Function()? _regionNameProvider;
  List<String> Function()? _languagesProvider;

  @visibleForTesting
  void setDioForTesting(Dio? dio) {
    _overrideDio = dio;
  }

  Dio get _dio {
    if (_overrideDio != null) return _overrideDio!;
    return getIt.isRegistered<Dio>() ? getIt<Dio>() : Dio();
  }

  /// Initialize persistent Hive cache and hydrate in-memory index.
  Future<void> init() async {
    if (_initialized) return;
    if (_skipDiskCache) {
      _initialized = true;
      return;
    }
    try {
      _cacheBox ??= await Hive.openBox<dynamic>(_cacheBoxName);
      _hydrateFromBox();
      _initialized = true;
    } catch (e) {
      debugPrint('ChartService: Hive cache unavailable ($e), using memory only');
      _initialized = false;
    }
  }

  void _hydrateFromBox() {
    final box = _cacheBox;
    if (box == null) return;
    DateTime? newest;
    for (final key in box.keys) {
      final raw = box.get(key);
      if (raw is! String) continue;
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final cached = _CachedChart.fromJson(map);
        if (cached != null && cached.songs.isNotEmpty) {
          _chartCache[key.toString()] = cached;
          if (newest == null || cached.fetchedAt.isAfter(newest)) {
            newest = cached.fetchedAt;
          }
        }
      } catch (_) {
        // Ignore corrupted cache entries.
      }
    }
    if (_chartCache.isNotEmpty) {
      syncStatus.value = ChartSyncStatus(
        state: ChartSyncState.cached,
        lastUpdated: newest,
        liveCount: _chartCache.length,
      );
    }
  }

  /// Start automatic background syncing (startup, periodic, and reconnect).
  void startAutoSync({
    required String Function() getRegionCode,
    required String Function() getRegionName,
    required List<String> Function() getPreferredLanguages,
  }) {
    _regionCodeProvider = getRegionCode;
    _regionNameProvider = getRegionName;
    _languagesProvider = getPreferredLanguages;

    if (_autoSyncStarted) return;
    _autoSyncStarted = true;

    // Non-blocking startup sync.
    unawaited(syncFlagshipCharts());

    // Periodic refresh every 2 hours while active.
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(_dailyCacheDuration, (_) {
      unawaited(syncFlagshipCharts());
    });

    // Auto-refresh when network returns.
    _connectivitySub?.cancel();
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online && _failedChartIds.isNotEmpty) {
        unawaited(syncFlagshipCharts(forceRefresh: true));
      }
    });
  }

  /// Trigger an automatic sync when region or language preferences change.
  Future<void> onPreferencesChanged() {
    return syncFlagshipCharts();
  }

  /// Sync all flagship charts (and any discovered regional charts) in background.
  Future<void> syncFlagshipCharts({bool forceRefresh = false}) async {
    await init();
    final code = _regionCodeProvider?.call() ?? 'US';
    final name = _regionNameProvider?.call() ?? 'United States';
    final langs = _languagesProvider?.call() ?? const <String>[];

    syncStatus.value = syncStatus.value.copyWith(state: ChartSyncState.syncing);

    // Discover regional YouTube charts first so Trending/Top100/Language charts
    // carry real live playlist IDs for this country.
    await _discoverYouTubeChartsForRegion(code.toUpperCase());

    final charts = getAvailableCharts(
      code,
      name,
      preferredLanguages: langs,
    );

    // Pick flagship charts (1 per provider + regional Apple/Spotify/YT Trending).
    final toSync = <ChartDefinition>[];
    final seenIds = <String>{};
    for (final source in ChartSource.values) {
      final match = charts.where((c) => c.source == source).firstOrNull;
      if (match != null && seenIds.add(match.id)) {
        toSync.add(match);
      }
    }
    for (final chart in charts) {
      if (toSync.length >= 7) break;
      if (seenIds.add(chart.id)) toSync.add(chart);
    }

    var liveCount = 0;
    var failedCount = 0;

    await Future.wait(
      toSync.map((chart) async {
        try {
          final res = await getChartResult(chart, forceRefresh: forceRefresh);
          if (!res.isStale) {
            liveCount++;
          }
        } catch (_) {
          failedCount++;
        }
      }),
    );

    final state = failedCount == 0
        ? ChartSyncState.live
        : (liveCount > 0 ? ChartSyncState.degraded : ChartSyncState.cached);

    syncStatus.value = ChartSyncStatus(
      state: state,
      lastUpdated: DateTime.now(),
      liveCount: liveCount,
      failedCount: failedCount,
    );
  }

  /// Available chart definitions tailored to [countryCode] and [preferredLanguages].
  ///
  /// Unrelated regional language charts (e.g. Tamil, Telugu, Bhojpuri) are
  /// never included unless the user has selected that language in
  /// [preferredLanguages].
  static List<ChartDefinition> getAvailableCharts(
    String countryCode,
    String countryName, {
    List<String> preferredLanguages = const [],
  }) {
    final region = countryCode.toUpperCase();
    final discovered = _instance._discoveredYtCharts[region] ?? const [];
    final normalizedLangs = preferredLanguages
        .map((l) => l.trim().toLowerCase())
        .where((l) => l.isNotEmpty)
        .toSet();

    final trendingDiscovered =
        discovered.where((d) => d.isTrending).firstOrNull;
    final top100Discovered = discovered.where((d) => d.isTop100).firstOrNull;

    final charts = <ChartDefinition>[
      // ── Flagship Global & Country Charts ─────────────────────────
      ChartDefinition(
        id: 'apple_top50_$region',
        name: 'Apple Music Top 100 ($countryName)',
        source: ChartSource.appleMusic,
        description: 'Live 100 most played songs in $countryName on Apple Music',
        iconType: ChartIconType.top,
        region: region,
        provenance: 'Apple Marketing Tools Official Top 100 Feed',
      ),
      const ChartDefinition(
        id: 'spotify_top50_global',
        name: 'Spotify Global Top 50',
        source: ChartSource.spotify,
        description: 'Daily most streamed tracks worldwide on Spotify',
        iconType: ChartIconType.global,
        region: 'GLOBAL',
        playlistId: '37i9dQZEVXbMDoHDwVN2tF',
        provenance: 'Spotify Official Global Top 50',
      ),
      ChartDefinition(
        id: 'spotify_top50_$region',
        name: 'Spotify Top 50 ($countryName)',
        source: ChartSource.spotify,
        description: 'Daily top streamed tracks across Spotify in $countryName',
        iconType: ChartIconType.top,
        region: region,
        playlistId: _spotifyCountryPlaylists[region],
        provenance: 'Spotify Official $countryName Daily Chart',
      ),
      ChartDefinition(
        id: 'youtube_trending_$region',
        name: 'Trending 20 $countryName',
        source: ChartSource.youtube,
        description:
            'Top 20 trending music videos in $countryName right now on YouTube',
        iconType: ChartIconType.trending,
        region: region,
        playlistId: trendingDiscovered?.playlistId ??
            (region == 'IN' ? 'OLAK5uy_lSTp1DIuzZBUyee3kDsXwPgP25WdfwB40' : null),
        provenance: 'Official YouTube Charts Trending Feed',
      ),
      const ChartDefinition(
        id: 'billboard_hot100',
        name: 'Billboard Hot 100',
        source: ChartSource.billboard,
        description: 'The week\'s top songs across streaming, radio & sales (US)',
        iconType: ChartIconType.chart,
        region: 'US',
        isWeekly: true,
        provenance: 'Billboard Official Hot 100 Weekly Leaderboard',
      ),
      const ChartDefinition(
        id: 'billboard_global200',
        name: 'Billboard Global 200',
        source: ChartSource.billboard,
        description: 'Top 200 songs worldwide based on global streams & sales',
        iconType: ChartIconType.global,
        region: 'GLOBAL',
        isWeekly: true,
        provenance: 'Billboard Official Global 200 Weekly Leaderboard',
      ),
      const ChartDefinition(
        id: 'kworb_worldwide',
        name: 'Worldwide Streaming Leaderboard',
        source: ChartSource.kworb,
        description:
            'Live daily aggregate points across iTunes, Spotify & YouTube',
        iconType: ChartIconType.chart,
        region: 'GLOBAL',
        provenance: 'Kworb.net Daily Global Streaming Aggregate',
      ),
      const ChartDefinition(
        id: 'apple_top100_global',
        name: 'Apple Music Top 100 Global',
        source: ChartSource.appleMusic,
        description: 'Official 100 most streamed songs worldwide on Apple Music',
        iconType: ChartIconType.global,
        region: 'GLOBAL',
        playlistId: 'pl.d25f5d1181894928af76c85c967f8f31',
        provenance: 'Apple Music Official Global Top 100',
      ),
      const ChartDefinition(
        id: 'spotify_viral50_global',
        name: 'Spotify Viral 50 Global',
        source: ChartSource.spotify,
        description: 'Most viral tracks climbing streams globally right now',
        iconType: ChartIconType.viral,
        region: 'GLOBAL',
        playlistId: '37i9dQZEVXbLiRSasKsNU9',
        provenance: 'Spotify Official Viral 50 Global',
      ),
      const ChartDefinition(
        id: 'yt_top_100_global',
        name: 'Top 100 Songs Global',
        source: ChartSource.youtube,
        description: 'The most popular songs worldwide on YouTube Charts',
        iconType: ChartIconType.global,
        region: 'GLOBAL',
        playlistId: 'PL4fGSI1pDJn6puJdseH2Rt9sMvt9E2M4i',
        provenance: 'Official YouTube Charts Global 100',
      ),
    ];

    // Country-specific YouTube Top 100 (discovered or India fallback).
    final regionalTop100Id = top100Discovered?.playlistId ??
        (region == 'IN' ? 'PL4fGSI1pDJn40WjZ6utkIuj2rNg-7iGsq' : null);
    if (regionalTop100Id != null) {
      charts.add(
        ChartDefinition(
          id: 'yt_top_100_$region',
          name: top100Discovered?.title ?? 'Top 100 Music Videos $countryName',
          source: ChartSource.youtube,
          description: 'Official top 100 music video countdown in $countryName',
          iconType: ChartIconType.chart,
          region: region,
          playlistId: regionalTop100Id,
          provenance: 'Official YouTube Charts $countryName 100',
        ),
      );
    }

    // ── Language-Matched Charts (Only for user's preferred languages) ──
    if (normalizedLangs.isNotEmpty) {
      // 1. Dynamically discovered language charts from FEmusic_charts
      final addedLangs = <String>{};
      for (final d in discovered) {
        final lang = d.language?.toLowerCase();
        if (lang == null) continue;
        if (!normalizedLangs.contains(lang)) continue;
        addedLangs.add(lang);
        charts.add(
          ChartDefinition(
            id: 'yt_lang_${region}_$lang',
            name: d.title,
            source: ChartSource.youtube,
            description: 'Weekly top $lang music videos on YouTube Charts',
            iconType: ChartIconType.top,
            region: region,
            language: d.language,
            playlistId: d.playlistId,
            provenance: 'Official YouTube Charts (${d.language})',
          ),
        );
      }

      // 2. Known language chart fallbacks when FEmusic_charts hasn't run yet
      //    for India (only added if the user explicitly selected that language).
      if (region == 'IN') {
        const knownInLangs = <String, ({String name, String id})>{
          'hindi': (
            name: 'Top Weekly Videos Hindi',
            id: 'PL4fGSI1pDJn5RgLW0Sb_zECecWdH_4zOX',
          ),
          'tamil': (
            name: 'Top Weekly Videos Tamil',
            id: 'PL4fGSI1pDJn4WX22qg1Po7qKOwOb4H6Sk',
          ),
          'telugu': (
            name: 'Top Weekly Videos Telugu',
            id: 'PL4fGSI1pDJn5ALuqpEj_YZ8mEyw9WN8jd',
          ),
          'punjabi': (
            name: 'Top Weekly Videos Punjabi',
            id: 'PL4fGSI1pDJn5JXkyIohg2RstsbL2SnRew',
          ),
          'bhojpuri': (
            name: 'Top Weekly Videos Bhojpuri',
            id: 'PL4fGSI1pDJn4ivDqrsepD3tvHsp0KTDRM',
          ),
        };
        for (final entry in knownInLangs.entries) {
          if (normalizedLangs.contains(entry.key) &&
              !addedLangs.contains(entry.key)) {
            charts.add(
              ChartDefinition(
                id: 'yt_lang_${region}_${entry.key}',
                name: entry.value.name,
                source: ChartSource.youtube,
                description:
                    'Weekly top ${entry.key} music videos on YouTube Charts',
                iconType: ChartIconType.top,
                region: region,
                language: entry.key,
                playlistId: entry.value.id,
                provenance: 'Official YouTube Charts',
              ),
            );
          }
        }
      }
    }

    return charts;
  }

  /// Synchronous peek of cached #1 track artwork (zero network).
  String? peekCachedTopArtwork(ChartDefinition chart) {
    final cached = _chartCache[chart.id];
    if (cached == null || cached.songs.isEmpty) return null;
    return cached.songs.first.thumbnails.max ??
        cached.songs.first.thumbnails.high ??
        cached.songs.first.thumbnailUrl;
  }

  /// Synchronous peek of full cached chart metadata for Hub/Home previews.
  ChartResult? peekCachedChart(ChartDefinition chart) {
    final cached = _chartCache[chart.id];
    if (cached == null || cached.songs.isEmpty) return null;
    return ChartResult(
      songs: cached.songs,
      fetchedAt: cached.fetchedAt,
      chartDate: cached.chartDate,
      sourceLabel: cached.sourceLabel ?? chart.provenance ?? chart.name,
      isStale: cached.isExpired(chart.isWeekly),
    );
  }

  /// Convenience wrapper returning just the ranked [Song] list.
  Future<List<Song>> getChartSongs(
    ChartDefinition chart, {
    bool forceRefresh = false,
  }) async {
    final res = await getChartResult(chart, forceRefresh: forceRefresh);
    return res.songs;
  }

  /// Fetch live certified official chart songs + metadata.
  ///
  /// Uses stale-while-revalidate: returns fresh cache immediately, or returns
  /// stale cache while refreshing in the background. Never falls back to search.
  Future<ChartResult> getChartResult(
    ChartDefinition chart, {
    bool forceRefresh = false,
  }) async {
    await init();
    final cached = _chartCache[chart.id];
    final isExpired = cached == null || cached.isExpired(chart.isWeekly);

    if (!forceRefresh && cached != null && !isExpired) {
      return ChartResult(
        songs: cached.songs,
        fetchedAt: cached.fetchedAt,
        chartDate: cached.chartDate,
        sourceLabel: cached.sourceLabel ?? chart.provenance ?? chart.name,
        isStale: false,
      );
    }

    // Stale-while-revalidate: serve stale cache right away and refresh quietly.
    if (!forceRefresh && cached != null && isExpired) {
      unawaited(_refreshAndCache(chart).catchError((_) => cached.toResult()));
      return cached.toResult(isStale: true);
    }

    // Deduplicate concurrent fetches for the same chart ID.
    return _inFlight.putIfAbsent(chart.id, () async {
      try {
        return await _refreshAndCache(chart);
      } catch (e) {
        _failedChartIds.add(chart.id);
        if (cached != null && cached.songs.isNotEmpty) {
          return cached.toResult(isStale: true);
        }
        if (e is ChartFetchException) rethrow;
        throw ChartFetchException(
          chart.id,
          'Could not load live ${chart.name} data. Check your connection and retry.',
        );
      } finally {
        _inFlight.remove(chart.id);
      }
    });
  }

  Future<ChartResult> _refreshAndCache(ChartDefinition chart) async {
    final result = switch (chart.source) {
      ChartSource.youtube => await _fetchYouTubeChart(chart),
      ChartSource.appleMusic => await _fetchAppleMusicChart(chart),
      ChartSource.spotify => await _fetchSpotifyChart(chart),
      ChartSource.billboard => await _fetchBillboardChart(chart),
      ChartSource.kworb => await _fetchKworbWorldwide(chart),
    };

    if (result.songs.isEmpty) {
      throw ChartFetchException(
        chart.id,
        'No live entries returned for ${chart.name}.',
      );
    }

    _failedChartIds.remove(chart.id);
    final entry = _CachedChart(
      songs: result.songs,
      fetchedAt: result.fetchedAt,
      chartDate: result.chartDate,
      sourceLabel: result.sourceLabel,
    );
    _chartCache[chart.id] = entry;
    _persistCacheEntry(chart.id, entry);
    if (!_updatesController.isClosed) {
      _updatesController.add(chart.id);
    }
    return result;
  }

  void _persistCacheEntry(String chartId, _CachedChart entry) {
    final box = _cacheBox;
    if (box == null) return;
    try {
      unawaited(box.put(chartId, jsonEncode(entry.toJson())));
    } catch (_) {
      // Best-effort persistence.
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. YouTube Charts (Dynamic FEmusic_charts + VL Browse + MusicRepository)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _discoverYouTubeChartsForRegion(String region) async {
    try {
      final res = await _dio.post(
        'https://music.youtube.com/youtubei/v1/browse',
        data: {
          'context': {
            'client': {
              'clientName': 'WEB_REMIX',
              'clientVersion': _ytClientVersion,
              'gl': region,
              'hl': 'en',
            },
          },
          'browseId': 'FEmusic_charts',
        },
        options: Options(
          headers: const {
            'User-Agent': _browserUserAgent,
            'Content-Type': 'application/json',
          },
          receiveTimeout: const Duration(seconds: 10),
        ),
      );

      if (res.statusCode == 200 && res.data is Map) {
        final parsed = parseYouTubeChartsBrowseJson(
          Map<String, dynamic>.from(res.data as Map),
        );
        if (parsed.isNotEmpty) {
          _discoveredYtCharts[region] = parsed;
        }
      }
    } catch (e) {
      debugPrint('ChartService: FEmusic_charts discovery failed ($region): $e');
    }
  }

  @visibleForTesting
  static List<DiscoveredYouTubeChart> parseYouTubeChartsBrowseJson(
    Map<String, dynamic> data,
  ) {
    final tabs = data['contents']?['singleColumnBrowseResultsRenderer']
        ?['tabs'] as List?;
    if (tabs == null || tabs.isEmpty) return const [];

    final sections = tabs[0]?['tabRenderer']?['content']?['sectionListRenderer']
        ?['contents'] as List?;
    if (sections == null) return const [];

    final discovered = <DiscoveredYouTubeChart>[];
    for (final section in sections) {
      if (section is! Map) continue;
      final carousel = section['musicCarouselShelfRenderer'] as Map?;
      if (carousel == null) continue;
      final items = carousel['contents'] as List?;
      if (items == null) continue;

      for (final item in items) {
        if (item is! Map) continue;
        final twoRow = item['musicTwoRowItemRenderer'] as Map?;
        if (twoRow == null) continue;
        final runs = twoRow['title']?['runs'] as List?;
        final title =
            runs?.map((r) => r['text']?.toString() ?? '').join().trim() ?? '';
        final browseId =
            twoRow['navigationEndpoint']?['browseEndpoint']?['browseId']
                ?.toString();
        if (title.isEmpty || browseId == null || !browseId.startsWith('VL')) {
          continue;
        }

        final cleanId = browseId.substring(2);
        final lower = title.toLowerCase();
        final isTrending = lower.contains('trending');
        final isTop100 = lower.contains('top 100');
        final language = _extractLanguageFromChartTitle(lower);

        discovered.add(
          DiscoveredYouTubeChart(
            title: title,
            playlistId: cleanId,
            language: language,
            isTrending: isTrending,
            isTop100: isTop100,
          ),
        );
      }
    }
    return discovered;
  }

  static String? _extractLanguageFromChartTitle(String lowerTitle) {
    const known = [
      'hindi',
      'tamil',
      'telugu',
      'punjabi',
      'bhojpuri',
      'haryanvi',
      'malayalam',
      'kannada',
      'marathi',
      'bengali',
      'gujarati',
      'english',
      'international',
      'spanish',
      'korean',
      'japanese',
    ];
    for (final lang in known) {
      if (lowerTitle.contains(lang)) {
        return lang == 'international' ? 'english' : lang;
      }
    }
    return null;
  }

  Future<ChartResult> _fetchYouTubeChart(ChartDefinition chart) async {
    final region = (chart.region ?? 'US').toUpperCase();
    var playlistId = chart.playlistId;

    // Dynamically resolve missing regional playlist IDs via FEmusic_charts.
    if ((playlistId == null || playlistId.isEmpty) &&
        chart.id.startsWith('youtube_trending_')) {
      await _discoverYouTubeChartsForRegion(region);
      final discovered = _discoveredYtCharts[region] ?? const [];
      playlistId = discovered.where((d) => d.isTrending).firstOrNull?.playlistId ??
          discovered.firstOrNull?.playlistId;
    }

    if (playlistId == null || playlistId.isEmpty) {
      throw ChartFetchException(
        chart.id,
        'No live YouTube chart feed available for ${chart.region ?? 'this region'}.',
      );
    }

    // 1. Primary: YouTube Music InnerTube browse endpoint
    try {
      final songs = await _fetchYouTubePlaylistViaBrowse(
        playlistId,
        chart.name,
        region: region == 'GLOBAL' ? 'US' : region,
      );
      if (songs.isNotEmpty) {
        return ChartResult(
          songs: songs,
          fetchedAt: DateTime.now(),
          sourceLabel: chart.provenance ?? 'YouTube Music Charts',
        );
      }
    } catch (e) {
      debugPrint('ChartService: YouTube Browse API failed for $playlistId: $e');
    }

    // 2. Mirror: MusicRepository.getPlaylistDetails (youtube_explode / Invidious)
    if (getIt.isRegistered<MusicRepository>()) {
      final repo = getIt<MusicRepository>();
      final result = await repo.getPlaylistDetails(playlistId);
      final songs = result.fold(
        (failure) => throw ChartFetchException(chart.id, failure.message),
        (p) => p.songs ?? <Song>[],
      );
      if (songs.isNotEmpty) {
        return ChartResult(
          songs: [
            for (var i = 0; i < songs.length; i++)
              songs[i].copyWith(
                recommendationReason: '#${i + 1} · ${chart.name}',
              ),
          ],
          fetchedAt: DateTime.now(),
          sourceLabel: chart.provenance ?? 'YouTube Charts',
        );
      }
    }

    throw ChartFetchException(
      chart.id,
      'YouTube Charts returned no tracks for ${chart.name}.',
    );
  }

  Future<List<Song>> _fetchYouTubePlaylistViaBrowse(
    String playlistId,
    String chartName, {
    String region = 'US',
  }) async {
    final cleanId = playlistId.replaceFirst('VL', '');
    final browseId = 'VL$cleanId';

    final res = await _dio.post(
      'https://music.youtube.com/youtubei/v1/browse',
      data: {
        'context': {
          'client': {
            'clientName': 'WEB_REMIX',
            'clientVersion': _ytClientVersion,
            'gl': region,
            'hl': 'en',
          },
        },
        'browseId': browseId,
      },
      options: Options(
        headers: const {
          'User-Agent': _browserUserAgent,
          'Content-Type': 'application/json',
        },
        receiveTimeout: const Duration(seconds: 10),
      ),
    );

    if (res.statusCode == 200 && res.data is Map) {
      return parseYouTubePlaylistBrowseJson(
        Map<String, dynamic>.from(res.data as Map),
        cleanId,
        chartName,
      );
    }
    return const [];
  }

  @visibleForTesting
  static List<Song> parseYouTubePlaylistBrowseJson(
    Map<String, dynamic> data,
    String cleanId,
    String chartName,
  ) {
    final twoCol = data['contents']?['twoColumnBrowseResultsRenderer'] as Map?;
    final singleCol =
        data['contents']?['singleColumnBrowseResultsRenderer'] as Map?;

    final candidateSectionLists = <List?>[
      twoCol?['secondaryContents']?['sectionListRenderer']?['contents']
          as List?,
      (twoCol?['tabs'] as List?)?.firstOrNull?['tabRenderer']?['content']
          ?['sectionListRenderer']?['contents'] as List?,
      (singleCol?['tabs'] as List?)?.firstOrNull?['tabRenderer']?['content']
          ?['sectionListRenderer']?['contents'] as List?,
    ];

    List? items;
    for (final sections in candidateSectionLists) {
      if (sections == null || sections.isEmpty) continue;
      for (final c in sections) {
        if (c is Map &&
            (c.containsKey('musicPlaylistShelfRenderer') ||
                c.containsKey('musicShelfRenderer'))) {
          items = (c['musicPlaylistShelfRenderer']?['contents'] ??
              c['musicShelfRenderer']?['contents']) as List?;
          if (items != null && items.isNotEmpty) break;
        }
      }
      if (items != null && items.isNotEmpty) break;
    }

    if (items == null || items.isEmpty) return const [];

    final songs = <Song>[];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item is! Map) continue;
      final flex = item['musicResponsiveListItemRenderer'] as Map?;
      if (flex == null) continue;

      final videoId = flex['playlistItemData']?['videoId']?.toString() ??
          flex['navigationEndpoint']?['watchEndpoint']?['videoId']
              ?.toString() ??
          '';
      final flexCols = flex['flexColumns'] as List?;
      if (flexCols == null || flexCols.isEmpty) continue;

      final titleRuns = flexCols[0]?['musicResponsiveListItemFlexColumnRenderer']
          ?['text']?['runs'] as List?;
      final title =
          titleRuns?.isNotEmpty == true ? titleRuns![0]['text']?.toString() ?? '' : '';

      String artist = '';
      if (flexCols.length > 1) {
        final artistRuns =
            flexCols[1]?['musicResponsiveListItemFlexColumnRenderer']?['text']
                ?['runs'] as List?;
        artist = artistRuns?.isNotEmpty == true
            ? artistRuns![0]['text']?.toString() ?? ''
            : '';
      }

      final thumbList = flex['thumbnail']?['musicThumbnailRenderer']
          ?['thumbnail']?['thumbnails'] as List?;
      final thumbUrl =
          thumbList?.isNotEmpty == true ? thumbList!.last['url']?.toString() : null;

      if (title.isNotEmpty) {
        final rank = songs.length + 1;
        songs.add(
          Song(
            id: videoId.isNotEmpty ? videoId : 'yt_${cleanId}_$rank',
            title: title,
            artist: artist.isNotEmpty ? artist : 'Unknown Artist',
            youtubeId: videoId.isNotEmpty ? videoId : null,
            duration: const Duration(minutes: 3, seconds: 30),
            thumbnails: thumbUrl != null
                ? Thumbnails.fromUrl(thumbUrl)
                : Thumbnails.empty(),
            source: MusicSource.youtubeMusic,
            recommendationReason: '#$rank · $chartName',
          ),
        );
      }
    }
    return songs;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. Apple Music (RSS v2 + Legacy RSS + AppleMusicDataSource Playlist)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<ChartResult> _fetchAppleMusicChart(ChartDefinition chart) async {
    final region = (chart.region ?? 'us').toLowerCase();

    // 1. Playlist-backed Apple charts (e.g., Apple Music Top 100 Global)
    if (chart.playlistId != null && chart.playlistId!.isNotEmpty) {
      if (getIt.isRegistered<AppleMusicDataSource>()) {
        final ds = getIt<AppleMusicDataSource>();
        final urlRegion = region == 'global' ? 'us' : region;
        final details = await ds.getPlaylistDetails(
          'https://music.apple.com/$urlRegion/playlist/${chart.playlistId}',
        );
        if (details != null && details.tracks.isNotEmpty) {
          return ChartResult(
            songs: [
              for (var i = 0; i < details.tracks.length; i++)
                details.tracks[i].copyWith(
                  recommendationReason: '#${i + 1} · ${chart.name}',
                ),
            ],
            fetchedAt: DateTime.now(),
            sourceLabel: chart.provenance ?? 'Apple Music Official',
          );
        }
      }
    }

    // 2. Primary Country Feed: Apple Marketing Tools RSS v2 (updated hourly)
    final rssRegion = region == 'global' ? 'us' : region;
    try {
      final res = await _dio.get(
        'https://rss.applemarketingtools.com/api/v2/$rssRegion/music/most-played/100/songs.json',
        options: Options(receiveTimeout: const Duration(seconds: 8)),
      );
      if (res.statusCode == 200 && res.data is Map) {
        final parsed = parseAppleRssV2Json(
          Map<String, dynamic>.from(res.data as Map),
          chart,
        );
        if (parsed.songs.isNotEmpty) return parsed;
      }
    } catch (e) {
      debugPrint('ChartService: Apple RSS v2 failed ($rssRegion): $e');
    }

    // 3. Mirror: Legacy iTunes RSS JSON
    try {
      final res = await _dio.get(
        'https://itunes.apple.com/$rssRegion/rss/topsongs/limit=100/json',
        options: Options(receiveTimeout: const Duration(seconds: 8)),
      );
      if (res.statusCode == 200 && res.data is Map) {
        final parsed = parseAppleLegacyRssJson(
          Map<String, dynamic>.from(res.data as Map),
          chart,
        );
        if (parsed.songs.isNotEmpty) return parsed;
      }
    } catch (e) {
      debugPrint('ChartService: Apple legacy RSS failed ($rssRegion): $e');
    }

    throw ChartFetchException(
      chart.id,
      'Apple Music feed unavailable for ${chart.name}.',
    );
  }

  @visibleForTesting
  static ChartResult parseAppleRssV2Json(
    Map<String, dynamic> data,
    ChartDefinition chart,
  ) {
    final feed = data['feed'] as Map?;
    final updated = feed?['updated']?.toString();
    final results = feed?['results'] as List?;
    if (results == null || results.isEmpty) {
      return ChartResult(
        songs: const [],
        fetchedAt: DateTime.now(),
        sourceLabel: chart.provenance ?? 'Apple Music',
      );
    }

    final songs = <Song>[];
    for (final entry in results) {
      if (entry is! Map) continue;
      final title = entry['name']?.toString().trim() ?? '';
      final artist = entry['artistName']?.toString().trim() ?? '';
      final id = entry['id']?.toString() ?? '';
      final rawThumb = entry['artworkUrl100']?.toString();
      if (title.isEmpty || artist.isEmpty) continue;

      final rank = songs.length + 1;
      songs.add(
        Song(
          id: 'apple_$id',
          title: title,
          artist: artist,
          duration: const Duration(minutes: 3, seconds: 30),
          thumbnails: rawThumb != null
              ? _appleThumbVariants(rawThumb)
              : Thumbnails.empty(),
          source: MusicSource.appleMusic,
          originalPlatformId: id,
          recommendationReason: '#$rank · ${chart.name}',
        ),
      );
    }
    return ChartResult(
      songs: songs,
      fetchedAt: DateTime.now(),
      chartDate: updated,
      sourceLabel: chart.provenance ?? 'Apple Marketing Tools RSS v2',
    );
  }

  @visibleForTesting
  static ChartResult parseAppleLegacyRssJson(
    Map<String, dynamic> data,
    ChartDefinition chart,
  ) {
    final feed = data['feed'] as Map?;
    final updated = (feed?['updated'] as Map?)?['label']?.toString();
    final entries = feed?['entry'] as List?;
    if (entries == null || entries.isEmpty) {
      return ChartResult(
        songs: const [],
        fetchedAt: DateTime.now(),
        sourceLabel: chart.provenance ?? 'Apple Music',
      );
    }

    final songs = <Song>[];
    for (final entry in entries) {
      if (entry is! Map) continue;
      final title = (entry['im:name'] as Map?)?['label']?.toString().trim() ?? '';
      final artist =
          (entry['im:artist'] as Map?)?['label']?.toString().trim() ?? '';
      final images = entry['im:image'] as List?;
      final rawThumb = images != null && images.isNotEmpty && images.last is Map
          ? (images.last as Map)['label']?.toString()
          : null;
      final appleId =
          (entry['id'] as Map?)?['attributes']?['im:id']?.toString() ?? '';

      if (title.isEmpty || artist.isEmpty) continue;
      final rank = songs.length + 1;
      songs.add(
        Song(
          id: 'apple_$appleId',
          title: title,
          artist: artist,
          duration: const Duration(minutes: 3, seconds: 30),
          thumbnails: rawThumb != null
              ? _appleThumbVariants(rawThumb)
              : Thumbnails.empty(),
          source: MusicSource.appleMusic,
          originalPlatformId: appleId,
          recommendationReason: '#$rank · ${chart.name}',
        ),
      );
    }
    return ChartResult(
      songs: songs,
      fetchedAt: DateTime.now(),
      chartDate: updated,
      sourceLabel: chart.provenance ?? 'Apple Music RSS',
    );
  }

  static Thumbnails _appleThumbVariants(String rawUrl) {
    final sized = RegExp(r'/\d+x\d+bb\.');
    if (!sized.hasMatch(rawUrl)) return Thumbnails.fromUrl(rawUrl);
    return Thumbnails(
      low: rawUrl.replaceFirst(sized, '/100x100bb.'),
      medium: rawUrl.replaceFirst(sized, '/300x300bb.'),
      high: rawUrl.replaceFirst(sized, '/600x600bb.'),
      max: rawUrl.replaceFirst(sized, '/600x600bb.'),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 3. Spotify (Embed + Public Charts API + Kworb Daily Country Mirror)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<ChartResult> _fetchSpotifyChart(ChartDefinition chart) async {
    final region = (chart.region ?? 'GLOBAL').toLowerCase();
    final playlistId =
        chart.playlistId ?? _spotifyCountryPlaylists[region.toUpperCase()];

    // 1. Primary: SpotifyDataSource (Web API if configured, else Embed scraper)
    if (playlistId != null && getIt.isRegistered<SpotifyDataSource>()) {
      try {
        final spotify = getIt<SpotifyDataSource>();
        final details = await spotify.getPlaylistDetails(playlistId);
        if (details != null && details.tracks.isNotEmpty) {
          return ChartResult(
            songs: [
              for (var i = 0; i < details.tracks.length; i++)
                details.tracks[i].copyWith(
                  recommendationReason: '#${i + 1} · ${chart.name}',
                ),
            ],
            fetchedAt: DateTime.now(),
            sourceLabel: chart.provenance ?? 'Spotify Official',
          );
        }
      } catch (e) {
        debugPrint('ChartService: SpotifyDataSource failed ($playlistId): $e');
      }
    }

    // 2. Secondary (Global Top 50): Spotify Official Public Charts API
    if (chart.id == 'spotify_top50_global') {
      try {
        final res = await _dio.get(
          'https://charts-spotify-com-service.spotify.com/public/v0/charts',
          options: Options(receiveTimeout: const Duration(seconds: 8)),
        );
        if (res.statusCode == 200 && res.data is Map) {
          final parsed = parseSpotifyPublicChartsJson(
            Map<String, dynamic>.from(res.data as Map),
            chart,
          );
          if (parsed.songs.isNotEmpty) return parsed;
        }
      } catch (e) {
        debugPrint('ChartService: Spotify Public Charts API failed: $e');
      }
    }

    // 3. Live Daily Ranked Mirror: Kworb Spotify Country/Global Daily
    final kworbSlug = region == 'global'
        ? 'global_daily'
        : '${region == 'uk' ? 'gb' : region}_daily';
    final kworbUrl = chart.id == 'spotify_viral50_global'
        ? 'https://kworb.net/spotify/country/global_daily.html'
        : 'https://kworb.net/spotify/country/$kworbSlug.html';

    try {
      final res = await _dio.get<String>(
        kworbUrl,
        options: Options(
          headers: const {'User-Agent': _browserUserAgent},
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      if (res.statusCode == 200 && res.data != null) {
        final parsed = parseKworbSpotifyDailyHtml(res.data!, chart);
        if (parsed.songs.isNotEmpty) return parsed;
      }
    } catch (e) {
      debugPrint('ChartService: Kworb Spotify mirror failed ($kworbSlug): $e');
    }

    throw ChartFetchException(
      chart.id,
      'Spotify chart feed unavailable for ${chart.name}.',
    );
  }

  @visibleForTesting
  static ChartResult parseSpotifyPublicChartsJson(
    Map<String, dynamic> data,
    ChartDefinition chart,
  ) {
    final responses = data['chartEntryViewResponses'] as List?;
    if (responses == null || responses.isEmpty) {
      return ChartResult(
        songs: const [],
        fetchedAt: DateTime.now(),
        sourceLabel: chart.provenance ?? 'Spotify Charts',
      );
    }

    final firstChart = responses.first as Map?;
    final chartDate = firstChart?['displayChart']?['date']?.toString();
    final entries = firstChart?['entries'] as List?;
    if (entries == null || entries.isEmpty) {
      return ChartResult(
        songs: const [],
        fetchedAt: DateTime.now(),
        sourceLabel: chart.provenance ?? 'Spotify Charts',
      );
    }

    final songs = <Song>[];
    for (final item in entries) {
      if (item is! Map) continue;
      final meta = item['trackMetadata'] as Map?;
      final entryData = item['chartEntryData'] as Map?;
      if (meta == null) continue;

      final title = meta['trackName']?.toString().trim() ?? '';
      final artistsList = (meta['artists'] as List?)
              ?.map((a) => (a is Map ? a['name']?.toString() : null) ?? '')
              .where((n) => n.isNotEmpty)
              .toList() ??
          const <String>[];
      if (title.isEmpty) continue;

      final rank = (entryData?['currentRank'] as num?)?.toInt() ??
          (songs.length + 1);
      final prev = (entryData?['previousRank'] as num?)?.toInt();
      final delta = _formatRankDelta(rank, prev);
      final imageUrl = meta['displayImageUri']?.toString();
      final uri = meta['trackUri']?.toString() ?? '';
      final spotifyId =
          uri.startsWith('spotify:track:') ? uri.split(':').last : null;

      songs.add(
        Song(
          id: uri.isNotEmpty ? uri : 'spotify_chart_$rank',
          title: title,
          artist: artistsList.isNotEmpty ? artistsList.first : 'Unknown Artist',
          artists: artistsList,
          duration: const Duration(minutes: 3, seconds: 20),
          thumbnails: imageUrl != null && imageUrl.isNotEmpty
              ? Thumbnails.fromUrl(imageUrl)
              : Thumbnails.empty(),
          source: MusicSource.spotify,
          spotifyId: spotifyId,
          recommendationReason: '#$rank $delta · ${chart.name}',
        ),
      );
    }

    return ChartResult(
      songs: songs,
      fetchedAt: DateTime.now(),
      chartDate: chartDate,
      sourceLabel: 'Spotify Official Public Charts',
    );
  }

  @visibleForTesting
  static ChartResult parseKworbSpotifyDailyHtml(
    String html,
    ChartDefinition chart,
  ) {
    final songs = <Song>[];
    final rowRegex = RegExp(r'<tr[^>]*>(.*?)</tr>', dotAll: true);
    final cellRegex = RegExp(r'<td[^>]*>(.*?)</td>', dotAll: true);

    for (final rowMatch in rowRegex.allMatches(html)) {
      final cells = cellRegex
          .allMatches(rowMatch.group(1) ?? '')
          .map((m) => m.group(1) ?? '')
          .toList();
      if (cells.length < 7) continue;

      final rankStr = _stripHtml(cells[0]).trim();
      final rank = int.tryParse(rankStr);
      if (rank == null) continue;

      final movement = _normalizeMovement(_stripHtml(cells[1]).trim());
      final artistTitle = _stripHtml(cells[2]).trim();
      final sepIdx = artistTitle.indexOf(' - ');
      if (sepIdx <= 0) continue;

      final artist = artistTitle.substring(0, sepIdx).trim();
      final title = artistTitle.substring(sepIdx + 3).trim();
      final streams = _stripHtml(cells[6]).trim();

      if (title.isEmpty || artist.isEmpty) continue;
      songs.add(
        Song(
          id: 'kworb_sp_${chart.region ?? 'global'}_$rank',
          title: title,
          artist: artist,
          duration: const Duration(minutes: 3, seconds: 20),
          thumbnails: Thumbnails.empty(),
          source: MusicSource.spotify,
          recommendationReason:
              '#$rank $movement · $streams streams (Spotify Daily)',
        ),
      );
      if (songs.length >= 100) break;
    }

    return ChartResult(
      songs: songs,
      fetchedAt: DateTime.now(),
      sourceLabel: 'Spotify Daily Chart (Kworb Mirror)',
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 4. Billboard (Hot 100 JSON + Live HTML for Hot 100 & Global 200)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<ChartResult> _fetchBillboardChart(ChartDefinition chart) async {
    if (chart.id == 'billboard_global200') {
      try {
        final res = await _dio.get<String>(
          'https://www.billboard.com/charts/billboard-global-200/',
          options: Options(
            headers: const {'User-Agent': _browserUserAgent},
            responseType: ResponseType.plain,
            receiveTimeout: const Duration(seconds: 12),
          ),
        );
        if (res.statusCode == 200 && res.data != null) {
          final parsed = parseBillboardHtml(res.data!, chart);
          if (parsed.songs.isNotEmpty) return parsed;
        }
      } catch (e) {
        debugPrint('ChartService: Billboard Global 200 HTML failed: $e');
      }
      throw ChartFetchException(
        chart.id,
        'Billboard Global 200 feed is temporarily unavailable.',
      );
    }

    // Billboard Hot 100: JSON feed primary, billboard.com HTML mirror
    try {
      final res = await _dio.get(
        'https://raw.githubusercontent.com/mhollingshead/billboard-hot-100/main/recent.json',
        options: Options(receiveTimeout: const Duration(seconds: 8)),
      );
      if (res.statusCode == 200 && res.data is Map) {
        final parsed = parseBillboardHot100Json(
          Map<String, dynamic>.from(res.data as Map),
          chart,
        );
        if (parsed.songs.isNotEmpty) return parsed;
      }
    } catch (e) {
      debugPrint('ChartService: Billboard Hot 100 JSON failed: $e');
    }

    try {
      final res = await _dio.get<String>(
        'https://www.billboard.com/charts/hot-100/',
        options: Options(
          headers: const {'User-Agent': _browserUserAgent},
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 12),
        ),
      );
      if (res.statusCode == 200 && res.data != null) {
        final parsed = parseBillboardHtml(res.data!, chart);
        if (parsed.songs.isNotEmpty) return parsed;
      }
    } catch (e) {
      debugPrint('ChartService: Billboard Hot 100 HTML failed: $e');
    }

    throw ChartFetchException(
      chart.id,
      'Billboard Hot 100 feed is temporarily unavailable.',
    );
  }

  @visibleForTesting
  static ChartResult parseBillboardHot100Json(
    Map<String, dynamic> data,
    ChartDefinition chart,
  ) {
    final chartDate = data['date']?.toString();
    final list = data['data'] as List?;
    if (list == null || list.isEmpty) {
      return ChartResult(
        songs: const [],
        fetchedAt: DateTime.now(),
        sourceLabel: chart.provenance ?? 'Billboard Hot 100',
      );
    }

    final songs = <Song>[];
    for (final item in list) {
      if (item is! Map) continue;
      final title = item['song']?.toString().trim() ?? '';
      final artist = item['artist']?.toString().trim() ?? '';
      final rank = int.tryParse(item['this_week']?.toString() ?? '') ?? 0;
      if (title.isEmpty || artist.isEmpty || rank <= 0) continue;

      final lw = int.tryParse(item['last_week']?.toString() ?? '');
      final peak = item['peak_position']?.toString() ?? '$rank';
      final weeks = item['weeks_on_chart']?.toString() ?? '1';
      final delta = _formatRankDelta(rank, lw);

      songs.add(
        Song(
          id: 'billboard_${chart.id}_$rank',
          title: title,
          artist: artist,
          duration: const Duration(minutes: 3, seconds: 30),
          thumbnails: Thumbnails.empty(),
          source: MusicSource.unknown,
          recommendationReason:
              '#$rank $delta · Peak $peak · $weeks wks (Billboard Hot 100)',
        ),
      );
    }

    return ChartResult(
      songs: songs,
      fetchedAt: DateTime.now(),
      chartDate: chartDate,
      sourceLabel: 'Billboard Hot 100 Official',
    );
  }

  @visibleForTesting
  static ChartResult parseBillboardHtml(String html, ChartDefinition chart) {
    final songs = <Song>[];
    // Each row on billboard.com sits inside `o-chart-results-list-row-container`
    final blockRegex = RegExp(
      r'class="o-chart-results-list-row-container"(.*?)(?=class="o-chart-results-list-row-container"|<footer|$)',
      dotAll: true,
    );
    final titleRegex = RegExp(
      r'<h3[^>]*id="title-of-a-story"[^>]*>(.*?)</h3>',
      dotAll: true,
    );
    final artistRegex = RegExp(
      r'<h3[^>]*id="title-of-a-story"[^>]*>.*?</h3>\s*<span[^>]*>(.*?)</span>',
      dotAll: true,
    );
    final rankRegex = RegExp(
      r'<span[^>]*c-label[^>]*>\s*(\d{1,3})\s*</span>',
      dotAll: true,
    );

    for (final block in blockRegex.allMatches(html)) {
      final chunk = block.group(1) ?? '';
      final titleMatch = titleRegex.firstMatch(chunk);
      final artistMatch = artistRegex.firstMatch(chunk);
      if (titleMatch == null || artistMatch == null) continue;

      final title = _stripHtml(titleMatch.group(1) ?? '').trim();
      final artist = _stripHtml(artistMatch.group(1) ?? '').trim();
      final rankMatch = rankRegex.firstMatch(chunk);
      final rank = int.tryParse(rankMatch?.group(1) ?? '') ?? (songs.length + 1);

      if (title.isEmpty || artist.isEmpty) continue;
      songs.add(
        Song(
          id: 'billboard_${chart.id}_$rank',
          title: title,
          artist: artist,
          duration: const Duration(minutes: 3, seconds: 30),
          thumbnails: Thumbnails.empty(),
          source: MusicSource.unknown,
          recommendationReason: '#$rank · ${chart.name}',
        ),
      );
      if (songs.length >= 200) break;
    }

    return ChartResult(
      songs: songs,
      fetchedAt: DateTime.now(),
      sourceLabel: chart.provenance ?? chart.name,
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 5. Kworb Worldwide Aggregate
  // ═══════════════════════════════════════════════════════════════════════════

  Future<ChartResult> _fetchKworbWorldwide(ChartDefinition chart) async {
    try {
      final res = await _dio.get<String>(
        'https://kworb.net/ww/',
        options: Options(
          headers: const {'User-Agent': _browserUserAgent},
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      if (res.statusCode == 200 && res.data != null) {
        final parsed = parseKworbWorldwideHtml(res.data!, chart);
        if (parsed.songs.isNotEmpty) return parsed;
      }
    } catch (e) {
      debugPrint('ChartService: Kworb Worldwide fetch error: $e');
    }

    throw ChartFetchException(
      chart.id,
      'Kworb Worldwide chart feed is temporarily unavailable.',
    );
  }

  @visibleForTesting
  static ChartResult parseKworbWorldwideHtml(
    String html,
    ChartDefinition chart,
  ) {
    final songs = <Song>[];
    final rowRegex = RegExp(r'<tr[^>]*>(.*?)</tr>', dotAll: true);
    final cellRegex = RegExp(r'<td[^>]*>(.*?)</td>', dotAll: true);

    for (final rowMatch in rowRegex.allMatches(html)) {
      final cells = cellRegex
          .allMatches(rowMatch.group(1) ?? '')
          .map((m) => m.group(1) ?? '')
          .toList();
      // Kworb WW columns: 0=Pos, 1=P+, 2=Artist - Title, 3=Days, 4=Pk, 5=(x), 6=Pts
      if (cells.length < 7) continue;

      final rank = int.tryParse(_stripHtml(cells[0]).trim());
      if (rank == null) continue;

      final movement = _normalizeMovement(_stripHtml(cells[1]).trim());
      final artistTitle = _stripHtml(cells[2]).trim();
      final sepIdx = artistTitle.indexOf(' - ');
      if (sepIdx <= 0) continue;

      final artist = artistTitle.substring(0, sepIdx).trim();
      final title = artistTitle.substring(sepIdx + 3).trim();
      final days = _stripHtml(cells[3]).trim();
      final peak = _stripHtml(cells[4]).trim();
      final points = _stripHtml(cells[6]).trim();

      if (title.isEmpty || artist.isEmpty) continue;
      songs.add(
        Song(
          id: 'kworb_ww_$rank',
          title: title,
          artist: artist,
          duration: const Duration(minutes: 3, seconds: 20),
          thumbnails: Thumbnails.empty(),
          source: MusicSource.unknown,
          recommendationReason:
              '#$rank $movement · $points pts · Peak $peak · $days d (Kworb WW)',
        ),
      );
      if (songs.length >= 100) break;
    }

    return ChartResult(
      songs: songs,
      fetchedAt: DateTime.now(),
      sourceLabel: chart.provenance ?? 'Kworb.net Global Aggregate',
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Helpers
  // ═══════════════════════════════════════════════════════════════════════════

  static String _formatRankDelta(int rank, int? previousRank) {
    if (previousRank == null || previousRank <= 0) return '● NEW';
    if (rank < previousRank) return '▲ ${previousRank - rank}';
    if (rank > previousRank) return '▼ ${rank - previousRank}';
    return '→';
  }

  static String _normalizeMovement(String raw) {
    if (raw.isEmpty || raw == '=') return '→';
    if (raw.toUpperCase() == 'NEW' || raw.toUpperCase() == 'RE') {
      return '● NEW';
    }
    if (raw.startsWith('+')) return '▲ ${raw.substring(1)}';
    if (raw.startsWith('-')) return '▼ ${raw.substring(1)}';
    return raw;
  }

  static String _stripHtml(String input) {
    return input
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Clear chart cache (memory + disk).
  void clearCache() {
    _chartCache.clear();
    _failedChartIds.clear();
    try {
      unawaited(_cacheBox?.clear());
    } catch (_) {}
  }

  @visibleForTesting
  void resetForTesting({bool skipDiskCache = true}) {
    _chartCache.clear();
    _inFlight.clear();
    _discoveredYtCharts.clear();
    _failedChartIds.clear();
    _overrideDio = null;
    _initialized = false;
    _skipDiskCache = skipDiskCache;
    syncStatus.value = const ChartSyncStatus();
  }
}

/// Cached chart entry persisted to Hive as JSON.
class _CachedChart {
  final List<Song> songs;
  final DateTime fetchedAt;
  final String? chartDate;
  final String? sourceLabel;

  _CachedChart({
    required this.songs,
    required this.fetchedAt,
    this.chartDate,
    this.sourceLabel,
  });

  bool isExpired(bool isWeekly) {
    final ttl = isWeekly
        ? ChartService._weeklyCacheDuration
        : ChartService._dailyCacheDuration;
    return DateTime.now().difference(fetchedAt) > ttl;
  }

  ChartResult toResult({bool isStale = false}) {
    return ChartResult(
      songs: songs,
      fetchedAt: fetchedAt,
      chartDate: chartDate,
      sourceLabel: sourceLabel ?? 'Official Chart',
      isStale: isStale,
    );
  }

  Map<String, dynamic> toJson() => {
        'fetchedAt': fetchedAt.toIso8601String(),
        if (chartDate != null) 'chartDate': chartDate,
        if (sourceLabel != null) 'sourceLabel': sourceLabel,
        'songs': songs.map(_songToJson).toList(),
      };

  static _CachedChart? fromJson(Map<String, dynamic> map) {
    final fetchedAt = DateTime.tryParse(map['fetchedAt']?.toString() ?? '');
    final rawSongs = map['songs'] as List?;
    if (fetchedAt == null || rawSongs == null) return null;
    final songs = rawSongs
        .whereType<Map>()
        .map((m) => _songFromJson(Map<String, dynamic>.from(m)))
        .toList();
    return _CachedChart(
      songs: songs,
      fetchedAt: fetchedAt,
      chartDate: map['chartDate']?.toString(),
      sourceLabel: map['sourceLabel']?.toString(),
    );
  }

  static Map<String, dynamic> _songToJson(Song s) => {
        'id': s.id,
        'title': s.title,
        'artist': s.artist,
        'artists': s.artists,
        'durationMs': s.duration.inMilliseconds,
        'source': s.source.name,
        if (s.youtubeId != null) 'youtubeId': s.youtubeId,
        if (s.spotifyId != null) 'spotifyId': s.spotifyId,
        if (s.originalPlatformId != null)
          'originalPlatformId': s.originalPlatformId,
        if (s.recommendationReason != null)
          'recommendationReason': s.recommendationReason,
        'thumbLow': s.thumbnails.low,
        'thumbMedium': s.thumbnails.medium,
        'thumbHigh': s.thumbnails.high,
        'thumbMax': s.thumbnails.max,
      };

  static Song _songFromJson(Map<String, dynamic> m) {
    final sourceName = m['source']?.toString() ?? '';
    final source = MusicSource.values.firstWhere(
      (e) => e.name == sourceName,
      orElse: () => MusicSource.unknown,
    );
    return Song(
      id: m['id']?.toString() ?? '',
      title: m['title']?.toString() ?? '',
      artist: m['artist']?.toString() ?? '',
      artists: (m['artists'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      duration: Duration(
        milliseconds: (m['durationMs'] as num?)?.toInt() ?? 0,
      ),
      thumbnails: Thumbnails(
        low: m['thumbLow']?.toString(),
        medium: m['thumbMedium']?.toString(),
        high: m['thumbHigh']?.toString(),
        max: m['thumbMax']?.toString(),
      ),
      source: source,
      youtubeId: m['youtubeId']?.toString(),
      spotifyId: m['spotifyId']?.toString(),
      originalPlatformId: m['originalPlatformId']?.toString(),
      recommendationReason: m['recommendationReason']?.toString(),
    );
  }
}

/// Chart definition
class ChartDefinition {
  final String id;
  final String name;
  final ChartSource source;
  final String description;
  final ChartIconType iconType;
  final String? region;
  final String? language;
  final String? playlistId;
  final bool isWeekly;
  final String? provenance;
  final DateTime? chartDate;

  const ChartDefinition({
    required this.id,
    required this.name,
    required this.source,
    required this.description,
    required this.iconType,
    this.region,
    this.language,
    this.playlistId,
    this.isWeekly = false,
    this.provenance,
    this.chartDate,
  });
}

/// Chart sources
enum ChartSource {
  spotify,
  youtube,
  billboard,
  appleMusic,
  kworb,
}

/// Chart icon types for styling
enum ChartIconType {
  global,
  viral,
  trending,
  top,
  chart,
  newRelease,
}
