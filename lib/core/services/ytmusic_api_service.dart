import 'dart:async';
import 'dart:convert';

import 'package:dart_ytmusic_api/yt_music.dart';
import 'package:dart_ytmusic_api/types.dart';
import 'package:logging/logging.dart';

class YtMusicApiService {
  static const Duration _initTimeout = Duration(seconds: 10);
  static const Duration _requestTimeout = Duration(seconds: 10);
  static const Duration _playlistTimeout = Duration(seconds: 15);

  final dynamic _ytMusic;
  final Logger _logger = Logger('YtMusicApiService');

  YtMusicApiService({dynamic ytMusic}) : _ytMusic = ytMusic ?? YTMusic();

  static const String _songsParams = 'Eg-KAQwIARAAGAAgACgAMABqChAEEAMQCRAFEAo%3D';
  static const String _artistsParams = 'Eg-KAQwIABAAGAAgASgAMABqChAEEAMQCRAFEAo%3D';
  static const String _albumsParams = 'Eg-KAQwIABAAGAEgACgAMABqChAEEAMQCRAFEAo%3D';
  static const String _playlistsParams = 'Eg-KAQwIABAAGAAgACgBMABqChAEEAMQCRAFEAo%3D';

  bool _initialized = false;
  Future<void>? _initInFlight;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    if (_initInFlight != null) {
      await _initInFlight;
      return;
    }

