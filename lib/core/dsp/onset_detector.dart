import 'dart:math' as math;
import 'dart:typed_data';
import 'audio_math.dart';

/// Result of onset, tempo, and climax detection.
class OnsetAnalysisResult {
  final double bpm;
  final List<double> onsetTimestamps; // in seconds
  final double bestPartStartSeconds;
  final double bestPartEndSeconds;

  const OnsetAnalysisResult({
    required this.bpm,
    required this.onsetTimestamps,
    required this.bestPartStartSeconds,
    required this.bestPartEndSeconds,
  });
}

/// Detects musical onsets, estimates BPM, and identifies high-energy song climaxes.
class OnsetDetector {
  final int windowSize;
  final int hopSize;
  final int sampleRate;

  OnsetDetector({
    this.windowSize = 2048,
    this.hopSize = 512,
    this.sampleRate = 44100,
  }) {
    if (windowSize < 64 || (windowSize & (windowSize - 1)) != 0) {
      throw ArgumentError.value(windowSize, 'windowSize', 'must be a power of 2 >= 64');
    }
    if (hopSize < 1) {
      throw ArgumentError.value(hopSize, 'hopSize', 'must be >= 1');
    }
    if (sampleRate < 8000) {
      throw ArgumentError.value(sampleRate, 'sampleRate', 'must be >= 8000');
    }
  }

  /// Analyzes mono PCM audio samples to extract BPM, onset locations, and the climax segment.
  OnsetAnalysisResult analyze(Float32List samples) {
    if (samples.length < windowSize * 2) {
      return const OnsetAnalysisResult(
        bpm: 120.0,
        onsetTimestamps: [],
        bestPartStartSeconds: 0.0,
        bestPartEndSeconds: 0.0,
      );
    }

    final window = hannWindow(windowSize);
    final numFrames = ((samples.length - windowSize) ~/ hopSize) + 1;
    if (numFrames <= 2) {
      return const OnsetAnalysisResult(
        bpm: 120.0,
        onsetTimestamps: [],
        bestPartStartSeconds: 0.0,
        bestPartEndSeconds: 0.0,
      );
    }

    final frameRate = sampleRate / hopSize;
    final halfWindow = windowSize ~/ 2;

    // Track spectral flux and frame energy with zero per-frame allocations
    final flux = Float64List(numFrames);
    final energy = Float64List(numFrames);
    final real = Float64List(windowSize);
    final imag = Float64List(windowSize);
    Float64List prevMag = Float64List(halfWindow);
    Float64List currMag = Float64List(halfWindow);

    for (int f = 0; f < numFrames; f++) {
      final offset = f * hopSize;
      for (int i = 0; i < windowSize; i++) {
        final raw = samples[offset + i];
        real[i] = (raw.isFinite ? raw.toDouble() : 0.0) * window[i];
      }
      imag.fillRange(0, windowSize, 0.0);

      fftInPlace(real, imag);

      double frameEnergy = 0.0;
      double currentFlux = 0.0;

      for (int k = 0; k < halfWindow; k++) {
        final rk = real[k];
        final ik = imag[k];
        final power = rk * rk + ik * ik;
        final mag = math.sqrt(power);
        currMag[k] = mag;
        frameEnergy += power;

        if (f > 0) {
          final diff = mag - prevMag[k];
          if (diff > 0.0) {
            currentFlux += diff;
          }
        }
      }

      flux[f] = f == 0 ? 0.0 : currentFlux;
      energy[f] = frameEnergy;
      final tmp = prevMag;
      prevMag = currMag;
      currMag = tmp;
    }

    // Peak picking with local adaptive thresholding
    final onsets = <double>[];
    final filterRadius = (0.2 * frameRate).round().clamp(2, 10); // ~200ms radius

    for (int i = filterRadius; i < numFrames - filterRadius; i++) {
      double localSum = 0.0;
      for (int j = i - filterRadius; j <= i + filterRadius; j++) {
        localSum += flux[j];
      }
      final localAvg = localSum / (filterRadius * 2 + 1);
      final threshold = localAvg * 1.35; // 35% above local average

      // Local maximum check
      if (flux[i] > threshold &&
          flux[i] > flux[i - 1] &&
          flux[i] >= flux[i + 1]) {
        final timeSec = (i * hopSize) / sampleRate;
        onsets.add(timeSec);
      }
    }

    // Estimate BPM via autocorrelation of spectral flux
    final bpm = _estimateBpm(flux, frameRate);

    // Identify Climax / Best-Part (25-second window with maximum energy + flux)
    final (bestStart, bestEnd) = _findBestPart(
      energy: energy,
      flux: flux,
      numFrames: numFrames,
      frameRate: frameRate,
      totalDurationSec: samples.length / sampleRate,
    );

    return OnsetAnalysisResult(
      bpm: bpm,
      onsetTimestamps: onsets,
      bestPartStartSeconds: bestStart,
      bestPartEndSeconds: bestEnd,
    );
  }

