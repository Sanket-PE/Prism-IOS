import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:http_parser/http_parser.dart';
import 'package:prism_music/core/services/stream_cache_service.dart';
import 'package:prism_music/data/datasources/remote/youtube/piped_datasource.dart';
import 'package:prism_music/data/datasources/remote/youtube/youtube_music_datasource.dart';
import 'package:prism_music/domain/entities/song.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;

class _FakeAudioOnlyStreamInfo implements yt.AudioOnlyStreamInfo {
  @override
  final Uri url;
  @override
  final yt.Bitrate bitrate;
  @override
  final yt.StreamContainer container;
  @override
  final yt.FileSize size;

  _FakeAudioOnlyStreamInfo({
    required String url,
    required int kbps,
  }) : url = Uri.parse(url),
       bitrate = yt.Bitrate(kbps * 1000),
       container = yt.StreamContainer.webM,
       size = const yt.FileSize(1024 * 1024);

  @override
  MediaType get codec => MediaType('audio', 'opus');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeYoutubeExplode implements yt.YoutubeExplode {
  int closeCalls = 0;
  final _FakeVideosClient _videos = _FakeVideosClient();
  final _FakeSearchClient _search = _FakeSearchClient();

  @override
  yt.VideoClient get videos => _videos;
  @override
  yt.SearchClient get search => _search;

  @override
  void close() {
    closeCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeVideosClient implements yt.VideoClient {
  final _FakeStreamsClient _streams = _FakeStreamsClient();
  @override
  yt.StreamClient get streamsClient => _streams;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStreamsClient implements yt.StreamClient {
  int calls = 0;
  bool failFirstWith429 = false;
  List<yt.AudioOnlyStreamInfo> streams = const [];

  @override
  Future<yt.StreamManifest> getManifest(
    dynamic videoId, {
    List<yt.YoutubeApiClient>? ytClients,
    bool requireWatchPage = true,
    bool fullManifest = false,
  }) async {
    calls++;
    if (failFirstWith429 && calls == 1) {
      throw Exception('HTTP 429 rate limit exceeded');
    }
    return _FakeStreamManifest(streams);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStreamManifest implements yt.StreamManifest {
  final List<yt.AudioOnlyStreamInfo> _audio;
  _FakeStreamManifest(this._audio);

  @override
  UnmodifiableListView<yt.AudioOnlyStreamInfo> get audioOnly =>
      UnmodifiableListView(_audio);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSearchClient implements yt.SearchClient {
  final List<DateTime> callTimes = [];

  @override
  Future<yt.VideoSearchList> search(
    String searchQuery, {
    dynamic filter,
  }) async {
    callTimes.add(DateTime.now());
    throw Exception('search stub');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePipedDataSource extends PipedDataSource {
  @override
  Future<List<Map<String, dynamic>>> search(
    String query, {
    String filter = 'all',
  }) async => const [];
}

void main() {
  group('YouTubeMusicDataSourceImpl', () {
    test('bitrateToQuality distinguishes lossy 320kbps from lossless codecs', () {
      final fakeYt = _FakeYoutubeExplode();
      final ds = YouTubeMusicDataSourceImpl(
        youtube: fakeYt,
        piped: _FakePipedDataSource(),
        cache: StreamCacheService(),
      );

      expect(ds.bitrateToQuality(320, 'mp4a'), AudioQuality.high);
      expect(ds.bitrateToQuality(320, 'opus'), AudioQuality.high);
      expect(ds.bitrateToQuality(320, 'flac'), AudioQuality.lossless);
      expect(ds.bitrateToQuality(128, 'mp4a'), AudioQuality.medium);
      expect(ds.bitrateToQuality(64, 'opus'), AudioQuality.low);

      ds.dispose();
      // Injected YoutubeExplode must not be closed by dispose()
      expect(fakeYt.closeCalls, 0);
    });

    test('rate-limit retry in getStreamUrl preserves preferredQuality (low/medium)', () async {
      final fakeYt = _FakeYoutubeExplode();
      final streamsClient = fakeYt.videos.streamsClient as _FakeStreamsClient;
      streamsClient.failFirstWith429 = true;
      streamsClient.streams = [
        _FakeAudioOnlyStreamInfo(
          url: 'https://cdn.example.com/high.webm',
          kbps: 256,
        ),
        _FakeAudioOnlyStreamInfo(
          url: 'https://cdn.example.com/med.webm',
          kbps: 130,
        ),
        _FakeAudioOnlyStreamInfo(
          url: 'https://cdn.example.com/low.webm',
          kbps: 50,
        ),
      ];

      final ds = YouTubeMusicDataSourceImpl(
        youtube: fakeYt,
        piped: _FakePipedDataSource(),
        cache: StreamCacheService(),
      );

      final lowRes = await ds.getStreamUrl(
        'vid_low',
        preferredQuality: AudioQuality.low,
      );
      expect(lowRes.url, 'https://cdn.example.com/low.webm');

      streamsClient.calls = 0;
      streamsClient.failFirstWith429 = true;
      final medRes = await ds.getStreamUrl(
        'vid_med',
        preferredQuality: AudioQuality.medium,
      );
      expect(medRes.url, 'https://cdn.example.com/med.webm');
    });

    test('concurrent searchSongs calls serialize rate-limit spacing cleanly', () async {
      final fakeYt = _FakeYoutubeExplode();
      final searchClient = fakeYt.search as _FakeSearchClient;
      final ds = YouTubeMusicDataSourceImpl(
        youtube: fakeYt,
        piped: _FakePipedDataSource(),
        cache: StreamCacheService(),
      );

      await Future.wait([
        ds.searchSongs('query 1'),
        ds.searchSongs('query 2'),
        ds.searchSongs('query 3'),
      ]);

      expect(searchClient.callTimes.length, 3);
      final gap1 = searchClient.callTimes[1].difference(searchClient.callTimes[0]);
      final gap2 = searchClient.callTimes[2].difference(searchClient.callTimes[1]);
      expect(gap1.inMilliseconds, greaterThanOrEqualTo(250));
      expect(gap2.inMilliseconds, greaterThanOrEqualTo(250));
    });
  });
}
