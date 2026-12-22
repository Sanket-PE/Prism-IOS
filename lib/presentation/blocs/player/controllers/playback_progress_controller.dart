import 'package:flutter/foundation.dart';

/// Immutable snapshot of high-frequency playback timing values.
///
/// Exposed via `PlayerBloc.progressListenable` so UI widgets such as seekbars
/// and time labels can rebuild independently of the main [PlayerState].
@immutable
class PlaybackProgress {
  final Duration position;
  final Duration bufferedPosition;
  final Duration duration;

  const PlaybackProgress({
    this.position = Duration.zero,
    this.bufferedPosition = Duration.zero,
    this.duration = Duration.zero,
  });

  static const PlaybackProgress zero = PlaybackProgress();

  double get progress {
    if (duration.inMilliseconds <= 0) return 0.0;
    return (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }

  double get bufferedProgress {
    if (duration.inMilliseconds <= 0) return 0.0;
    return (bufferedPosition.inMilliseconds / duration.inMilliseconds).clamp(
      0.0,
      1.0,
    );
  }

  Duration get remaining {
    final diff = duration - position;
    return diff.isNegative ? Duration.zero : diff;
  }

  String get formattedPosition => _formatDuration(position);
  String get formattedDuration => _formatDuration(duration);
  String get formattedRemaining => _formatDuration(remaining);

  static String _formatDuration(Duration d) {
    final clamped = d.isNegative ? Duration.zero : d;
    final hours = clamped.inHours;
    final minutes = clamped.inMinutes.remainder(60);
    final seconds = clamped.inSeconds.remainder(60);
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  PlaybackProgress copyWith({
    Duration? position,
    Duration? bufferedPosition,
    Duration? duration,
  }) {
    return PlaybackProgress(
      position: position ?? this.position,
      bufferedPosition: bufferedPosition ?? this.bufferedPosition,
      duration: duration ?? this.duration,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PlaybackProgress &&
        other.position == position &&
        other.bufferedPosition == bufferedPosition &&
        other.duration == duration;
  }

  @override
  int get hashCode => Object.hash(position, bufferedPosition, duration);
}

/// Manages a [ValueNotifier] of [PlaybackProgress] with deduplicated updates.
class PlaybackProgressController {
  final ValueNotifier<PlaybackProgress> _notifier =
      ValueNotifier<PlaybackProgress>(PlaybackProgress.zero);

  ValueListenable<PlaybackProgress> get listenable => _notifier;
  PlaybackProgress get current => _notifier.value;

  void updatePosition(Duration position) {
    final prev = _notifier.value;
    if (prev.position == position) return;
    _notifier.value = prev.copyWith(position: position);
  }

  void updateBuffered(Duration bufferedPosition) {
    final prev = _notifier.value;
    if (prev.bufferedPosition == bufferedPosition) return;
    _notifier.value = prev.copyWith(bufferedPosition: bufferedPosition);
  }

  void updateDuration(Duration duration) {
    final prev = _notifier.value;
    if (prev.duration == duration) return;
    _notifier.value = prev.copyWith(duration: duration);
  }

  void reset() {
    if (_notifier.value == PlaybackProgress.zero) return;
    _notifier.value = PlaybackProgress.zero;
  }

  void dispose() {
    _notifier.dispose();
  }
}