  double _estimateBpm(Float64List novelty, double frameRate) {
    if (novelty.length < 50) return 120.0;

    // Tempo range: 60 to 200 BPM
    final maxValidLag = novelty.length - 1;
    final minLag = (frameRate * 60.0 / 200.0).round().clamp(1, maxValidLag);
    final maxLag = (frameRate * 60.0 / 60.0).round().clamp(minLag, maxValidLag);
    if (maxLag <= minLag) return 120.0;

    double bestCorr = -1.0;
    int bestLag = minLag;

    final n = novelty.length;
    for (int lag = minLag; lag <= maxLag; lag++) {
      double sum = 0.0;
      int count = 0;
      for (int i = 0; i < n - lag; i++) {
        sum += novelty[i] * novelty[i + lag];
        count++;
      }
      final corr = count > 0 ? sum / count : 0.0;
      if (corr > bestCorr) {
        bestCorr = corr;
        bestLag = lag;
      }
    }

    if (bestCorr <= 1e-9 || bestLag <= 0) return 120.0;

    double estimatedBpm = 60.0 * frameRate / bestLag;
    if (!estimatedBpm.isFinite || estimatedBpm <= 0) return 120.0;

    // Normalize octave: keep BPM between 70 and 175 if possible
    while (estimatedBpm < 70.0) {
      estimatedBpm *= 2.0;
    }
    while (estimatedBpm > 175.0) {
      estimatedBpm /= 2.0;
    }

    return (estimatedBpm * 10).roundToDouble() / 10.0;
  }

  (double, double) _findBestPart({
    required Float64List energy,
    required Float64List flux,
    required int numFrames,
    required double frameRate,
    required double totalDurationSec,
  }) {
    if (totalDurationSec <= 30.0) {
      return (0.0, (totalDurationSec * 10).roundToDouble() / 10.0);
    }

    // Default target best-part duration: 25 seconds
    const targetDurationSec = 25.0;
    final windowFrames = (targetDurationSec * frameRate).round().clamp(10, numFrames);
    if (windowFrames >= numFrames) {
      return (0.0, (totalDurationSec * 10).roundToDouble() / 10.0);
    }

    double maxEnergy = 0.0;
    double maxFlux = 0.0;
    for (int i = 0; i < numFrames; i++) {
      if (energy[i] > maxEnergy) maxEnergy = energy[i];
      if (flux[i] > maxFlux) maxFlux = flux[i];
    }

    if (maxEnergy <= 1e-12) {
      return (0.0, math.min(targetDurationSec, totalDurationSec));
    }

    final invMaxEnergy = 1.0 / maxEnergy;
    final invMaxFlux = maxFlux > 1e-12 ? 0.6 / maxFlux : 0.0;
    double frameScore(int i) => energy[i] * invMaxEnergy + flux[i] * invMaxFlux;

    // Calculate moving sum of combined normalized energy and flux
    double currentWindowScore = 0.0;
    for (int i = 0; i < windowFrames; i++) {
      currentWindowScore += frameScore(i);
    }

    // Slide across frames (skip first 10% intro to avoid false climax on quiet intros)
    final maxStart = numFrames > windowFrames ? numFrames - windowFrames : 0;
    final startOffset = (numFrames * 0.10).round().clamp(0, maxStart);
    for (int i = 0; i < startOffset && i + windowFrames < numFrames; i++) {
      currentWindowScore += frameScore(i + windowFrames) - frameScore(i);
    }

    double maxScore = currentWindowScore;
    int bestStartFrame = startOffset;

    for (int i = startOffset; i + windowFrames < numFrames; i++) {
      currentWindowScore += frameScore(i + windowFrames) - frameScore(i);
      if (currentWindowScore > maxScore) {
        maxScore = currentWindowScore;
        bestStartFrame = i + 1;
      }
    }

    final startSec = (bestStartFrame / frameRate).clamp(0.0, totalDurationSec);
    final endSec = (startSec + targetDurationSec).clamp(startSec, totalDurationSec);

    return (
      (startSec * 10).roundToDouble() / 10.0,
      (endSec * 10).roundToDouble() / 10.0,
    );
  }
}
