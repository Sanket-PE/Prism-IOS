import 'dart:async';
import 'dart:collection';
import 'dart:io';

import '../../domain/entities/entities.dart';
import '../utils/link_validation.dart';
import '../utils/logger.dart';
import 'download_service.dart';
import 'offline_mode_service.dart';
import 'stream_cache_service.dart';
import 'stream_loader_service.dart';
import 'youtube_audio_source.dart';

/// Result of resolving a [Song] into a playable media source.
class ResolvedMediaSource {
  final String uri;
  final Map<String, String>? headers;
  final bool isOffline;
  final String? videoId;
  final StreamInfo? streamInfo;

  const ResolvedMediaSource({
    required this.uri,
    this.headers,
    required this.isOffline,
    this.videoId,
    this.streamInfo,
  });
}

/// A pre-resolved source plus the moment it was resolved, so a warm entry
/// that has been sitting around (or whose URL has since expired) is never
/// handed to the player as if it were fresh.
class _PreResolvedEntry {
  static const maxAge = Duration(minutes: 30);

  final ResolvedMediaSource source;
  final AudioQuality quality;
  final DateTime resolvedAt;

  _PreResolvedEntry(this.source, this.quality) : resolvedAt = DateTime.now();

  bool get isStale {
    if (DateTime.now().difference(resolvedAt) > maxAge) return true;
    // Local files never go stale over time.
    if (source.isOffline) return false;
    if (source.streamInfo?.isExpired == true) return true;
    return StreamCacheService.isUrlExpired(source.uri);
  }
}

/// Central resolver that keeps PlayerBloc backend-agnostic.
class MediaResolverService {
  static const int maxPreResolved = 25;

  final StreamLoaderService _streamLoader;
  final DownloadService _downloadService;
  final LinkedHashMap<String, _PreResolvedEntry> _preResolved = LinkedHashMap();
  final Map<String, Future<ResolvedMediaSource>> _inflightPreResolve = {};
  // Monotonic global generation prevents LRU reset back to 0 (cache poisoning).
  int _globalGen = 1;
  final Map<String, int> _invalidationGen = {};

  void _log(String message) {
    logDebug(message);
  }

  String _cacheKey(String songId, AudioQuality quality) =>
      '${songId}_${quality.name}';

  void _removePreResolvedForSong(String songId) {
    final prefix = '${songId}_';
    _preResolved.removeWhere((k, _) => k == songId || k.startsWith(prefix));
  }

  int _genFor(String songId) => _invalidationGen[songId] ?? 0;

  MediaResolverService({
    required StreamLoaderService streamLoader,
    required DownloadService downloadService,
  }) : _streamLoader = streamLoader,
       _downloadService = downloadService;

  Future<ResolvedMediaSource> resolveForPlayback(
    Song song, {
    AudioQuality preferredQuality = AudioQuality.high,
    String? preferredResolverName,
  }) async {
    final songId = song.playableId;

    if (preferredResolverName != null) {
      _removePreResolvedForSong(songId);
    }

    // Prefer local file when available for offline-safe playback.
    if (_downloadService.isDownloaded(songId) && preferredResolverName == null) {
      final localPath = _downloadService.getLocalPath(songId);
      if (localPath != null && await File(localPath).exists()) {
        _log('MediaResolver: Offline HIT for ${song.title}');
        return ResolvedMediaSource(
          uri: localPath,
          isOffline: true,
          videoId: songId,
        );
      }
    }

    // Enforce offline policy BEFORE accepting any remote direct stream URL.
    if (OfflineModeService.instance.isOffline) {
      throw const SocketException('App is in offline mode and track is not downloaded');
    }

    // Source-aware branch: if provider already supplied a direct stream URL,
    // use it directly and avoid unnecessary resolver round trips.
    if (_hasDirectStream(song) && preferredResolverName == null) {
      _log('MediaResolver: Direct stream HIT for ${song.title}');
      return ResolvedMediaSource(
        uri: song.streamUrl!,
        isOffline: false,
        videoId: song.playableId,
      );
    }

    final key = _cacheKey(songId, preferredQuality);
    if (preferredResolverName == null) {
      final inflight = _inflightPreResolve[key];
      if (inflight != null) {
        final genBefore = _genFor(songId);
        try {
          final coalesced = await inflight;
          if (_genFor(songId) == genBefore &&
              (coalesced.isOffline ||
                  (coalesced.streamInfo?.isExpired != true &&
                      !StreamCacheService.isUrlExpired(coalesced.uri)))) {
            return coalesced;
          }
        } catch (_) {
          // Never let a failed speculative pre-resolve poison active playback.
          _log('MediaResolver: Speculative pre-resolve failed for $songId; resolving fresh');
        }
      }
    }

    final streamResolveStopwatch = Stopwatch()..start();
    final streamInfo = await _streamLoader.loadStream(
      song,
      preferredQuality: preferredQuality,
      preferredResolverName: preferredResolverName,
    );
    streamResolveStopwatch.stop();
    _log(
      'MediaResolver: StreamLoader resolved ${song.title} '
      'in ${streamResolveStopwatch.elapsedMilliseconds}ms',
    );

    return ResolvedMediaSource(
      uri: streamInfo.url,
      headers: streamInfo.headers,
      isOffline: false,
      videoId: songId,
      streamInfo: streamInfo,
    );
  }