    final completer = Completer<void>();
    _initInFlight = completer.future;
    try {
      await (_ytMusic.initialize() as Future).timeout(_initTimeout);
      _initialized = true;
    } catch (e) {
      _logger.warning('YTMusic initialization failed, will retry on next request: $e');
    } finally {
      if (!completer.isCompleted) completer.complete();
      _initInFlight = null;
    }
  }

  Future<Map<String, dynamic>> getPlaylist(String playlistId) async {
    if (playlistId.trim().isEmpty) return <String, dynamic>{};
    await _ensureInitialized();
    try {
      final raw = await (_ytMusic.getPlaylist(playlistId) as Future)
          .timeout(_playlistTimeout);
      final map = _toMap(raw) ?? <String, dynamic>{};
      try {
        final videos = await (_ytMusic.getPlaylistVideos(playlistId) as Future)
            .timeout(_playlistTimeout);
        final tracksList = _normalizeToList(videos)
            .map((v) => _toMap(v))
            .whereType<Map<String, dynamic>>()
            .toList();
        if (tracksList.isNotEmpty) {
          map['tracks'] = tracksList;
          map['songs'] = tracksList;
        }
      } catch (e) {
        _logger.warning('getPlaylistVideos failed for "$playlistId": $e');
      }
      return map;
    } catch (e, st) {
      _logger.severe('getPlaylist failed for "$playlistId"', e, st);
      return <String, dynamic>{};
    }
  }

  Future<Map<String, dynamic>> getArtist(String artistId) async {
    if (artistId.trim().isEmpty) return <String, dynamic>{};
    await _ensureInitialized();
    try {
      final raw = await (_ytMusic.getArtist(artistId) as Future)
          .timeout(_requestTimeout);
      return _toMap(raw) ?? <String, dynamic>{};
    } catch (e, st) {
      _logger.severe('getArtist failed for "$artistId"', e, st);
      return <String, dynamic>{};
    }
  }

  Future<Map<String, dynamic>> getAlbum(String albumId) async {
    if (albumId.trim().isEmpty) return <String, dynamic>{};
    await _ensureInitialized();
    try {
      final raw = await (_ytMusic.getAlbum(albumId) as Future)
          .timeout(_requestTimeout);
      return _toMap(raw) ?? <String, dynamic>{};
    } catch (e, st) {
      _logger.severe('getAlbum failed for "$albumId"', e, st);
      return <String, dynamic>{};
    }
  }

  Future<List<Map<String, dynamic>>> searchSongs(String query) async {
    if (query.trim().isEmpty) return const [];
    await _ensureInitialized();
    try {
      final raw = await (_ytMusic.searchSongs(query) as Future)
          .timeout(_requestTimeout);
      final list = _normalizeToList(raw)
          .map(_toMap)
          .whereType<Map<String, dynamic>>()
          .toList();

      if (list.isNotEmpty) {
        return list;
      }

      _logger.warning('searchSongs typed parser returned 0, trying raw fallback');
      return await _searchFromRawRequest(
        query: query,
        params: _songsParams,
        expectedType: 'song',
      );
    } catch (e, st) {
      _logger.severe('searchSongs failed', e, st);
      return _searchFromRawRequest(
        query: query,
        params: _songsParams,
        expectedType: 'song',
      );
    }
  }

  /// Directly fetches Radio Mixes (RDCLAK, RDMM) using the watch playlist endpoint.
  Future<Map<String, dynamic>> getRadioPlaylist(String playlistId) async {
    if (playlistId.trim().isEmpty) return <String, dynamic>{};
    await _ensureInitialized();
    try {
      final body = <String, dynamic>{
        'playlistId': playlistId,
      };

      final raw = await (_ytMusic.constructRequest('next', body: body) as Future)
          .timeout(_playlistTimeout);
      
      final contents = _dig(raw, [
        'contents',
        'singleColumnMusicWatchNextResultsRenderer',
        'tabbedRenderer',
        'watchNextTabbedResultsRenderer',
        'tabs',
        0,
        'tabRenderer',
        'content',
        'musicQueueRenderer',
        'content',
        'playlistPanelRenderer',
        'contents'
      ]);

      if (contents is! List) {
        _logger.warning('getRadioPlaylist: contents is null or not a List');
        return <String, dynamic>{};
      }

      final out = <Map<String, dynamic>>[];
      for (final item in contents) {
        if (item is! Map) continue;
        final renderer = item['playlistPanelVideoRenderer'];
        if (renderer is! Map) continue;
        
        final videoId = renderer['videoId']?.toString();
        if (videoId == null) continue;
        
        // 1. Extract Title
        final title = _readText(renderer['title']);
        
        // 2. Extract Duration (Cleans hidden spaces/newlines, forces raw numbers and colons)
        final rawLength = _readText(renderer['lengthText']).replaceAll(RegExp(r'[^\d:]'), '');
        int durationSec = 0;
        if (rawLength.isNotEmpty) {
          final parts = rawLength.split(':').map((e) => int.tryParse(e) ?? 0).toList();
          if (parts.length == 2) {
            durationSec = parts[0] * 60 + parts[1];
          } else if (parts.length == 3) {
            durationSec = parts[0] * 3600 + parts[1] * 60 + parts[2];
          }
        }
        
        // 3. Extract Artists and Albums safely using YouTube ID prefixes
        final bylineRuns = _dig(renderer, ['longBylineText', 'runs']);
        final artistsList = <Map<String, dynamic>>[];
        String? albumName;
        String? albumId;
        
        if (bylineRuns is List) {
          for (final run in bylineRuns) {
            if (run is! Map) continue;
            final text = (run['text']?.toString() ?? '').trim();
            if (text.isEmpty || text == '•') continue;
            
            final browseId = _dig(run, ['navigationEndpoint', 'browseEndpoint', 'browseId'])?.toString();
            
            if (browseId != null) {
              // YouTube Artist IDs always start with 'UC'
              if (browseId.startsWith('UC')) {
                artistsList.add({'artistId': browseId, 'name': text});
              } 
              // YouTube Album IDs always start with 'MPRE'
              else if (browseId.startsWith('MPRE')) {
                albumName = text;
                albumId = browseId;
              } else {
                // Safe fallback for unknown prefixes
                if (albumName == null) artistsList.add({'artistId': browseId, 'name': text});
              }
            } else {
              // If no ID exists, check if it's a year. If not, it's an unlinked artist.
              if (albumName == null && !RegExp(r'^\d{4}$').hasMatch(text)) {
                artistsList.add({'artistId': '', 'name': text});
              }
            }
          }
        }
        
        // Ultimate fallback if no artists were mapped
        if (artistsList.isEmpty) {
          final fallbackArtist = _readText(renderer['shortBylineText']);
          artistsList.add({
            'artistId': '',
            'name': fallbackArtist.isNotEmpty ? fallbackArtist : 'Unknown Artist'
          });
        }

        // Format a clean, comma-separated string for your UI (e.g. "Anirudh Ravichander, Jonita Gandhi")
        final artistString = artistsList.map((a) => a['name']).join(', ');

        // 4. Extract Thumbnail
        final thumb = _dig(renderer, ['thumbnail', 'thumbnails']);
        String image = '';
        if (thumb is List && thumb.isNotEmpty) {
          final last = thumb.last;
          if (last is Map) {
            image = last['url']?.toString() ?? '';
          }
        }

        out.add({
          'type': 'song',
          'id': videoId,
          'videoId': videoId,
          'title': title,
          'name': title,
          // Sends the clean, comma-separated string to your existing `Song` model
          'artist': artistString, 
          // Sends the rich array map for advanced mapping
          'artists': artistsList, 
          'album': albumName != null ? {
             'albumId': albumId ?? '',
             'name': albumName
          } : null,
          'durationSeconds': durationSec,
          'duration': durationSec,
          'thumbnails': [
            if (image.isNotEmpty) {'url': image}
          ],
        });
      }
      
      return {
        'type': 'playlist',
        'playlistId': playlistId,
        'browseId': playlistId,
        'id': playlistId,
        'title': 'Curated Mix',
        'name': 'Curated Mix',
        'artist': 'YouTube Music',
        'thumbnails': [],
        'tracks': out, 
      };
    } catch (e, st) {
      _logger.severe('getRadioPlaylist failed for "$playlistId"', e, st);
      return <String, dynamic>{};
    }
  }

  Future<List<Map<String, dynamic>>> search(String query) async {
    if (query.trim().isEmpty) return const [];
    await _ensureInitialized();
    try {
      final raw = await (_ytMusic.search(query) as Future)
          .timeout(_requestTimeout);
      final list = _normalizeToList(raw)
          .map(_toMap)
          .whereType<Map<String, dynamic>>()
          .toList();
      if (list.isNotEmpty) {
        return list;
      }

      _logger.warning('search typed parser returned 0, trying raw fallback');
      return await _searchFromRawRequest(query: query);
    } catch (e, st) {
      _logger.severe('search failed', e, st);
      return _searchFromRawRequest(query: query);
    }
  }

  Future<List<Map<String, dynamic>>> searchArtists(String query) async {
    if (query.trim().isEmpty) return const [];
    await _ensureInitialized();
    try {
      final raw = await (_ytMusic.searchArtists(query) as Future)
          .timeout(_requestTimeout);
      final list = _normalizeToList(raw)
          .map(_toMap)
          .whereType<Map<String, dynamic>>()
          .toList();
      if (list.isNotEmpty) {
        return list;
      }

      return await _searchFromRawRequest(
        query: query,
        params: _artistsParams,
        expectedType: 'artist',
      );
    } catch (e, st) {
      _logger.severe('searchArtists failed', e, st);
      return _searchFromRawRequest(
        query: query,
        params: _artistsParams,
        expectedType: 'artist',
      );
    }
  }

  Future<List<Map<String, dynamic>>> searchAlbums(String query) async {
    if (query.trim().isEmpty) return const [];
    await _ensureInitialized();
    try {
      final raw = await (_ytMusic.searchAlbums(query) as Future)
          .timeout(_requestTimeout);
      final list = _normalizeToList(raw)
          .map(_toMap)
          .whereType<Map<String, dynamic>>()
          .toList();
      if (list.isNotEmpty) {
        return list;
      }

      return await _searchFromRawRequest(
        query: query,
        params: _albumsParams,
        expectedType: 'album',
      );
    } catch (e, st) {
      _logger.severe('searchAlbums failed', e, st);
      return _searchFromRawRequest(
        query: query,
        params: _albumsParams,
        expectedType: 'album',
      );
    }
  }

  Future<List<Map<String, dynamic>>> searchPlaylists(String query) async {
    if (query.trim().isEmpty) return const [];
    await _ensureInitialized();
    try {
      final raw = await (_ytMusic.searchPlaylists(query) as Future)
          .timeout(_requestTimeout);
      final list = _normalizeToList(raw)
          .map(_toMap)
          .whereType<Map<String, dynamic>>()
          .toList();
      if (list.isNotEmpty) {
        return list;
      }

      return await _searchFromRawRequest(
        query: query,
        params: _playlistsParams,
        expectedType: 'playlist',
      );
    } catch (e, st) {
      _logger.severe('searchPlaylists failed', e, st);
      return _searchFromRawRequest(
        query: query,
        params: _playlistsParams,
        expectedType: 'playlist',
      );
    }
  }

  Future<List<Map<String, dynamic>>> _searchFromRawRequest({
    required String query,
    String? params,
    String? expectedType,
  }) async {
    try {
      final body = <String, dynamic>{
        'query': query,
        if (params != null) 'params': params,
      };
      final raw = await (_ytMusic.constructRequest('search', body: body) as Future)
          .timeout(_requestTimeout);
      final items = _extractRawSearchItems(raw, expectedType: expectedType);
      _logger.info('raw fallback search -> ${items.length} items');
      return items;
    } catch (e, st) {
      _logger.severe('raw fallback search failed', e, st);
      return const [];
    }
  }

  List<Map<String, dynamic>> _extractRawSearchItems(
    dynamic root, {
    String? expectedType,
  }) {
    final sections = _extractSections(root);
    final out = <Map<String, dynamic>>[];

    for (final section in sections) {
      if (section is! Map) continue;
      final renderer = section['musicShelfRenderer'] ?? section['musicCardShelfRenderer'];
      if (renderer is! Map) continue;

      final entries = renderer['contents'];
      if (entries is! List) continue;

      for (final entry in entries) {
        if (entry is! Map) continue;
        final parsed = _parseListItem(entry);
        if (parsed == null) continue;
        if (expectedType != null) {
          final t = (parsed['type']?.toString() ?? '').toLowerCase();
          if (t != expectedType && !(expectedType == 'song' && t == 'video')) {
            continue;
          }
        }
        out.add(parsed);
      }
    }

    return out;
  }

  List _extractSections(dynamic root) {
    final paths = <List<dynamic>>[
      [
        'contents',
        'tabbedSearchResultsRenderer',
        'tabs',
        0,
        'tabRenderer',
        'content',
        'sectionListRenderer',
        'contents',
      ],
      [
        'contents',
        'sectionListRenderer',
        'contents',
      ],
      [
        'contents',
        'twoColumnSearchResultsRenderer',
        'primaryContents',
        'sectionListRenderer',
        'contents',
      ],
    ];

    for (final path in paths) {
      final value = _dig(root, path);
      if (value is List && value.isNotEmpty) {
        return value;
      }
    }

    return const [];
  }

  Map<String, dynamic>? _parseListItem(Map entry) {
    final item = entry['musicResponsiveListItemRenderer'];
    if (item is! Map) {
      return null;
    }

    final title = _readText(_dig(item, ['flexColumns', 0, 'musicResponsiveListItemFlexColumnRenderer', 'text']));
    if (title.isEmpty) {
      return null;
    }

    final subtitleRuns = _readRuns(_dig(
      item,
      ['flexColumns', 1, 'musicResponsiveListItemFlexColumnRenderer', 'text', 'runs'],
    ));

    String? videoId = _dig(item, ['playlistItemData', 'videoId'])?.toString();
    videoId ??= _dig(item, ['navigationEndpoint', 'watchEndpoint', 'videoId'])?.toString();

    String? browseId = _dig(item, ['navigationEndpoint', 'browseEndpoint', 'browseId'])?.toString();

    final info = _parseSubtitleInfo(subtitleRuns);
    final type = _detectType(subtitleRuns, videoId: videoId, browseId: browseId);

    final thumb = _dig(item, ['thumbnail', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails']);
    String image = '';
    if (thumb is List && thumb.isNotEmpty) {
      final last = thumb.last;
      if (last is Map) {
        image = last['url']?.toString() ?? '';
      }
    }

    return {
      'type': type,
      'id': (videoId ?? browseId ?? '').toString(),
      'videoId': videoId,
      'title': title,
      'name': title,
      'artist': info['artist'] ?? '',
      'album': info['album'],
      'durationSeconds': info['duration'] ?? 0,
      'duration': info['duration'] ?? 0,
      'thumbnails': [
        if (image.isNotEmpty) {'url': image}
      ],
    };
  }

  String _detectType(List<Map<String, dynamic>> runs, {String? videoId, String? browseId}) {
    for (final run in runs) {
      final pageType = run['pageType']?.toString() ?? '';
      if (pageType.endsWith('ARTIST')) return 'artist';
      if (pageType.endsWith('ALBUM')) return 'album';
      if (pageType.endsWith('PLAYLIST')) return 'playlist';
    }

    if (videoId != null && videoId.isNotEmpty) {
      return 'song';
    }

    if (browseId != null) {
      if (browseId.startsWith('UC')) return 'artist';
      if (browseId.startsWith('MPRE')) return 'album';
      if (browseId.startsWith('VL')) return 'playlist';
    }

    return 'song';
  }

  Map<String, dynamic> _parseSubtitleInfo(List<Map<String, dynamic>> runs) {
    final artists = <String>[];
    final fallbackArtists = <String>[];
    String? album;
    int? duration;

    const typeBadges = {'song', 'video', 'album', 'single', 'ep'};

    for (final run in runs) {
      final text = (run['text']?.toString() ?? '').trim();
      if (text.isEmpty || text == '•') continue;

      final pageType = run['pageType']?.toString() ?? '';
      if (pageType.endsWith('ARTIST')) {
        artists.add(text);
        continue;
      }
      if (pageType.endsWith('ALBUM')) {
        album = text;
        continue;
      }

      final d = _parseDurationToSeconds(text);
      if (d != null) {
        duration = d;
        continue;
      }

      final lower = text.toLowerCase();
      if (typeBadges.contains(lower) ||
          RegExp(r'^\d{4}$').hasMatch(text) ||
          RegExp(r'^\d[\d.,]*\s*[kmb]?\s*plays?$', caseSensitive: false).hasMatch(text)) {
        continue;
      }
      if (pageType.isEmpty) {
        fallbackArtists.add(text);
      }
    }

    final resolvedArtists =
        artists.isNotEmpty ? artists : (fallbackArtists.isNotEmpty ? [fallbackArtists.first] : const <String>[]);

    return {
      'artist': resolvedArtists.join(', '),
      'album': album,
      'duration': duration,
    };
  }

  int? _parseDurationToSeconds(String text) {
    if (!RegExp(r'^\d{1,2}:\d{2}(:\d{2})?$').hasMatch(text)) {
      return null;
    }
    final parts = text.split(':').map((e) => int.tryParse(e) ?? 0).toList();
    if (parts.length == 2) {
      return parts[0] * 60 + parts[1];
    }
    if (parts.length == 3) {
      return parts[0] * 3600 + parts[1] * 60 + parts[2];
    }
    return null;
  }

  List<Map<String, dynamic>> _readRuns(dynamic node) {
    if (node is! List) {
      return const [];
    }

    final output = <Map<String, dynamic>>[];
    for (final run in node) {
      if (run is! Map) continue;
      final endpoint = run['navigationEndpoint'];
      output.add({
        'text': run['text']?.toString() ?? '',
        'pageType': endpoint is Map
            ? _dig(endpoint, [
                'browseEndpoint',
                'browseEndpointContextSupportedConfigs',
                'browseEndpointContextMusicConfig',
                'pageType',
              ])
                ?.toString()
            : null,
      });
    }

    return output;
  }

  String _readText(dynamic node) {
    if (node == null) return '';
    if (node is String) return node;
    if (node is Map) {
      final simpleText = node['simpleText'];
      if (simpleText is String) return simpleText;
      final runs = node['runs'];
      if (runs is List) {
        return runs
            .whereType<Map>()
            .map((r) => r['text']?.toString() ?? '')
            .where((t) => t.isNotEmpty)
            .join();
      }
    }
    return '';
  }

  dynamic _dig(dynamic data, List<dynamic> path) {
    dynamic current = data;
    for (final key in path) {
      if (current is Map && key is String) {
        current = current[key];
      } else if (current is List && key is int) {
        if (key < 0 || key >= current.length) return null;
        current = current[key];
      } else {
        return null;
      }
      if (current == null) return null;
    }
    return current;
  }

  Future<Map<String, dynamic>> getSong(String videoId) async {
    if (videoId.trim().isEmpty) return const <String, dynamic>{};
    await _ensureInitialized();
    try {
      final raw = await (_ytMusic.getSong(videoId) as Future)
          .timeout(_requestTimeout);
      return _toMap(raw) ?? <String, dynamic>{};
    } catch (e, st) {
      _logger.severe('getSong failed for "$videoId"', e, st);
      return const <String, dynamic>{};
    }
  }

  Future<List<Map<String, dynamic>>> getUpNexts(
    String videoId, {
    int limit = 20,
  }) async {
    if (videoId.trim().isEmpty) return const [];
    await _ensureInitialized();
    try {
      final raw = await (_ytMusic.getUpNexts(videoId) as Future)
          .timeout(_requestTimeout);
      return _normalizeToList(raw)
          .map(_toMap)
          .whereType<Map<String, dynamic>>()
          .where((item) {
            final id = (item['videoId'] ?? item['id'])?.toString() ?? '';
            return id.isNotEmpty;
          })
          .take(limit)
          .toList();
    } catch (e, st) {
      _logger.severe('getUpNexts failed for "$videoId"', e, st);
      return const [];
    }
  }

  List<dynamic> _normalizeToList(dynamic raw) {
    if (raw is List) {
      return raw;
    }

    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      final directCandidates = <String>[
        'results',
        'items',
        'content',
        'songs',
        'artists',
        'albums',
        'playlists',
      ];
      for (final key in directCandidates) {
        final value = map[key];
        if (value is List) {
          return value;
        }
      }
    }

    return const [];
  }

  Map<String, dynamic>? _toMap(dynamic raw) {
    if (raw == null) {
      return null;
    }

    // Explicit support for dart_ytmusic_api typed models.
    if (raw is SongDetailed) {
      return {
        'type': raw.type,
        'videoId': raw.videoId,
        'title': raw.name,
        'name': raw.name,
        'artist': raw.artist.name,
        'artists': [
          {
            'artistId': raw.artist.artistId,
            'name': raw.artist.name,
          }
        ],
        'album': raw.album == null
            ? null
            : {
                'albumId': raw.album!.albumId,
                'name': raw.album!.name,
              },
        'durationSeconds': raw.duration,
        'duration': raw.duration,
        'thumbnails': raw.thumbnails
            .map((t) => {
                  'url': t.url,
                  'width': t.width,
                  'height': t.height,
                })
            .toList(),
      };
    }

    if (raw is VideoDetailed) {
      return {
        'type': raw.type,
        'videoId': raw.videoId,
        'title': raw.name,
        'name': raw.name,
        'artist': raw.artist.name,
        'artists': [
          {
            'artistId': raw.artist.artistId,
            'name': raw.artist.name,
          }
        ],
        'durationSeconds': raw.duration,
        'duration': raw.duration,
        'thumbnails': raw.thumbnails
            .map((t) => {
                  'url': t.url,
                  'width': t.width,
                  'height': t.height,
                })
            .toList(),
      };
    }

    if (raw is ArtistDetailed) {
      return {
        'type': raw.type,
        'artistId': raw.artistId,
        'browseId': raw.artistId,
        'id': raw.artistId,
        'title': raw.name,
        'name': raw.name,
        'thumbnails': raw.thumbnails
            .map((t) => {
                  'url': t.url,
                  'width': t.width,
                  'height': t.height,
                })
            .toList(),
      };
    }

    if (raw is AlbumDetailed) {
      return {
        'type': raw.type,
        'albumId': raw.albumId,
        'browseId': raw.albumId,
        'id': raw.albumId,
        'playlistId': raw.playlistId,
        'title': raw.name,
        'name': raw.name,
        'artist': raw.artist.name,
        'year': raw.year,
        'thumbnails': raw.thumbnails
            .map((t) => {
                  'url': t.url,
                  'width': t.width,
                  'height': t.height,
                })
            .toList(),
      };
    }

    if (raw is AlbumFull) {
      return {
        'type': raw.type,
        'albumId': raw.albumId,
        'browseId': raw.albumId,
        'id': raw.albumId,
        'playlistId': raw.playlistId,
        'youtubePlaylistId': raw.playlistId,
        'title': raw.name,
        'name': raw.name,
        'artist': raw.artist.name,
        'year': raw.year,
        'thumbnails': raw.thumbnails
            .map((t) => {
                  'url': t.url,
                  'width': t.width,
                  'height': t.height,
                })
            .toList(),
        'tracks': raw.songs
            .map((s) => _toMap(s))
            .whereType<Map<String, dynamic>>()
            .toList(),
        'songs': raw.songs
            .map((s) => _toMap(s))
            .whereType<Map<String, dynamic>>()
            .toList(),
      };
    }

    if (raw is PlaylistFull) {
      return {
        'type': raw.type,
        'playlistId': raw.playlistId,
        'browseId': raw.playlistId,
        'id': raw.playlistId,
        'title': raw.name,
        'name': raw.name,
        'artist': raw.artist.name,
        'thumbnails': raw.thumbnails
            .map((t) => {'url': t.url, 'width': t.width, 'height': t.height})
            .toList(),
        'tracks': <Map<String, dynamic>>[],
        'songs': <Map<String, dynamic>>[],
      };
    }

    if (raw is PlaylistDetailed) {
      return {
        'type': raw.type,
        'playlistId': raw.playlistId,
        'browseId': raw.playlistId,
        'id': raw.playlistId,
        'title': raw.name,
        'name': raw.name,
        'artist': raw.artist.name,
        'thumbnails': raw.thumbnails
            .map((t) => {'url': t.url, 'width': t.width, 'height': t.height})
            .toList(),
        'tracks': <Map<String, dynamic>>[],
        'songs': <Map<String, dynamic>>[],
      };
    }

    if (raw is ArtistFull) {
      return {
        'type': raw.type,
        'artistId': raw.artistId,
        'browseId': raw.artistId,
        'id': raw.artistId,
        'name': raw.name,
        'thumbnails': raw.thumbnails
            .map((t) => {'url': t.url, 'width': t.width, 'height': t.height})
            .toList(),
        'topSongs': raw.topSongs
            .map((s) => _toMap(s))
            .whereType<Map<String, dynamic>>()
            .toList(),
        'songs': raw.topSongs
            .map((s) => _toMap(s))
            .whereType<Map<String, dynamic>>()
            .toList(),
        'topAlbums': raw.topAlbums
            .map((a) => _toMap(a))
            .whereType<Map<String, dynamic>>()
            .toList(),
        'albums': raw.topAlbums
            .map((a) => _toMap(a))
            .whereType<Map<String, dynamic>>()
            .toList(),
      };
    }

    if (raw is SongFull) {
      return {
        'type': raw.type,
        'videoId': raw.videoId,
        'title': raw.name,
        'name': raw.name,
        'artist': raw.artist.name,
        'artists': [
          {
            'artistId': raw.artist.artistId,
            'name': raw.artist.name,
          }
        ],
        'durationSeconds': raw.duration,
        'duration': raw.duration,
        'thumbnails': raw.thumbnails
            .map((t) => {
                  'url': t.url,
                  'width': t.width,
                  'height': t.height,
                })
            .toList(),
      };
    }

    if (raw is UpNextsDetails) {
      final dynamic rawArtists = raw.artists;
      final String artistName = (rawArtists is ArtistBasic ? rawArtists.name : rawArtists?.name?.toString()) ?? 'Unknown Artist';
      final String artistId = (rawArtists is ArtistBasic ? rawArtists.artistId : rawArtists?.artistId?.toString()) ?? '';
      final dynamic rawAlbum = raw.album;
      final String? albumName = rawAlbum is AlbumBasic ? rawAlbum.name : rawAlbum?.name?.toString();
      final String? albumId = rawAlbum is AlbumBasic ? rawAlbum.albumId : rawAlbum?.albumId?.toString();

      return {
        'type': 'song',
        'videoId': raw.videoId,
        'id': raw.videoId,
        'title': raw.title,
        'name': raw.title,
        'artist': artistName,
        'artists': [
          {
            'artistId': artistId,
            'name': artistName,
          }
        ],
        'album': albumName != null
            ? {
                'albumId': albumId ?? '',
                'name': albumName,
              }
            : null,
        'durationSeconds': raw.duration,
        'duration': raw.duration,
        'thumbnails': raw.thumbnails
            .map((t) => {
                  'url': t.url,
                  'width': t.width,
                  'height': t.height,
                })
            .toList(),
      };
    }

    if (raw is Map<String, dynamic>) {
      return raw;
    }

    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }

    // Fallback for typed model classes with toJson().
    try {
      final dynamic dyn = raw;
      final jsonMap = dyn.toJson();
      if (jsonMap is Map<String, dynamic>) {
        return jsonMap;
      }
      if (jsonMap is Map) {
        return Map<String, dynamic>.from(jsonMap);
      }
    } catch (_) {
      // ignored
    }

    // Last-resort: JSON roundtrip if encodable.
    try {
      final encoded = jsonEncode(raw);
      final decoded = jsonDecode(encoded);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // ignored
    }

    return null;
  }
}
