import 'dart:math' as math;

import '../../../../domain/entities/song.dart';
import '../player_event.dart';

/// Result of a queue mutation on [PlayerQueueController].
class QueueMutationResult {
  final List<Song> queue;
  final List<Song> originalQueue;
  final int queueIndex;

  const QueueMutationResult({
    required this.queue,
    required this.originalQueue,
    required this.queueIndex,
  });
}

/// Result of removing an item from the queue.
class QueueRemovalResult {
  final List<Song> queue;
  final List<Song> originalQueue;
  final int queueIndex;
  final bool removedActiveTrack;
  final bool queueEmpty;

  const QueueRemovalResult({
    required this.queue,
    required this.originalQueue,
    required this.queueIndex,
    required this.removedActiveTrack,
    required this.queueEmpty,
  });
}

/// Result of merging recommendation candidates into the queue.
class RecommendationMergeResult {
  final List<Song> queue;
  final List<Song> addedSongs;

  const RecommendationMergeResult({
    required this.queue,
    required this.addedSongs,
  });
}

/// Pure, side-effect-free queue operations extracted from [PlayerBloc].
class PlayerQueueController {
  const PlayerQueueController();

  QueueMutationResult enableShuffle({
    required List<Song> queue,
    required List<Song> originalQueue,
    required int queueIndex,
    Song? currentSong,
    math.Random? random,
  }) {
    final original = List<Song>.from(
      originalQueue.isNotEmpty ? originalQueue : queue,
    );
    final shuffled = List<Song>.from(queue);

    if (currentSong != null && queueIndex >= 0 && queueIndex < shuffled.length) {
      final activeSong = shuffled.removeAt(queueIndex);
      shuffled.shuffle(random);
      shuffled.insert(0, activeSong);
      return QueueMutationResult(
        queue: shuffled,
        originalQueue: original,
        queueIndex: 0,
      );
    }

    shuffled.shuffle(random);
    return QueueMutationResult(
      queue: shuffled,
      originalQueue: original,
      queueIndex: queueIndex,
    );
  }

  QueueMutationResult disableShuffle({
    required List<Song> queue,
    required List<Song> originalQueue,
    required int queueIndex,
    Song? currentSong,
  }) {
    final restored = List<Song>.from(
      originalQueue.isNotEmpty ? originalQueue : queue,
    );
    var originalIndex = -1;
    if (currentSong != null) {
      originalIndex = restored.indexWhere(
        (s) => s.playableId == currentSong.playableId,
      );
    }
    if (originalIndex == -1) {
      originalIndex = queueIndex.clamp(
        0,
        (restored.length - 1).clamp(0, 999999),
      );
    }
    return QueueMutationResult(
      queue: restored,
      originalQueue: restored,
      queueIndex: originalIndex,
    );
  }

  QueueMutationResult addToQueue({
    required List<Song> queue,
    required List<Song> originalQueue,
    required int queueIndex,
    required Song song,
    required bool playNext,
  }) {
    final updatedQueue = List<Song>.from(queue);
    final updatedOriginal = List<Song>.from(
      originalQueue.isNotEmpty ? originalQueue : queue,
    );
    if (playNext) {
      final insertIndex = (queueIndex + 1).clamp(0, updatedQueue.length);
      updatedQueue.insert(insertIndex, song);
      updatedOriginal.add(song);
    } else {
      updatedQueue.add(song);
      updatedOriginal.add(song);
    }
    return QueueMutationResult(
      queue: updatedQueue,
      originalQueue: updatedOriginal,
      queueIndex: queueIndex,
    );
  }

  QueueRemovalResult? removeFromQueue({
    required List<Song> queue,
    required List<Song> originalQueue,
    required int queueIndex,
    required int removeIndex,
  }) {
    if (removeIndex < 0 || removeIndex >= queue.length) return null;

    final removedSong = queue[removeIndex];
    final updatedQueue = List<Song>.from(queue)..removeAt(removeIndex);
    final updatedOriginal = List<Song>.from(
      originalQueue.isNotEmpty ? originalQueue : queue,
    );
    final origIdx = updatedOriginal.indexWhere(
      (s) => s.playableId == removedSong.playableId,
    );
    if (origIdx != -1) {
      updatedOriginal.removeAt(origIdx);
    }

    var newIndex = queueIndex;
    var removedActiveTrack = false;

    if (removeIndex < queueIndex) {
      newIndex--;
    } else if (removeIndex == queueIndex) {
      removedActiveTrack = true;
      if (updatedQueue.isEmpty) {
        return const QueueRemovalResult(
          queue: [],
          originalQueue: [],
          queueIndex: 0,
          removedActiveTrack: true,
          queueEmpty: true,
        );
      }
      if (newIndex >= updatedQueue.length) {
        newIndex = updatedQueue.length - 1;
      }
    }

    if (updatedQueue.isNotEmpty && newIndex >= updatedQueue.length) {
      newIndex = updatedQueue.length - 1;
    }

    return QueueRemovalResult(
      queue: updatedQueue,
      originalQueue: updatedOriginal,
      queueIndex: newIndex,
      removedActiveTrack: removedActiveTrack,
      queueEmpty: false,
    );
  }

