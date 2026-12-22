import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_audio/just_audio.dart';

/// Two seconds of silent 16-bit mono PCM at 8 kHz, in a WAV container.
Uint8List _silentWav() {
  const sampleRate = 8000;
  const dataLength = sampleRate * 2 * 2;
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

class _MemorySource extends StreamAudioSource {
  _MemorySource(this.bytes);

  final Uint8List bytes;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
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

/// YouTube playback uses a StreamAudioSource, which just_audio serves from
/// http://127.0.0.1. This fails if Info.plist blocks that address.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('plays audio served by the local HTTP proxy', (tester) async {
    final player = AudioPlayer();
    addTearDown(player.dispose);

    final duration = await player
        .setAudioSource(_MemorySource(_silentWav()))
        .timeout(const Duration(seconds: 30));
    expect(duration?.inMilliseconds, closeTo(2000, 100));

    await player.play().timeout(const Duration(seconds: 30));
    expect(player.processingState, ProcessingState.completed);
  });
}
