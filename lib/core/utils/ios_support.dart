import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

import 'logger.dart';

/// iOS-specific playback and storage rules, kept in one place so every other
/// platform keeps its existing behaviour.
class IosSupport {
  IosSupport._();

  /// Overrides platform detection in tests. Reset to null afterwards.
  @visibleForTesting
  static bool? debugIsIosOverride;

  static bool get isIos =>
      debugIsIosOverride ?? (!kIsWeb && Platform.isIOS);

  /// Whether this device can play audio described by [description], which may
  /// be a MIME type ('audio/webm; codecs="opus"') or a container name ('mp4').
  ///
  /// AVPlayer has no WebM/Ogg demuxer, so those are refused on iOS. Everything
  /// is accepted on other platforms.
  static bool canPlay(String? description) {
    if (!isIos || description == null) return true;
    final value = description.toLowerCase();
    return !const ['webm', 'opus', 'ogg', 'vorbis'].any(value.contains);
  }

  /// Display label for YouTube audio on this platform.
  static String get youtubeQualityLabel =>
      isIos ? 'YouTube · 128 kbps AAC' : 'YouTube · 160 kbps Opus';

  static const MethodChannel _backgroundTime =
      MethodChannel('com.prismmusic/background_time');

  /// Asks iOS to keep the app running for a short while without sound.
  ///
  /// iOS suspends a background audio app within seconds of it going silent,
  /// which is too soon to look up the next song or replace one that failed.
  static Future<void> requestBackgroundTime() async {
    if (!isIos) return;
    try {
      await _backgroundTime.invokeMethod<void>('request');
    } on PlatformException catch (e) {
      logError('IosSupport: background time refused', e);
    } on MissingPluginException {
      // Running without the native app shell, as in unit tests.
    }
  }

  static final RegExp _containerRoot = RegExp(
    r'^(?:file://)?(/.*?/Containers/Data/Application/[0-9A-Fa-f-]{36})(?=/|$)',
  );

  /// The app data container that [path] lives in, or null when it is not
  /// inside one.
  static String? containerRootOf(String path) =>
      _containerRoot.firstMatch(path)?.group(1);

  /// Points stored container paths inside [value] at [currentRoot].
  ///
  /// Handles strings, and lists/maps nested to any depth. Returns the same
  /// instance when there was nothing to change.
  static dynamic rebase(dynamic value, String currentRoot) {
    if (value is String) {
      final oldRoot = containerRootOf(value);
      if (oldRoot == null || oldRoot == currentRoot) return value;
      return value.replaceFirst(oldRoot, currentRoot);
    }
    if (value is Map) {
      var changed = false;
      final result = <dynamic, dynamic>{};
      value.forEach((key, item) {
        final next = rebase(item, currentRoot);
        if (!identical(next, item)) changed = true;
        result[key] = next;
      });
      return changed ? result : value;
    }
    if (value is List) {
      var changed = false;
      final result = <dynamic>[];
      for (final item in value) {
        final next = rebase(item, currentRoot);
        if (!identical(next, item)) changed = true;
        result.add(next);
      }
      return changed ? result : value;
    }
    return value;
  }

  static const String _stateBoxName = 'ios_container_state';
  static const String _rootKey = 'root';
  static const List<String> _boxesWithPaths = [
    'downloads',
    'song_cache',
    'prism_queue_session',
  ];

  /// Moves Hive out of Documents (which the Files app exposes) and repairs
  /// download paths after an app update.
  ///
  /// iOS can give the app a new container path on every update. Must run after
  /// `Hive.initFlutter()` and before any service opens a box. No-op elsewhere.
  static Future<void> prepareStorage() async {
    if (!isIos) return;
    final support = await getApplicationSupportDirectory();
    await support.create(recursive: true);
    Hive.init(support.path);

    try {
      final currentRoot = containerRootOf(support.path);
      if (currentRoot != null) await rebaseStoredPaths(currentRoot);
    } catch (e, stack) {
      logError('IosSupport: could not repair stored paths', e, stack);
    }
  }

  /// Rewrites container paths in every box that stores file locations. Skips
  /// the work when [currentRoot] is unchanged since the last launch.
  @visibleForTesting
  static Future<void> rebaseStoredPaths(String currentRoot) async {
    final state = await Hive.openBox(_stateBoxName);
    if (state.get(_rootKey) == currentRoot) return;

    for (final name in _boxesWithPaths) {
      final box = await Hive.openBox(name);
      for (final key in box.keys.toList()) {
        final value = box.get(key);
        final next = rebase(value, currentRoot);
        if (!identical(next, value)) await box.put(key, next);
      }
    }
    await state.put(_rootKey, currentRoot);
  }
}
