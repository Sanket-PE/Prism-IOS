import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/services/media_resolver_service.dart';
import 'package:prism_music/core/services/playback_reliability_service.dart';
import 'package:prism_music/core/services/stream_loader_service.dart';
import 'package:prism_music/domain/entities/entities.dart';
import 'package:prism_music/presentation/blocs/player/controllers/player_recovery_controller.dart';

class _FakeMediaResolverService implements MediaResolverService {
  final List<String> invalidated = [];
  @override
  void invalidate(String songId) => invalidated.add(songId);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStreamLoaderService implements StreamLoaderService {
  bool untried = false;
  final List<String> markedFailed = [];

  @override
  void markResolverFailedForPlayback(String songId, String? provenance) {
    markedFailed.add('$songId:$provenance');
  }

  @override
  bool hasUntriedResolvers(String songId) => untried;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Song _song(String id) => Song(
  id: id,
  youtubeId: id,
  title: 'Song $id',
  artist: 'Artist $id',
  duration: const Duration(minutes: 3),
  thumbnails: const Thumbnails(),
);

void main() {
  late PlaybackReliabilityService reliability;
  late _FakeMediaResolverService mediaResolver;
  late _FakeStreamLoaderService streamLoader;
  late PlayerRecoveryController controller;

  setUp(() {
    reliability = PlaybackReliabilityService();
    mediaResolver = _FakeMediaResolverService();
    streamLoader = _FakeStreamLoaderService();
    controller = PlayerRecoveryController(
      reliability: reliability,
      mediaResolver: mediaResolver,
      streamLoader: streamLoader,
      trackStartWatchdogTimeout: const Duration(milliseconds: 50),
    );
  });

  tearDown(() {
    controller.dispose();
  });

  group('PlayerRecoveryController', () {
    test('returns RecoveryStaleIgnored when isStale is true', () {
      final s1 = _song('1');
      final action = controller.evaluateFailure(
        failedSong: s1,
        error: Exception('network'),
        queue: [s1],
        queueIndex: 0,
        fallbackQueue: [s1],
        currentSongPlayableId: s1.playableId,
        currentStreamProvenance: null,
        isOffline: false,
        isStale: true,
      );

      expect(action, isA<RecoveryStaleIgnored>());
      expect(mediaResolver.invalidated, isEmpty);
      expect(reliability.isCircuitOpen, isFalse);
    });

    test('triggers RecoveryFailover when untried resolver exists', () {
      final s1 = _song('1');
      streamLoader.untried = true;

      final action = controller.evaluateFailure(
        failedSong: s1,
        error: Exception('codec error'),
        queue: [s1],
        queueIndex: 0,
        fallbackQueue: [s1],
        currentSongPlayableId: s1.playableId,
        currentStreamProvenance: 'jiosaavn',
        isOffline: false,
        isStale: false,
      );

      expect(action, isA<RecoveryFailover>());
      final failover = action as RecoveryFailover;
      expect(failover.canFailoverToAlternateResolver, isTrue);
      expect(failover.statusMessage, 'Switching audio source...');
      expect(streamLoader.markedFailed, contains('1:jiosaavn'));
    });

    test('triggers RecoveryRetry on transient errors while retry budget remains', () {
      final s1 = _song('1');

      final action = controller.evaluateFailure(
        failedSong: s1,
        error: Exception('SocketException: connection reset'),
        queue: [s1],
        queueIndex: 0,
        fallbackQueue: [s1],
        currentSongPlayableId: s1.playableId,
        currentStreamProvenance: null,
        isOffline: false,
        isStale: false,
      );

      expect(action, isA<RecoveryRetry>());
      final retry = action as RecoveryRetry;
      expect(retry.attemptNumber, 1);
    });

    test('triggers RecoveryAutoAdvance on fatal 404 when next track exists', () {
      final s1 = _song('1');
      final s2 = _song('2');

      final action = controller.evaluateFailure(
        failedSong: s1,
        error: Exception('404 Not Found'),
        queue: [s1, s2],
        queueIndex: 0,
        fallbackQueue: [s1, s2],
        currentSongPlayableId: s1.playableId,
        currentStreamProvenance: null,
        isOffline: false,
        isStale: false,
      );

      expect(action, isA<RecoveryAutoAdvance>());
      final advance = action as RecoveryAutoAdvance;
      expect(advance.nextSong.playableId, '2');
      expect(advance.nextIndex, 1);
      expect(advance.consecutiveSkips, 1);
    });

    test('returns RecoveryTerminalError when no next track exists', () {
      final s1 = _song('1');

      final action = controller.evaluateFailure(
        failedSong: s1,
        error: Exception('404 Not Found'),
        queue: [s1],
        queueIndex: 0,
        fallbackQueue: [s1],
        currentSongPlayableId: s1.playableId,
        currentStreamProvenance: null,
        isOffline: false,
        isStale: false,
      );

      expect(action, isA<RecoveryTerminalError>());
      expect(controller.consecutiveFailureSkips, 0);
    });

    test('isVideoStream403 distinguishes video itags from audio itags', () {
      expect(controller.isVideoStream403('HTTP 403 stream: 137'), isTrue);
      expect(controller.isVideoStream403('HTTP 403 stream: 140'), isFalse);
      expect(controller.isVideoStream403('HTTP 403 stream: 251'), isFalse);
    });

    test('armWatchdog fires after timeout and cancelAll prevents firing', () async {
      var fired = 0;
      controller.armWatchdog(() => fired++);
      controller.cancelAll();
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(fired, 0);

      controller.armWatchdog(() => fired++);
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(fired, 1);
    });
  });
}