  void preResolveSong(
    Song song, {
    AudioQuality preferredQuality = AudioQuality.high,
  }) {
    final songId = song.playableId;
    final key = _cacheKey(songId, preferredQuality);
    if (_preResolved.containsKey(key) ||
        _inflightPreResolve.containsKey(key)) {
      return;
    }

    final gen = _invalidationGen[songId] ?? 0;
    final future = resolveForPlayback(song, preferredQuality: preferredQuality);
    _inflightPreResolve[key] = future;

    unawaited(
      future
          .then((resolved) {
            if ((_invalidationGen[songId] ?? 0) != gen) {
              _log(
                'MediaResolver: Discarding pre-resolve result for $songId (invalidated while in flight)',
              );
              return;
            }
            while (_preResolved.length >= maxPreResolved &&
                _preResolved.isNotEmpty) {
              _preResolved.remove(_preResolved.keys.first);
            }
            _preResolved.remove(key);
            _preResolved[key] = _PreResolvedEntry(resolved, preferredQuality);
          })
          .catchError((_) {
            // Keep preloading failures non-fatal.
          })
          .whenComplete(() {
            if (identical(_inflightPreResolve[key], future)) {
              _inflightPreResolve.remove(key);
            }
          }),
    );
  }

  ResolvedMediaSource? takePreResolved(String songId) {
    final prefix = '${songId}_';
    final matchKey = _preResolved.keys.cast<String?>().firstWhere(
      (k) => k == songId || (k != null && k.startsWith(prefix)),
      orElse: () => null,
    );
    final entry = matchKey != null ? _preResolved.remove(matchKey) : null;
    if (entry == null) return null;
    if (entry.isStale) {
      _log('MediaResolver: Discarding stale pre-resolved source for $songId');
      _streamLoader.invalidateCache(songId);
      return null;
    }
    return entry.source;
  }

  ResolvedMediaSource? takePreResolvedForQuality(
    String songId,
    AudioQuality preferredQuality,
  ) {
    final key = _cacheKey(songId, preferredQuality);
    final entry = _preResolved.remove(key);
    // Discard any mismatched-quality pre-resolved entry for the same song.
    _removePreResolvedForSong(songId);
    if (entry == null) return null;
    if (entry.isStale) {
      _log('MediaResolver: Discarding stale pre-resolved source for $songId');
      _streamLoader.invalidateCache(songId);
      return null;
    }
    return entry.source;
  }

  void invalidate(String songId) {
    _invalidationGen[songId] = ++_globalGen;

    _removePreResolvedForSong(songId);
    final prefix = '${songId}_';
    _inflightPreResolve.removeWhere((k, _) => k == songId || k.startsWith(prefix));
    _streamLoader.invalidateCache(songId);
    YouTubeAudioSource.invalidate(songId);
  }

  bool _hasDirectStream(Song song) {
    final url = song.streamUrl?.trim();
    if (url == null || url.isEmpty) return false;
    if (!isSafePublicHttpsUrl(url)) return false;

    // A URL that carries an `expire` timestamp in the past (minus the usual
    // safety buffer) would only produce a 403/decode failure downstream.
    if (StreamCacheService.isUrlExpired(url)) return false;

    final uri = Uri.tryParse(url);
    if (uri == null) return false;

    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    final query = uri.query.toLowerCase();

    // Never treat web/watch pages as direct media URLs.
    if (path.contains('/watch') ||
        path.contains('/playlist') ||
        path.contains('/results')) {
      return false;
    }

    final isYouTubeSource =
        song.source == MusicSource.youtube ||
        song.source == MusicSource.youtubeMusic;
    final isYouTubeHost =
        isHostOrSubdomain(host, 'youtube.com') || isHostOrSubdomain(host, 'youtu.be');
    final isGoogleVideoHost = isHostOrSubdomain(host, 'googlevideo.com');

    // For YouTube-family sources, only accept links that look like audio streams.
    if (isYouTubeSource || isYouTubeHost || isGoogleVideoHost) {
      final itag = uri.queryParameters['itag'];
      const audioItags = {
        '139',
        '140',
        '141',
        '171',
        '172',
        '249',
        '250',
        '251',
        '256',
        '258',
        '325',
        '327',
        '328',
        '599',
        '600',
        '774',
      };

      final hasAudioMime =
          query.contains('mime=audio') || query.contains('audio%2f');
      final isKnownAudioItag = itag != null && audioItags.contains(itag);
      return hasAudioMime || isKnownAudioItag;
    }

    return true;
  }
}
