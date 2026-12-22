import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:smtc_windows/smtc_windows.dart';

import '../../domain/entities/song.dart';

/// Coordinates desktop audio backend initialization (`media_kit` via
/// `just_audio_media_kit` on Windows/Linux) and Windows System Media
/// Transport Controls (SMTC).
class DesktopMediaControlsService {
  DesktopMediaControlsService._();

  static final DesktopMediaControlsService instance =
      DesktopMediaControlsService._();

  SMTCWindows? _smtc;
  StreamSubscription<PressedButton>? _buttonSub;
  bool _backendInitialized = false;

  VoidCallback? _onPlay;
  VoidCallback? _onPause;
  VoidCallback? _onNext;
  VoidCallback? _onPrevious;

  /// Ensures `just_audio_media_kit` is initialized on Windows and Linux so
  /// `just_audio` can play streams and local files through `libmpv`.
  void ensureAudioBackendInitialized() {
    if (_backendInitialized || kIsWeb) return;
    if (Platform.isWindows || Platform.isLinux) {
      try {
        JustAudioMediaKit.ensureInitialized(
          windows: Platform.isWindows,
          linux: Platform.isLinux,
        );
        _backendInitialized = true;
      } catch (e) {
        debugPrint('DesktopMediaControlsService: media_kit init failed: $e');
      }
    }
  }

  /// Initializes native desktop transport controls (Windows SMTC) and binds
  /// transport callbacks.
  Future<void> initialize({
    VoidCallback? onPlay,
    VoidCallback? onPause,
    VoidCallback? onNext,
    VoidCallback? onPrevious,
  }) async {
    _onPlay = onPlay;
    _onPause = onPause;
    _onNext = onNext;
    _onPrevious = onPrevious;

    if (kIsWeb || !Platform.isWindows || _smtc != null) return;
    try {
      _smtc = SMTCWindows(
        config: const SMTCConfig(
          playEnabled: true,
          pauseEnabled: true,
          nextEnabled: true,
          prevEnabled: true,
          stopEnabled: false,
          fastForwardEnabled: false,
          rewindEnabled: false,
        ),
      );
      _buttonSub = _smtc!.buttonPressStream.listen((button) {
        switch (button) {
          case PressedButton.play:
            _onPlay?.call();
          case PressedButton.pause:
            _onPause?.call();
          case PressedButton.next:
            _onNext?.call();
          case PressedButton.previous:
            _onPrevious?.call();
          default:
            break;
        }
      });
    } catch (e) {
      debugPrint('DesktopMediaControlsService: SMTC init skipped: $e');
    }
  }

  /// Updates the OS media overlay metadata and playback status.
  Future<void> updateNowPlaying({
    required Song song,
    required bool isPlaying,
  }) async {
    final smtc = _smtc;
    if (smtc == null) return;
    try {
      await smtc.updateMetadata(
        MusicMetadata(
          title: song.title,
          artist: song.artist,
          album: song.album ?? 'Prism Music',
          thumbnail: song.thumbnailUrl.isNotEmpty ? song.thumbnailUrl : null,
        ),
      );
      await smtc.setPlaybackStatus(
        isPlaying ? PlaybackStatus.playing : PlaybackStatus.paused,
      );
    } catch (e) {
      debugPrint('DesktopMediaControlsService: SMTC update failed: $e');
    }
  }

  /// Updates only the playback state on the OS media overlay.
  Future<void> updatePlaybackStatus(bool isPlaying) async {
    final smtc = _smtc;
    if (smtc == null) return;
    try {
      await smtc.setPlaybackStatus(
        isPlaying ? PlaybackStatus.playing : PlaybackStatus.paused,
      );
    } catch (_) {}
  }

  Future<void> dispose() async {
    await _buttonSub?.cancel();
    _buttonSub = null;
    await _smtc?.dispose();
    _smtc = null;
  }
}
