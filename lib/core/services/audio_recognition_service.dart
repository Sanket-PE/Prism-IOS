import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../domain/entities/song.dart';
import '../../domain/repositories/music_repository.dart';
import '../di/injection.dart';
import '../dsp/audio_math.dart';
import '../utils/link_validation.dart';

/// Audio recognition result.
class RecognitionResult {
  final Song song;
  final double confidence;
  final String provider;
  final bool isTextFallback;

  const RecognitionResult({
    required this.song,
    required this.confidence,
    required this.provider,
    this.isTextFallback = false,
  });
}

/// Audio Recognition Service.
///
/// Generates real Hann-windowed FFT spectral peak signatures from 16-bit mono
/// PCM audio using [fftInPlace]. When no microphone capture plugin or remote
/// endpoint is configured, callers can use [recognizeFromQuery] for honest
/// text/lyrics search without fabricated confidence scores.
class AudioRecognitionService {
  static final AudioRecognitionService _instance =
      AudioRecognitionService._internal();
  static AudioRecognitionService get instance => _instance;

  AudioRecognitionService._internal();

  /// Identifies audio from 16-bit signed little-endian mono PCM bytes.
  ///
  /// When [endpointUrl] is supplied (must pass [isSafePublicHttpsUrl]), posts
  /// the generated spectral signature to that endpoint. Returns `null` when
  /// samples are too short, silent, or no endpoint matches.
  Future<RecognitionResult?> recognizeFromPcm(
    Uint8List pcmBytes, {
    int sampleRate = 16000,
    String? endpointUrl,
  }) async {
    try {
      final sigBase64 = generateSignatureBlob(pcmBytes, sampleRate: sampleRate);
      if (sigBase64 == null) return null;

      if (endpointUrl == null || endpointUrl.trim().isEmpty) {
        return null;
      }

      return await _queryEndpoint(sigBase64, endpointUrl.trim());
    } catch (e) {
      debugPrint('AudioRecognitionService: PCM recognition failed: $e');
      return null;
    }
  }

  /// Identifies candidate songs from a text or lyrics query.
  ///
  /// Always marks the result with `isTextFallback: true` and `confidence: 0.0`
  /// because a catalog search cannot verify an acoustic match.
  Future<RecognitionResult?> recognizeFromQuery(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return null;
    try {
      final repo = getIt<MusicRepository>();
      final searchResult = await repo.searchSongs(trimmed, limit: 5);
      return searchResult.fold(
        (_) => null,
        (songs) {
          if (songs.isNotEmpty) {
            return RecognitionResult(
              song: songs.first,
              confidence: 0.0,
              provider: 'Text Search',
              isTextFallback: true,
            );
          }
          return null;
        },
      );
    } catch (e) {
      debugPrint('AudioRecognitionService: Query search error: $e');
      return null;
    }
  }

