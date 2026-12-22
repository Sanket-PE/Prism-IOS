import 'dart:async';

import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;
import '../../../../core/services/instance_health_service.dart';
import '../../../../core/services/stream_cache_service.dart';
import '../../../../core/services/youtube_manifest_resolver.dart';
import '../../../../core/utils/ios_support.dart';
import '../../../../core/utils/link_validation.dart';
import '../../../../core/utils/logger.dart';
import '../../../../domain/entities/playlist.dart';
import '../../../../domain/entities/song.dart';
import '../../../../domain/entities/stream_info.dart' as domain;
import 'invidious_datasource.dart';
import 'piped_datasource.dart';

/// Data source for YouTube Music API operations
abstract class YouTubeMusicDataSource {
  /// Get stream URL for a video
  Future<domain.StreamInfo> getStreamUrl(
    String videoId, {
    AudioQuality preferredQuality = AudioQuality.high,
    bool forceRefresh = false,
  });

  /// Get all available streams for a video
  Future<List<domain.StreamInfo>> getAvailableStreams(String videoId);

  /// Get related/recommended songs
  Future<List<Song>> getRelatedSongs(String videoId, {int limit = 20});

  /// Get video/song details
  Future<Song> getSongDetails(String videoId);

  /// Get playlist details and tracks
  Future<Playlist> getPlaylistDetails(String playlistId, {int page = 1});

  /// Get YouTube Music charts
  Future<List<Song>> getCharts({String region = 'US', int limit = 50});

  /// Search songs via YouTube Explode
  Future<List<Song>> searchSongs(String query, {int limit = 20});
}

/// Implementation using youtube_explode_dart
class YouTubeMusicDataSourceImpl implements YouTubeMusicDataSource {
  static const Duration _metadataTimeout = Duration(seconds: 10);
  static const Duration _playlistTimeout = Duration(seconds: 15);
  static const int _maxPlaylistTracks = 200;

  final yt.YoutubeExplode _youtube;
  final bool _ownsYoutube;
  final InvidiousDataSource _invidious;
  final PipedDataSource _piped;
  final StreamCacheService? _cache;

  YouTubeMusicDataSourceImpl({
    yt.YoutubeExplode? youtube,
    InvidiousDataSource? invidious,
    PipedDataSource? piped,
    StreamCacheService? cache,
    InstanceHealthService? healthService,
  }) : _youtube = youtube ?? yt.YoutubeExplode(),
       _ownsYoutube = youtube == null,
       _invidious =
           invidious ?? InvidiousDataSource(healthService: healthService),
       _piped = piped ?? PipedDataSource(healthService: healthService),
       _cache = cache;

  // Lightweight rate limiting + caching to keep fetches snappy without hitting limits
  DateTime _nextAvailableRequestTime = DateTime.fromMillisecondsSinceEpoch(0);
  static const _minRequestInterval = Duration(
    milliseconds: 300,
  ); // balance between responsiveness and rate-limit avoidance

  /// Wait before making request to avoid rate limiting (concurrency-safe)
  Future<void> _waitForRateLimit() async {
    final now = DateTime.now();
    final scheduled = now.isAfter(_nextAvailableRequestTime)
        ? now
        : _nextAvailableRequestTime;
    _nextAvailableRequestTime = scheduled.add(_minRequestInterval);
    final waitTime = scheduled.difference(now);
    if (waitTime > Duration.zero) {
      logDebug(
        'YouTubeDataSource: Rate limiting - waiting ${waitTime.inMilliseconds}ms',
      );
      await Future.delayed(waitTime);
    }
  }

  /// Retry a search operation with exponential backoff
  Future<T> _retrySearch<T>(
    Future<T> Function() operation, {
    int maxRetries = 2,
    Duration initialDelay = const Duration(seconds: 2),
  }) async {
    int attempt = 0;
    Duration delay = initialDelay;

    while (true) {
      try {
        await _waitForRateLimit();
        return await operation();
      } catch (e) {
        attempt++;
        if (attempt > maxRetries ||
            !e.toString().contains('Redirect limit exceeded')) {
          rethrow;
        }

        logDebug(
          'YouTubeDataSource: Retry attempt $attempt after ${delay.inSeconds}s due to rate limit',
        );
        await Future.delayed(delay);
        delay *= 2; // Exponential backoff
      }
    }
  }

