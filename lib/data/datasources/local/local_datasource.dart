import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:hive_flutter/hive_flutter.dart';
import '../../../../core/error/error.dart';
import '../../../../core/services/local_backup_service.dart';
import '../../../../core/services/user_profile_service.dart';
import '../../../../core/utils/path_safety.dart';
import '../../../../domain/entities/entities.dart';

/// Data source for local storage operations
abstract class LocalDataSource {
  /// Set active user profile scope for local data isolation
  void setScopeProfile(String? profileId);

  // ============ LIKED SONGS ============
  
  /// Get all liked songs
  Future<List<Song>> getLikedSongs();
  
  /// Add a song to liked songs
  Future<void> likeSong(Song song);
  
  /// Remove a song from liked songs
  Future<void> unlikeSong(String songId);
  
  /// Check if a song is liked
  Future<bool> isSongLiked(String songId);

  // ============ FAVORITE ARTISTS ============

  /// Get all favorite artists
  Future<List<Artist>> getFavoriteArtists();

  /// Save an artist to favorites
  Future<void> saveFavoriteArtist(Artist artist);

  /// Remove an artist from favorites
  Future<void> removeFavoriteArtist(String artistId);

  /// Check if an artist is favorited
  Future<bool> isArtistFavorite(String artistId);

  // ============ PLAYLISTS ============
  
  /// Get all user playlists
  Future<List<Playlist>> getPlaylists();
  
  /// Create a new playlist
  Future<Playlist> createPlaylist(String name, {String? description});
  
  /// Delete a playlist
  Future<void> deletePlaylist(String playlistId);
  
  /// Update playlist details
  Future<Playlist> updatePlaylist(
    String playlistId, {
    String? name,
    String? description,
    String? customCoverUrl,
    bool? isPinned,
  });
  
  /// Add song to playlist
  Future<void> addSongToPlaylist(String playlistId, Song song);
  
  /// Update playlist songs (for reordering)
  Future<void> updatePlaylistSongs(String playlistId, List<Song> songs);

  /// Remove song from playlist
  Future<void> removeSongFromPlaylist(String playlistId, String songId);
  
  /// Get playlist with songs
  Future<Playlist?> getPlaylist(String playlistId);

  /// Save an entire imported playlist with metadata and songs atomically
  Future<Playlist> saveImportedPlaylist(Playlist playlist);

  // ============ LISTENING HISTORY ============
  
  /// Get listening history
  Future<List<Song>> getListeningHistory({int limit = 50, DateTime? since});
  
  /// Add song to listening history
  Future<void> addToHistory(Song song);

  /// Remove a song from listening history
  Future<void> removeFromHistory(String songId);

  /// Get every recorded play (not de-duplicated) with timestamps, newest first.
  Future<List<HistoryEntry>> getFullHistory();

  /// Clear listening history
  Future<void> clearHistory();

  // ============ DOWNLOADS ============
  
  /// Get downloaded songs
  Future<List<Song>> getDownloadedSongs();
  
  /// Save download info
  Future<void> saveDownload(Song song, String filePath);
  
  /// Delete download
  Future<void> deleteDownload(String songId);
  
  /// Check if song is downloaded
  Future<bool> isSongDownloaded(String songId);
  
  /// Get download file path
  Future<String?> getDownloadPath(String songId);

  // ============ CACHED METADATA ============
  
  /// Cache song metadata
  Future<void> cacheSong(Song song);
  
  /// Get cached song
  Future<Song?> getCachedSong(String songId);
  
  /// Clear all cached data
  Future<void> clearCache();

  // ============ SETTINGS ============

  /// Get a setting value
  Future<T?> getSetting<T>(String key);

  /// Save a setting value
  Future<void> saveSetting<T>(String key, T value);

  // ============ SEARCH HISTORY ============

  /// Get search history (most recent first)
  Future<List<Map<String, String>>> getSearchHistory({int limit = 20});

  /// Get searches similar to query
  Future<List<Map<String, String>>> getSimilarSearches(String query, {int limit = 5});

  /// Add a search query to history
  Future<void> addSearchHistory(String query);

  /// Remove a specific search from history
  Future<void> removeSearchHistory(String id);

  /// Clear all search history
  Future<void> clearSearchHistory();
}

