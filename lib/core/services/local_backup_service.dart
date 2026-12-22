import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../utils/link_validation.dart';
import '../utils/logger.dart';
import '../utils/path_safety.dart';
import 'settings_service.dart';

/// Structured result of a backup write operation.
class BackupResult {
  final bool isSuccess;
  final DateTime timestamp;
  final int bytesWritten;
  final Map<String, int> boxCounts;
  final String? error;

  const BackupResult({
    required this.isSuccess,
    required this.timestamp,
    this.bytesWritten = 0,
    this.boxCounts = const {},
    this.error,
  });

  int get totalItems => boxCounts.values.fold(0, (sum, count) => sum + count);
}

/// Structured result of a backup restore operation.
class RestoreResult {
  final bool isSuccess;
  final DateTime? backupTimestamp;
  final Map<String, int> restoredCounts;
  final String? error;

  const RestoreResult({
    required this.isSuccess,
    this.backupTimestamp,
    this.restoredCounts = const {},
    this.error,
  });

  int get totalRestored => restoredCounts.values.fold(0, (sum, count) => sum + count);
}

/// Metadata describing a reachable backup snapshot on disk.
class BackupSnapshotInfo {
  final DateTime timestamp;
  final int fileSizeBytes;
  final Map<String, int> boxCounts;
  final String filePath;

  const BackupSnapshotInfo({
    required this.timestamp,
    required this.fileSizeBytes,
    required this.boxCounts,
    required this.filePath,
  });

  int get totalItems => boxCounts.values.fold(0, (sum, count) => sum + count);
}

/// Local backup of the user's library.
///
/// The automatic backup is written to *app-private* storage only. An extra
/// copy in shared storage (public Downloads on Android) is written only
/// when the user opts in from Settings — that copy survives an uninstall
/// but is readable by any app or user with storage access, which is why it
/// is opt-in and off by default. Nothing is ever uploaded to the cloud.
/// Restore always validates a candidate file before writing anything
/// (see [restoreIfNeeded]).
class LocalBackupService {
  LocalBackupService._();

  static final LocalBackupService instance = LocalBackupService._();

  /// Boxes that hold user data worth preserving across uninstalls.
  static const List<String> _boxes = <String>[
    'listening_history',
    'liked_songs',
    'playlists',
    'search_history',
    'downloads',
  ];

  /// Backup schema version written by this build; restore supports v1 and v2.
  static const int _version = 2;

  /// Restore refuses files larger than this before decoding them.
  static const int _maxBackupBytes = 50 * 1024 * 1024;

  /// Restore refuses any box with more entries than this.
  static const int _maxEntriesPerBox = 5000;

  static const int _maxNestingDepth = 12;
  static const int _maxEntryBytes = 512 * 1024;

  Timer? _debounce;

  void dispose() {
    _debounce?.cancel();
    _debounce = null;
  }

  /// Backup read candidates, best first: private locations, then the legacy
  /// shared Downloads location (older builds wrote there; still restorable
  /// after validation, even when the opt-in is off).
  Future<List<Directory>> _candidateBaseDirs() async {
    final dirs = <Directory>[];
    try {
      dirs.add(await getApplicationDocumentsDirectory());
    } catch (_) {
      // Not available on this platform.
    }
    try {
      final external = await getExternalStorageDirectory();
      if (external != null) dirs.add(external);
    } catch (_) {
      // Not available on this platform.
    }
    dirs.add(Directory('/storage/emulated/0/Download'));
    return dirs;
  }

  /// Creates (if needed) the PrismMusic backup file under [base].
  Future<File?> _backupFileIn(Directory base) async {
    try {
      final Directory backupDir = Directory('${base.path}/PrismMusic/backup');
      await backupDir.create(recursive: true);
      return File('${backupDir.path}/library_backup.json');
    } catch (_) {
      return null;
    }
  }

