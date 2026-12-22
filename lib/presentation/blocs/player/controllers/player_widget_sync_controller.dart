import 'dart:async';
import 'dart:io' show File;

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../../../core/services/widget_service.dart';
import '../../../../domain/entities/song.dart';

/// Coordinates home-screen widget updates with async file checks and
/// monotonic sync tokens so stale artwork lookups never overwrite newer tracks.
class PlayerWidgetSyncController {
  static const int _maxArtworkCacheSize = 50;

  final Map<String, String> _artworkPathCache = {};
  String? _lastSongKey;
  bool? _lastIsPlaying;
  String? _lastArtworkPath;
  int _syncToken = 0;

  Future<void> sync(
    Song? song,
    bool isPlaying, {
    required String? Function(Song song) downloadedPathFor,
    required Song? Function() currentSongGetter,
    required bool Function() isPlayingGetter,
    required bool Function() isClosedGetter,
  }) async {
    final token = ++_syncToken;

    if (song == null) {
      if (_lastSongKey == null && _lastIsPlaying == false) return;
      _lastSongKey = null;
      _lastIsPlaying = false;
      _lastArtworkPath = null;
      unawaited(
        WidgetService.instance.updateWidget(
          title: 'Prism Music',
          artist: 'No song playing',
          isPlaying: false,
        ),
      );
      return;
    }

    final localPath = downloadedPathFor(song);
    String? knownArtwork;

    if (song.thumbnailUrl.isNotEmpty) {
      final cached = _artworkPathCache[song.thumbnailUrl];
      if (cached != null) {
        if (await File(cached).exists()) {
          knownArtwork = cached;
        } else {
          _artworkPathCache.remove(song.thumbnailUrl);
        }
      }
    }

    if (isClosedGetter() || token != _syncToken) return;

    if (knownArtwork == null && localPath != null && localPath.isNotEmpty) {
      final localArtwork = '$localPath.art';
      if (await File(localArtwork).exists()) {
        knownArtwork = localArtwork;
      }
    }

    if (isClosedGetter() || token != _syncToken) return;

    if (_lastSongKey == song.playableId &&
        _lastIsPlaying == isPlaying &&
        _lastArtworkPath == knownArtwork) {
      return;
    }

    _lastSongKey = song.playableId;
    _lastIsPlaying = isPlaying;
    _lastArtworkPath = knownArtwork;

    unawaited(
      WidgetService.instance.updateWidget(
        title: song.title,
        artist: song.artist,
        isPlaying: isPlaying,
        artworkPath: knownArtwork,
      ),
    );

    if (knownArtwork == null && song.thumbnailUrl.isNotEmpty) {
      unawaited(
        _fetchAndSyncArtwork(
          song,
          token: token,
          currentSongGetter: currentSongGetter,
          isPlayingGetter: isPlayingGetter,
          isClosedGetter: isClosedGetter,
        ),
      );
    }
  }

  Future<void> _fetchAndSyncArtwork(
    Song song, {
    required int token,
    required Song? Function() currentSongGetter,
    required bool Function() isPlayingGetter,
    required bool Function() isClosedGetter,
  }) async {
    try {
      final fileInfo = await DefaultCacheManager().getFileFromCache(
        song.thumbnailUrl,
      );
      if (isClosedGetter() || token != _syncToken) return;
      if (fileInfo != null && await fileInfo.file.exists()) {
        if (isClosedGetter() || token != _syncToken) return;
        final path = fileInfo.file.path;
        if (_artworkPathCache.length >= _maxArtworkCacheSize) {
          _artworkPathCache.remove(_artworkPathCache.keys.first);
        }
        _artworkPathCache[song.thumbnailUrl] = path;

        if (currentSongGetter()?.playableId == song.playableId) {
          _lastArtworkPath = path;
          await WidgetService.instance.updateWidget(
            title: song.title,
            artist: song.artist,
            isPlaying: isPlayingGetter(),
            artworkPath: path,
          );
        }
      }
    } catch (_) {
      // Best-effort artwork sync
    }
  }
}
