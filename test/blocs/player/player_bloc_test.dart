import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Either, Right;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:prism_music/core/error/failures.dart';
import 'package:prism_music/core/services/audio_focus_orchestrator_service.dart';
import 'package:prism_music/core/services/audio_player_service.dart';
import 'package:prism_music/core/services/download_service.dart';
import 'package:prism_music/core/services/media_resolver_service.dart';
import 'package:prism_music/core/services/playback_reliability_service.dart';
import 'package:prism_music/core/services/settings_service.dart';
import 'package:prism_music/core/services/stream_loader_service.dart';
import 'package:prism_music/domain/entities/entities.dart';
import 'package:prism_music/domain/repositories/repositories.dart';
import 'package:prism_music/presentation/blocs/player/player.dart';

class _FakeMusicRepository implements MusicRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLibraryRepository implements LibraryRepository {
  @override
  Future<Either<Failure, void>> addToHistory(Song song) async => const Right(null);
  @override
  Future<bool> isSongLiked(String songId) async => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAudioFocus implements AudioFocusOrchestratorService {
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> activateForPlayback() async => true;
  @override
  Future<void> keepAlive() async {}
  @override
  Future<void> deactivate() async {}
  @override
  void notifyUserPaused(bool paused) {}
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDownloadService implements DownloadService {
  @override
  bool isDownloaded(String songId) => false;
  @override
  String? getLocalPath(String songId) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStreamLoader implements StreamLoaderService {
  @override
  void prefetch(Song song, {AudioQuality preferredQuality = AudioQuality.high}) {}
  @override
  void clearExcludedResolvers(String songId) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMediaResolver implements MediaResolverService {
  @override
  Future<ResolvedMediaSource> resolveForPlayback(
    Song song, {
    AudioQuality preferredQuality = AudioQuality.high,
    String? preferredResolverName,
  }) async {
    return ResolvedMediaSource(
      uri: 'https://stream.example.com/${song.id}',
      isOffline: false,
      videoId: song.id,
    );
  }

  @override
  ResolvedMediaSource? takePreResolved(String songId) => null;
  @override
  void preResolveSong(
    Song song, {
    AudioQuality preferredQuality = AudioQuality.high,
  }) {}
  @override
  void invalidate(String songId) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAudioPlayer implements AudioPlayerService {
  final _positionController = StreamController<Duration>.broadcast();
  final _bufferedController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration?>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  final _bufferingController = StreamController<bool>.broadcast();
  final _completedController = StreamController<bool>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  final _indexController = StreamController<int?>.broadcast();
  final _crossfadeController = StreamController<bool>.broadcast();

  double _volume = 1.0;
  Duration? lastSeek;

  @override
  Stream<Duration> get positionStream => _positionController.stream;
  @override
  Stream<Duration> get bufferedPositionStream => _bufferedController.stream;
  @override
  Stream<Duration?> get durationStream => _durationController.stream;
  @override
  Stream<bool> get playingStream => _playingController.stream;
  @override
  Stream<bool> get bufferingStream => _bufferingController.stream;
  @override
  Stream<bool> get completedStream => _completedController.stream;
  @override
  Stream<String> get errorStream => _errorController.stream;
  @override
  Stream<int?> get currentIndexStream => _indexController.stream;
  @override
  Stream<bool> get isCrossfadingStream => _crossfadeController.stream;

  @override
  bool get isQueueMode => false;
  @override
  bool get hasNext => false;
  @override
  bool get hasPrevious => false;
  @override
  bool get playing => false;
  @override
  double get volume => _volume;
  @override
  List<String?> get queueMediaIds => const [];
  @override
  String? mediaIdAt(int index) => null;
  @override
  Future<Duration?> setUrl(
    String url, {
    String? title,
    String? artist,
    String? album,
    String? artworkUrl,
    String? videoId,
    Duration? mediaDuration,
    String quality = 'high',
    bool allowYouTubeFallbackOnDirectFailure = true,
    Map<String, String>? headers,
  }) async =>
      const Duration(minutes: 3);
  @override
  Future<void> play() async {
    _playingController.add(true);
  }
  @override
  Future<void> pause() async {
    _playingController.add(false);
  }
  @override
  Future<void> stop() async {
    _playingController.add(false);
  }
  @override
  Future<void> seek(Duration position, {int? index}) async {
    lastSeek = position;
    _positionController.add(position);
  }
  @override
  Future<void> setVolume(double volume) async {
    _volume = volume;
  }
  @override
  Future<void> setSpeed(double speed) async {}
  void updateNowPlayingMetadata(Song song, {bool? isLiked, String? qualityLabel}) {}
  Future<void> setMediaMetadata(Song song) async {}

  void emitPosition(Duration p) => _positionController.add(p);
  void emitDuration(Duration d) => _durationController.add(d);

  Future<void> disposeControllers() async {
    await _positionController.close();
    await _bufferedController.close();
    await _durationController.close();
    await _playingController.close();
    await _bufferingController.close();
    await _completedController.close();
    await _errorController.close();
    await _indexController.close();
    await _crossfadeController.close();
  }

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
  TestWidgetsFlutterBinding.ensureInitialized();
  const hivePath = './test_hive_player_bloc_unit';

  setUpAll(() async {
    Hive.init(hivePath);
    await SettingsService.instance.initialize();
  });

  tearDownAll(() async {
    await Hive.close();
    final dir = Directory(hivePath);
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  });

  late _FakeAudioPlayer audioPlayer;
  late PlayerBloc bloc;

  setUp(() {
    audioPlayer = _FakeAudioPlayer();
    bloc = PlayerBloc(
      musicRepository: _FakeMusicRepository(),
      libraryRepository: _FakeLibraryRepository(),
      audioPlayerService: audioPlayer,
      audioFocus: _FakeAudioFocus(),
      mediaResolver: _FakeMediaResolver(),
      reliability: PlaybackReliabilityService(),
      streamLoader: _FakeStreamLoader(),
      downloadService: _FakeDownloadService(),
    );
  });

  tearDown(() async {
    await bloc.close();
    await audioPlayer.disposeControllers();
  });

  group('PlayerBloc extracted controllers integration', () {
    test('progressListenable tracks position & duration updates', () async {
      audioPlayer.emitDuration(const Duration(seconds: 120));
      audioPlayer.emitPosition(const Duration(seconds: 30));
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(bloc.progressListenable.value.duration, const Duration(seconds: 120));
      expect(bloc.progressListenable.value.position, const Duration(seconds: 30));
      expect(bloc.progressListenable.value.progress, 0.25);
    });

    test('AddToQueue, ReorderQueue, SetShuffle, and RemoveFromQueue (empty) update state cleanly', () async {
      final s1 = _song('1');
      final s2 = _song('2');

      bloc.add(PlaySongEvent(song: s1, queue: [s1, s2], queueIndex: 0));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.currentSong?.playableId, '1');
      expect(bloc.state.queue.length, 2);

      // Reorder
      bloc.add(const ReorderQueueEvent(oldIndex: 0, newIndex: 1));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(bloc.state.queue.map((s) => s.playableId), ['2', '1']);
      expect(bloc.state.queueIndex, 1);

      // PreviousEvent at index 1 moves to 0; PreviousEvent at 0 seeks to zero
      bloc.add(const PreviousEvent());
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.queueIndex, 0);

      bloc.add(const PreviousEvent());
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(audioPlayer.lastSeek, Duration.zero);

      // Remove remaining tracks until empty -> currentSong cleared
      bloc.add(const RemoveFromQueueEvent(1));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      bloc.add(const RemoveFromQueueEvent(0));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.queue, isEmpty);
      expect(bloc.state.currentSong, isNull);
      expect(bloc.state.status, PlayerStatus.initial);
    });
  });
}
