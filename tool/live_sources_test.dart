// Looks up real songs with the real sources, using the iPhone format rules.
// Needs internet, so it is not part of `flutter test`. Run it with:
//   flutter test tool/live_sources_test.dart
//
// YouTube sometimes refuses data-centre addresses. A failure on GitHub is
// therefore a warning, not proof that the app is broken on a phone.
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:prism_music/core/providers/audio_stream_resolver.dart';
import 'package:prism_music/core/providers/innertube/innertube_stream_resolver.dart';
import 'package:prism_music/core/providers/stream_resolvers.dart';
import 'package:prism_music/core/services/youtube_manifest_resolver.dart';
import 'package:prism_music/core/utils/ios_support.dart';
import 'package:prism_music/data/datasources/remote/youtube/youtube_music_datasource.dart';
import 'package:prism_music/domain/entities/song.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' show YoutubeExplode;

Song _song(String id, String title, String artist, int seconds) => Song(
      id: id,
      title: title,
      artist: artist,
      duration: Duration(seconds: seconds),
      thumbnails: const Thumbnails(),
      source: MusicSource.youtube,
      youtubeId: id,
    );

/// Fetches the first bytes, as the player does, and returns the status code.
Future<int> _probe(String url, Map<String, String>? headers) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(url));
    headers?.forEach(request.headers.set);
    request.headers.set('range', 'bytes=0-1023');
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  } finally {
    client.close(force: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  IosSupport.debugIsIosOverride = true;
  // The InnerTube lookup remembers which client worked last.
  final storage = Directory.systemTemp.createTempSync('live_sources');
  Hive.init(storage.path);
  tearDownAll(() async {
    await Hive.close();
    storage.deleteSync(recursive: true);
  });

  final songs = [
    _song('BddP6PYo2gs', 'Kesariya', 'Arijit Singh', 172),
    _song('dQw4w9WgXcQ', 'Never Gonna Give You Up', 'Rick Astley', 213),
    _song('JGwWNGJdvx8', 'Shape of You', 'Ed Sheeran', 263),
  ];

  test('each YouTube client', () async {
    final yt = YoutubeExplode();
    for (final song in songs) {
      for (final client in YouTubeManifestResolver.candidateClients) {
        try {
          final manifest = await YouTubeManifestResolver.fetchAudioManifest(
            yt,
            song.playableId,
            clients: [client],
          );
          print('CLIENT ${client.name} "${song.title}": '
              '${manifest.audioOnly.map((s) => '${s.container.name}/${s.bitrate.kiloBitsPerSecond.round()}k').join(' ')}');
        } catch (e) {
          print('CLIENT ${client.name} "${song.title}": FAILED '
              '${e.toString().split('\n').first}');
        }
      }
    }
    yt.close();
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('songs can be found and fetched', () async {
    final sources = <AudioStreamResolver>[
      YouTubeExplodeAudioStreamResolver(dataSource: YouTubeMusicDataSourceImpl()),
      InnerTubeStreamResolver(),
      JioSaavnAudioStreamResolver(),
    ];
    final working = <String>{};
    for (final song in songs) {
      for (final source in sources) {
        final watch = Stopwatch()..start();
        try {
          final stream = await source.resolveStream(song);
          if (stream == null) {
            print('LIVE ${source.resolverName} "${song.title}": nothing found '
                '(${watch.elapsedMilliseconds}ms)');
            continue;
          }
          final ms = watch.elapsedMilliseconds;
          final status = await _probe(stream.url, stream.headers);
          print('LIVE ${source.resolverName} "${song.title}": '
              '${stream.streamProvenance} ${stream.container}/${stream.codec} '
              '${stream.bitrate}k ${ms}ms http=$status');
          if (status == 200 || status == 206) working.add(source.resolverName);
        } catch (e) {
          print('LIVE ${source.resolverName} "${song.title}": FAILED '
              '${e.toString().split('\n').first}');
        }
      }
    }
    print('LIVE working sources: $working');
    expect(
      working.intersection({'youtube_explode', 'innertube_ladder'}),
      isNotEmpty,
      reason: 'YouTube returned nothing an iPhone can play',
    );
  }, timeout: const Timeout(Duration(minutes: 4)));
}