  QueueMutationResult? reorderQueue({
    required List<Song> queue,
    required List<Song> originalQueue,
    required int queueIndex,
    required int oldIndex,
    required int newIndex,
  }) {
    if (oldIndex < 0 ||
        oldIndex >= queue.length ||
        newIndex < 0 ||
        newIndex >= queue.length ||
        oldIndex == newIndex) {
      return null;
    }

    final updatedQueue = List<Song>.from(queue);
    final song = updatedQueue.removeAt(oldIndex);
    updatedQueue.insert(newIndex, song);

    var adjustedIndex = queueIndex;
    if (queueIndex == oldIndex) {
      adjustedIndex = newIndex;
    } else if (oldIndex < queueIndex && newIndex >= queueIndex) {
      adjustedIndex--;
    } else if (oldIndex > queueIndex && newIndex <= queueIndex) {
      adjustedIndex++;
    }

    return QueueMutationResult(
      queue: updatedQueue,
      originalQueue: originalQueue,
      queueIndex: adjustedIndex,
    );
  }

  RecommendationMergeResult mergeRecommendations({
    required List<Song> queue,
    required List<Song> candidates,
    int maxQueueLength = 50,
  }) {
    final availableCapacity = maxQueueLength - queue.length;
    if (availableCapacity <= 0) {
      return RecommendationMergeResult(queue: queue, addedSongs: const []);
    }

    final uniqueSongs = <Song>[];
    final seenKeys = queue
        .map(
          (s) =>
              '${s.title.toLowerCase().trim()}|${s.artist.toLowerCase().trim()}',
        )
        .toSet();
    final seenIds = queue
        .map((s) => s.playableId)
        .where((id) => id.isNotEmpty)
        .toSet();

    for (final song in candidates) {
      if (uniqueSongs.length >= availableCapacity) break;
      final key =
          '${song.title.toLowerCase().trim()}|${song.artist.toLowerCase().trim()}';
      if (seenKeys.contains(key)) continue;
      if (song.playableId.isNotEmpty && !seenIds.add(song.playableId)) continue;
      seenKeys.add(key);
      uniqueSongs.add(song);
    }

    if (uniqueSongs.isEmpty) {
      return RecommendationMergeResult(queue: queue, addedSongs: const []);
    }

    return RecommendationMergeResult(
      queue: [...queue, ...uniqueSongs],
      addedSongs: uniqueSongs,
    );
  }

  int? resolveNextIndex({
    required List<Song> queue,
    required int queueIndex,
    required RepeatMode repeatMode,
    required bool isOffline,
    required bool Function(String playableId) isDownloaded,
  }) {
    if (queue.isEmpty) return null;

    if (queueIndex + 1 < queue.length) {
      var nextIndex = queueIndex + 1;
      if (isOffline) {
        var found = -1;
        for (var i = queueIndex + 1; i < queue.length; i++) {
          if (isDownloaded(queue[i].playableId)) {
            found = i;
            break;
          }
        }
        if (found != -1) {
          nextIndex = found;
        } else if (repeatMode == RepeatMode.all) {
          for (var i = 0; i < queue.length; i++) {
            if (isDownloaded(queue[i].playableId)) {
              found = i;
              break;
            }
          }
          if (found != -1) nextIndex = found;
        }
      }
      return nextIndex;
    }

    if (repeatMode == RepeatMode.all) {
      return 0;
    }
    return null;
  }

  int? resolvePreviousIndex({
    required List<Song> queue,
    required int queueIndex,
    required RepeatMode repeatMode,
    required bool isOffline,
    required bool Function(String playableId) isDownloaded,
  }) {
    if (queue.isEmpty) return null;

    if (queueIndex > 0) {
      var prevIndex = queueIndex - 1;
      if (isOffline) {
        var found = -1;
        for (var i = queueIndex - 1; i >= 0; i--) {
          if (isDownloaded(queue[i].playableId)) {
            found = i;
            break;
          }
        }
        if (found != -1) prevIndex = found;
      }
      return prevIndex;
    }

    if (repeatMode == RepeatMode.all) {
      return queue.length - 1;
    }
    return null;
  }

  int? blocIndexForNativeIndex({
    required List<Song> queue,
    required int nativeIndex,
    required String? mediaId,
  }) {
    if (nativeIndex < 0) return null;
    if (mediaId == null) {
      return (nativeIndex < queue.length) ? nativeIndex : null;
    }
    if (nativeIndex < queue.length && queue[nativeIndex].playableId == mediaId) {
      return nativeIndex;
    }
    for (var offset = 1; offset < queue.length; offset++) {
      final forward = nativeIndex + offset;
      if (forward < queue.length && queue[forward].playableId == mediaId) {
        return forward;
      }
      final backward = nativeIndex - offset;
      if (backward >= 0 && queue[backward].playableId == mediaId) {
        return backward;
      }
    }
    return null;
  }

  bool isNativeQueueInSync({
    required List<Song> queue,
    required List<String?> nativeMediaIds,
  }) {
    if (nativeMediaIds.length != queue.length) return false;
    for (var i = 0; i < queue.length; i++) {
      if (nativeMediaIds[i] != queue[i].playableId) return false;
    }
    return true;
  }
}
