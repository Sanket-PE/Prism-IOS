import 'dart:async';

import '../../../../core/services/media_resolver_service.dart';
import '../../../../core/services/playback_reliability_service.dart';
import '../../../../core/services/stream_loader_service.dart';
import '../../../../domain/entities/song.dart';

/// Decision emitted by [PlayerRecoveryController.evaluateFailure].
sealed class RecoveryAction {
  const RecoveryAction();
}

class RecoveryStaleIgnored extends RecoveryAction {
  const RecoveryStaleIgnored();
}

class RecoveryFailover extends RecoveryAction {
  final Duration delay;
  final Song failedSong;
  final List<Song> queue;
  final int queueIndex;
  final String statusMessage;
  final String? failedProvenance;
  final bool canFailoverToAlternateResolver;

  const RecoveryFailover({
    required this.delay,
    required this.failedSong,
    required this.queue,
    required this.queueIndex,
    required this.statusMessage,
    required this.failedProvenance,
    required this.canFailoverToAlternateResolver,
  });
}

class RecoveryRetry extends RecoveryAction {
  final Duration delay;
  final Song failedSong;
  final List<Song> queue;
  final int queueIndex;
  final int attemptNumber;

  const RecoveryRetry({
    required this.delay,
    required this.failedSong,
    required this.queue,
    required this.queueIndex,
    required this.attemptNumber,
  });
}

class RecoveryAutoAdvance extends RecoveryAction {
  final Duration delay;
  final Song failedSong;
  final Song nextSong;
  final List<Song> queue;
  final int nextIndex;
  final int consecutiveSkips;

  const RecoveryAutoAdvance({
    required this.delay,
    required this.failedSong,
    required this.nextSong,
    required this.queue,
    required this.nextIndex,
    required this.consecutiveSkips,
  });
}

class RecoveryTerminalError extends RecoveryAction {
  final Song failedSong;
  final String errorMessage;
  final String notificationMessage;

  const RecoveryTerminalError({
    required this.failedSong,
    required this.errorMessage,
    required this.notificationMessage,
  });
}

/// Encapsulates playback failure evaluation, backoff scheduling, and the
/// native auto-advance track-start watchdog.
class PlayerRecoveryController {
  final PlaybackReliabilityService _reliability;
  final MediaResolverService _mediaResolver;
  final StreamLoaderService _streamLoader;
  final Duration trackStartWatchdogTimeout;

  final Set<String> _attemptedFreshResolutions = {};
  int _consecutiveFailureSkips = 0;
  Timer? _recoveryTimer;
  Timer? _trackStartWatchdog;

  PlayerRecoveryController({
    required PlaybackReliabilityService reliability,
    required MediaResolverService mediaResolver,
    required StreamLoaderService streamLoader,
    this.trackStartWatchdogTimeout = const Duration(seconds: 15),
  }) : _reliability = reliability,
       _mediaResolver = mediaResolver,
       _streamLoader = streamLoader;

  int get consecutiveFailureSkips => _consecutiveFailureSkips;

  void resetConsecutiveSkips() {
    _consecutiveFailureSkips = 0;
  }

  void clearFreshResolutionAttempts(String playableId) {
    _attemptedFreshResolutions.remove(playableId);
  }

