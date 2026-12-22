import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../services/settings_service.dart';
import 'link_validation.dart';
import 'logger.dart';

const Set<String> _windowsReservedNames = {
  'CON',
  'PRN',
  'AUX',
  'NUL',
  'COM1',
  'COM2',
  'COM3',
  'COM4',
  'COM5',
  'COM6',
  'COM7',
  'COM8',
  'COM9',
  'LPT1',
  'LPT2',
  'LPT3',
  'LPT4',
  'LPT5',
  'LPT6',
  'LPT7',
  'LPT8',
  'LPT9',
};

/// Sanitizes an untrusted string (provider id, song title, restored backup
/// value) for use as a single filename component.
///
/// Keeps only `[A-Za-z0-9_-]` so separators, colons and traversal sequences
/// cannot survive, collapses runs of removed characters, guards Windows
/// reserved device names, and caps the length.
String sanitizePathComponent(String input, {int maxLength = 120}) {
  final cleaned = input.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), ' ').trim();
  final collapsed = cleaned.replaceAll(RegExp(r'\s+'), '-');
  final capped = collapsed.length > maxLength ? collapsed.substring(0, maxLength) : collapsed;
  if (capped.isEmpty) return 'unknown';
  if (_windowsReservedNames.contains(capped.toUpperCase())) {
    return 'file-$capped';
  }
  return capped;
}

/// Random id usable in filenames (never derived from provider data).
String secureFileId() {
  final rand = Random.secure();
  final values = List<int>.generate(16, (_) => rand.nextInt(256));
  return values.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// True when [url] is an acceptable remote media URL.
/// Enforces strict public HTTPS (SSRF-safe). Plain-HTTP loopback addresses are
/// permitted only in debug builds when [allowDebugLoopback] is explicitly true.
bool isAcceptableStreamUrl(String url, {bool allowDebugLoopback = false}) {
  if (isSafePublicHttpsUrl(url)) return true;
  if (kDebugMode && allowDebugLoopback) {
    final uri = Uri.tryParse(url.trim());
    if (uri != null && uri.isScheme('http') && uri.userInfo.isEmpty) {
      const loopbackHosts = {'127.0.0.1', 'localhost', '::1', '10.0.2.2'};
      return loopbackHosts.contains(uri.host.toLowerCase());
    }
  }
  return false;
}

/// True when [path] unambiguously resolves inside one of [roots].
///
/// Both sides are canonicalized; when the target exists, symlinks are
/// resolved first so a link pointing outside the roots is rejected.
bool isPathWithinAllowedRoots(String path, List<String> roots) {
  if (path.isEmpty || roots.isEmpty) return false;

  String resolved = p.canonicalize(path);
  try {
    final entity = File(path);
    if (entity.existsSync()) {
      resolved = p.canonicalize(entity.resolveSymbolicLinksSync());
    } else {
      final dir = Directory(path);
      if (dir.existsSync()) {
        resolved = p.canonicalize(dir.resolveSymbolicLinksSync());
      }
    }
  } catch (_) {
    return false;
  }

  for (final root in roots) {
    if (root.isEmpty) continue;
    var canonicalRoot = p.canonicalize(root);
    try {
      final rootDir = Directory(root);
      if (rootDir.existsSync()) {
        canonicalRoot = p.canonicalize(rootDir.resolveSymbolicLinksSync());
      }
    } catch (_) {}
    // Never treat the root itself (or a parent of the root) as deletable.
    if (resolved == canonicalRoot) continue;
    if (p.isWithin(canonicalRoot, resolved)) return true;
  }
  return false;
}

/// Computes and caches the directories Prism Music owns for downloads, so
/// deletion of stored `localPath` values can be restricted to those roots.
///
/// Paths restored from backups or written by providers are untrusted; a value
/// outside these roots must never be handed to [File.delete].
class DownloadPathGuard {
  DownloadPathGuard._();

  static List<String>? _cachedRoots;

  /// Clears cached roots when user changes the download directory setting.
  static void invalidateCache() => _cachedRoots = null;

  /// App-owned roots: the user-configured download folder (if any) plus every
  /// app-specific/legacy PrismMusic directory the app may have used.
  static Future<List<String>> allowedRoots() async {
    final cached = _cachedRoots;
    if (cached != null) return cached;

    final roots = <String>{};

    try {
      final custom = SettingsService.instance.downloadFolderPath;
      if (custom != null && custom.isNotEmpty) {
        final canonical = p.canonicalize(custom);
        final isRoot = p.dirname(canonical) == canonical;
        if (!isRoot) {
          roots.add(canonical);
        }
      }
    } catch (_) {}

    try {
      final ext = await getExternalStorageDirectory();
      if (ext != null) roots.add(ext.path);
    } catch (_) {}

    if (!kIsWeb && Platform.isAndroid) {
      roots.add('/storage/emulated/0/Download/PrismMusic');
    }

    for (final getter in <Future<Directory> Function()>[
      getApplicationDocumentsDirectory,
      getApplicationSupportDirectory,
      getTemporaryDirectory,
    ]) {
      try {
        roots.add((await getter()).path);
      } catch (_) {}
    }

    _cachedRoots = roots.toList(growable: false);
    return _cachedRoots!;
  }

  /// Whether a stored [path] may be deleted. Only existing files strictly
  /// inside an allowed root qualify; symlinks escaping a root are refused.
  static Future<bool> canDelete(String path, {List<String>? roots}) async {
    if (path.isEmpty) return false;
    final file = File(path);
    try {
      if (!await file.exists()) return false;
    } catch (_) {
      return false;
    }
    final effectiveRoots = roots ?? await allowedRoots();
    final allowed = isPathWithinAllowedRoots(path, effectiveRoots);
    if (!allowed) {
      logError('Refusing to delete file outside app-owned roots: $path');
    }
    return allowed;
  }

  /// Clears the cached roots (used by tests to inject fresh directories).
  static void resetForTesting() => _cachedRoots = null;
}
