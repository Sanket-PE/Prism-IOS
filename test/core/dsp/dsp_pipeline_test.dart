import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/dsp/audio_math.dart';
import 'package:prism_music/core/dsp/biquad_equalizer.dart';
import 'package:prism_music/core/dsp/ebu_r128.dart';
import 'package:prism_music/core/dsp/key_estimator.dart';
import 'package:prism_music/core/dsp/onset_detector.dart';
import 'package:prism_music/core/dsp/silence_detector.dart';
import 'package:prism_music/core/services/audio_normalization_service.dart';
import 'package:prism_music/core/services/song_analysis_cache_service.dart';
import 'package:prism_music/domain/entities/entities.dart';

Float32List _sineWave({
  required int length,
  int sampleRate = 44100,
  double freqHz = 1000.0,
  double amplitude = 0.5,
}) {
  final out = Float32List(length);
  for (int i = 0; i < length; i++) {
    out[i] = amplitude * math.sin(2.0 * math.pi * freqHz * i / sampleRate);
  }
  return out;
}

void main() {
  group('Batch 3D-1 DSP & Normalization', () {
    test('fftInPlace matches fft() output within 1e-9 tolerance', () {
      const n = 256;
      final input = List<Complex>.generate(
        n,
        (i) => Complex(math.sin(2.0 * math.pi * 7 * i / n), 0.0),
      );
      final expected = fft(input);

      final real = Float64List(n);
      final imag = Float64List(n);
      for (int i = 0; i < n; i++) {
        real[i] = input[i].real;
      }
      fftInPlace(real, imag);

      for (int i = 0; i < n; i++) {
        expect((real[i] - expected[i].real).abs(), lessThan(1e-9));
        expect((imag[i] - expected[i].imag).abs(), lessThan(1e-9));
      }

      expect(hannWindow(-5), isEmpty);
    });

    test('BiquadEqualizer recovers from NaN/Infinity samples and rejects invalid sampleRate', () {
      expect(
        () => BiquadEqualizer(sampleRate: 0),
        throwsArgumentError,
      );

      final eq = BiquadEqualizer(sampleRate: 44100)..setBandGain(3, 6.0);
      final input = Float32List.fromList([
        0.2,
        double.nan,
        double.infinity,
        0.5,
        -0.3,
        0.1,
      ]);

      final output = eq.process(input);
      expect(output.length, input.length);
      for (final s in output) {
        expect(s.isFinite, isTrue);
      }
      // Subsequent valid samples must not remain poisoned at 0
      expect(output[3].abs(), greaterThan(0.1));
    });

    test('EbuR128LoudnessMeter measures 1kHz sine accurately and ignores NaN', () {
      final meter = EbuR128LoudnessMeter(sampleRate: 44100);
      // 1 second of 1 kHz sine at 0.5 amplitude (-9.03 dBFS RMS -> -9.1 LUFS with K-weighting)
      final sine = _sineWave(length: 44100, amplitude: 0.5);
      final lufs = meter.calculateIntegratedLufs(sine);
      expect(lufs, closeTo(-9.1, 0.3));

      final withNan = Float32List.fromList([...sine, double.nan, double.infinity]);
      final lufsWithNan = meter.calculateIntegratedLufs(withNan);
      expect(lufsWithNan.isFinite, isTrue);
      expect(lufsWithNan, closeTo(lufs, 0.2));
      expect(meter.calculateTruePeakDbfs(withNan), closeTo(-6.0, 0.2));
    });

    test('SilenceDetector detects active audio in short buffers (< blockSize)', () {
      final detector = SilenceDetector(sampleRate: 44100);
      final shortActive = _sineWave(length: 128, amplitude: 0.5);
      final res = detector.detect(shortActive);
      expect(res.trimStartSample, 0);
      expect(res.trimEndSample, 128);
    });

    test('KeyEstimator handles exact windowSize and returns 0 confidence on silence', () {
      final estimator = KeyEstimator(windowSize: 4096, hopSize: 2048, sampleRate: 44100);
      final exactSine = _sineWave(length: 4096, freqHz: 261.63, amplitude: 0.4);
      final res = estimator.estimate(exactSine);
      expect(res.confidence, greaterThan(0.0));

      final silence = Float32List(8192);
      final silentRes = estimator.estimate(silence);
      expect(silentRes.confidence, 0.0);
    });

    test('OnsetDetector handles short high-framerate buffers and returns 120 BPM on silence', () {
      // Short buffer with hopSize=128 gives ~50-60 frames where minLag can approach novelty.length - 1
      final detector = OnsetDetector(windowSize: 512, hopSize: 128, sampleRate: 44100);
      final silence = Float32List(8000);
      final res = detector.analyze(silence);
      expect(res.bpm, 120.0);
    });

    test('SongAnalysisCacheService.analyzePcmAsync matches sync analyzePcm', () async {
      final service = SongAnalysisCacheService();
      final samples = _sineWave(length: 44100, freqHz: 440.0, amplitude: 0.5);

      final syncRes = service.analyzePcm('s1', samples);
      final asyncRes = await service.analyzePcmAsync(
        's1',
        samples,
        cacheResult: false,
      );

      expect(asyncRes.songId, syncRes.songId);
      expect(asyncRes.integratedLufs, syncRes.integratedLufs);
      expect(asyncRes.truePeakDbfs, syncRes.truePeakDbfs);
      expect(asyncRes.bpm, syncRes.bpm);
      expect(asyncRes.camelotKey, syncRes.camelotKey);
    });

    test('AudioNormalizationService.computeGainFactor never returns NaN and clamps extreme preamp', () {
      const song = Song(
        id: 'norm_1',
        title: 'Norm',
        artist: 'Artist',
        duration: Duration(minutes: 3),
        thumbnails: Thumbnails(),
      );

      final nanPreamp = AudioNormalizationService.instance.computeGainFactor(
        song,
        enabled: true,
        preampDb: double.nan,
        measuredLufs: -14.0,
      );
      expect(nanPreamp.isFinite, isTrue);
      expect(nanPreamp, closeTo(1.0, 0.01));

      final infLufs = AudioNormalizationService.instance.computeGainFactor(
        song,
        enabled: true,
        preampDb: 0.0,
        measuredLufs: double.infinity,
      );
      expect(infLufs.isFinite, isTrue);

      final extremePreamp = AudioNormalizationService.instance.computeGainFactor(
        song,
        enabled: true,
        preampDb: 999.0,
        measuredLufs: -14.0,
      );
      expect(extremePreamp, 1.25);
    });
  });
}
