import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/domain/entities/entities.dart';
import 'package:prism_music/presentation/blocs/player/controllers/playback_progress_controller.dart';
import 'package:prism_music/presentation/blocs/player/controllers/player_queue_controller.dart';
import 'package:prism_music/presentation/blocs/player/player_event.dart';

Song _song(String id, {String? title, String? artist}) {
  return Song(
    id: id,
    youtubeId: id,
    title: title ?? 'Track $id',
    artist: artist ?? 'Artist $id',
    duration: const Duration(minutes: 3),
    thumbnails: const Thumbnails(),
  );
}

void main() {
  const controller = PlayerQueueController();

  group('PlayerQueueController', () {
    test('enableShuffle keeps active track at index 0 and preserves originalQueue', () {
      final s1 = _song('1');
      final s2 = _song('2');
      final s3 = _song('3');
      final s4 = _song('4');

      final res = controller.enableShuffle(
        queue: [s1, s2, s3, s4],
        originalQueue: const [],
        queueIndex: 2,
        currentSong: s3,
        random: math.Random(42),
      );

      expect(res.queueIndex, 0);
      expect(res.queue.first.playableId, '3');
      expect(res.queue.length, 4);
      expect(res.originalQueue.map((s) => s.playableId), ['1', '2', '3', '4']);
    });

    test('disableShuffle restores originalQueue and resolves active track index', () {
      final s1 = _song('1');
      final s2 = _song('2');
      final s3 = _song('3');

      final res = controller.disableShuffle(
        queue: [s2, s3, s1],
        originalQueue: [s1, s2, s3],
        queueIndex: 0,
        currentSong: s2,
      );

      expect(res.queue.map((s) => s.playableId), ['1', '2', '3']);
      expect(res.queueIndex, 1);
    });

    test('addToQueue appends or inserts next properly', () {
      final s1 = _song('1');
      final s2 = _song('2');
      final s3 = _song('3');

      final nextRes = controller.addToQueue(
        queue: [s1, s2],
        originalQueue: [s1, s2],
        queueIndex: 0,
        song: s3,
        playNext: true,
      );
      expect(nextRes.queue.map((s) => s.playableId), ['1', '3', '2']);

      final appendRes = controller.addToQueue(
        queue: [s1, s2],
        originalQueue: [s1, s2],
        queueIndex: 0,
        song: s3,
        playNext: false,
      );
      expect(appendRes.queue.map((s) => s.playableId), ['1', '2', '3']);
    });

    test('removeFromQueue adjusts index when removing before/at/last active track', () {
      final s1 = _song('1');
      final s2 = _song('2');
      final s3 = _song('3');

      // Remove before active -> decrements queueIndex
      final before = controller.removeFromQueue(
        queue: [s1, s2, s3],
        originalQueue: [s1, s2, s3],
        queueIndex: 2,
        removeIndex: 0,
      )!;
      expect(before.removedActiveTrack, isFalse);
      expect(before.queueIndex, 1);
      expect(before.queue.map((s) => s.playableId), ['2', '3']);

      // Remove active at last slot -> clamps to new last index
      final atLast = controller.removeFromQueue(
        queue: [s1, s2, s3],
        originalQueue: [s1, s2, s3],
        queueIndex: 2,
        removeIndex: 2,
      )!;
      expect(atLast.removedActiveTrack, isTrue);
      expect(atLast.queueEmpty, isFalse);
      expect(atLast.queueIndex, 1);

      // Remove only track -> queueEmpty = true
      final only = controller.removeFromQueue(
        queue: [s1],
        originalQueue: [s1],
        queueIndex: 0,
        removeIndex: 0,
      )!;
      expect(only.removedActiveTrack, isTrue);
      expect(only.queueEmpty, isTrue);
    });

    test('reorderQueue updates active queueIndex across moves', () {
      final q = [_song('1'), _song('2'), _song('3'), _song('4')];

      // Move active track (1 -> 3)
      final r1 = controller.reorderQueue(
        queue: q,
        originalQueue: q,
        queueIndex: 1,
        oldIndex: 1,
        newIndex: 3,
      )!;
      expect(r1.queueIndex, 3);
      expect(r1.queue.map((s) => s.playableId), ['1', '3', '4', '2']);

      // Move track from after active to before active (3 -> 0)
      final r2 = controller.reorderQueue(
        queue: q,
        originalQueue: q,
        queueIndex: 1,
        oldIndex: 3,
        newIndex: 0,
      )!;
      expect(r2.queueIndex, 2);
    });

    test('mergeRecommendations deduplicates by title+artist and playableId and caps at 50', () {
      final existing = [
        _song('1', title: 'Hello', artist: 'Adele'),
        _song('2', title: 'World', artist: 'Band'),
      ];
      final candidates = [
        _song('x1', title: ' hello ', artist: 'ADELE'), // duplicate metadata
        _song('2', title: 'Different', artist: 'Other'), // duplicate playableId
        _song('3', title: 'Fresh', artist: 'New'),
      ];

      final merged = controller.mergeRecommendations(
        queue: existing,
        candidates: candidates,
      );

      expect(merged.addedSongs.map((s) => s.playableId), ['3']);
      expect(merged.queue.length, 3);
    });

    test('resolveNextIndex & resolvePreviousIndex handle offline and repeatAll', () {
      final q = [_song('1'), _song('2'), _song('3')];
      final downloaded = {'1', '3'};

      expect(
        controller.resolveNextIndex(
          queue: q,
          queueIndex: 0,
          repeatMode: RepeatMode.off,
          isOffline: true,
          isDownloaded: downloaded.contains,
        ),
        2,
      );

      expect(
        controller.resolveNextIndex(
          queue: q,
          queueIndex: 2,
          repeatMode: RepeatMode.all,
          isOffline: false,
          isDownloaded: downloaded.contains,
        ),
        0,
      );

      expect(
        controller.resolvePreviousIndex(
          queue: q,
          queueIndex: 0,
          repeatMode: RepeatMode.all,
          isOffline: false,
          isDownloaded: downloaded.contains,
        ),
        2,
      );
    });

    test('blocIndexForNativeIndex resolves positional and drifted indices', () {
      final q = [_song('a'), _song('b'), _song('c'), _song('b')];

      expect(
        controller.blocIndexForNativeIndex(
          queue: q,
          nativeIndex: 1,
          mediaId: 'b',
        ),
        1,
      );

      // Drifted: native index 2 reports 'b' -> nearest match forward is 3
      expect(
        controller.blocIndexForNativeIndex(
          queue: q,
          nativeIndex: 2,
          mediaId: 'b',
        ),
        3,
      );

      expect(
        controller.isNativeQueueInSync(
          queue: q,
          nativeMediaIds: ['a', 'b', 'c', 'b'],
        ),
        isTrue,
      );
      expect(
        controller.isNativeQueueInSync(
          queue: q,
          nativeMediaIds: ['a', 'c', 'b'],
        ),
        isFalse,
      );
    });
  });

  group('PlaybackProgressController', () {
    test('clamps progress, deduplicates identical updates, and resets', () {
      final progressController = PlaybackProgressController();
      var notifications = 0;
      progressController.listenable.addListener(() => notifications++);

      progressController.updateDuration(const Duration(seconds: 100));
      progressController.updatePosition(const Duration(seconds: 25));
      progressController.updatePosition(const Duration(seconds: 25)); // deduped
      progressController.updateBuffered(const Duration(seconds: 150)); // > dur

      expect(notifications, 3);
      expect(progressController.current.progress, 0.25);
      expect(progressController.current.bufferedProgress, 1.0);
      expect(progressController.current.remaining, const Duration(seconds: 75));

      progressController.reset();
      expect(progressController.current, PlaybackProgress.zero);
      progressController.dispose();
    });
  });
}