  /// Generates a spectral peak landmark signature blob encoded as base64.
  ///
  /// Computes a real Hann-windowed radix-2 FFT across overlapping frames and
  /// emits peak frequency bin + magnitude landmarks across 4 perceptual bands:
  /// - Band 0: 250–520 Hz
  /// - Band 1: 520–1450 Hz
  /// - Band 2: 1450–3500 Hz
  /// - Band 3: 3500–5500 Hz
  static String? generateSignatureBlob(
    Uint8List pcmBytes, {
    int sampleRate = 16000,
    int windowSize = 1024,
  }) {
    if (sampleRate < 8000 || windowSize < 64 || (windowSize & (windowSize - 1)) != 0) {
      return null;
    }
    final sampleCount = pcmBytes.length ~/ 2;
    if (sampleCount < windowSize) return null;

    // Decode 16-bit signed little-endian PCM to normalized float samples.
    final byteData = ByteData.sublistView(pcmBytes);
    final samples = Float64List(sampleCount);
    double maxAbs = 0.0;
    for (int i = 0; i < sampleCount; i++) {
      final s = byteData.getInt16(i * 2, Endian.little) / 32768.0;
      samples[i] = s;
      final a = s.abs();
      if (a > maxAbs) maxAbs = a;
    }
    // Reject digital silence so we never emit meaningless landmarks.
    if (maxAbs < 1e-4) return null;

    final window = hannWindow(windowSize);
    final hopSize = windowSize ~/ 2;
    final freqRes = sampleRate / windowSize;
    final maxBin = windowSize ~/ 2;

    const bandEdges = <(double, double)>[
      (250.0, 520.0),
      (520.0, 1450.0),
      (1450.0, 3500.0),
      (3500.0, 5500.0),
    ];

    final buffer = BytesBuilder();
    // Magic header: 0xCAFE2580 (little-endian)
    buffer.add([0x80, 0x25, 0xFE, 0xCA]);
    // Actual sample rate (little-endian uint32)
    final header = ByteData(8)
      ..setUint32(0, sampleRate, Endian.little)
      ..setUint32(4, sampleCount, Endian.little);
    buffer.add(header.buffer.asUint8List());

    final real = Float64List(windowSize);
    final imag = Float64List(windowSize);
    int landmarksWritten = 0;
    const maxLandmarks = 256;

    for (int offset = 0, frameIdx = 0;
        offset + windowSize <= sampleCount && landmarksWritten < maxLandmarks;
        offset += hopSize, frameIdx++) {
      for (int i = 0; i < windowSize; i++) {
        real[i] = samples[offset + i] * window[i];
        imag[i] = 0.0;
      }
      fftInPlace(real, imag);

      for (int bandId = 0;
          bandId < bandEdges.length && landmarksWritten < maxLandmarks;
          bandId++) {
        final (lowHz, highHz) = bandEdges[bandId];
        final startBin = (lowHz / freqRes).floor().clamp(1, maxBin);
        final endBin = (highHz / freqRes).ceil().clamp(startBin, maxBin);
        if (startBin >= maxBin) continue;

        int peakBin = startBin;
        double peakMag = 0.0;
        for (int k = startBin; k <= endBin; k++) {
          final mag = math.sqrt(real[k] * real[k] + imag[k] * imag[k]);
          if (mag > peakMag) {
            peakMag = mag;
            peakBin = k;
          }
        }

        if (peakMag < 0.05) continue;
        final quantMag = (peakMag / (windowSize * 0.25) * 255.0).round().clamp(1, 255);
        buffer.add([
          peakBin & 0xFF,
          (frameIdx >> 8) & 0xFF,
          frameIdx & 0xFF,
          bandId & 0xFF,
          quantMag,
        ]);
        landmarksWritten++;
      }
    }

    if (landmarksWritten == 0) return null;
    return base64.encode(buffer.toBytes());
  }

  /// Queries an explicitly configured HTTPS recognition endpoint.
  Future<RecognitionResult?> _queryEndpoint(
    String sigBase64,
    String endpointUrl,
  ) async {
    final uri = Uri.tryParse(endpointUrl);
    if (uri == null || !isSafePublicHttpsUrl(endpointUrl)) {
      return null;
    }

    try {
      final dio = getIt.isRegistered<Dio>() ? getIt<Dio>() : Dio();
      final response = await dio.post(
        uri.toString(),
        data: jsonEncode({
          'signature': sigBase64,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        }),
        options: Options(
          followRedirects: false,
          headers: const {
            'User-Agent': 'PrismMusic/1.1 (audio-recognition)',
            'Content-Type': 'application/json',
          },
          receiveTimeout: const Duration(seconds: 8),
          sendTimeout: const Duration(seconds: 8),
        ),
      );

      if (response.statusCode == 200 && response.data is Map) {
        final track = response.data['track'] as Map?;
        if (track != null) {
          final title = track['title'] as String? ?? '';
          final artist = track['subtitle'] as String? ?? '';
          final images = track['images'] as Map?;
          final coverUrl = images?['coverart'] as String?;

          if (title.isNotEmpty && artist.isNotEmpty) {
            final song = Song(
              id: 'rec_${track['key'] ?? DateTime.now().millisecondsSinceEpoch}',
              title: title,
              artist: artist,
              duration: Duration.zero,
              thumbnails: coverUrl != null
                  ? Thumbnails.fromUrl(coverUrl)
                  : Thumbnails.empty(),
            );
            return RecognitionResult(
              song: song,
              confidence: (track['confidence'] as num?)?.toDouble().clamp(0.0, 1.0) ?? 0.0,
              provider: uri.host,
            );
          }
        }
      }
    } catch (e) {
      debugPrint('AudioRecognitionService: Endpoint request error: $e');
    }
    return null;
  }
}