/// Implementation using Hive for local persistence
class LocalDataSourceImpl implements LocalDataSource {
  static const String _historyBoxName = 'listening_history';
  static const String _likedBoxName = 'liked_songs';
  static const String _searchHistoryBoxName = 'search_history';
  static const String _downloadsBoxName = 'downloads';
  static const String _playlistsBoxName = 'playlists';
  static const String _cacheBoxName = 'song_cache';
  static const String _favoriteArtistsBoxName = 'favorite_artists';
  static const String _metaBoxName = 'app_metadata';
  static const String _settingsBoxName = 'local_settings';
  static const String _schemaVersionKey = 'schema_version';
  static const int currentSchemaVersion = 2;

  Box? _historyBox;
  Box? _likedBox;
  Box? _favoriteArtistsBox;
  Box? _searchHistoryBox;
  Box? _downloadsBox;
  Box? _playlistsBox;
  Box? _cacheBox;
  Box? _settingsBox;
  Box? _metaBox;

  final Map<String, Future<void>> _playlistLocks = {};
  StreamSubscription<dynamic>? _profileSubscription;

  LocalDataSourceImpl() {
    _ensureSchemaVersion();
    _scopedProfileId = UserProfileService.instance.getActiveProfile().id;
    _profileSubscription =
        UserProfileService.instance.activeProfileStream.listen((profile) {
      setScopeProfile(profile.id);
    });
  }

  Future<void> dispose() async {
    await _profileSubscription?.cancel();
    _profileSubscription = null;
  }

  String? _scopedProfileId;

  @override
  void setScopeProfile(String? profileId) {
    if (_scopedProfileId != profileId) {
      _scopedProfileId = profileId;
      _historyBox = null;
      _likedBox = null;
      _searchHistoryBox = null;
      _playlistsBox = null;
      _favoriteArtistsBox = null;
    }
  }

  String _scopeBoxName(String baseName) {
    if (_scopedProfileId == null ||
        _scopedProfileId == 'default' ||
        _scopedProfileId!.isEmpty) {
      return baseName;
    }
    return '${baseName}_$_scopedProfileId';
  }

  Future<void> _ensureSchemaVersion() async {
    try {
      final box = await _getMetaBox();
      final current = box.get(_schemaVersionKey) as int?;
      if (current == null || current < currentSchemaVersion) {
        await box.put(_schemaVersionKey, currentSchemaVersion);
      }
    } catch (_) {}
  }

  Future<Box> _getMetaBox() async {
    if (_metaBox != null && _metaBox!.isOpen) return _metaBox!;
    _metaBox = await Hive.openBox(_metaBoxName);
    return _metaBox!;
  }

