import 'dart:math' as math;
import 'dart:typed_data';

/// A single second-order IIR peaking filter band.
class BiquadBand {
  final double centerFrequency;
  final double sampleRate;
  final double q;

  double _gainDb = 0.0;
  bool _isBypassed = true;
  double _b0 = 1.0;
  double _b1 = 0.0;
  double _b2 = 0.0;
  double _a1 = 0.0;
  double _a2 = 0.0;

  // Filter state per channel (Direct Form II Transposed)
  double _s1 = 0.0;
  double _s2 = 0.0;
  double _s1R = 0.0;
  double _s2R = 0.0;

  BiquadBand({
    required this.centerFrequency,
    this.sampleRate = 44100,
    this.q = 1.414,
  }) {
    if (!sampleRate.isFinite || sampleRate < 8000) {
      throw ArgumentError.value(sampleRate, 'sampleRate', 'must be >= 8000');
    }
    if (!q.isFinite || q <= 0) {
      throw ArgumentError.value(q, 'q', 'must be finite and > 0');
    }
    _updateCoefficients();
  }

  double get gainDb => _gainDb;
  bool get isBypassed => _isBypassed;

  set gainDb(double value) {
    if (!value.isFinite) return;
    final clamped = value.clamp(-12.0, 12.0);
    if ((clamped - _gainDb).abs() > 0.01) {
      _gainDb = clamped;
      _updateCoefficients();
    }
  }

  void _updateCoefficients() {
    final wasBypassed = _isBypassed;
    if ((_gainDb).abs() < 0.05) {
      // Flat bypass
      _isBypassed = true;
      _b0 = 1.0;
      _b1 = 0.0;
      _b2 = 0.0;
      _a1 = 0.0;
      _a2 = 0.0;
      if (!wasBypassed) reset();
      return;
    }

    _isBypassed = false;
    if (wasBypassed) reset();
    final nyquist = sampleRate / 2.0;
    final maxFreq = math.max(10.0, nyquist - 100.0);
    final f0 = centerFrequency.clamp(10.0, maxFreq);
    final w0 = 2.0 * math.pi * f0 / sampleRate;
    final alpha = math.sin(w0) / (2.0 * q);
    final a = math.pow(10.0, _gainDb / 40.0).toDouble();

    final b0 = 1.0 + alpha * a;
    final b1 = -2.0 * math.cos(w0);
    final b2 = 1.0 - alpha * a;
    final a0 = 1.0 + alpha / a;
    final a1 = -2.0 * math.cos(w0);
    final a2 = 1.0 - alpha / a;

    _b0 = b0 / a0;
    _b1 = b1 / a0;
    _b2 = b2 / a0;
    _a1 = a1 / a0;
    _a2 = a2 / a0;
  }

  /// Processes a single left/mono audio sample through the filter.
  @pragma('vm:prefer-inline')
  double processSample(double x) {
    final safeX = x.isFinite ? x : 0.0;
    if (_isBypassed) return safeX;
    final y = _b0 * safeX + _s1;
    _s1 = _b1 * safeX - _a1 * y + _s2;
    _s2 = _b2 * safeX - _a2 * y;
    if (!_s1.isFinite || !_s2.isFinite || !y.isFinite) {
      _s1 = 0.0;
      _s2 = 0.0;
      return 0.0;
    }
    return y;
  }

  /// Processes a single right-channel audio sample with isolated stereo state.
  @pragma('vm:prefer-inline')
  double processSampleRight(double x) {
    final safeX = x.isFinite ? x : 0.0;
    if (_isBypassed) return safeX;
    final y = _b0 * safeX + _s1R;
    _s1R = _b1 * safeX - _a1 * y + _s2R;
    _s2R = _b2 * safeX - _a2 * y;
    if (!_s1R.isFinite || !_s2R.isFinite || !y.isFinite) {
      _s1R = 0.0;
      _s2R = 0.0;
      return 0.0;
    }
    return y;
  }

  /// Resets filter history/state.
  void reset() {
    _s1 = 0.0;
    _s2 = 0.0;
    _s1R = 0.0;
    _s2R = 0.0;
  }
}

/// Pure-Dart 10-band second-order IIR peaking filter cascade.
/// Center frequencies: 31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000 Hz.
class BiquadEqualizer {
  static const List<double> standardCenterFrequencies = [
    31.25,
    62.5,
    125.0,
    250.0,
    500.0,
    1000.0,
    2000.0,
    4000.0,
    8000.0,
    16000.0,
  ];

  final int sampleRate;
  late final List<BiquadBand> bands;

  BiquadEqualizer({
    this.sampleRate = 44100,
    List<double>? frequencies,
  }) {
    if (sampleRate < 8000) {
      throw ArgumentError.value(sampleRate, 'sampleRate', 'must be >= 8000');
    }
    final freqs = frequencies ?? standardCenterFrequencies;
    bands = freqs
        .map((f) => BiquadBand(centerFrequency: f, sampleRate: sampleRate.toDouble()))
        .toList();
  }

  int get bandCount => bands.length;

  /// Sets the gain in dB for a specific band index.
  void setBandGain(int bandIndex, double gainDb) {
    if (bandIndex >= 0 && bandIndex < bands.length) {
      bands[bandIndex].gainDb = gainDb;
    }
  }

  /// Sets gains for all bands simultaneously.
  void setGains(List<double> gainsDb) {
    for (int i = 0; i < bands.length && i < gainsDb.length; i++) {
      bands[i].gainDb = gainsDb[i];
    }
  }

  /// Retrieves current band gains.
  List<double> getGains() => bands.map((b) => b.gainDb).toList();

  /// Processes mono audio samples through the 10-band cascade.
  Float32List process(Float32List samples) {
    final activeBands = bands.where((b) => !b.isBypassed).toList(growable: false);
    final output = Float32List(samples.length);
    for (int i = 0; i < samples.length; i++) {
      final raw = samples[i];
      double s = raw.isFinite ? raw : 0.0;
      for (int b = 0; b < activeBands.length; b++) {
        s = activeBands[b].processSample(s);
      }
      // Soft saturation clamp to prevent harsh digital distortion
      output[i] = s.isFinite ? s.clamp(-1.0, 1.0) : 0.0;
    }
    return output;
  }

  /// Processes interleaved stereo `[L, R, L, R, ...]` samples with isolated channel states.
  Float32List processStereo(Float32List interleaved) {
    final activeBands = bands.where((b) => !b.isBypassed).toList(growable: false);
    final output = Float32List(interleaved.length);
    for (int i = 0; i + 1 < interleaved.length; i += 2) {
      final rawL = interleaved[i];
      final rawR = interleaved[i + 1];
      double l = rawL.isFinite ? rawL : 0.0;
      double r = rawR.isFinite ? rawR : 0.0;
      for (int b = 0; b < activeBands.length; b++) {
        l = activeBands[b].processSample(l);
        r = activeBands[b].processSampleRight(r);
      }
      output[i] = l.isFinite ? l.clamp(-1.0, 1.0) : 0.0;
      output[i + 1] = r.isFinite ? r.clamp(-1.0, 1.0) : 0.0;
    }
    if (interleaved.length.isOdd) {
      final last = interleaved.last;
      output[interleaved.length - 1] = last.isFinite ? last.clamp(-1.0, 1.0) : 0.0;
    }
    return output;
  }

  /// Resets all filter delay states.
  void reset() {
    for (final band in bands) {
      band.reset();
    }
  }
}
