import 'dart:convert';
import 'dart:io' show HttpDate;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:xml/xml.dart' as xml;

import '../../domain/entities/podcast.dart';
import '../../domain/entities/song.dart';
import '../utils/link_validation.dart';

/// Service managing podcast discovery, episode parsing, and subscriptions.
class PodcastService {
  static final PodcastService instance = PodcastService._();
  PodcastService._({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                sendTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 15),
              ),
            );
  factory PodcastService({Dio? dio}) =>
      dio != null ? PodcastService._(dio: dio) : instance;

  static const int _maxRssBytes = 5 * 1024 * 1024; // 5 MB safety cap
  static const int _maxEpisodes = 500;

  final Dio _dio;
  static const String _subscriptionsBoxName = 'podcast_subscriptions_box';
  static const String _progressBoxName = 'podcast_progress_box';

  Box? _subsBox;
  Box? _progressBox;
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized && (_subsBox?.isOpen ?? false) && (_progressBox?.isOpen ?? false)) {
      return;
    }
    try {
      _subsBox = await Hive.openBox(_subscriptionsBoxName);
      _progressBox = await Hive.openBox(_progressBoxName);
      _initialized = true;
    } catch (e) {
      debugPrint('PodcastService: Initialization warning: $e');
      _initialized = false;
    }
  }

  /// Search podcasts globally via iTunes Search API (no API key required)
  Future<List<Podcast>> searchPodcasts(String query, {int limit = 20}) async {
    final clean = query.trim();
    if (clean.isEmpty) return [];

    try {
      final url = 'https://itunes.apple.com/search?media=podcast&term=${Uri.encodeComponent(clean)}&limit=$limit';
      final response = await _dio.get<dynamic>(url);

      if (response.statusCode == 200) {
        final data = response.data is String ? jsonDecode(response.data as String) : response.data;
        if (data is Map && data.containsKey('results')) {
          final results = data['results'] as List<dynamic>;
          return results.map((item) {
            final m = item as Map<dynamic, dynamic>;
            final genresList = (m['genres'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
            return Podcast(
              id: m['collectionId']?.toString() ?? '',
              title: m['collectionName']?.toString() ?? 'Podcast',
              author: m['artistName']?.toString() ?? 'Unknown Author',
              feedUrl: m['feedUrl']?.toString() ?? '',
              artworkUrl: m['artworkUrl600']?.toString() ?? m['artworkUrl100']?.toString() ?? '',
              genres: genresList,
              episodeCount: (m['trackCount'] as num?)?.toInt() ?? 0,
            );
          }).where((p) => p.feedUrl.isNotEmpty).toList();
        }
      }
    } catch (e) {
      debugPrint('PodcastService: searchPodcasts error for "$query": $e');
    }

    return [];
  }

  /// Fetch popular podcasts by category
  Future<List<Podcast>> getFeaturedPodcasts({String query = 'technology'}) async {
    return searchPodcasts(query, limit: 12);
  }

  /// Fetch and parse episodes from a podcast's RSS feed (SSRF-safe, bounded).
  Future<List<PodcastEpisode>> fetchEpisodes(Podcast podcast) async {
    if (podcast.feedUrl.isEmpty || !isSafePublicHttpsUrl(podcast.feedUrl)) {
      return [];
    }

    try {
      var currentUrl = podcast.feedUrl;
      const maxRedirects = 3;
      for (var hop = 0; hop <= maxRedirects; hop++) {
        if (!isSafePublicHttpsUrl(currentUrl)) return [];
        final response = await _dio.get<ResponseBody>(
          currentUrl,
          options: Options(
            responseType: ResponseType.stream,
            followRedirects: false,
            receiveTimeout: const Duration(seconds: 15),
            validateStatus: (s) => s != null && s < 400,
          ),
        );
        final status = response.statusCode ?? 200;
        if (status >= 300 && status < 400) {
          final loc = response.headers.value('location');
          if (loc == null || loc.isEmpty || hop == maxRedirects) return [];
          currentUrl = Uri.parse(currentUrl).resolve(loc).toString();
          continue;
        }
        if (status != 200 || response.data == null) return [];

        final bytes = <int>[];
        await for (final chunk in response.data!.stream) {
          if (bytes.length + chunk.length > _maxRssBytes) {
            debugPrint('PodcastService: RSS feed exceeded ${_maxRssBytes}B cap for ${podcast.title}');
            return [];
          }
          bytes.addAll(chunk);
        }
        final xmlText = utf8.decode(bytes, allowMalformed: true);
        return parseRssFeed(xmlText, podcast);
      }
    } catch (e) {
      debugPrint('PodcastService: fetchEpisodes error for ${podcast.title}: $e');
    }

    return [];
  }

  /// Parse RSS feed XML into episode entities
  List<PodcastEpisode> parseRssFeed(String xmlContent, Podcast podcast) {
    final episodes = <PodcastEpisode>[];
    if (xmlContent.length > _maxRssBytes) return episodes;
    final lowerHead = xmlContent.length > 2048
        ? xmlContent.substring(0, 2048).toLowerCase()
        : xmlContent.toLowerCase();
    if (lowerHead.contains('<!doctype') || lowerHead.contains('<!entity')) {
      return episodes;
    }

    try {
      final document = xml.XmlDocument.parse(xmlContent);
      final items = document.findAllElements('item');

      for (final item in items) {
        if (episodes.length >= _maxEpisodes) break;
        final title = item.findElements('title').firstOrNull?.innerText.trim() ?? '';
        final desc = item.findElements('description').firstOrNull?.innerText.trim() ??
            item.findElements('itunes:summary').firstOrNull?.innerText.trim() ?? '';
        final enclosure = item.findElements('enclosure').firstOrNull;
        final audioUrl = enclosure?.getAttribute('url')?.trim() ?? '';

        if (audioUrl.isEmpty || !isSafePublicHttpsUrl(audioUrl)) continue;

        // Parse pubDate (ISO-8601 or RFC 822 / RFC 1123 RSS date)
        DateTime? pubDate;
        final pubDateStr = item.findElements('pubDate').firstOrNull?.innerText.trim();
        if (pubDateStr != null && pubDateStr.isNotEmpty) {
          pubDate = DateTime.tryParse(pubDateStr);
          if (pubDate == null) {
            try {
              pubDate = HttpDate.parse(pubDateStr);
            } catch (_) {}
          }
        }

        // Parse duration
        Duration duration = Duration.zero;
        final durationStr = item.findElements('itunes:duration').firstOrNull?.innerText.trim();
        if (durationStr != null) {
          duration = _parseDuration(durationStr);
        }

        // Artwork (validate scheme/host)
        final itunesImage = item.findElements('itunes:image').firstOrNull?.getAttribute('href')?.trim();
        final artworkUrl = (itunesImage != null && isSafePublicHttpsUrl(itunesImage))
            ? itunesImage
            : podcast.artworkUrl;

        final episodeId = item.findElements('guid').firstOrNull?.innerText.trim() ??
            '${podcast.id}_${title.hashCode}';

        final progress = getEpisodeProgress(episodeId);

        episodes.add(
          PodcastEpisode(
            id: episodeId,
            podcastId: podcast.id,
            podcastTitle: podcast.title,
            title: title.isEmpty ? 'Episode' : title,
            description: desc,
            audioUrl: audioUrl,
            publishedAt: pubDate,
            duration: duration,
            artworkUrl: artworkUrl,
            playbackPosition: progress,
            isCompleted: duration > Duration.zero && progress >= duration - const Duration(seconds: 15),
          ),
        );
      }
    } catch (e) {
      debugPrint('PodcastService: XML parsing error: $e');
    }

    return episodes;
  }

  Duration _parseDuration(String raw) {
    if (raw.contains(':')) {
      final parts = raw.split(':').map((e) => int.tryParse(e) ?? 0).toList();
      if (parts.length == 3) {
        return Duration(hours: parts[0], minutes: parts[1], seconds: parts[2]);
      } else if (parts.length == 2) {
        return Duration(minutes: parts[0], seconds: parts[1]);
      }
    } else {
      final seconds = int.tryParse(raw) ?? 0;
      return Duration(seconds: seconds);
    }
    return Duration.zero;
  }

  /// Check if a podcast is subscribed
  bool isSubscribed(String podcastId) {
    return _subsBox?.containsKey(podcastId) ?? false;
  }

  /// Subscribe to a podcast
  Future<void> subscribe(Podcast podcast) async {
    await initialize();
    await _subsBox?.put(podcast.id, podcast.toMap());
  }

  /// Unsubscribe from a podcast
  Future<void> unsubscribe(String podcastId) async {
    await initialize();
    await _subsBox?.delete(podcastId);
  }

  /// Get all subscribed podcasts
  List<Podcast> getSubscribedPodcasts() {
    if (_subsBox == null || !_subsBox!.isOpen) return [];

    final list = <Podcast>[];
    for (final val in _subsBox!.values) {
      if (val is Map) {
        list.add(Podcast.fromMap(val));
      }
    }
    return list;
  }

  /// Save playback progress for an episode
  Future<void> saveEpisodeProgress(String episodeId, Duration position) async {
    await initialize();
    await _progressBox?.put(episodeId, position.inMilliseconds);
  }

  /// Retrieve playback progress for an episode
  Duration getEpisodeProgress(String episodeId) {
    final ms = _progressBox?.get(episodeId) as int?;
    return ms != null ? Duration(milliseconds: ms) : Duration.zero;
  }

  /// Adapt a PodcastEpisode to Prism's standard playable Song entity
  Song episodeToSong(PodcastEpisode episode) {
    return Song(
      id: episode.id,
      title: episode.title,
      artist: episode.podcastTitle,
      duration: episode.duration,
      thumbnails: Thumbnails.fromUrl(episode.artworkUrl ?? ''),
      source: MusicSource.unknown,
      streamUrl: episode.audioUrl,
      streamProvenance: 'podcast_feed',
    );
  }
}