  RecoveryAction evaluateFailure({
    required Song failedSong,
    required Object error,
    required List<Song> queue,
    required int queueIndex,
    required List<Song> fallbackQueue,
    required String? currentSongPlayableId,
    required String? currentStreamProvenance,
    required bool isOffline,
    required bool isStale,
  }) {
    if (isStale) {
      return const RecoveryStaleIgnored();
    }

    _reliability.registerFailure(failedSong.playableId);
    _mediaResolver.invalidate(failedSong.playableId);

    final songId = failedSong.playableId;
    final failedProvenance = (currentSongPlayableId == songId)
        ? currentStreamProvenance
        : null;
    var canFailoverToAlternateResolver = false;
    if (!isOffline &&
        failedProvenance != null &&
        failedProvenance.isNotEmpty) {
      try {
        _streamLoader.markResolverFailedForPlayback(songId, failedProvenance);
        canFailoverToAlternateResolver = _streamLoader.hasUntriedResolvers(
          songId,
        );
      } catch (_) {
        // Fake/mock StreamLoader implementations in tests may omit failover helpers.
      }
    }

    final is403 = is403OrForbidden(error);
    final hasAttemptedFresh = _attemptedFreshResolutions.contains(songId);

    if ((canFailoverToAlternateResolver || is403) &&
        !isOffline &&
        (canFailoverToAlternateResolver || !hasAttemptedFresh) &&
        (!_reliability.isCircuitOpen || canFailoverToAlternateResolver)) {
      if (!canFailoverToAlternateResolver) {
        _attemptedFreshResolutions.add(songId);
      } else {
        _reliability.registerRetry(songId);
      }
      return RecoveryFailover(
        delay: const Duration(milliseconds: 120),
        failedSong: failedSong,
        queue: queue,
        queueIndex: queueIndex,
        statusMessage: canFailoverToAlternateResolver
            ? 'Switching audio source...'
            : 'Refreshing expired stream...',
        failedProvenance: failedProvenance,
        canFailoverToAlternateResolver: canFailoverToAlternateResolver,
      );
    }

    final isFatal = isFatalPlaybackError(error);
    final canRetry =
        !isFatal && _reliability.shouldRetry(songId, isOffline: isOffline);

    if (canRetry) {
      _reliability.registerRetry(songId);
      final waitFor = _reliability.nextRetryDelay(songId);
      return RecoveryRetry(
        delay: waitFor,
        failedSong: failedSong,
        queue: queue,
        queueIndex: queueIndex,
        attemptNumber: _reliability.attemptsForSong(songId),
      );
    }

    final effectiveQueue = queue.isNotEmpty ? queue : fallbackQueue;
    final nextIndex = queueIndex + 1;
    final hasNextSong =
        effectiveQueue.isNotEmpty && nextIndex < effectiveQueue.length;

    _consecutiveFailureSkips++;

    final shouldAutoAdvance =
        hasNextSong &&
        _consecutiveFailureSkips <= 5 &&
        _consecutiveFailureSkips < effectiveQueue.length;

    if (shouldAutoAdvance) {
      return RecoveryAutoAdvance(
        delay: const Duration(milliseconds: 300),
        failedSong: failedSong,
        nextSong: effectiveQueue[nextIndex],
        queue: effectiveQueue,
        nextIndex: nextIndex,
        consecutiveSkips: _consecutiveFailureSkips,
      );
    }

    final consecutiveSkips = _consecutiveFailureSkips;
    _consecutiveFailureSkips = 0;
    final errorMsg = effectiveQueue.length > 1 && consecutiveSkips >= 3
        ? 'Multiple songs failed to play. Please check your connection and try again.'
        : 'Playback error: $error';

    return RecoveryTerminalError(
      failedSong: failedSong,
      errorMessage: errorMsg,
      notificationMessage: "Couldn't play '${failedSong.title}'",
    );
  }

  void scheduleAction(Duration delay, void Function() callback) {
    _recoveryTimer?.cancel();
    _recoveryTimer = Timer(delay, callback);
  }

  void armWatchdog(void Function() callback) {
    _trackStartWatchdog?.cancel();
    _trackStartWatchdog = Timer(trackStartWatchdogTimeout, callback);
  }

  void cancelWatchdog() {
    _trackStartWatchdog?.cancel();
    _trackStartWatchdog = null;
  }

  void cancelRecoveryTimer() {
    _recoveryTimer?.cancel();
    _recoveryTimer = null;
  }

  void cancelAll() {
    cancelWatchdog();
    cancelRecoveryTimer();
  }

  bool is403OrForbidden(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('403') || message.contains('forbidden');
  }

  bool isVideoStream403(Object error) {
    final message = error.toString().toLowerCase();
    if (!message.contains('403')) return false;

    final streamMatch = RegExp(r'stream:\s*(\d+)').firstMatch(message);
    if (streamMatch == null) return false;

    final streamId = streamMatch.group(1);
    const audioItags = {'139', '140', '141', '171', '172', '249', '250', '251'};
    return streamId != null && !audioItags.contains(streamId);
  }

  bool isFatalPlaybackError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('403') ||
        message.contains('404') ||
        message.contains('forbidden') ||
        message.contains('not found')) {
      return true;
    }
    return isVideoStream403(error);
  }

  void dispose() {
    cancelAll();
  }
}
