import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prism_music/core/providers/audio_stream_resolver.dart';
import 'package:prism_music/core/providers/innertube/innertube_client.dart';
import 'package:prism_music/core/providers/innertube/innertube_stream_resolver.dart';
import 'package:prism_music/domain/entities/song.dart';
import 'package:prism_music/domain/entities/stream_info.dart';

class _FakeInnerTubeClient extends InnerTubeClient {
  final bool shouldFail;
  final List<InnerTubeAudioFormat> formats;

  _FakeInnerTubeClient({
    this.shouldFail = false,
    this.formats = const [],
  });

  @override
  Future<List<InnerTubeAudioFormat>> fetchAudioFormats(
    String videoId, {
    InnerTubeClientContext context = InnerTubeClientContext.tvSamsung,
    Duration timeout = const Duration(milliseconds: 3500),
  }) async {
    if (shouldFail) throw Exception('Simulated InnerTube failure');
    return formats;
  }
}

class _FakeFallbackResolver implements AudioStreamResolver {
  final StreamInfo? streamInfo;

  _FakeFallbackResolver({this.streamInfo});

  @override
  String get resolverName => 'fake_fallback';

  @override
  bool get isAvailable => true;

  @override
  Future<StreamInfo?> resolveStream(
    Song song, {
    AudioQuality preferredQuality = AudioQuality.high,
  }) async {
    return streamInfo;
  }
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tempDir = await Directory.systemTemp.createTemp('innertube_test_hive_');
    Hive.init(tempDir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  const testSong = Song(
    id: 'test_song_1',
    title: 'Test Song',
    artist: 'Test Artist',
    duration: Duration(minutes: 3),
    thumbnails: Thumbnails(),
  );

  group('InnerTubeStreamResolver', () {
    test('resolves stream successfully when InnerTube returns formats', () async {
      final fakeFormats = [
        const InnerTubeAudioFormat(
          itag: 140,
          url: 'https://googlevideo.com/videoplayback?id=123',
          mimeType: 'audio/mp4; codecs="mp4a.40.2"',
          bitrate: 320000,
          contentLength: 4500000,
          clientContextName: 'TV_SAMSUNG',
        ),
      ];

      final resolver = InnerTubeStreamResolver(
        client: _FakeInnerTubeClient(formats: fakeFormats),
      );

      final result = await resolver.resolveStream(testSong);

      expect(result, isNotNull);
      expect(result!.url, equals('https://googlevideo.com/videoplayback?id=123'));
      expect(result.bitrate, equals(320));
      expect(result.quality, equals(AudioQuality.ultra));
      expect(result.streamProvenance, contains('androidVr'));
      expect(result.headers?['User-Agent'], isNotEmpty);
    });

    test('uses mobile contexts before web and parses stream expiry', () async {
      final expiryEpoch =
          DateTime.now().add(const Duration(hours: 4)).millisecondsSinceEpoch ~/
              1000;
      final fakeFormats = [
        InnerTubeAudioFormat(
          itag: 140,
          url: 'https://googlevideo.com/videoplayback?id=123&expire=$expiryEpoch',
          mimeType: 'audio/mp4; codecs="mp4a.40.2"',
          bitrate: 192000,
          contentLength: 3200000,
          clientContextName: 'ANDROID_VR',
        ),
      ];

      expect(
        InnerTubeStreamResolver.defaultContexts,
        equals([
          InnerTubeClientContext.androidVr,
          InnerTubeClientContext.android,
          InnerTubeClientContext.ios,
          InnerTubeClientContext.webRemix,
        ]),
      );

      final resolver = InnerTubeStreamResolver(
        client: _FakeInnerTubeClient(formats: fakeFormats),
      );
      final result = await resolver.resolveStream(testSong);

      expect(result, isNotNull);
      expect(result!.expiresAt, isNotNull);
      expect(result.headers?['User-Agent'], InnerTubeClientContext.androidVr.userAgent);
    });

    test('falls back to secondary resolver when InnerTube fails', () async {
      const fallbackStream = StreamInfo(
        url: 'https://fallback.example.com/audio.mp4',
        codec: 'mp4a',
        bitrate: 160,
        container: 'mp4',
        quality: AudioQuality.high,
        streamProvenance: 'fake_fallback',
      );

      final resolver = InnerTubeStreamResolver(
        client: _FakeInnerTubeClient(shouldFail: true),
        fallbackResolver: _FakeFallbackResolver(streamInfo: fallbackStream),
      );

      final result = await resolver.resolveStream(testSong);

      expect(result, isNotNull);
      expect(result!.url, equals('https://fallback.example.com/audio.mp4'));
      expect(result.streamProvenance, equals('fake_fallback'));
    });

    test('returns null when all resolvers fail', () async {
      final resolver = InnerTubeStreamResolver(
        client: _FakeInnerTubeClient(shouldFail: true),
        fallbackResolver: _FakeFallbackResolver(streamInfo: null),
      );

      final result = await resolver.resolveStream(testSong);
      expect(result, isNull);
    });

    test('selects ~128 kbps for AudioQuality.medium and lowest for AudioQuality.low', () async {
      const formats = [
        InnerTubeAudioFormat(
          itag: 251,
          url: 'https://googlevideo.com/videoplayback?id=high',
          mimeType: 'audio/webm; codecs="opus"',
          bitrate: 256000,
          clientContextName: 'ANDROID_VR',
        ),
        InnerTubeAudioFormat(
          itag: 140,
          url: 'https://googlevideo.com/videoplayback?id=med',
          mimeType: 'audio/mp4; codecs="mp4a.40.2"',
          bitrate: 129000,
          clientContextName: 'ANDROID_VR',
        ),
        InnerTubeAudioFormat(
          itag: 249,
          url: 'https://googlevideo.com/videoplayback?id=low',
          mimeType: 'audio/webm; codecs="opus"',
          bitrate: 48000,
          clientContextName: 'ANDROID_VR',
        ),
      ];

      final resolver = InnerTubeStreamResolver(
        client: _FakeInnerTubeClient(formats: formats),
      );

      final med = await resolver.resolveStream(
        testSong,
        preferredQuality: AudioQuality.medium,
      );
      final low = await resolver.resolveStream(
        testSong,
        preferredQuality: AudioQuality.low,
      );

      expect(med?.url, 'https://googlevideo.com/videoplayback?id=med');
      expect(low?.url, 'https://googlevideo.com/videoplayback?id=low');
    });

    test('pure JioSaavn track without youtubeId returns null immediately', () async {
      const saavnSong = Song(
        id: 'saavn_123',
        title: 'Saavn Song',
        artist: 'Artist',
        duration: Duration(minutes: 3),
        thumbnails: Thumbnails(),
        source: MusicSource.jiosaavn,
      );

      final resolver = InnerTubeStreamResolver(
        client: _FakeInnerTubeClient(
          formats: [
            const InnerTubeAudioFormat(
              itag: 140,
              url: 'https://googlevideo.com/videoplayback?id=123',
              mimeType: 'audio/mp4',
              bitrate: 128000,
              clientContextName: 'ANDROID_VR',
            ),
          ],
        ),
      );

      final res = await resolver.resolveStream(saavnSong);
      expect(res, isNull);
    });

    test('InnerTubeClient skips malformed non-map entries in adaptiveFormats', () async {
      final mockClient = MockClient((request) async {
        expect(request.headers['X-YouTube-Client-Name'], '28');
        return http.Response(
          jsonEncode({
            'streamingData': {
              'adaptiveFormats': [
                'malformed_string_entry',
                42,
                {
                  'itag': 140,
                  'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                  'url': 'https://googlevideo.com/videoplayback?id=ok',
                  'bitrate': 128000,
                },
              ],
            },
          }),
          200,
        );
      });

      final client = InnerTubeClient(httpClient: mockClient);
      final formats = await client.fetchAudioFormats(
        'dQw4w9WgXcQ',
        context: InnerTubeClientContext.androidVr,
      );

      expect(formats.length, 1);
      expect(formats.first.url, 'https://googlevideo.com/videoplayback?id=ok');
      client.dispose();
    });
  });
}
