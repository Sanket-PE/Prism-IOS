import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/services/download_service.dart';
import 'package:prism_music/core/services/media_resolver_service.dart';
import 'package:prism_music/core/services/stream_loader_service.dart';
import 'package:prism_music/domain/entities/entities.dart';

class _FakeDownloadService implements DownloadService {
  @override
  bool isDownloaded(String songId) => false;
  @override
  String? getLocalPath(String songId) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStreamLoaderService implements StreamLoaderService {
  int loadCalls = 0;
  Completer<StreamInfo>? pendingLoad;
  String nextUrl = 'https://cdn.example.com/resolved.m4a';

  @override
  Future<StreamInfo> loadStream(
    Song song, {
    bool useCache = true,
    AudioQuality preferredQuality = AudioQuality.high,
    String? preferredResolverName,
  }) async {
    loadCalls++;
    if (pendingLoad != null) {
      return pendingLoad!.future;
    }
    return StreamInfo(
      url: nextUrl,
      codec: 'aac',
      bitrate: 128000,
      container: 'mp4',
      quality: preferredQuality,
    );
  }

  @override
  void invalidateCache(String videoId) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Song _song(String id, {String? streamUrl, MusicSource source = MusicSource.jiosaavn}) {
  return Song(
    id: id,
    youtubeId: source == MusicSource.youtube ? id : null,
    title: 'Track $id',
    artist: 'Artist $id',
    duration: const Duration(minutes: 3),
    thumbnails: const Thumbnails(),
    source: source,
    streamUrl: streamUrl,
  );
}

void main() {
  group('MediaResolverService', () {
    late _FakeStreamLoaderService streamLoader;
    late MediaResolverService resolver;

    setUp(() {
      streamLoader = _FakeStreamLoaderService();
      resolver = MediaResolverService(
        streamLoader: streamLoader,
        downloadService: _FakeDownloadService(),
      );
    });

    test('rejects cleartext LAN and loopback streamUrl (SSRF guard)', () async {
      final lanSong = _song('1', streamUrl: 'http://192.168.1.1/a.mp3');
      final loopbackSong = _song('2', streamUrl: 'http://127.0.0.1:8088/a.mp3');

      final r1 = await resolver.resolveForPlayback(lanSong);
      final r2 = await resolver.resolveForPlayback(loopbackSong);

      expect(r1.uri, streamLoader.nextUrl);
      expect(r2.uri, streamLoader.nextUrl);
      expect(streamLoader.loadCalls, 2);
    });

    test('accepts public HTTPS direct audio stream without calling StreamLoader', () async {
      final publicSong = _song(
        '3',
        streamUrl: 'https://aac.saavncdn.com/123/audio.mp4',
      );

      final res = await resolver.resolveForPlayback(publicSong);
      expect(res.uri, 'https://aac.saavncdn.com/123/audio.mp4');
      expect(streamLoader.loadCalls, 0);
    });

    test('invalidate during in-flight preResolveSong prevents repopulating cache', () async {
      final completer = Completer<StreamInfo>();
      streamLoader.pendingLoad = completer;
      final s = _song('4');

      resolver.preResolveSong(s, preferredQuality: AudioQuality.high);
      resolver.invalidate('4');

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

      expect(
        resolver.takePreResolvedForQuality('4', AudioQuality.high),
        isNull,
      );
    });

    test('quality mismatch discards mismatched pre-resolved entry', () async {
      final s = _song('5');
      resolver.preResolveSong(s, preferredQuality: AudioQuality.high);
      await Future<void>.delayed(Duration.zero);

      expect(
        resolver.takePreResolvedForQuality('5', AudioQuality.low),
        isNull,
      );
      // Already discarded so second lookup at high is also null
      expect(
        resolver.takePreResolvedForQuality('5', AudioQuality.high),
        isNull,
      );
    });

    test('resolveForPlayback coalesces with active preResolveSong for same key', () async {
      final completer = Completer<StreamInfo>();
      streamLoader.pendingLoad = completer;
      final s = _song('6');

      resolver.preResolveSong(s, preferredQuality: AudioQuality.high);
      final playbackFuture = resolver.resolveForPlayback(
        s,
        preferredQuality: AudioQuality.high,
      );

      completer.complete(
        const StreamInfo(
          url: 'https://cdn.example.com/coalesced.m4a',
          codec: 'aac',
          bitrate: 128000,
          container: 'mp4',
          quality: AudioQuality.high,
        ),
      );

      final res = await playbackFuture;
      expect(res.uri, 'https://cdn.example.com/coalesced.m4a');
      expect(streamLoader.loadCalls, 1);
    });
  });
}
