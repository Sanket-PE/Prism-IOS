import 'dart:isolate';
import 'dart:typed_data';

import 'package:hive/hive.dart';
import '../dsp/ebu_r128.dart';
import '../dsp/key_estimator.dart';
import '../dsp/onset_detector.dart';
import '../dsp/silence_detector.dart';
import '../models/song_scan_data.dart';
import '../utils/logger.dart';

List<double> _computeWaveformEnvelope(Float32List samples, {int buckets = 48}) {
  if (samples.isEmpty || buckets <= 0) return const [];
  final raw = List<double>.filled(buckets, 0.0);
  double maxPeak = 0.0;
  for (int b = 0; b < buckets; b++) {
    final start = (b * samples.length) ~/ buckets;
    final end = ((b + 1) * samples.length) ~/ buckets;
    double peak = 0.0;
    for (int i = start; i < end && i < samples.length; i++) {
      final v = samples[i];
      if (!v.isFinite) continue;
      final a = v.abs();
      if (a > peak) peak = a;
    }
    raw[b] = peak;
    if (peak > maxPeak) maxPeak = peak;
  }
  if (maxPeak <= 1e-6) {
    return List<double>.filled(buckets, 0.1, growable: false);
  }
  return raw.map((p) => (p / maxPeak).clamp(0.08, 1.0)).toList(growable: false);
}

SongScanData _runPcmAnalysisPayload(
  ({String songId, TransferableTypedData pcm, int sampleRate}) args,
) {
  final bytes = args.pcm.materialize();
  final monoSamples = bytes.asFloat32List();
  final loudnessMeter = EbuR128LoudnessMeter(sampleRate: args.sampleRate);
  final onsetDetector = OnsetDetector(sampleRate: args.sampleRate);
  final keyEstimator = KeyEstimator(sampleRate: args.sampleRate);
  final silenceDetector = SilenceDetector(sampleRate: args.sampleRate);

  final lufs = loudnessMeter.calculateIntegratedLufs(monoSamples);
  final truePeak = loudnessMeter.calculateTruePeakDbfs(monoSamples);
  final onsetResult = onsetDetector.analyze(monoSamples);
  final keyResult = keyEstimator.estimate(monoSamples);
  final silenceResult = silenceDetector.detect(monoSamples);
  final peaks = _computeWaveformEnvelope(monoSamples);

  return SongScanData(
    songId: args.songId,
    integratedLufs: lufs,
    truePeakDbfs: truePeak,
    bpm: onsetResult.bpm,
    camelotKey: keyResult.camelotCode,
    leadSilenceSeconds: silenceResult.leadSilenceSeconds,
    tailSilenceSeconds: silenceResult.tailSilenceSeconds,
    bestPartStartSeconds: onsetResult.bestPartStartSeconds,
    bestPartEndSeconds: onsetResult.bestPartEndSeconds,
    waveformPeaks: peaks,
    scannedAt: DateTime.now(),
  );
}

/// Service responsible for scanning audio buffers and caching acoustic metadata
/// (LUFS, Peak, BPM, Key, Silences, Climax drop) in a dedicated Hive box.
class SongAnalysisCacheService {
  static const String _boxName = 'song_scan_cache';
  static const int maxCachedEntries = 500;

  Box? _box;
  final Map<String, Future<SongScanData>> _inflightScans = {};

  SongAnalysisCacheService({Box? box}) : _box = box;

  Future<Box> _getBox() async {
    if (_box != null && _box!.isOpen) return _box!;
    if (Hive.isBoxOpen(_boxName)) {
      _box = Hive.box(_boxName);
    } else {
      _box = await Hive.openBox(_boxName);
    }
    return _box!;
  }

  /// Retrieves cached scan data for [songId] if available.
  Future<SongScanData?> getScanData(String songId) async {
    try {
      final box = await _getBox();
      final raw = box.get(songId);
      if (raw == null) return null;
      if (raw is Map) {
        return SongScanData.fromMap(raw);
      }
      return null;
    } catch (e) {
      logError('SongAnalysisCacheService.getScanData error: $e');
      return null;
    }
  }