  /// Existing backup files, best-first order. Returns every candidate that
  /// exists on disk; [restoreIfNeeded] uses the first valid one.
  Future<List<File>> _existingBackupFiles() async {
    final files = <File>[];
    for (final Directory base in await _candidateBaseDirs()) {
      final file = File('${base.path}/PrismMusic/backup/library_backup.json');
      try {
        if (await file.exists()) files.add(file);
      } catch (_) {
        // Unreadable candidate — skip it.
      }
    }
    return files;
  }

  /// App-private base dirs for *writing* the automatic backup.
  Future<List<Directory>> _privateBaseDirs() async {
    final dirs = <Directory>[];
    try {
      dirs.add(await getApplicationDocumentsDirectory());
    } catch (_) {
      // Not available on this platform.
    }
    try {
      final external = await getExternalStorageDirectory();
      if (external != null) dirs.add(external);
    } catch (_) {
      // Not available on this platform.
    }
    return dirs;
  }

  /// Shared base dir for *writing* the opt-in extra copy.
  Future<List<Directory>> _sharedBaseDirs() async =>
      <Directory>[Directory('/storage/emulated/0/Download')];

  /// The shared-storage copy is written only on explicit opt-in. When the
  /// setting cannot be read, fail closed: no shared writes.
  bool _sharedBackupOptIn() {
    try {
      return SettingsService.instance.sharedBackupEnabled;
    } catch (_) {
      return false;
    }
  }

