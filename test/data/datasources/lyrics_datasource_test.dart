import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:prism_music/data/datasources/remote/lyrics/fallback_lyrics_provider.dart';
import 'package:prism_music/data/datasources/remote/lyrics/lyrics_datasource.dart';
import 'package:prism_music/data/datasources/remote/lyrics/lyrics_local_cache.dart';

import '../../helpers/fakes.dart';

class _CountingDioAdapter implements HttpClientAdapter {
  int requestCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestCount++;
    return ResponseBody.fromString('{}', 404);
  }

  @override
  void close({bool force = false}) {}
}

class _MockFallbackProvider extends Mock implements FallbackLyricsProvider {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    initTestHive('lyrics_ds_test');
  });

  group('LyricsDataSourceImpl security & reliability', () {
    test('skips disallowed providers in getSyncedLyrics and getAvailableSources', () async {
      final adapter = _CountingDioAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final ds = LyricsDataSourceImpl(
        dio: dio,
        cache: LyricsLocalCache(),
        isProviderAllowed: (_) => false,
      );

      final direct = await ds.getSyncedLyrics(
        'Test Song',
        'Test Artist',
        preferredProviderId: 'lrclib',
        forceRefresh: true,
      );
      expect(direct, isNull);
      expect(adapter.requestCount, 0);

      final sources = await ds.getAvailableSources('Test Song', 'Test Artist');
      expect(sources, isNotEmpty);
      expect(adapter.requestCount, 0);
      for (final s in sources.where((s) => s.id != 'prism_custom')) {
        expect(s.isAvailable, isFalse);
      }
    });

    test('opens circuit breaker after 3 consecutive provider failures', () async {
      final adapter = _CountingDioAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final fallback = _MockFallbackProvider();
      when(() => fallback.fetchLyrics(any(), any()))
          .thenThrow(Exception('network down'));

      final ds = LyricsDataSourceImpl(
        dio: dio,
        cache: LyricsLocalCache(),
        fallbackProvider: fallback,
        isProviderAllowed: (id) => id == 'lyrics.ovh',
      );

      for (var i = 0; i < 3; i++) {
        await ds.getSyncedLyrics('Song $i', 'Artist', forceRefresh: true);
      }
      verify(() => fallback.fetchLyrics(any(), any())).called(3);

      // 4th call should short-circuit without calling fallbackProvider
      await ds.getSyncedLyrics('Song 3', 'Artist', forceRefresh: true);
      verifyNever(() => fallback.fetchLyrics('Song 3', 'Artist'));
    });

    test('caps oversized lyrics and strips control chars and script tags', () async {
      final adapter = _CountingDioAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final fallback = _MockFallbackProvider();
      final dirty = 'Line1\x00\x07<script>alert(1)</script> ${'A' * (110 * 1024)}';
      when(() => fallback.fetchLyrics('Dirty', 'Artist'))
          .thenAnswer((_) async => dirty);

      final ds = LyricsDataSourceImpl(
        dio: dio,
        cache: LyricsLocalCache(),
        fallbackProvider: fallback,
        isProviderAllowed: (id) => id == 'lyrics.ovh',
      );

      final result = await ds.getSyncedLyrics('Dirty', 'Artist', forceRefresh: true);
      expect(result, isNotNull);
      final plain = result!.plainLyrics!;
      expect(plain.length, 100 * 1024);
      expect(plain.contains('\x00'), isFalse);
      expect(plain.contains('\x07'), isFalse);
      expect(plain.contains('<script>'), isFalse);
      expect(plain.contains('alert(1)'), isFalse);
      expect(plain, startsWith('Line1 '));
    });
  });
}