  /// Saves physical scan results for [data.songId] with bounded LRU eviction.
  Future<void> saveScanData(SongScanData data) async {
    if (data.songId.trim().isEmpty) return;
    if (!data.integratedLufs.isFinite ||
        !data.truePeakDbfs.isFinite ||
        !data.bpm.isFinite ||
        !data.leadSilenceSeconds.isFinite ||
        !data.tailSilenceSeconds.isFinite) {
      return;
    }
    try {
      final box = await _getBox();
      await box.put(data.songId, data.toMap());
      if (box.length > maxCachedEntries) {
        final entries = <({dynamic key, DateTime scannedAt})>[];
        for (final key in box.keys) {
          final raw = box.get(key);
          DateTime scannedAt = DateTime.fromMillisecondsSinceEpoch(0);
          if (raw is Map && raw['scannedAt'] is int) {
            scannedAt = DateTime.fromMillisecondsSinceEpoch(raw['scannedAt'] as int);
          } else if (raw is Map && raw['scannedAt'] is String) {
            scannedAt = DateTime.tryParse(raw['scannedAt'] as String) ?? scannedAt;
          }
          entries.add((key: key, scannedAt: scannedAt));
        }
        entries.sort((a, b) => a.scannedAt.compareTo(b.scannedAt));
        final evictCount = box.length - maxCachedEntries;
        for (int i = 0; i < evictCount; i++) {
          await box.delete(entries[i].key);
        }
      }
    } catch (e) {
      logError('SongAnalysisCacheService.saveScanData error: $e');
    }
  }

  /// Checks if scan data exists in cache for [songId].
  Future<bool> hasScanData(String songId) async {
    try {
      final box = await _getBox();
      return box.containsKey(songId);
    } catch (_) {
      return false;
    }
  }

  /// Removes cached scan data for [songId].
  Future<void> removeScanData(String songId) async {
    try {
      final box = await _getBox();
      await box.delete(songId);
    } catch (_) {}
  }

  /// Clears all cached scan records.
  Future<void> clearAll() async {
    try {
      final box = await _getBox();
      await box.clear();
    } catch (_) {}
  }

  /// Runs full pure-Dart acoustic scan on a background isolate using
  /// zero-copy [TransferableTypedData], coalescing concurrent scans per [songId].
  Future<SongScanData> analyzePcmAsync(
    String songId,
    Float32List monoSamples, {
    int sampleRate = 44100,
    bool cacheResult = true,
  }) {
    final existing = _inflightScans[songId];
    if (existing != null) return existing;

    final transferable = TransferableTypedData.fromList([monoSamples]);
    final future = Isolate.run(
      () => _runPcmAnalysisPayload((
        songId: songId,
        pcm: transferable,
        sampleRate: sampleRate,
      )),
    ).then((result) async {
      if (cacheResult && songId.trim().isNotEmpty) {
        await saveScanData(result);
      }
      return result;
    }).whenComplete(() {
      _inflightScans.remove(songId);
    });

    _inflightScans[songId] = future;
    return future;
  }

  /// Performs full pure-Dart acoustic scan on mono PCM samples synchronously.
  SongScanData analyzePcm(
    String songId,
    Float32List monoSamples, {
    int sampleRate = 44100,
  }) {
    final loudnessMeter = EbuR128LoudnessMeter(sampleRate: sampleRate);
    final onsetDetector = OnsetDetector(sampleRate: sampleRate);
    final keyEstimator = KeyEstimator(sampleRate: sampleRate);
    final silenceDetector = SilenceDetector(sampleRate: sampleRate);

    final lufs = loudnessMeter.calculateIntegratedLufs(monoSamples);
    final truePeak = loudnessMeter.calculateTruePeakDbfs(monoSamples);
    final onsetResult = onsetDetector.analyze(monoSamples);
    final keyResult = keyEstimator.estimate(monoSamples);
    final silenceResult = silenceDetector.detect(monoSamples);
    final peaks = _computeWaveformEnvelope(monoSamples);

    return SongScanData(
      songId: songId,
      integratedLufs: lufs,
      truePeakDbfs: truePeak,
      bpm: onsetResult.bpm,
      camelotKey: keyResult.camelotCode,
      leadSilenceSeconds: silenceResult.leadSilenceSeconds,
      tailSilenceSeconds: silenceResult.tailSilenceSeconds,
      bestPartStartSeconds: onsetResult.bestPartStartSeconds,
      bestPartEndSeconds: onsetResult.bestPartEndSeconds,
      waveformPeaks: peaks,
      scannedAt: DateTime.now(),
    );
  }
}
