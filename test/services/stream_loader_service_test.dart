import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/error/exceptions.dart';
import 'package:prism_music/core/providers/audio_stream_resolver.dart';
import 'package:prism_music/core/services/instance_health_service.dart';
import 'package:prism_music/core/services/stream_cache_service.dart';
import 'package:prism_music/core/services/stream_loader_service.dart';
import 'package:prism_music/data/datasources/remote/youtube/youtube_music_datasource.dart';
import 'package:prism_music/domain/entities/entities.dart';

class _FakeYouTubeMusicDataSource implements YouTubeMusicDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubResolver implements AudioStreamResolver {
  @override
  final String resolverName;
  @override
  bool get isAvailable => true;

  int calls = 0;
  Future<StreamInfo?> Function(Song song, AudioQuality quality)? onResolve;

  _StubResolver(
    this.resolverName, {
    this.onResolve,
  });

  @override
  Future<StreamInfo?> resolveStream(
    Song song, {
    AudioQuality preferredQuality = AudioQuality.high,
  }) async {
    calls++;
    return onResolve?.call(song, preferredQuality);
  }
}

Song _song(String id) => Song(
  id: id,
  youtubeId: id,
  title: 'Track $id',
  artist: 'Artist $id',
  duration: const Duration(minutes: 3),
  thumbnails: const Thumbnails(),
);

void main() {
  group('StreamLoaderService', () {
    late StreamCacheService cache;

    setUp(() {
      cache = StreamCacheService();
    });

    test('concurrent loadStream calls coalesce to 1 resolver invocation', () async {
      final completer = Completer<StreamInfo?>();
      final resolver = _StubResolver(
        'innertube_ladder',
        onResolve: (_, __) => completer.future,
      );
      final loader = StreamLoaderService(
        _FakeYouTubeMusicDataSource(),
        cache,
        resolvers: [resolver],
      );

      final s = _song('coalesce_1');
      final f1 = loader.loadStream(s, preferredQuality: AudioQuality.high);
      final f2 = loader.loadStream(s, preferredQuality: AudioQuality.high);

      completer.complete(
        const StreamInfo(
          url: 'https://cdn.example.com/audio.m4a',
          codec: 'aac',
          bitrate: 128000,
          container: 'mp4',
          quality: AudioQuality.high,
        ),
      );

      final results = await Future.wait([f1, f2]);
      expect(results[0].url, 'https://cdn.example.com/audio.m4a');
      expect(results[1].url, 'https://cdn.example.com/audio.m4a');
      expect(resolver.calls, 1);
      loader.dispose();
    });

    test('invalidateCache discards stale in-flight prefetch cleanly', () async {
      final completer = Completer<StreamInfo?>();
      final resolver = _StubResolver(
        'innertube_ladder',
        onResolve: (_, __) => completer.future,
      );
      final loader = StreamLoaderService(
        _FakeYouTubeMusicDataSource(),
        cache,
        resolvers: [resolver],
      );

      final s = _song('prefetch_1');
      loader.prefetch(s, preferredQuality: AudioQuality.high);
      loader.invalidateCache('prefetch_1');

      completer.complete(
        const StreamInfo(
          url: 'https://cdn.example.com/stale.m4a',
          codec: 'aac',
          bitrate: 128000,
          container: 'mp4',
          quality: AudioQuality.high,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(cache.getCached('prefetch_1', AudioQuality.high), isNull);
      loader.dispose();
    });

    test('rejects unsafe non-HTTPS / LAN URLs from resolvers', () async {
      final unsafeResolver = _StubResolver(
        'piped',
        onResolve: (_, __) async => const StreamInfo(
          url: 'http://192.168.1.50/audio.m4a',
          codec: 'aac',
          bitrate: 128000,
          container: 'mp4',
          quality: AudioQuality.high,
        ),
      );
      final safeResolver = _StubResolver(
        'invidious',
        onResolve: (_, __) async => const StreamInfo(
          url: 'https://cdn.example.com/safe.m4a',
          codec: 'aac',
          bitrate: 128000,
          container: 'mp4',
          quality: AudioQuality.high,
        ),
      );
      final loader = StreamLoaderService(
        _FakeYouTubeMusicDataSource(),
        cache,
        resolvers: [unsafeResolver, safeResolver],
        hedgeDelay: const Duration(milliseconds: 5),
      );

      final res = await loader.loadStream(_song('ssrf_1'));
      expect(res.url, 'https://cdn.example.com/safe.m4a');
      loader.dispose();
    });

    test('getProviderHealthSummary reflects injected InstanceHealthService', () {
      final healthService = InstanceHealthService();
      healthService.recordSuccess(
        'piped.example.com',
        const Duration(milliseconds: 142),
      );

      final loader = StreamLoaderService(
        _FakeYouTubeMusicDataSource(),
        cache,
        healthService: healthService,
        resolvers: [_StubResolver('piped')],
      );

      final summary = loader.getProviderHealthSummary();
      expect(summary['piped']?.averageLatencyMs, 142);
      loader.dispose();
    });

    test('resolveCandidateStream after dispose does not throw on GeoRestrictionException', () async {
      final geoResolver = _StubResolver(
        'youtube_explode',
        onResolve: (_, __) async => throw const GeoRestrictionException(),
      );
      final loader = StreamLoaderService(
        _FakeYouTubeMusicDataSource(),
        cache,
        resolvers: [geoResolver],
      );

      loader.dispose();
      final res = await loader.resolveCandidateStream(
        _song('geo_1'),
        'youtube_explode',
      );
      expect(res, isNull);
    });
  });
}
