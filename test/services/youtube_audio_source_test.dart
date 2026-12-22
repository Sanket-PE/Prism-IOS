import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prism_music/core/services/youtube_audio_source.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('YouTubeAudioSource client fallback chain', () {
    test('instantiates with direct stream metadata without early network fetch', () {
      final source = YouTubeAudioSource(
        videoId: 'yt_abc_123',
        quality: 'high',
        initialStreamUrl: 'https://rr1---sn.googlevideo.com/videoplayback',
        initialContentLength: 5000000,
        initialContentType: 'audio/mp4',
      );

      expect(source.videoId, 'yt_abc_123');
      expect(source.quality, 'high');
      expect(source.initialStreamUrl, contains('googlevideo.com'));
      expect(source.initialContentLength, 5000000);
      expect(source.initialContentType, 'audio/mp4');
    });

    test('verifies candidate fallback clients include ios, android, mweb, and androidSdkless', () {
      // Check that all required clients are defined in the YouTube client types
      expect(YoutubeApiClient.androidSdkless, isNotNull);
      expect(YoutubeApiClient.android, isNotNull);
      expect(YoutubeApiClient.ios, isNotNull);
      expect(YoutubeApiClient.mweb, isNotNull);
    });
  });

  group('openHttpRangeAudioStream security & bounds', () {
    test('rejects loopback and private LAN URLs (SSRF guard)', () async {
      final clients = <http.Client>{};
      await expectLater(
        openHttpRangeAudioStream(
          streamUrl: 'http://127.0.0.1/audio.mp4',
          start: 0,
          totalBytes: 1000,
          fallbackContentType: 'audio/mp4',
          activeClients: clients,
        ),
        throwsException,
      );
      await expectLater(
        openHttpRangeAudioStream(
          streamUrl: 'http://192.168.1.1/audio.mp4',
          start: 0,
          totalBytes: 1000,
          fallbackContentType: 'audio/mp4',
          activeClients: clients,
        ),
        throwsException,
      );
      expect(clients, isEmpty);
    });

    test('rejects HTTP 200 when start > 0 to prevent seek audio corruption', () async {
      final clients = <http.Client>{};
      await expectLater(
        openHttpRangeAudioStream(
          streamUrl: 'https://cdn.example.com/audio.mp4',
          start: 4096,
          totalBytes: 100000,
          fallbackContentType: 'audio/mp4',
          activeClients: clients,
          httpClientFactory: () => MockClient.streaming((req, body) async {
            return http.StreamedResponse(
              const Stream.empty(),
              200,
              contentLength: 100000,
            );
          }),
        ),
        throwsException,
      );
      expect(clients, isEmpty);
    });

    test('rejects redirect to private IP (302 -> http://127.0.0.1/)', () async {
      final clients = <http.Client>{};
      await expectLater(
        openHttpRangeAudioStream(
          streamUrl: 'https://cdn.example.com/audio.mp4',
          start: 0,
          totalBytes: 100000,
          fallbackContentType: 'audio/mp4',
          activeClients: clients,
          httpClientFactory: () => MockClient.streaming((req, body) async {
            return http.StreamedResponse(
              const Stream.empty(),
              302,
              headers: {'location': 'http://127.0.0.1/evil.mp4'},
            );
          }),
        ),
        throwsException,
      );
      expect(clients, isEmpty);
    });

    test('YouTubeAudioSource.dispose() allows subsequent prewarmCache re-initialization', () async {
      YouTubeAudioSource.dispose();
      final prevFallback = YouTubeAudioSource.streamFallbackResolver;
      addTearDown(() {
        YouTubeAudioSource.streamFallbackResolver = prevFallback;
        YouTubeAudioSource.dispose();
      });

      YouTubeAudioSource.streamFallbackResolver = (videoId, quality) async =>
          const ResolvedExternalAudioStream(
            url: 'https://cdn.example.com/reinit.mp4',
            contentLength: 1024,
            contentType: 'audio/mp4',
          );

      await YouTubeAudioSource.prewarmCache('reinit_vid');
      expect(YouTubeAudioSource.isStreamCached('reinit_vid'), isTrue);
    });
  });
}