  /// Schedule a debounced backup. Safe to call after every mutation; rapid
  /// successive calls collapse into a single write a few seconds later.
  /// No-op when the user disabled automatic backups.
  void scheduleBackup() {
    try {
      if (!SettingsService.instance.autoBackupEnabled) return;
    } catch (_) {
      // Settings unavailable — default to backing up.
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), () async {
      await backup();
    });
  }

  /// Write all tracked boxes to the JSON backup file: always to app-private
  /// storage, plus one shared-storage copy when the user opted in.
  Future<BackupResult> backup() async {
    final now = DateTime.now();
    try {
      final Map<String, dynamic> payload = <String, dynamic>{
        'version': _version,
        'format': 'prism_portable_backup_v2',
        'backedUpAt': now.toIso8601String(),
        'boxes': <String, dynamic>{},
      };

      final Map<String, int> boxCounts = <String, int>{};

      for (final String name in _boxes) {
        try {
          final Box<dynamic> box = await Hive.openBox(name);
          final Map<String, dynamic> entries = <String, dynamic>{};
          for (final dynamic key in box.keys) {
            final dynamic value = box.get(key);
            if (value != null) entries[key.toString()] = value;
          }
          payload['boxes'][name] = entries;
          boxCounts[name] = entries.length;
        } catch (_) {
          // Skip boxes that fail to open; keep the rest.
        }
      }

      payload['boxCounts'] = boxCounts;
      payload['totalItems'] = boxCounts.values.fold<int>(0, (sum, count) => sum + count);

      final String encoded = jsonEncode(payload);
      final List<File> targets = <File>[];

      // Private primary copy — always.
      for (final Directory base in await _privateBaseDirs()) {
        final File? file = await _backupFileIn(base);
        if (file != null) {
          targets.add(file);
          break;
        }
      }

      // Shared copy — only on explicit opt-in (survives uninstall, but is
      // readable by other apps with storage access).
      if (_sharedBackupOptIn()) {
        for (final Directory base in await _sharedBaseDirs()) {
          final File? file = await _backupFileIn(base);
          if (file != null) {
            targets.add(file);
            break;
          }
        }
      }

      if (targets.isEmpty) {
        return BackupResult(
          isSuccess: false,
          timestamp: now,
          error: 'No writable storage location found for backup',
        );
      }

      final bytes = utf8.encode(encoded);
      int writtenBytes = 0;
      for (final File file in targets) {
        try {
          final tempFile = File('${file.path}.tmp');
          final bakFile = File('${file.path}.bak');
          await tempFile.writeAsBytes(bytes, flush: true);
          final hadExisting = await file.exists();
          if (hadExisting) {
            if (await bakFile.exists()) {
              await bakFile.delete();
            }
            await file.rename(bakFile.path);
          }
          try {
            await tempFile.rename(file.path);
            if (hadExisting && await bakFile.exists()) {
              await bakFile.delete();
            }
            writtenBytes = bytes.length;
          } catch (renameErr) {
            if (hadExisting && await bakFile.exists() && !await file.exists()) {
              await bakFile.rename(file.path);
            }
            rethrow;
          }
        } catch (e) {
          logError('Failed writing backup to ${file.path}: $e');
        }
      }

      if (writtenBytes == 0) {
        return BackupResult(
          isSuccess: false,
          timestamp: now,
          error: 'Failed to write backup files to disk',
        );
      }

      return BackupResult(
        isSuccess: true,
        timestamp: now,
        bytesWritten: writtenBytes,
        boxCounts: boxCounts,
      );
    } catch (e) {
      logError('Unexpected error during backup: $e');
      return BackupResult(
        isSuccess: false,
        timestamp: now,
        error: e.toString(),
      );
    }
  }

  /// Inspect the newest valid backup candidate on disk without modifying Hive.
  Future<BackupSnapshotInfo?> getLatestBackupInfo() async {
    try {
      final candidates = await _existingBackupFiles();
      if (candidates.isEmpty) return null;

      final downloadRoots = await DownloadPathGuard.allowedRoots();

      for (final file in candidates) {
        try {
          final length = await file.length();
          if (length > _maxBackupBytes) continue;

          final dynamic payload = jsonDecode(await file.readAsString());
          if (payload is! Map<String, dynamic>) continue;

          final boxes = validateRestoredPayload(payload, downloadRoots: downloadRoots);
          if (boxes == null) continue;

          final backedUpAtStr = payload['backedUpAt']?.toString();
          final DateTime backupTime = backedUpAtStr != null
              ? (DateTime.tryParse(backedUpAtStr) ?? await file.lastModified())
              : await file.lastModified();

          final counts = <String, int>{};
          for (final entry in boxes.entries) {
            counts[entry.key] = entry.value.length;
          }

          return BackupSnapshotInfo(
            timestamp: backupTime,
            fileSizeBytes: length,
            boxCounts: counts,
            filePath: file.path,
          );
        } catch (_) {
          continue;
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Manually restore all boxes from the newest valid backup file.
  /// When [overwrite] is true, replaces existing entries in each box.
  Future<RestoreResult> restoreFromBackup({bool overwrite = true}) async {
    try {
      final candidates = await _existingBackupFiles();
      if (candidates.isEmpty) {
        return const RestoreResult(
          isSuccess: false,
          error: 'No backup file found on device',
        );
      }

      final downloadRoots = await DownloadPathGuard.allowedRoots();
      final List<(DateTime, Map<String, Map<String, dynamic>>)> validBackups = [];

      for (final file in candidates) {
        try {
          if (await file.length() > _maxBackupBytes) continue;

          final dynamic payload = jsonDecode(await file.readAsString());
          if (payload is! Map<String, dynamic>) continue;

          final boxes = validateRestoredPayload(payload, downloadRoots: downloadRoots);
          if (boxes == null) continue;

          final backedUpAtStr = payload['backedUpAt']?.toString();
          final DateTime backupTime = backedUpAtStr != null
              ? (DateTime.tryParse(backedUpAtStr) ?? await file.lastModified())
              : await file.lastModified();

          validBackups.add((backupTime, boxes));
        } catch (_) {}
      }

      if (validBackups.isEmpty) {
        return const RestoreResult(
          isSuccess: false,
          error: 'No valid or compatible backup snapshot found',
        );
      }

      // Sort newest first
      validBackups.sort((a, b) => b.$1.compareTo(a.$1));
      final selected = validBackups.first;
      final boxes = selected.$2;

      final restoredCounts = <String, int>{};
      for (final String name in _boxes) {
        final Map<String, dynamic>? entries = boxes[name];
        if (entries == null || entries.isEmpty) continue;

        final Box<dynamic> box = await Hive.openBox(name);
        if (overwrite) {
          await box.clear();
        }
        for (final MapEntry<String, dynamic> entry in entries.entries) {
          await box.put(entry.key, entry.value);
        }
        restoredCounts[name] = entries.length;
      }

      return RestoreResult(
        isSuccess: true,
        backupTimestamp: selected.$1,
        restoredCounts: restoredCounts,
      );
    } catch (e) {
      return RestoreResult(
        isSuccess: false,
        error: e.toString(),
      );
    }
  }

  /// Exports the latest backup file. If none exists, creates one first.
  Future<File?> getBackupFileForExport() async {
    var candidates = await _existingBackupFiles();
    if (candidates.isEmpty) {
      final res = await backup();
      if (!res.isSuccess) return null;
      candidates = await _existingBackupFiles();
    }
    if (candidates.isEmpty) return null;
    return candidates.first;
  }

  /// Exports a timestamped portable JSON backup file suitable for user sharing/saving.
  Future<File?> exportPortableBackup() async {
    final res = await backup();
    if (!res.isSuccess) return null;
    final file = await getBackupFileForExport();
    if (file == null || !await file.exists()) return null;

    try {
      final tempDir = await getTemporaryDirectory();
      final now = DateTime.now();
      final formattedDate =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
          '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
      final targetPath = '${tempDir.path}/prism_backup_$formattedDate.json';
      final targetFile = File(targetPath);
      await file.copy(targetFile.path);
      return targetFile;
    } catch (e) {
      logError('Failed to create portable backup file: $e');
      return file;
    }
  }

  /// Inspects any arbitrary backup file candidate on disk without modifying Hive.
  Future<BackupSnapshotInfo?> inspectBackupFile(File file) async {
    try {
      if (!await file.exists()) return null;
      final length = await file.length();
      if (length > _maxBackupBytes) return null;

      final dynamic payload = jsonDecode(await file.readAsString());
      if (payload is! Map<String, dynamic>) return null;

      final downloadRoots = await DownloadPathGuard.allowedRoots();
      final boxes = validateRestoredPayload(payload, downloadRoots: downloadRoots);
      if (boxes == null) return null;

      final backedUpAtStr = payload['backedUpAt']?.toString();
      final DateTime backupTime = backedUpAtStr != null
          ? (DateTime.tryParse(backedUpAtStr) ?? await file.lastModified())
          : await file.lastModified();

      final counts = <String, int>{};
      for (final entry in boxes.entries) {
        counts[entry.key] = entry.value.length;
      }

      return BackupSnapshotInfo(
        timestamp: backupTime,
        fileSizeBytes: length,
        boxCounts: counts,
        filePath: file.path,
      );
    } catch (_) {
      return null;
    }
  }

  /// Imports and merges user data from a backup file into existing boxes.
  /// Unlike [importBackupFromFile] with overwrite=true which wipes existing data,
  /// [mergeBackupFromFile] performs granular reconciliation:
  /// - Playlists: merges tracks into existing playlists with identical title or ID,
  ///   or restores missing playlists preserving original identity.
  /// - Liked songs: retains existing likes and merges restored non-duplicate likes.
  /// - History: adds missing plays or updates playCount and timestamp.
  /// - Downloads: validates that localPath exists on disk before keeping.
  Future<RestoreResult> mergeBackupFromFile(File file) async {
    try {
      if (!await file.exists()) {
        return const RestoreResult(
          isSuccess: false,
          error: 'Specified backup file does not exist',
        );
      }

      if (await file.length() > _maxBackupBytes) {
        return const RestoreResult(
          isSuccess: false,
          error: 'Backup file exceeds maximum allowed size (50MB)',
        );
      }

      final dynamic payload = jsonDecode(await file.readAsString());
      if (payload is! Map<String, dynamic>) {
        return const RestoreResult(
          isSuccess: false,
          error: 'Backup file does not contain valid JSON metadata',
        );
      }

      final downloadRoots = await DownloadPathGuard.allowedRoots();
      final boxes = validateRestoredPayload(payload, downloadRoots: downloadRoots);
      if (boxes == null) {
        return const RestoreResult(
          isSuccess: false,
          error: 'Backup format is incompatible or contains corrupted entries',
        );
      }

      final backedUpAtStr = payload['backedUpAt']?.toString();
      final DateTime backupTime = backedUpAtStr != null
          ? (DateTime.tryParse(backedUpAtStr) ?? await file.lastModified())
          : await file.lastModified();

      final restoredCounts = <String, int>{};

      for (final String name in _boxes) {
        final Map<String, dynamic>? entries = boxes[name];
        if (entries == null || entries.isEmpty) continue;

        final Box<dynamic> box = await Hive.openBox(name);
        int mergedInBox = 0;

        if (name == 'playlists') {
          for (final MapEntry<String, dynamic> entry in entries.entries) {
            final restoredPlaylistMap = Map<String, dynamic>.from(entry.value as Map);
            final existingRaw = box.get(entry.key);
            if (existingRaw == null) {
              // Try to find if a playlist with the exact same name exists
              String? matchingKey;
              for (final dynamic key in box.keys) {
                final cur = box.get(key);
                if (cur is Map && cur['name'] == restoredPlaylistMap['name']) {
                  matchingKey = key.toString();
                  break;
                }
              }

              if (matchingKey != null) {
                final curMap = Map<String, dynamic>.from(box.get(matchingKey) as Map);
                _mergePlaylistSongs(curMap, restoredPlaylistMap);
                await box.put(matchingKey, curMap);
              } else {
                // Restore new playlist with original id
                await box.put(entry.key, restoredPlaylistMap);
              }
              mergedInBox++;
            } else if (existingRaw is Map) {
              final existingMap = Map<String, dynamic>.from(existingRaw);
              _mergePlaylistSongs(existingMap, restoredPlaylistMap);
              await box.put(entry.key, existingMap);
              mergedInBox++;
            }
          }
        } else if (name == 'liked_songs' || name == 'search_history') {
          for (final MapEntry<String, dynamic> entry in entries.entries) {
            if (!box.containsKey(entry.key)) {
              await box.put(entry.key, entry.value);
              mergedInBox++;
            }
          }
        } else if (name == 'listening_history') {
          for (final MapEntry<String, dynamic> entry in entries.entries) {
            if (!box.containsKey(entry.key)) {
              await box.put(entry.key, entry.value);
              mergedInBox++;
            } else {
              final existing = box.get(entry.key);
              if (existing is Map && entry.value is Map) {
                final merged = Map<String, dynamic>.from(existing);
                final restored = Map<String, dynamic>.from(entry.value as Map);
                final existingCount = (merged['playCount'] as num?)?.toInt() ?? 1;
                final restoredCount = (restored['playCount'] as num?)?.toInt() ?? 1;
                merged['playCount'] = existingCount + restoredCount;

                final existingPlayedAt = DateTime.tryParse(merged['playedAt']?.toString() ?? '');
                final restoredPlayedAt = DateTime.tryParse(restored['playedAt']?.toString() ?? '');
                if (restoredPlayedAt != null &&
                    (existingPlayedAt == null || restoredPlayedAt.isAfter(existingPlayedAt))) {
                  merged['playedAt'] = restoredPlayedAt.toIso8601String();
                }
                await box.put(entry.key, merged);
                mergedInBox++;
              }
            }
          }
        } else if (name == 'downloads') {
          for (final MapEntry<String, dynamic> entry in entries.entries) {
            if (entry.value is Map) {
              final item = Map<String, dynamic>.from(entry.value as Map);
              final localPath = item['localPath'] as String?;
              if (localPath != null && File(localPath).existsSync()) {
                try {
                  final resolved = File(localPath).resolveSymbolicLinksSync();
                  if (isPathWithinAllowedRoots(resolved, downloadRoots)) {
                    await box.put(entry.key, item);
                    mergedInBox++;
                  }
                } catch (_) {}
              }
            }
          }
        } else {
          for (final MapEntry<String, dynamic> entry in entries.entries) {
            if (!box.containsKey(entry.key)) {
              await box.put(entry.key, entry.value);
              mergedInBox++;
            }
          }
        }

        restoredCounts[name] = mergedInBox;
      }

      return RestoreResult(
        isSuccess: true,
        backupTimestamp: backupTime,
        restoredCounts: restoredCounts,
      );
    } catch (e) {
      return RestoreResult(
        isSuccess: false,
        error: e.toString(),
      );
    }
  }

  void _mergePlaylistSongs(Map<String, dynamic> target, Map<String, dynamic> source) {
    final targetSongs =
        (target['songs'] as List?)?.map((s) => Map<String, dynamic>.from(s as Map)).toList() ?? [];
    final sourceSongs =
        (source['songs'] as List?)?.map((s) => Map<String, dynamic>.from(s as Map)).toList() ?? [];

    final existingIds = targetSongs.map((s) => s['id']?.toString()).whereType<String>().toSet();
    for (final song in sourceSongs) {
      final songId = song['id']?.toString();
      if (songId != null && !existingIds.contains(songId)) {
        targetSongs.add(song);
        existingIds.add(songId);
      }
    }
    target['songs'] = targetSongs;
    target['trackCount'] = targetSongs.length;
    final totalMs = targetSongs.fold<int>(
      0,
      (sum, s) => sum + ((s['durationMs'] as num?)?.toInt() ?? 0),
    );
    target['totalDurationMs'] = totalMs;
  }

  /// Imports and restores user data from a given backup file.
  Future<RestoreResult> importBackupFromFile(
    File file, {
    bool overwrite = true,
  }) async {
    try {
      if (!await file.exists()) {
        return const RestoreResult(
          isSuccess: false,
          error: 'Specified backup file does not exist',
        );
      }

      if (await file.length() > _maxBackupBytes) {
        return const RestoreResult(
          isSuccess: false,
          error: 'Backup file exceeds maximum allowed size (50MB)',
        );
      }

      final dynamic payload = jsonDecode(await file.readAsString());
      if (payload is! Map<String, dynamic>) {
        return const RestoreResult(
          isSuccess: false,
          error: 'Backup file does not contain valid JSON metadata',
        );
      }

      final downloadRoots = await DownloadPathGuard.allowedRoots();
      final boxes =
          validateRestoredPayload(payload, downloadRoots: downloadRoots);
      if (boxes == null) {
        return const RestoreResult(
          isSuccess: false,
          error: 'Backup format is incompatible or contains corrupted entries',
        );
      }

      final backedUpAtStr = payload['backedUpAt']?.toString();
      final DateTime backupTime = backedUpAtStr != null
          ? (DateTime.tryParse(backedUpAtStr) ?? await file.lastModified())
          : await file.lastModified();

      final restoredCounts = <String, int>{};
      for (final String name in _boxes) {
        final Map<String, dynamic>? entries = boxes[name];
        if (entries == null || entries.isEmpty) continue;

        final Box<dynamic> box = await Hive.openBox(name);
        if (overwrite) {
          await box.clear();
        }
        for (final MapEntry<String, dynamic> entry in entries.entries) {
          await box.put(entry.key, entry.value);
        }
        restoredCounts[name] = entries.length;
      }

      return RestoreResult(
        isSuccess: true,
        backupTimestamp: backupTime,
        restoredCounts: restoredCounts,
      );
    } catch (e) {
      return RestoreResult(
        isSuccess: false,
        error: e.toString(),
      );
    }
  }

  /// Deletes all backup files found across private and shared locations.
  Future<int> deleteBackupFiles() async {
    final candidates = await _existingBackupFiles();
    int count = 0;
    for (final file in candidates) {
      try {
        if (await file.exists()) {
          await file.delete();
          count++;
        }
      } catch (_) {}
    }
    return count;
  }

  /// Removes backup files or refreshes backup after user explicitly clears data.
  Future<void> clearBackupData({List<String>? boxes}) async {
    try {
      if (boxes == null) {
        final candidates = await _existingBackupFiles();
        for (final file in candidates) {
          try {
            if (await file.exists()) await file.delete();
          } catch (_) {}
        }
      } else {
        // Rewrite backup with current live state
        await backup();
      }
    } catch (_) {}
  }

  /// Restore boxes from the newest reachable valid backup file, but only when a
  /// box is currently empty (so a fresh install reuses old data without
  /// clobbering new data).
  ///
  /// Backup files live in storage other parties may be able to modify, so
  /// every candidate is size-capped and schema-validated *before* anything
  /// is written; a corrupt or hostile file is rejected wholesale.
  Future<bool> restoreIfNeeded() async {
    try {
      final candidates = await _existingBackupFiles();
      if (candidates.isEmpty) return false;

      final List<(DateTime, Map<String, Map<String, dynamic>>)> validBackups = [];
      final downloadRoots = await DownloadPathGuard.allowedRoots();

      for (final file in candidates) {
        try {
          if (await file.length() > _maxBackupBytes) {
            logError('Backup restore skipped: file too large (${file.path})');
            continue;
          }

          final dynamic payload = jsonDecode(await file.readAsString());
          if (payload is! Map<String, dynamic>) continue;

          final boxes = validateRestoredPayload(payload, downloadRoots: downloadRoots);
          if (boxes == null) {
            logError('Backup restore rejected: invalid schema (${file.path})');
            continue;
          }

          DateTime backupTime;
          final backedUpAtStr = payload['backedUpAt']?.toString();
          if (backedUpAtStr != null) {
            backupTime = DateTime.tryParse(backedUpAtStr) ?? await file.lastModified();
          } else {
            backupTime = await file.lastModified();
          }

          validBackups.add((backupTime, boxes));
        } catch (_) {
          // Corrupt or unreadable candidate — try the next one.
        }
      }

      if (validBackups.isEmpty) return false;

      // Sort newest first
      validBackups.sort((a, b) => b.$1.compareTo(a.$1));

      // Restore from the newest valid backup
      return await _writeValidatedBoxes(validBackups.first.$2);
    } catch (_) {
      // If the backup is corrupt or unreadable, ignore it.
      return false;
    }
  }

  /// Validates a decoded backup payload against the schema (v1 or v2).
  ///
  /// Returns the normalized box entries eligible for restore, or null when
  /// the payload must be rejected wholesale (wrong version, unexpected
  /// structure, or entry/count abuse). Download paths outside the app-owned
  /// [downloadRoots] are stripped from the returned entries — the file they
  /// point at must never be deleted or played by this app. Pure function:
  /// nothing is written to Hive here.
  static Map<String, Map<String, dynamic>>? validateRestoredPayload(
    Map<String, dynamic> payload, {
    List<String> downloadRoots = const [],
  }) {
    final dynamic version = payload['version'];
    if (version is! num || (version != 1 && version != 2)) return null;

    final dynamic rawBoxes = payload['boxes'];
    if (rawBoxes is! Map || rawBoxes.isEmpty) return null;

    // Strict v1 schema: any unrecognized box name rejects the payload.
    for (final dynamic name in rawBoxes.keys) {
      if (!_boxes.contains(name)) return null;
    }

    final validated = <String, Map<String, dynamic>>{};
    for (final String name in _boxes) {
      final dynamic rawEntries = rawBoxes[name];
      if (rawEntries == null) continue;
      if (rawEntries is! Map) return null;
      if (rawEntries.length > _maxEntriesPerBox) return null;

      final entries = <String, dynamic>{};
      for (final MapEntry<dynamic, dynamic> entry in rawEntries.entries) {
        if (entry.key is! String) return null;
        if (entry.value is! Map) return null;
        if (_exceedsDepth(entry.value, 0)) return null;
        if (utf8.encode(jsonEncode(entry.value)).length > _maxEntryBytes) {
          return null;
        }
        entries[entry.key as String] =
            _sanitizeRestoredEntry(name, entry.value as Map, downloadRoots);
      }
      validated[name] = entries;
    }
    return validated;
  }

  static bool _exceedsDepth(dynamic node, int depth) {
    if (depth > _maxNestingDepth) return true;
    if (node is Map) {
      for (final val in node.values) {
        if (_exceedsDepth(val, depth + 1)) return true;
      }
    } else if (node is List) {
      for (final val in node) {
        if (_exceedsDepth(val, depth + 1)) return true;
      }
    }
    return false;
  }

  /// Strips untrusted fields from a single restored entry.
  static Map<String, dynamic> _sanitizeRestoredEntry(
    String boxName,
    Map<dynamic, dynamic> value,
    List<String> downloadRoots,
  ) {
    final map = Map<String, dynamic>.from(value);
    for (final urlKey in const ['thumbnailUrl', 'artworkUrl', 'streamUrl', 'url']) {
      final rawUrl = map[urlKey];
      if (rawUrl != null && (rawUrl is! String || !isSafePublicHttpsUrl(rawUrl))) {
        map.remove(urlKey);
      }
    }
    if (map['thumbnails'] is Map) {
      final thumbs = Map<String, dynamic>.from(map['thumbnails'] as Map);
      thumbs.removeWhere(
        (_, v) => v is! String || !isSafePublicHttpsUrl(v),
      );
      map['thumbnails'] = thumbs;
    }
    if (boxName == 'playlists' && map['songs'] is List) {
      final rawSongs = map['songs'] as List;
      final sanitizedSongs = <Map<String, dynamic>>[];
      for (final entry in rawSongs) {
        if (entry is Map) {
          final songMap = _sanitizeRestoredEntry(
            'songs',
            entry,
            downloadRoots,
          );
          for (final pathKey in const [
            'localPath',
            'localArtworkPath',
            'localLyricsPath',
          ]) {
            songMap.remove(pathKey);
          }
          sanitizedSongs.add(songMap);
        }
      }
      map['songs'] = sanitizedSongs;
    }
    if (boxName == 'downloads') {
      for (final pathKey in const ['localPath', 'localArtworkPath', 'localLyricsPath']) {
        final dynamic path = map[pathKey];
        if (path is! String ||
            path.isEmpty ||
            !isPathWithinAllowedRoots(path, downloadRoots)) {
          map.remove(pathKey);
        }
      }
    }
    return map;
  }

  /// Writes validated entries into currently-empty boxes only.
  /// Returns true if at least one box was restored.
  Future<bool> _writeValidatedBoxes(Map<String, Map<String, dynamic>> boxes) async {
    var restoredAny = false;
    for (final String name in _boxes) {
      final Map<String, dynamic>? entries = boxes[name];
      if (entries == null || entries.isEmpty) continue;

      final Box<dynamic> box = await Hive.openBox(name);
      if (box.isNotEmpty) continue; // Never clobber live data.

      for (final MapEntry<String, dynamic> entry in entries.entries) {
        await box.put(entry.key, entry.value);
      }
      restoredAny = true;
    }
    return restoredAny;
  }
}