  Future<yt.StreamManifest> _fetchAudioManifest(String videoId) async {
    return YouTubeManifestResolver.fetchAudioManifest(
      _youtube,
      videoId,
      onClientFailure: (clientName, e) {
        logDebug('YouTubeDataSource: $clientName client failed ($e), falling back...');
      },
    );
  }

  yt.AudioOnlyStreamInfo _selectStreamForQuality(
    List<yt.AudioOnlyStreamInfo> audioStreams,
    AudioQuality preferredQuality,
  ) {
    switch (preferredQuality) {
      case AudioQuality.ultra:
      case AudioQuality.high:
        return _selectBestAudioStream(audioStreams, preferWebM: true);
      case AudioQuality.medium:
        return _selectMediumQualityStream(audioStreams);
      case AudioQuality.low:
        return _selectLowQualityStream(audioStreams);
    }
  }

  domain.StreamInfo _buildStreamInfo(yt.AudioOnlyStreamInfo selectedStream) {
    final directUrl = selectedStream.url.toString();
    return domain.StreamInfo(
      url: directUrl,
      codec: selectedStream.codec.subtype,
      bitrate: selectedStream.bitrate.kiloBitsPerSecond.toInt(),
      container: selectedStream.container.name,
      quality: bitrateToQuality(
        selectedStream.bitrate.kiloBitsPerSecond.toInt(),
        selectedStream.codec.subtype,
      ),
      contentLength: selectedStream.size.totalBytes,
      expiresAt: _extractExpiryFromUrl(directUrl),
      isAudioOnly: true,
      headers: const {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
      },
    );
  }

