import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/providers/audio_stream_resolver.dart';
import 'package:prism_music/core/providers/resolver_order.dart';
import 'package:prism_music/core/services/stream_cache_service.dart';
import 'package:prism_music/core/services/stream_loader_service.dart';
import 'package:prism_music/data/datasources/remote/youtube/youtube_music_datasource.dart';
import 'package:prism_music/domain/entities/song.dart';
import 'package:prism_music/domain/entities/stream_info.dart';

class _FakeResolver implements AudioStreamResolver {
  _FakeResolver(this.resolverName, {this.works = true});

  @override
  final String resolverName;
  final bool works;
  int calls = 0;

  @override
  bool get isAvailable => true;

  @override
  Future<StreamInfo?> resolveStream(
    Song song, {
    AudioQuality preferredQuality = AudioQuality.high,
  }) async {
    calls++;
    if (!works) return null;
    return StreamInfo(
      url: 'https://cdn.example.com/$resolverName.m4a',
      codec: 'aac',
      bitrate: 128,
      container: 'm4a',
      quality: preferredQuality,
      streamProvenance: resolverName,
    );
  }
}

class _UnusedYouTube implements YouTubeMusicDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const song = Song(
    id: 'BddP6PYo2gs',
    title: 'Kesariya',
    artist: 'Arijit Singh',
    duration: Duration(seconds: 268),
    thumbnails: Thumbnails(),
    source: MusicSource.youtube,
    youtubeId: 'BddP6PYo2gs',
  );

  Future<StreamInfo> load(List<AudioStreamResolver> resolvers) =>
      StreamLoaderService(
        _UnusedYouTube(),
        StreamCacheService(),
        resolvers: youtubeFirst(resolvers),
      ).loadStream(song);

  test('puts JioSaavn after direct YouTube and before the relays', () {
    final names = youtubeFirst([
      _FakeResolver('custom'),
      _FakeResolver('jiosaavn'),
      _FakeResolver('youtube_explode'),
      _FakeResolver('innertube_ladder'),
      _FakeResolver('piped'),
      _FakeResolver('invidious'),
    ]).map((r) => r.resolverName);

    expect(names, [
      'youtube_explode',
      'innertube_ladder',
      'jiosaavn',
      'piped',
      'invidious',
      'custom',
    ]);
  });

  test('plays from YouTube without asking JioSaavn when YouTube works',
      () async {
    final saavn = _FakeResolver('jiosaavn');
    final stream = await load([saavn, _FakeResolver('youtube_explode')]);
    expect(stream.streamProvenance, 'youtube_explode');
    expect(saavn.calls, 0);
  });

  test('falls back to JioSaavn when YouTube fails', () async {
    final stream = await load([
      _FakeResolver('jiosaavn'),
      _FakeResolver('youtube_explode', works: false),
      _FakeResolver('innertube_ladder', works: false),
    ]);
    expect(stream.streamProvenance, 'jiosaavn');
  });
}
