import 'dart:collection';

import '../../domain/entities/song.dart';
import '../../domain/entities/stream_info.dart';
import '../utils/logger.dart';

/// Cache entry for stream URLs with expiration
class _CacheEntry {
  final StreamInfo streamInfo;
  final DateTime expiresAt;

  _CacheEntry(this.streamInfo, Duration ttl)
      : expiresAt = DateTime.now().add(ttl);

  bool get isExpired {
    if (DateTime.now().isAfter(expiresAt)) return true;
    if (streamInfo.isExpired) return true;
    return StreamCacheService.isUrlExpired(streamInfo.url);
  }

  Duration get remainingTime => expiresAt.difference(DateTime.now());
}

/// Production-ready stream cache service with TTL, quality-awareness, and prefetching
class StreamCacheService {
  static const int maxEntries = 150;

  final LinkedHashMap<String, _CacheEntry> _cache = LinkedHashMap();

  // Conservative baseline TTL
  static const Duration _defaultTTL = Duration(minutes: 45);

  /// Extracts the expiration [DateTime] embedded in a stream URL's `expire` query parameter.
  static DateTime? extractExpiryFromUrl(String url) {
    try {
      final uri = Uri.tryParse(url);
      final expireParam = uri?.queryParameters['expire'];
      if (expireParam == null) return null;
      final expireSeconds = int.tryParse(expireParam);
      if (expireSeconds == null) return null;
      return DateTime.fromMillisecondsSinceEpoch(expireSeconds * 1000);
    } catch (_) {
      return null;
    }
  }

  /// Checks whether a stream URL with an embedded `expire` parameter is expired or expiring soon.
  static bool isUrlExpired(String url, {Duration safetyBuffer = const Duration(minutes: 5)}) {
    final expireDate = extractExpiryFromUrl(url);
    if (expireDate == null) return false;
    return DateTime.now().add(safetyBuffer).isAfter(expireDate);
  }

  String _buildKey(String videoId, [AudioQuality? quality]) =>
      quality != null ? '${videoId}_${quality.name}' : videoId;

  Duration _resolveTTL(StreamInfo streamInfo, Duration? requestedTtl) {
    var effectiveTtl = requestedTtl ?? _defaultTTL;
    try {
      final candidates = <DateTime>[];
      if (streamInfo.expiresAt != null) {
        candidates.add(streamInfo.expiresAt!);
      }
      final urlExpiry = extractExpiryFromUrl(streamInfo.url);
      if (urlExpiry != null) {
        candidates.add(urlExpiry);
      }
      for (final expireDate in candidates) {
        final remaining = expireDate.difference(DateTime.now());
        final safeRemaining = remaining - const Duration(minutes: 5);
        if (safeRemaining <= Duration.zero) {
          return Duration.zero;
        }
        if (safeRemaining < effectiveTtl) {
          effectiveTtl = safeRemaining;
        }
      }
    } catch (_) {}
    return effectiveTtl;
  }

  /// Get cached stream if available and not expired (strict quality match)
  StreamInfo? getCached(String videoId, [AudioQuality? quality]) {
    final key = _buildKey(videoId, quality);
    final entry = _cache[key];
    if (entry == null) {
      return null;
    }

    if (entry.isExpired) {
      logDebug('StreamCache: Proactively removing expired cache for $key');
      _cache.remove(key);
      return null;
    }

    // Touch LRU order on hit.
    _cache.remove(key);
    _cache[key] = entry;

    logDebug('StreamCache: HIT for $key (expires in ${entry.remainingTime.inMinutes}m)');
    return entry.streamInfo;
  }

  /// Cache a stream URL with quality and parsed expiry
  void cache(
    String videoId,
    StreamInfo streamInfo, {
    AudioQuality? quality,
    Duration? ttl,
  }) {
    if (streamInfo.isExpired || isUrlExpired(streamInfo.url)) {
      logDebug('StreamCache: Refusing to cache already-expired URL for $videoId');
      return;
    }

    final actualTtl = _resolveTTL(streamInfo, ttl);
    if (actualTtl <= Duration.zero) {
      logDebug('StreamCache: Refusing to cache near-expiry URL for $videoId');
      return;
    }

    if (_cache.length >= maxEntries) {
      clearExpired();
      while (_cache.length >= maxEntries && _cache.isNotEmpty) {
        _cache.remove(_cache.keys.first);
      }
    }

    final entry = _CacheEntry(streamInfo, actualTtl);
    final key = _buildKey(videoId, quality);
    _cache.remove(key);
    _cache[key] = entry;
    logDebug('StreamCache: Cached $key (TTL: ${actualTtl.inMinutes}m)');
  }

  /// Invalidate cached stream for a specific videoId and all its quality variants
  void invalidate(String videoId) {
    _cache.remove(videoId);
    final prefix = '${videoId}_';
    _cache.removeWhere((k, _) => k.startsWith(prefix));
    logDebug('StreamCache: Invalidated $videoId and variants');
  }

  /// Check if stream is cached and valid (strict quality match)
  bool isCached(String videoId, [AudioQuality? quality]) {
    final key = _buildKey(videoId, quality);
    final entry = _cache[key];
    if (entry == null) return false;
    if (entry.isExpired) {
      _cache.remove(key);
      return false;
    }
    return true;
  }

  /// Proactively check if a stream is cached and fresh (both TTL and URL expiration).
  /// If expired or stale within [threshold], proactively invalidates the entry and returns false.
  bool isFresh(
    String videoId, [
    AudioQuality? quality,
    Duration threshold = const Duration(minutes: 5),
  ]) {
    final key = _buildKey(videoId, quality);
    final entry = _cache[key];
    if (entry == null) return false;

    if (entry.isExpired ||
        entry.remainingTime <= threshold ||
        isUrlExpired(entry.streamInfo.url, safetyBuffer: threshold)) {
      logDebug('StreamCache: Proactively invalidating stale cache for $key');
      _cache.remove(key);
      return false;
    }
    return true;
  }

  /// Clear expired entries
  void clearExpired() {
    final expiredKeys = _cache.entries
        .where((e) => e.value.isExpired)
        .map((e) => e.key)
        .toList();

    for (final key in expiredKeys) {
      _cache.remove(key);
    }

    if (expiredKeys.isNotEmpty) {
      logDebug('StreamCache: Cleared ${expiredKeys.length} expired entries');
    }
  }

  /// Clear all cache
  void clearAll() {
    final count = _cache.length;
    _cache.clear();
    logDebug('StreamCache: Cleared all $count entries');
  }
  
  /// Get cache statistics
  Map<String, dynamic> getStats() {
    final validEntries = _cache.values.where((e) => !e.isExpired).length;
    final expiredEntries = _cache.length - validEntries;
    
    return {
      'total': _cache.length,
      'valid': validEntries,
      'expired': expiredEntries,
    };
  }
}