  @override
  Future<domain.StreamInfo> getStreamUrl(
    String videoId, {
    AudioQuality preferredQuality = AudioQuality.high,
    bool forceRefresh = false,
  }) async {
    if (videoId.trim().isEmpty) {
      throw ArgumentError.value(videoId, 'videoId', 'must not be empty');
    }

    final totalStopwatch = Stopwatch()..start();
    logDebug('YouTubeDataSource: Getting stream URL for $videoId');

    if (forceRefresh) {
      logDebug('YouTubeDataSource: Bypassing cache for $videoId (forceRefresh: true)');
      _cache?.invalidate(videoId);
    } else {
      final cached = _cache?.getCached(videoId, preferredQuality);
      if (cached != null) {
        totalStopwatch.stop();
        logDebug(
          'YouTubeDataSource: Stream cache HIT for $videoId ($preferredQuality) '
          'in ${totalStopwatch.elapsedMilliseconds}ms',
        );
        return cached;
      }
    }

    // Primary approach: YouTube Explode (direct streams - most reliable)
    // Strict audio-only path: fetch manifest once, select audio stream only.
    try {
      logDebug(
        'YouTubeDataSource: Trying YouTube Explode (audio-only manifest)...',
      );
      final manifest = await _fetchAudioManifest(videoId);

      // Audio-only streams only — muxed streams contain video data which
      // wastes bandwidth and is more likely to be blocked by YouTube.
      final audioStreams = manifest.audioOnly
          .where((s) => isSafePublicHttpsUrl(s.url.toString()))
          .where((s) => IosSupport.canPlay(s.container.name))
          .toList()
        ..sort(
          (a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
        );

      if (audioStreams.isNotEmpty) {
        logDebug(
          'YouTubeDataSource: Found ${audioStreams.length} pure audio streams',
        );

        final selectedStream = _selectStreamForQuality(
          audioStreams,
          preferredQuality,
        );
        totalStopwatch.stop();

        logDebug('YouTubeDataSource: ✓ YouTube Explode SUCCESS (pure audio ${selectedStream.codec.subtype})');
        logDebug(
          '  - ${selectedStream.container.name} ${selectedStream.codec.subtype} '
          '${selectedStream.bitrate.kiloBitsPerSecond}kbps',
        );

        final streamInfo = _buildStreamInfo(selectedStream);
        _cache?.cache(
          videoId,
          streamInfo,
          quality: preferredQuality,
        );
        return streamInfo;
      }

      throw Exception('No safe audio streams available for video $videoId');
    } catch (e) {
      logDebug('YouTubeDataSource: ✗ YouTube Explode failed: $e');
      final errorText = e.toString();

      if (_isVideoStream403Error(errorText)) {
        logDebug(
          'YouTubeDataSource: Skipping retries for video-stream 403 '
          '(not needed for audio playback)',
        );
      }

      // On rate limiting, single retry after short delay
      if (_isRateLimitError(errorText) && !_isVideoStream403Error(errorText)) {
        logDebug(
          'YouTubeDataSource: Rate limited, retrying in 1.5 seconds...',
        );
        await Future.delayed(const Duration(milliseconds: 1500));

        try {
          final manifest = await _fetchAudioManifest(videoId);

          final audioStreams = manifest.audioOnly
              .where((s) => isSafePublicHttpsUrl(s.url.toString()))
              .where((s) => IosSupport.canPlay(s.container.name))
              .toList()
            ..sort(
              (a, b) =>
                  b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
            );

          if (audioStreams.isNotEmpty) {
            final selectedStream = _selectStreamForQuality(
              audioStreams,
              preferredQuality,
            );

            logDebug('YouTubeDataSource: ✓ YouTube Explode RETRY SUCCESS (pure audio ${selectedStream.codec.subtype})');

            final streamInfo = _buildStreamInfo(selectedStream);
            _cache?.cache(
              videoId,
              streamInfo,
              quality: preferredQuality,
            );
            return streamInfo;
          }
        } catch (retryE) {
          logDebug('YouTubeDataSource: ✗ Retry also failed: $retryE');
        }
      }
    }

    totalStopwatch.stop();
    logDebug(
      'YouTubeDataSource: YouTube Explode could not extract audio stream for $videoId '
      'in ${totalStopwatch.elapsedMilliseconds}ms',
    );
    throw Exception('YouTube Explode failed to extract stream for $videoId');
  }

  bool _isRateLimitError(String errorText) {
    final lower = errorText.toLowerCase();
    return lower.contains('429') || lower.contains('rate limit');
  }

  bool _isVideoStream403Error(String errorText) {
    final lower = errorText.toLowerCase();
    if (!lower.contains('403')) return false;

    final streamMatch = RegExp(r'stream:\s*(\d+)').firstMatch(lower);
    if (streamMatch == null) return false;

    final streamId = streamMatch.group(1);
    const audioItags = {'139', '140', '141', '171', '172', '249', '250', '251'};
    return streamId != null && !audioItags.contains(streamId);
  }

  @override
  Future<List<domain.StreamInfo>> getAvailableStreams(String videoId) async {
    if (videoId.trim().isEmpty) return const [];
    final manifest = await _fetchAudioManifest(videoId);

    return manifest.audioOnly
        .where((s) => isSafePublicHttpsUrl(s.url.toString()))
        .where((s) => IosSupport.canPlay(s.container.name))
        .map(
          (s) => domain.StreamInfo(
            url: s.url.toString(),
            codec: s.codec.subtype,
            bitrate: s.bitrate.kiloBitsPerSecond.toInt(),
            container: s.container.name,
            quality: bitrateToQuality(
              s.bitrate.kiloBitsPerSecond.toInt(),
              s.codec.subtype,
            ),
            contentLength: s.size.totalBytes,
            isAudioOnly: true,
            headers: const {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
            },
          ),
        )
        .toList();
  }

  @override
  Future<List<Song>> getRelatedSongs(String videoId, {int limit = 20}) async {
    if (videoId.trim().isEmpty) return const [];
    try {
      // Try YouTube's Mix/Radio playlist for the video — better related content
      final mixPlaylistId = 'RDMM$videoId';
      try {
        final videos = await _youtube.playlists
            .getVideos(mixPlaylistId)
            .take(limit + 10)
            .toList()
            .timeout(_playlistTimeout);
        if (videos.length > 1) {
          logDebug(
            'YouTubeDataSource: Got ${videos.length} from Mix playlist',
          );
          // Skip the first entry (usually the source song itself)
          final related = _filterRelatedSongs(
            videos.skip(1).map(_videoToSong),
            videoId,
            limit,
          );
          if (related.isNotEmpty) return related;
        }
      } catch (_) {
        logDebug(
          'YouTubeDataSource: Mix playlist fetch failed, falling back to search',
        );
      }

      // Fallback 1: search by author + title (also cascades into Piped search)
      try {
        final video = await _youtube.videos.get(videoId).timeout(_metadataTimeout);
        final query = '${video.author} ${video.title.split('-').first.trim()}';
        final bySearch = await _searchSongsByQuery(query, limit: limit);
        final filtered = bySearch.where((s) => s.playableId != videoId).toList();
        if (filtered.isNotEmpty) return filtered;
      } catch (e) {
        logDebug('YouTubeDataSource: Related search fallback failed: $e');
      }

      // Fallback 2: Invidious Mix endpoint (/api/v1/mixes/RDMM...)
      try {
        final mix = await _invidious
            .getPlaylistDetails(mixPlaylistId)
            .timeout(_metadataTimeout);
        if (mix != null && mix.songs.isNotEmpty) {
          final fromInvidious = _filterRelatedSongs(mix.songs, videoId, limit);
          if (fromInvidious.isNotEmpty) return fromInvidious;
        }
      } catch (e) {
        logDebug('YouTubeDataSource: Invidious mix fallback failed: $e');
      }

      // Fallback 3: Piped /streams relatedStreams
      final details = await _piped
          .getVideoDetails(videoId)
          .timeout(_metadataTimeout);
      final relatedRaw = details?['relatedStreams'] as List?;
      if (relatedRaw != null && relatedRaw.isNotEmpty) {
        final pipedSongs = relatedRaw
            .whereType<Map<String, dynamic>>()
            .map(_pipedItemToSong)
            .whereType<Song>();
        return _filterRelatedSongs(pipedSongs, videoId, limit);
      }

      return [];
    } catch (e) {
      logDebug('YouTubeDataSource: getRelatedSongs error: $e');
      return [];
    }
  }

  List<Song> _filterRelatedSongs(
    Iterable<Song> candidates,
    String sourceVideoId,
    int limit,
  ) {
    return candidates
        .where(
          (s) =>
              s.playableId != sourceVideoId &&
              s.duration.inSeconds >= 60 &&
              s.duration.inSeconds <= 600 &&
              !_isLikelyNonMusic(s),
        )
        .take(limit)
        .toList();
  }

  List<Song> _dedupMusicSongs(Iterable<Song> candidates, int limit) {
    final songs = <Song>[];
    final seen = <String>{};

    for (final song in candidates) {
      if (songs.length >= limit) break;
      final trackKey = '${song.title.toLowerCase()}|${song.artist.toLowerCase()}';
      if (!seen.add(trackKey)) continue;
      if (song.duration.inSeconds < 45 || song.duration.inSeconds > 720) {
        continue;
      }
      if (_isLikelyNonMusic(song)) continue;
      songs.add(song);
    }

    return songs;
  }

  Future<List<Song>> _searchSongsByQuery(String query, {int limit = 20}) async {
    if (query.trim().isEmpty) return const [];
    try {
      final results = await _retrySearch(
        () => _youtube.search.search(query).timeout(_metadataTimeout),
      );
      final songs = _dedupMusicSongs(
        results.whereType<yt.SearchVideo>().map(_videoToSong),
        limit,
      );
      if (songs.isNotEmpty) return songs;
      logDebug(
        'YouTubeDataSource: YoutubeExplode search returned 0 songs for "$query", trying Piped',
      );
    } catch (e) {
      logDebug(
        'YouTubeDataSource: _searchSongsByQuery failed for "$query": $e — trying Piped fallback',
      );
    }

    try {
      final pipedItems = await _piped
          .search(query, filter: 'music_songs')
          .timeout(_metadataTimeout);
      return _dedupMusicSongs(
        pipedItems.map(_pipedItemToSong).whereType<Song>(),
        limit,
      );
    } catch (e) {
      logDebug('YouTubeDataSource: Piped search fallback failed for "$query": $e');
      return [];
    }
  }

  @override
  Future<List<Song>> searchSongs(String query, {int limit = 20}) async {
    return _searchSongsByQuery(query, limit: limit);
  }

  @override
  Future<Song> getSongDetails(String videoId) async {
    if (videoId.trim().isEmpty) {
      throw ArgumentError.value(videoId, 'videoId', 'must not be empty');
    }
    try {
      final video = await _youtube.videos.get(videoId).timeout(_metadataTimeout);
      return _videoToSong(video);
    } catch (primaryError) {
      logDebug(
        'YouTubeDataSource: getSongDetails failed for $videoId ($primaryError), trying Piped fallback',
      );
      final details = await _piped
          .getVideoDetails(videoId)
          .timeout(_metadataTimeout);
      if (details != null) {
        final rawTitle = (details['title'] ?? '').toString().trim();
        if (rawTitle.isNotEmpty) {
          final seconds = (details['duration'] as num?)?.toInt();
          return _buildYouTubeSong(
            videoId: videoId,
            rawTitle: rawTitle,
            channelName: (details['uploader'] ?? 'YouTube').toString(),
            duration: seconds != null && seconds > 0
                ? Duration(seconds: seconds)
                : const Duration(minutes: 3),
            thumbnailUrl: details['thumbnailUrl']?.toString(),
          );
        }
      }
      rethrow;
    }
  }

  @override
  Future<Playlist> getPlaylistDetails(String playlistId, {int page = 1}) async {
    if (playlistId.trim().isEmpty) {
      return Playlist(
        id: playlistId,
        name: 'Playlist',
        songs: const [],
        isUserCreated: false,
      );
    }

    if (page > 1) {
      final alt = await _invidious
          .getPlaylistDetails(playlistId, page: page)
          .timeout(_playlistTimeout);
      if (alt != null) {
        final thumbUrl = alt.thumbnailUrl;
        return Playlist(
          id: playlistId,
          name: alt.title,
          author: alt.author,
          description: alt.description,
          thumbnails: thumbUrl != null && isSafePublicHttpsUrl(thumbUrl)
              ? Thumbnails.fromUrl(thumbUrl)
              : null,
          songs: alt.songs,
          isUserCreated: false,
        );
      }
      return Playlist(
        id: playlistId,
        name: 'Playlist',
        songs: const [],
        isUserCreated: false,
      );
    }

    // Metadata first — playlists.get is still served reliably.
    String? name;
    String? author;
    String? description;
    Thumbnails? thumbnails;
    try {
      final playlist = await _youtube.playlists
          .get(playlistId)
          .timeout(_metadataTimeout);
      name = playlist.title;
      author = playlist.author;
      description = playlist.description;
      try {
        final thumbnailUrl = playlist.thumbnails.maxResUrl;
        if (thumbnailUrl.isNotEmpty && isSafePublicHttpsUrl(thumbnailUrl)) {
          thumbnails = Thumbnails.fromUrl(thumbnailUrl);
        }
      } catch (_) {
        thumbnails = null;
      }
    } catch (e) {
      logDebug('YouTubeDataSource: playlists.get failed for $playlistId: $e');
    }

    // Tracks: cap at _maxPlaylistTracks so 2,000-track playlists never hang or OOM.
    List<Song> songs = const [];
    try {
      final videos = await _youtube.playlists
          .getVideos(playlistId)
          .take(_maxPlaylistTracks)
          .toList()
          .timeout(_playlistTimeout);
      songs = videos.map(_videoToSong).toList();
    } catch (e) {
      logDebug('YouTubeDataSource: getVideos failed for $playlistId: $e');
    }

    if (songs.isEmpty || name == null) {
      final alt = await _invidious
          .getPlaylistDetails(playlistId, page: page)
          .timeout(_playlistTimeout);
      if (alt != null) {
        if (songs.isEmpty) songs = alt.songs;
        name ??= alt.title;
        author ??= alt.author;
        description ??= alt.description;
        final thumbUrl = alt.thumbnailUrl;
        thumbnails ??= thumbUrl != null && isSafePublicHttpsUrl(thumbUrl)
            ? Thumbnails.fromUrl(thumbUrl)
            : null;
      }
    }

    // Calculate total duration
    Duration totalDuration = Duration.zero;
    for (final song in songs) {
      totalDuration = totalDuration + song.duration;
    }

    return Playlist(
      id: playlistId,
      name: (name == null || name.isEmpty) ? 'YouTube Playlist' : name,
      description: description,
      thumbnails: thumbnails ?? Thumbnails.empty(),
      author: author,
      trackCount: songs.length,
      totalDuration: totalDuration,
      songs: songs,
      youtubePlaylistId: playlistId,
    );
  }

  @override
  Future<List<Song>> getCharts({String region = 'US', int limit = 50}) async {
    // Search for trending music with region-specific query
    // YouTube's search naturally adapts to regional content
    final regionQuery = region.toUpperCase();
    logDebug('YouTubeDataSource: Fetching charts for region: $regionQuery');

    final currentYear = DateTime.now().year;
    // Region-specific search strategies
    final searchQueries = [
      'top hits $regionQuery $currentYear',
      'trending music $regionQuery $currentYear',
      'popular songs $regionQuery',
    ];

    final allSongs = <Song>[];
    final seen = <String>{};

    for (final query in searchQueries) {
      if (allSongs.length >= limit) break;

      try {
        final searchResults = await _retrySearch(
          () => _youtube.search.search(query).timeout(_metadataTimeout),
        );

        for (final result in searchResults) {
          if (allSongs.length >= limit) break;
          if (result is! yt.SearchVideo) continue;

          final song = _videoToSong(result);
          final trackKey =
              '${song.title.toLowerCase()}|${song.artist.toLowerCase()}';

          // Skip duplicates and invalid durations
          if (seen.contains(trackKey)) continue;
          if (song.duration.inSeconds < 90 || song.duration.inSeconds > 420) {
            continue;
          }

          seen.add(trackKey);
          allSongs.add(song);
        }
      } catch (e) {
        logDebug('YouTubeDataSource: Chart query "$query" failed: $e');
      }
    }

    logDebug(
      'YouTubeDataSource: Returning ${allSongs.length} chart songs for $regionQuery',
    );
    return allSongs.take(limit).toList();
  }

  /// Parse a duration string like "3:45" or "1:02:30" into a [Duration].
  Duration? _parseDuration(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split(':').map((s) => int.tryParse(s) ?? 0).toList();
    if (parts.length == 3) {
      return Duration(hours: parts[0], minutes: parts[1], seconds: parts[2]);
    } else if (parts.length == 2) {
      return Duration(minutes: parts[0], seconds: parts[1]);
    }
    return null;
  }

  // Helper methods
  String? _extractVideoId(String? rawUrlOrId) {
    if (rawUrlOrId == null || rawUrlOrId.isEmpty) return null;
    if (!rawUrlOrId.contains('/') && !rawUrlOrId.contains('?')) {
      return rawUrlOrId;
    }
    final uri = Uri.tryParse(rawUrlOrId);
    final v = uri?.queryParameters['v'];
    if (v != null && v.isNotEmpty) return v;
    if (uri != null && uri.pathSegments.isNotEmpty) {
      final last = uri.pathSegments.last;
      if (last.isNotEmpty && last != 'watch') return last;
    }
    return null;
  }

  Song? _pipedItemToSong(Map<String, dynamic> item) {
    final videoId = _extractVideoId(
      item['url']?.toString() ?? item['videoId']?.toString(),
    );
    final rawTitle = (item['title'] ?? '').toString().trim();
    if (videoId == null || videoId.isEmpty || rawTitle.isEmpty) return null;

    final channelName =
        (item['uploaderName'] ?? item['uploader'] ?? 'YouTube').toString();
    final seconds = (item['duration'] as num?)?.toInt();
    // Skip livestreams (-1) or empty durations when filtering Piped tracks.
    final duration = seconds != null && seconds > 0
        ? Duration(seconds: seconds)
        : Duration.zero;
    final thumbnailUrl =
        item['thumbnail']?.toString() ?? item['thumbnailUrl']?.toString();

    return _buildYouTubeSong(
      videoId: videoId,
      rawTitle: rawTitle,
      channelName: channelName,
      duration: duration,
      thumbnailUrl: thumbnailUrl,
    );
  }

  Song _buildYouTubeSong({
    required String videoId,
    required String rawTitle,
    required String channelName,
    Duration? duration,
    String? thumbnailUrl,
  }) {
    // ── Clean title ──
    final cleanTitle = rawTitle
        .replaceAll(
          RegExp(
            r'[\[\(]\s*(?:official\s*(?:music\s*)?(?:video|audio|lyric(?:s)?\s*(?:video)?|visuali[sz]er|mv)|'
            r'lyric(?:s)?\s*(?:video)?|music\s*video|audio|(?:full\s*)?hd|hq|4k|360°?|'
            r'explicit|clean\s*version|remastered|remaster|official)\s*[\]\)]',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    String artist = channelName;
    String songName = cleanTitle;

    final dashIdx = cleanTitle.indexOf(' - ');
    if (dashIdx > 0) {
      final before = cleanTitle.substring(0, dashIdx).trim();
      final after = cleanTitle.substring(dashIdx + 3).trim();
      if (before.isNotEmpty && after.isNotEmpty) {
        artist = before;
        songName = after;
      }
    }

    artist = artist
        .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '')
        .trim();
    artist = artist
        .replaceAll(RegExp(r'VEVO$', caseSensitive: false), '')
        .trim();

    final safeThumbnail =
        thumbnailUrl != null && isSafePublicHttpsUrl(thumbnailUrl)
            ? thumbnailUrl
            : null;

    return Song(
      id: videoId,
      title: songName,
      artist: artist,
      duration: duration ?? const Duration(minutes: 3),
      thumbnails: safeThumbnail != null
          ? Thumbnails.fromUrl(safeThumbnail)
          : Thumbnails.empty(),
      // Mark the source so MediaResolver's YouTube stream heuristics and
      // lyrics matching treat these songs correctly.
      source: MusicSource.youtube,
      youtubeId: videoId,
    );
  }

  Song _videoToSong(dynamic video) {
    String videoId;
    String title;
    String channelName;
    String? thumbnailUrl;
    Duration? duration;

    try {
      // 1. Safe extraction using dynamic property access (Duck Typing)
      // This bypasses strict class checks (yt.Video, yt.SearchVideo, yt.PlaylistVideo)
      // and just looks for the data we need, making it immune to package version changes.

      videoId = video.id.value.toString();
      title = video.title.toString();
      channelName = video.author.toString();

      // Safely extract thumbnail
      try {
        if (video.thumbnails != null && video.thumbnails.isNotEmpty) {
          // Check if it has maxResUrl property first
          try {
            thumbnailUrl = video.thumbnails.maxResUrl.toString();
          } catch (_) {
            // Fallback to the first available URL
            thumbnailUrl = video.thumbnails.first.url.toString();
          }
        }
      } catch (e) {
        thumbnailUrl = null;
      }

      // Safely extract duration (Handles both String and Duration types)
      final rawDuration = video.duration;
      if (rawDuration is Duration) {
        duration = rawDuration;
      } else if (rawDuration is String) {
        duration = _parseDuration(rawDuration);
      } else {
        duration = const Duration(minutes: 3);
      }
    } catch (e) {
      throw Exception('Unsupported video structure: ${video.runtimeType} - $e');
    }

    return _buildYouTubeSong(
      videoId: videoId,
      rawTitle: title,
      channelName: channelName,
      duration: duration,
      thumbnailUrl: thumbnailUrl,
    );
  }

  /// Select the best audio stream (highest quality) similar to yt-dlp's 'bestaudio'
  yt.AudioOnlyStreamInfo _selectBestAudioStream(
    List<yt.AudioOnlyStreamInfo> streams, {
    bool preferWebM = true,
  }) {
    if (streams.isEmpty) throw Exception('No audio streams available');

    // First, try to find the highest bitrate WebM/Opus stream (modern, efficient codec)
    if (preferWebM) {
      final webmStreams = streams
          .where(
            (s) =>
                s.container.name.toLowerCase() == 'webm' &&
                s.codec.subtype.toLowerCase().contains('opus'),
          )
          .toList();

      if (webmStreams.isNotEmpty) {
        final bestWebm = webmStreams.first; // Already sorted by bitrate
        logDebug(
          'YouTubeDataSource: Selected best WebM/Opus: ${bestWebm.bitrate.kiloBitsPerSecond}kbps',
        );
        return bestWebm;
      }

      // If no Opus, try any WebM
      final anyWebm = streams
          .where((s) => s.container.name.toLowerCase() == 'webm')
          .toList();
      if (anyWebm.isNotEmpty) {
        logDebug(
          'YouTubeDataSource: Selected best WebM: ${anyWebm.first.bitrate.kiloBitsPerSecond}kbps',
        );
        return anyWebm.first;
      }
    }

    // Fall back to highest bitrate stream regardless of container
    final best = streams.first;
    logDebug(
      'YouTubeDataSource: Selected highest bitrate stream: ${best.container.name} ${best.bitrate.kiloBitsPerSecond}kbps',
    );
    return best;
  }

  /// Select medium quality stream (around 128-160 kbps)
  yt.AudioOnlyStreamInfo _selectMediumQualityStream(
    List<yt.AudioOnlyStreamInfo> streams,
  ) {
    // Look for streams in the 128-160 kbps range
    final mediumQualityStreams = streams
        .where(
          (s) =>
              s.bitrate.kiloBitsPerSecond >= 128 &&
              s.bitrate.kiloBitsPerSecond <= 160,
        )
        .toList();

    if (mediumQualityStreams.isNotEmpty) {
      // Prefer WebM in this range
      final webmMedium = mediumQualityStreams
          .where((s) => s.container.name.toLowerCase() == 'webm')
          .toList();
      if (webmMedium.isNotEmpty) {
        return webmMedium.first;
      }
      return mediumQualityStreams.first;
    }

    // If no medium quality, pick middle stream
    final middleIndex = streams.length ~/ 2;
    return streams[middleIndex];
  }

  /// Select low quality stream (lowest bitrate but still prefer WebM)
  yt.AudioOnlyStreamInfo _selectLowQualityStream(
    List<yt.AudioOnlyStreamInfo> streams,
  ) {
    // Try to find the lowest bitrate WebM stream first
    final webmStreams = streams
        .where((s) => s.container.name.toLowerCase() == 'webm')
        .toList();
    if (webmStreams.isNotEmpty) {
      return webmStreams.last; // Last element has lowest bitrate
    }

    // Fall back to overall lowest bitrate
    return streams.last;
  }

  AudioQuality bitrateToQuality(int bitrateKbps, [String? codec]) {
    final lowerCodec = codec?.toLowerCase() ?? '';
    if (lowerCodec.contains('flac') ||
        lowerCodec.contains('alac') ||
        lowerCodec.contains('wav')) {
      return AudioQuality.lossless;
    }
    if (bitrateKbps >= 160) return AudioQuality.high;
    if (bitrateKbps >= 96) return AudioQuality.medium;
    return AudioQuality.low;
  }

  /// Non-music channel names — interviews, reactions, podcasts, news.
  /// Uses word-boundary matching to avoid false positives (e.g. "Radiohead").
  static final _nonMusicChannels = RegExp(
    r'(?:^|\W)(?:entertainment tonight|billboard news|access hollywood|'
    r'the tonight show|jimmy kimmel|jimmy fallon|late night with|good morning america|'
    r'the breakfast club|hot 97|siriusxm|complex news|xxl mag|the fader|'
    r'pitchfork|nardwuar|fine brothers|teens react|'
    r'first we feast|hot ones)(?:$|\W)',
    caseSensitive: false,
  );

  /// Non-music title patterns — not actual songs.
  /// More precise patterns to avoid blocking legitimate music.
  static final _nonMusicTitles = RegExp(
    r'(?:^|\W)(?:interview|reacts? to|talks? about|talks? upcoming|responds to|'
    r'reveals|breaks down|explains|podcast|behind the scenes|making of|documentary|'
    r'unboxing|haul|\bvlog\b|Q&A|\bAMA\b|livestream|live stream|'
    r'cipher|tier list|ranking .* songs|'
    r'commentary|roast|exposed|'
    r'\btutorial\b|\bhow to\b|\blesson\b|\bguide\b|\btips\b)(?:$|\W)',
    caseSensitive: false,
  );

  /// Check if a song result is likely NOT music (interview, reaction, podcast, etc.)
  bool _isLikelyNonMusic(Song song) {
    final title = song.title.toLowerCase();
    final artist = song.artist.toLowerCase();

    // Check non-music channels
    if (_nonMusicChannels.hasMatch(artist)) return true;

    // Check non-music title patterns (match against the FULL original title)
    if (_nonMusicTitles.hasMatch(title)) return true;

    return false;
  }

  DateTime? _extractExpiryFromUrl(String url) =>
      StreamCacheService.extractExpiryFromUrl(url);

  void dispose() {
    if (_ownsYoutube) {
      _youtube.close();
    }
  }
}