  Future<T> _withPlaylistLock<T>(String playlistId, Future<T> Function() action) {
    final prev = _playlistLocks[playlistId] ?? Future.value();
    final next = prev.then((_) => action(), onError: (_) => action());
    _playlistLocks[playlistId] = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<Box> _getHistoryBox() async {
    if (_historyBox != null && _historyBox!.isOpen) return _historyBox!;
    _historyBox = await Hive.openBox(_scopeBoxName(_historyBoxName));
    return _historyBox!;
  }

  Future<Box> _getLikedBox() async {
    if (_likedBox != null && _likedBox!.isOpen) return _likedBox!;
    _likedBox = await Hive.openBox(_scopeBoxName(_likedBoxName));
    return _likedBox!;
  }

  Future<Box> _getSearchHistoryBox() async {
    if (_searchHistoryBox != null && _searchHistoryBox!.isOpen) return _searchHistoryBox!;
    _searchHistoryBox = await Hive.openBox(_scopeBoxName(_searchHistoryBoxName));
    return _searchHistoryBox!;
  }

  Future<Box> _getDownloadsBox() async {
    if (_downloadsBox != null && _downloadsBox!.isOpen) return _downloadsBox!;
    _downloadsBox = await Hive.openBox(_downloadsBoxName);
    return _downloadsBox!;
  }

  Future<Box> _getPlaylistsBox() async {
    if (_playlistsBox != null && _playlistsBox!.isOpen) return _playlistsBox!;
    _playlistsBox = await Hive.openBox(_scopeBoxName(_playlistsBoxName));
    return _playlistsBox!;
  }

  Future<Box> _getCacheBox() async {
    if (_cacheBox != null && _cacheBox!.isOpen) return _cacheBox!;
    _cacheBox = await Hive.openBox(_cacheBoxName);
    return _cacheBox!;
  }

  Future<Box> _getFavoriteArtistsBox() async {
    if (_favoriteArtistsBox != null && _favoriteArtistsBox!.isOpen) return _favoriteArtistsBox!;
    _favoriteArtistsBox = await Hive.openBox(_scopeBoxName(_favoriteArtistsBoxName));
    return _favoriteArtistsBox!;
  }

  /// Persist user data to the on-device backup file (debounced).
  void _triggerBackup() => LocalBackupService.instance.scheduleBackup();

  Map<String, dynamic> _songToMap(Song song) => {
    'id': song.id,
    'title': song.title,
    'artist': song.artist,
    'artists': song.artists,
    'album': song.album,
    'albumId': song.albumId,
    'durationMs': song.duration.inMilliseconds,
    'thumbnailLow': song.thumbnails.low,
    'thumbnailMed': song.thumbnails.medium,
    'thumbnailHigh': song.thumbnails.high,
    'thumbnailMax': song.thumbnails.max,
    'source': song.source.index,
    'sourceName': song.source.name,
    'jioSaavnId': song.jioSaavnId,
    'youtubeId': song.youtubeId,
    'spotifyId': song.spotifyId,
    'isExplicit': song.isExplicit,
    'year': song.year,
    'genre': song.genre,
    'playCount': song.playCount,
    'streamUrl': song.streamUrl,
    'cachedQuality': song.cachedQuality?.name,
    'streamProvenance': song.streamProvenance,
    'isrc': song.isrc,
    'matchConfidence': song.matchConfidence,
  };

  Song _mapToSong(Map data) {
    MusicSource source = MusicSource.unknown;
    if (data['sourceName'] != null) {
      source = MusicSource.values.firstWhere(
        (s) => s.name == data['sourceName'],
        orElse: () => MusicSource.unknown,
      );
    } else if (data['source'] is int) {
      source = MusicSource.values.elementAtOrNull(data['source'] as int) ?? MusicSource.unknown;
    }

    return Song(
      id: data['id'] as String? ?? '',
      title: data['title'] as String? ?? '',
      artist: data['artist'] as String? ?? '',
      artists: (data['artists'] as List?)?.cast<String>() ?? const [],
      album: data['album'] as String?,
      albumId: data['albumId'] as String?,
      duration: Duration(milliseconds: data['durationMs'] as int? ?? 0),
      thumbnails: Thumbnails(
        low: data['thumbnailLow'] as String?,
        medium: data['thumbnailMed'] as String?,
        high: data['thumbnailHigh'] as String?,
        max: data['thumbnailMax'] as String?,
      ),
      source: source,
      jioSaavnId: data['jioSaavnId'] as String?,
      youtubeId: data['youtubeId'] as String?,
      spotifyId: data['spotifyId'] as String?,
      isExplicit: data['isExplicit'] as bool? ?? false,
      year: data['year'] as int?,
      genre: data['genre'] as String?,
      playCount: data['playCount'] as int?,
      streamUrl: data['streamUrl'] as String?,
      cachedQuality: data['cachedQuality'] is String
          ? AudioQuality.values.cast<AudioQuality?>().firstWhere(
                (q) => q?.name == data['cachedQuality'],
                orElse: () => null,
              )
          : null,
      streamProvenance: data['streamProvenance'] as String?,
      isrc: data['isrc'] as String?,
      matchConfidence: (data['matchConfidence'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> _playlistToMap(Playlist playlist) => {
    'id': playlist.id,
    'name': playlist.name,
    'description': playlist.description,
    'author': playlist.author,
    'thumbnailsLow': playlist.thumbnails?.low,
    'thumbnailsMed': playlist.thumbnails?.medium,
    'thumbnailsHigh': playlist.thumbnails?.high,
    'thumbnailsMax': playlist.thumbnails?.max,
    'spotifyPlaylistId': playlist.spotifyPlaylistId,
    'youtubePlaylistId': playlist.youtubePlaylistId,
    'appleMusicPlaylistId': playlist.appleMusicPlaylistId,
    'isUserCreated': playlist.isUserCreated,
    'createdAt': playlist.createdAt?.toIso8601String(),
    'updatedAt': playlist.updatedAt?.toIso8601String(),
    'trackCount': playlist.trackCount,
    'totalDurationMs': playlist.totalDuration?.inMilliseconds ?? 0,
    'isPinned': playlist.isPinned,
    'customCoverUrl': playlist.customCoverUrl,
    'songs': playlist.songs?.map((s) => _songToMap(s)).toList() ?? [],
  };

  Playlist _mapToPlaylist(Map data) {
    final songsData = data['songs'] as List? ?? [];
    final songs = songsData.map((s) => _mapToSong(Map<String, dynamic>.from(s))).toList();

    return Playlist(
      id: data['id'] as String? ?? '',
      name: data['name'] as String? ?? '',
      description: data['description'] as String?,
      author: data['author'] as String?,
      thumbnails: data['thumbnailsLow'] != null || data['thumbnailsMed'] != null || data['thumbnailsHigh'] != null || data['thumbnailsMax'] != null
          ? Thumbnails(
              low: data['thumbnailsLow'] as String?,
              medium: data['thumbnailsMed'] as String?,
              high: data['thumbnailsHigh'] as String?,
              max: data['thumbnailsMax'] as String?,
            )
          : null,
      spotifyPlaylistId: data['spotifyPlaylistId'] as String?,
      youtubePlaylistId: data['youtubePlaylistId'] as String?,
      appleMusicPlaylistId: data['appleMusicPlaylistId'] as String?,
      isUserCreated: data['isUserCreated'] as bool? ?? false,
      createdAt: DateTime.tryParse(data['createdAt'] as String? ?? ''),
      updatedAt: DateTime.tryParse(data['updatedAt'] as String? ?? ''),
      trackCount: data['trackCount'] as int? ?? songs.length,
      totalDuration: Duration(milliseconds: data['totalDurationMs'] as int? ?? 0),
      isPinned: data['isPinned'] as bool? ?? false,
      customCoverUrl: data['customCoverUrl'] as String?,
      songs: songs,
    );
  }

  /// Timestamp alone collides when two playlists are created in the same
  /// millisecond (Hive keys would overwrite each other) — add random salt.
  String _newPlaylistId() {
    final random = Random.secure();
    final suffix = List.generate(
      4,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    return '${DateTime.now().millisecondsSinceEpoch}-$suffix';
  }

  // ============ LIKED SONGS ============

  @override
  Future<List<Song>> getLikedSongs() async {
    final box = await _getLikedBox();
    final songs = <Song>[];
    for (final key in box.keys) {
      final data = box.get(key);
      if (data is Map) songs.add(_mapToSong(data));
    }
    return songs;
  }

  @override
  Future<void> likeSong(Song song) async {
    final box = await _getLikedBox();
    await box.put(song.playableId, _songToMap(song));
    _triggerBackup();
  }

  @override
  Future<void> unlikeSong(String songId) async {
    final box = await _getLikedBox();
    await box.delete(songId);
    _triggerBackup();
  }

  @override
  Future<bool> isSongLiked(String songId) async {
    final box = await _getLikedBox();
    return box.containsKey(songId);
  }

  // ============ FAVORITE ARTISTS ============

  Map<String, dynamic> _artistToMap(Artist artist) => {
    'id': artist.id,
    'name': artist.name,
    'thumbnailLow': artist.thumbnails?.low,
    'thumbnailMed': artist.thumbnails?.medium,
    'thumbnailHigh': artist.thumbnails?.high,
    'thumbnailMax': artist.thumbnails?.max,
    'description': artist.description,
    'subscriberCount': artist.subscriberCount,
    'youtubeChannelId': artist.youtubeChannelId,
    'spotifyId': artist.spotifyId,
    'isVerified': artist.isVerified,
  };

  Artist _mapToArtist(Map data) => Artist(
    id: data['id'] as String? ?? '',
    name: data['name'] as String? ?? '',
    thumbnails: (data['thumbnailLow'] != null ||
            data['thumbnailMed'] != null ||
            data['thumbnailHigh'] != null ||
            data['thumbnailMax'] != null)
        ? Thumbnails(
            low: data['thumbnailLow'] as String?,
            medium: data['thumbnailMed'] as String?,
            high: data['thumbnailHigh'] as String?,
            max: data['thumbnailMax'] as String?,
          )
        : null,
    description: data['description'] as String?,
    subscriberCount: data['subscriberCount'] as int?,
    youtubeChannelId: data['youtubeChannelId'] as String?,
    spotifyId: data['spotifyId'] as String?,
    isVerified: data['isVerified'] as bool? ?? false,
  );

  @override
  Future<List<Artist>> getFavoriteArtists() async {
    final box = await _getFavoriteArtistsBox();
    final artists = <Artist>[];
    for (final key in box.keys) {
      final data = box.get(key);
      if (data is Map) {
        artists.add(_mapToArtist(Map<String, dynamic>.from(data)));
      }
    }
    return artists;
  }

  @override
  Future<void> saveFavoriteArtist(Artist artist) async {
    final box = await _getFavoriteArtistsBox();
    await box.put(artist.id, _artistToMap(artist));
    _triggerBackup();
  }

  @override
  Future<void> removeFavoriteArtist(String artistId) async {
    final box = await _getFavoriteArtistsBox();
    await box.delete(artistId);
    _triggerBackup();
  }

  @override
  Future<bool> isArtistFavorite(String artistId) async {
    final box = await _getFavoriteArtistsBox();
    return box.containsKey(artistId);
  }

  // ============ PLAYLISTS ============

  @override
  Future<List<Playlist>> getPlaylists() async {
    final box = await _getPlaylistsBox();
    final playlists = <Playlist>[];
    for (final key in box.keys) {
      final data = box.get(key);
      if (data is Map) {
        playlists.add(_mapToPlaylist(Map<String, dynamic>.from(data)));
      }
    }
    return playlists;
  }

  @override
  Future<Playlist> createPlaylist(String name, {String? description}) async {
    final box = await _getPlaylistsBox();
    final playlist = Playlist(
      id: _newPlaylistId(),
      name: name,
      description: description,
      isUserCreated: true,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      songs: [],
    );
    await box.put(playlist.id, _playlistToMap(playlist));
    _triggerBackup();
    return playlist;
  }

  @override
  Future<Playlist> saveImportedPlaylist(Playlist playlist) {
    final targetId = playlist.id.isNotEmpty ? playlist.id : _newPlaylistId();
    return _withPlaylistLock(targetId, () async {
      final box = await _getPlaylistsBox();
      final songs = playlist.songs ?? const [];
      final completePlaylist = playlist.copyWith(
        id: targetId,
        isUserCreated: true,
        createdAt: playlist.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
        trackCount: songs.length,
        totalDuration: Duration(
          milliseconds: songs.fold(0, (sum, s) => sum + s.duration.inMilliseconds),
        ),
      );
      await box.put(completePlaylist.id, _playlistToMap(completePlaylist));
      _triggerBackup();
      return completePlaylist;
    });
  }

  @override
  Future<void> deletePlaylist(String playlistId) async {
    final box = await _getPlaylistsBox();
    await box.delete(playlistId);
    _triggerBackup();
  }

  @override
  Future<Playlist> updatePlaylist(
    String playlistId, {
    String? name,
    String? description,
    String? customCoverUrl,
    bool? isPinned,
  }) => _withPlaylistLock(playlistId, () async {
    final box = await _getPlaylistsBox();
    final data = box.get(playlistId);
    if (data == null) {
      throw Exception('Playlist not found: $playlistId');
    }
    final existing = _mapToPlaylist(Map<String, dynamic>.from(data));
    final updated = existing.copyWith(
      name: name ?? existing.name,
      description: description ?? existing.description,
      customCoverUrl: customCoverUrl ?? existing.customCoverUrl,
      isPinned: isPinned ?? existing.isPinned,
    );
    await box.put(playlistId, _playlistToMap(updated));
    _triggerBackup();
    return updated;
  });

  @override
  Future<void> addSongToPlaylist(String playlistId, Song song) =>
      _withPlaylistLock(playlistId, () async {
    final box = await _getPlaylistsBox();
    final data = box.get(playlistId);
    if (data == null) {
      throw Exception('Playlist not found: $playlistId');
    }
    final existing = _mapToPlaylist(Map<String, dynamic>.from(data));
    final updatedSongs = [...?existing.songs, song];
    final updated = existing.copyWith(
      songs: updatedSongs,
      trackCount: updatedSongs.length,
      totalDuration: Duration(
        milliseconds: updatedSongs.fold(0, (sum, s) => sum + s.duration.inMilliseconds),
      ),
      updatedAt: DateTime.now(),
    );
    await box.put(playlistId, _playlistToMap(updated));
    _triggerBackup();
  });

  @override
  Future<void> removeSongFromPlaylist(String playlistId, String songId) =>
      _withPlaylistLock(playlistId, () async {
    final box = await _getPlaylistsBox();
    final data = box.get(playlistId);
    if (data == null) {
      throw Exception('Playlist not found: $playlistId');
    }
    final existing = _mapToPlaylist(Map<String, dynamic>.from(data));
    final existingSongs = existing.songs ?? [];
    final updatedSongs = existingSongs
        .where((s) => s.id != songId && s.playableId != songId)
        .toList();
    final updated = existing.copyWith(
      songs: updatedSongs,
      trackCount: updatedSongs.length,
      totalDuration: Duration(
        milliseconds: updatedSongs.fold(0, (sum, s) => sum + s.duration.inMilliseconds),
      ),
      updatedAt: DateTime.now(),
    );
    await box.put(playlistId, _playlistToMap(updated));
    _triggerBackup();
  });

  @override
  Future<void> updatePlaylistSongs(String playlistId, List<Song> songs) =>
      _withPlaylistLock(playlistId, () async {
    final box = await _getPlaylistsBox();
    final data = box.get(playlistId);
    if (data == null) {
      throw Exception('Playlist not found: $playlistId');
    }
    final existing = _mapToPlaylist(Map<String, dynamic>.from(data));
    final updated = existing.copyWith(
      songs: songs,
      trackCount: songs.length,
      totalDuration: Duration(
        milliseconds: songs.fold(0, (sum, s) => sum + s.duration.inMilliseconds),
      ),
      updatedAt: DateTime.now(),
    );
    await box.put(playlistId, _playlistToMap(updated));
    _triggerBackup();
  });

  @override
  Future<Playlist?> getPlaylist(String playlistId) async {
    final box = await _getPlaylistsBox();
    final data = box.get(playlistId);
    if (data == null) return null;
    return _mapToPlaylist(Map<String, dynamic>.from(data));
  }

  // ============ LISTENING HISTORY ============

  @override
  Future<List<Song>> getListeningHistory({int limit = 50, DateTime? since}) async {
    final box = await _getHistoryBox();
    // Keys are stored as 'timestamp_songId' so reverse‐sorted keys = newest first
    final keys = box.keys.toList()..sort((a, b) => b.toString().compareTo(a.toString()));
    final songs = <Song>[];
    final seenIds = <String>{};
    for (final key in keys) {
      if (songs.length >= limit) break;
      final data = box.get(key);
      if (data is Map) {
        final song = _mapToSong(data);
        // Deduplicate — only keep the most recent play of each song
        if (seenIds.add(song.playableId)) {
          if (since != null) {
            final ts = int.tryParse(key.toString().split('_').first);
            if (ts != null && DateTime.fromMillisecondsSinceEpoch(ts).isBefore(since)) continue;
          }
          songs.add(song);
        }
      }
    }
    return songs;
  }

  static const int maxHistoryEntries = 1000;
  static const Duration maxHistoryRetention = Duration(days: 90);

  @override
  Future<void> addToHistory(Song song) async {
    final box = await _getHistoryBox();
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;

    // Deduplicate if identical song recorded within 15 seconds (anti-spam)
    if (box.isNotEmpty) {
      final keys = box.keys.toList()
        ..sort((a, b) => b.toString().compareTo(a.toString()));
      final latestKey = keys.first.toString();
      final parts = latestKey.split('_');
      if (parts.length >= 2) {
        final lastTs = int.tryParse(parts[0]);
        final lastId = parts.sublist(1).join('_');
        if (lastId == song.playableId &&
            lastTs != null &&
            (nowMs - lastTs) < 15000) {
          return;
        }
      }
    }

    final key = '${nowMs}_${song.playableId}';
    await box.put(key, _songToMap(song));
    _triggerBackup();

    // Enforce consistent retention: prune entries older than 90 days and cap at 1000 entries
    await _pruneHistoryBox(box);
  }

  Future<void> _pruneHistoryBox(Box<dynamic> box) async {
    final cutoff =
        DateTime.now().subtract(maxHistoryRetention).millisecondsSinceEpoch;
    final keys = box.keys.toList()
      ..sort((a, b) => a.toString().compareTo(b.toString()));
    final toDelete = <dynamic>[];

    for (final k in keys) {
      final ts = int.tryParse(k.toString().split('_').first);
      if (ts != null && ts < cutoff) {
        toDelete.add(k);
      }
    }

    final remaining = keys.length - toDelete.length;
    if (remaining > maxHistoryEntries) {
      final excess = remaining - maxHistoryEntries;
      var added = 0;
      for (final k in keys) {
        if (!toDelete.contains(k)) {
          toDelete.add(k);
          added++;
          if (added >= excess) break;
        }
      }
    }

    for (final k in toDelete) {
      await box.delete(k);
    }
  }

  @override
  Future<void> removeFromHistory(String songId) async {
    final box = await _getHistoryBox();
    final toDelete = <dynamic>[];
    for (final dynamic key in box.keys) {
      final keyStr = key.toString();
      if (keyStr.endsWith('_$songId') || keyStr == songId) {
        toDelete.add(key);
      }
    }
    for (final k in toDelete) {
      await box.delete(k);
    }
    _triggerBackup();
  }

  @override
  Future<void> clearHistory() async {
    final box = await _getHistoryBox();
    await box.clear();
    _triggerBackup();
  }

  @override
  Future<List<HistoryEntry>> getFullHistory() async {
    final box = await _getHistoryBox();
    final entries = <HistoryEntry>[];
    for (final dynamic key in box.keys) {
      final dynamic data = box.get(key);
      if (data is! Map) continue;
      final Song song = _mapToSong(data);
      final int? ts = int.tryParse(key.toString().split('_').first);
      final DateTime playedAt = ts != null
          ? DateTime.fromMillisecondsSinceEpoch(ts)
          : DateTime.now();
      entries.add(HistoryEntry(song: song, playedAt: playedAt));
    }
    entries.sort((a, b) => b.playedAt.compareTo(a.playedAt));
    return entries;
  }

  // ============ DOWNLOADS ============

  @override
  Future<List<Song>> getDownloadedSongs() async {
    final box = await _getDownloadsBox();
    final songs = <Song>[];

    for (final key in box.keys) {
      final data = box.get(key);
      if (data is! Map) continue;

      final localPath = data['localPath']?.toString();
      if (localPath == null || localPath.isEmpty || !File(localPath).existsSync()) {
        continue;
      }

      final file = File(localPath);
      if (file.lengthSync() < 16 * 1024) {
        continue;
      }

      final title = data['title']?.toString() ?? 'Unknown Title';
      final artist = data['artist']?.toString() ?? 'Unknown Artist';
      final album = data['album']?.toString();
      final songId = (data['songId'] ?? key).toString();
      int durationSeconds = int.tryParse(data['duration']?.toString() ?? '') ??
          int.tryParse(data['durationSec']?.toString() ?? '') ??
          0;
      if (durationSeconds == 0) {
        final durationMs = int.tryParse(data['durationMs']?.toString() ?? '');
        if (durationMs != null && durationMs > 0) {
          durationSeconds = durationMs ~/ 1000;
        }
      }
      final thumb = data['thumbnailUrl']?.toString() ?? '';

      songs.add(
        Song(
          id: songId,
          title: title,
          artist: artist,
          artists: [artist],
          album: album,
          duration: Duration(seconds: durationSeconds),
          thumbnails: Thumbnails.fromUrl(thumb),
          source: MusicSource.local,
          streamUrl: localPath,
        ),
      );
    }

    return songs;
  }

  @override
  Future<void> saveDownload(Song song, String filePath) async {
    final box = await _getDownloadsBox();
    await box.put(song.playableId, {
      'songId': song.playableId,
      'title': song.title,
      'artist': song.artist,
      'album': song.album,
      'duration': song.duration.inSeconds,
      'thumbnailUrl': song.thumbnailUrl,
      'localPath': filePath,
      'downloadedAt': DateTime.now().toIso8601String(),
    });
    // M20: Cache song metadata with local stream URL so offline search & offline cache can retrieve full song details without network.
    await cacheSong(song.copyWith(
      streamUrl: filePath,
      source: MusicSource.local,
    ));
    _triggerBackup();
  }

  @override
  Future<void> deleteDownload(String songId) async {
    final box = await _getDownloadsBox();
    final data = box.get(songId);
    if (data is Map) {
      final path = data['localPath']?.toString();
      if (path != null && path.isNotEmpty && await DownloadPathGuard.canDelete(path)) {
        await File(path).delete();
      }
    }
    await box.delete(songId);
    _triggerBackup();
  }

  @override
  Future<bool> isSongDownloaded(String songId) async {
    final box = await _getDownloadsBox();
    final data = box.get(songId);
    if (data is! Map) return false;
    final path = data['localPath']?.toString();
    if (path == null || path.isEmpty) return false;
    return File(path).existsSync();
  }

  @override
  Future<String?> getDownloadPath(String songId) async {
    final box = await _getDownloadsBox();
    final data = box.get(songId);
    if (data is! Map) return null;
    final path = data['localPath']?.toString();
    if (path == null || path.isEmpty) return null;
    return File(path).existsSync() ? path : null;
  }

  // ============ CACHED METADATA ============

  @override
  Future<void> cacheSong(Song song) async {
    try {
      final box = await _getCacheBox();
      await box.put(song.playableId, _songToMap(song));
    } on CacheException {
      rethrow;
    } catch (e) {
      throw CacheException(message: e.toString());
    }
  }

  @override
  Future<Song?> getCachedSong(String songId) async {
    try {
      final box = await _getCacheBox();
      final data = box.get(songId);
      if (data is Map) {
        return _mapToSong(data);
      }
      return null;
    } on CacheException {
      rethrow;
    } catch (e) {
      throw CacheException(message: e.toString());
    }
  }

  @override
  Future<void> clearCache() async {
    try {
      final box = await _getCacheBox();
      await box.clear();
    } on CacheException {
      rethrow;
    } catch (e) {
      throw CacheException(message: e.toString());
    }
  }

  // ============ SETTINGS ============

  @override
  Future<T?> getSetting<T>(String key) async {
    try {
      final box = await _getSettingsBox();
      final value = box.get(key);
      return value as T?;
    } catch (e) {
      return null;
    }
  }

  @override
  Future<void> saveSetting<T>(String key, T value) async {
    try {
      final box = await _getSettingsBox();
      await box.put(key, value);
    } catch (e) {
      throw CacheException(message: e.toString());
    }
  }

  Future<Box> _getSettingsBox() async {
    if (_settingsBox != null && _settingsBox!.isOpen) return _settingsBox!;
    _settingsBox = await Hive.openBox(_settingsBoxName);
    return _settingsBox!;
  }

  // ============ SEARCH HISTORY ============

  @override
  Future<List<Map<String, String>>> getSearchHistory({int limit = 20}) async {
    final box = await _getSearchHistoryBox();
    final entries = <Map<String, String>>[];

    // Get all keys sorted by timestamp (newest first)
    final keys = box.keys.toList()..sort((a, b) => b.toString().compareTo(a.toString()));

    for (final key in keys.take(limit)) {
      final data = box.get(key);
      if (data is Map) {
        entries.add({
          'id': key.toString(),
          'query': data['query']?.toString() ?? '',
          'timestamp': data['timestamp']?.toString() ?? '',
        });
      }
    }

    return entries;
  }

  @override
  Future<List<Map<String, String>>> getSimilarSearches(String query, {int limit = 5}) async {
    final box = await _getSearchHistoryBox();
    final queryLower = query.toLowerCase().trim();
    final matches = <Map<String, String>>[];

    // Get all keys sorted by timestamp (newest first)
    final keys = box.keys.toList()..sort((a, b) => b.toString().compareTo(a.toString()));

    for (final key in keys) {
      if (matches.length >= limit) break;
      final data = box.get(key);
      if (data is Map) {
        final storedQuery = data['query']?.toString().toLowerCase() ?? '';
        // Check if stored query starts with or contains the search query
        if (storedQuery.startsWith(queryLower) || storedQuery.contains(queryLower)) {
          // Avoid duplicates
          if (!matches.any((m) => m['query']?.toLowerCase() == storedQuery)) {
            matches.add({
              'id': key.toString(),
              'query': data['query']?.toString() ?? '',
              'timestamp': data['timestamp']?.toString() ?? '',
            });
          }
        }
      }
    }

    return matches;
  }

  @override
  Future<void> addSearchHistory(String query) async {
    final trimmedQuery = query.trim();
    if (trimmedQuery.isEmpty) return;

    final box = await _getSearchHistoryBox();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final key = '${timestamp}_${trimmedQuery.hashCode}';

    // Check if this exact query already exists (case-insensitive), remove old entry
    final existingKey = box.keys.firstWhere(
      (k) {
        final data = box.get(k);
        return data is Map && data['query']?.toString().toLowerCase() == trimmedQuery.toLowerCase();
      },
      orElse: () => null,
    );
    if (existingKey != null) {
      await box.delete(existingKey);
    }

    await box.put(key, {
      'query': trimmedQuery,
      'timestamp': timestamp,
    });

    // Cap history at 100 entries
    if (box.length > 100) {
      final allKeys = box.keys.toList()..sort((a, b) => a.toString().compareTo(b.toString()));
      final toRemove = allKeys.sublist(0, box.length - 100);
      for (final k in toRemove) {
        await box.delete(k);
      }
    }
    _triggerBackup();
  }

  @override
  Future<void> removeSearchHistory(String id) async {
    final box = await _getSearchHistoryBox();
    await box.delete(id);
    _triggerBackup();
  }

  @override
  Future<void> clearSearchHistory() async {
    final box = await _getSearchHistoryBox();
    await box.clear();
    _triggerBackup();
  }
}
