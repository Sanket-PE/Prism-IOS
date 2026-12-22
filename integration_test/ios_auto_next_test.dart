import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:prism_music/core/services/audio_player_service.dart';

/// Silent 16-bit mono PCM at 8 kHz, in a WAV container.
Uint8List _silentWav(int seconds) {
  const sampleRate = 8000;
  final dataLength = sampleRate * 2 * seconds;
  final bytes = ByteData(44 + dataLength);
  void ascii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      bytes.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  bytes.setUint32(4, 36 + dataLength, Endian.little);
  ascii(8, 'WAVEfmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, sampleRate, Endian.little);
  bytes.setUint32(28, sampleRate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  bytes.setUint32(40, dataLength, Endian.little);
  return bytes.buffer.asUint8List();
}

/// Stands in for a YouTube song: served through just_audio's local proxy, and
/// slow or broken in the ways a real stream lookup can be.
class _LazySource extends StreamAudioSource {
  _LazySource(this.bytes, {this.delay = Duration.zero, this.fails = false});

  final Uint8List bytes;
  final Duration delay;
  final bool fails;
  int requests = 0;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    requests++;
    if (requests == 1) await Future<void>.delayed(delay);
    if (fails) throw Exception('stream lookup failed');
    final from = start ?? 0;
    final to = end ?? bytes.length;
    return StreamAudioResponse(
      sourceLength: bytes.length,
      contentLength: to - from,
      offset: from,
      stream: Stream.value(bytes.sublist(from, to)),
      contentType: 'audio/wav',
    );
  }
}

Map<String, dynamic> _entry(String id, String path) => {
      'videoId': id,
      'url': path,
      'title': id,
      'artist': 'Test',
      'durationMs': 3000,
    };

Future<bool> _waitFor(bool Function() done, {int seconds = 20}) async {
  final deadline = DateTime.now().add(Duration(seconds: seconds));
  while (DateTime.now().isBefore(deadline)) {
    if (done()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  return done();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late String first;
  late String second;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('auto_next');
    first = '${dir.path}/first.wav';
    second = '${dir.path}/second.wav';
    await File(first).writeAsBytes(_silentWav(4));
    await File(second).writeAsBytes(_silentWav(4));
  });

  group('app player', () {
    late AudioPlayerService service;
    setUp(() => service = AudioPlayerService());
    tearDown(() => service.dispose());

    testWidgets('plays the next song of a playlist', (tester) async {
      await service.loadQueue([_entry('a', first), _entry('b', second)]);
      unawaited(service.play());
      expect(await _waitFor(() => service.currentIndex == 1), isTrue);
      expect(await _waitFor(() => service.position.inSeconds >= 1), isTrue);
    });

    testWidgets('plays a song added after a single song started',
        (tester) async {
      await service.setUrl(first, title: 'a');
      unawaited(service.play());
      await Future<void>.delayed(const Duration(seconds: 1));
      await service.appendToQueue([_entry('b', second)]);
      expect(await _waitFor(() => service.currentIndex == 1), isTrue);
      expect(await _waitFor(() => service.position.inSeconds >= 1), isTrue);
    });

    testWidgets('plays a song added while the first one is still loading',
        (tester) async {
      final loading = service.setUrl(first, title: 'a');
      final adding = service.appendToQueue([_entry('b', second)]);
      await Future.wait<Object?>([loading, adding]);
      debugPrintSynchronously('PROBE native=${service.queueMediaIds}');
      unawaited(service.play());
      expect(await _waitFor(() => service.currentIndex == 1), isTrue);
      expect(await _waitFor(() => service.position.inSeconds >= 1), isTrue);
    });
  });

  group('streamed songs', () {
    late AudioPlayer player;
    final errors = <Object>[];
    late StreamSubscription<PlaybackEvent> events;
    setUp(() {
      errors.clear();
      player = AudioPlayer(handleInterruptions: false);
      events = player.playbackEventStream
          .listen((_) {}, onError: (Object e) => errors.add(e));
    });
    tearDown(() async {
      await events.cancel();
      await player.dispose();
    });

    void report(String name) => debugPrintSynchronously(
          'PROBE $name index=${player.currentIndex} '
          'state=${player.processingState} playing=${player.playing} '
          'position=${player.position} errors=$errors',
        );

    testWidgets('waits for a slow next song and then plays it', (tester) async {
      final next = _LazySource(_silentWav(4), delay: const Duration(seconds: 9));
      await player.setAudioSources([_LazySource(_silentWav(4))]);
      unawaited(player.play());
      await player.addAudioSources([next]);
      final played = await _waitFor(
        () => player.currentIndex == 1 && player.position.inSeconds >= 1,
        seconds: 30,
      );
      report('slow requests=${next.requests}');
      expect(played, isTrue);
    });

    testWidgets('reports a broken next song instead of stopping silently',
        (tester) async {
      final broken = _LazySource(_silentWav(4), fails: true);
      await player.setAudioSources([_LazySource(_silentWav(4))]);
      unawaited(player.play());
      await player.addAudioSources([broken, _LazySource(_silentWav(4))]);
      await _waitFor(
        () =>
            errors.isNotEmpty ||
            (player.currentIndex == 2 && player.position.inSeconds >= 1),
        seconds: 30,
      );
      report('broken requests=${broken.requests}');
      expect(
        errors.isNotEmpty || player.currentIndex == 2,
        isTrue,
        reason: 'playback stopped with no error to recover from',
      );
    });
  });
}
