import 'dart:async';

import '../../../../core/services/recommendation_service.dart';
import '../../../../core/services/settings_service.dart';
import '../../../../domain/entities/song.dart';
import '../../../../domain/repositories/repositories.dart';
import '../player_event.dart';

/// Coordinates autoplay recommendation top-ups and repository fallbacks.
class PlayerRecommendationController {
  static const int recommendTopUpRemaining = 3;
  static const int recommendationBatchSize = 10;

  final RecommendationService? _recommendationService;
  final MusicRepository _musicRepository;
  final SettingsService _settingsService;

  bool _isFetching = false;
  String? _lastSeedSongId;
  int _generation = 0;
  Timer? _timer;

  PlayerRecommendationController({
    required RecommendationService? recommendationService,
    required MusicRepository musicRepository,
    required SettingsService settingsService,
  }) : _recommendationService = recommendationService,
       _musicRepository = musicRepository,
       _settingsService = settingsService;

  void resetForNewTrack() {
    _lastSeedSongId = null;
  }

  void cancelPending() {
    _timer?.cancel();
    _timer = null;
    _generation++;
  }

  void maybeScheduleTopUp({
    required Song? currentSong,
    required int queueIndex,
    required int queueLength,
    required bool autoPlay,
    required RepeatMode repeatMode,
    required bool Function() isClosed,
    required Song? Function() currentSongGetter,
    required void Function(List<Song> songs) onRecommendations,
    void Function(String message)? log,
  }) {
    if (_isFetching || _recommendationService == null) return;
    if (currentSong == null || queueLength == 0) return;
    if (!autoPlay || !_settingsService.autoPlay) return;
    if (repeatMode != RepeatMode.off) return;
    if (queueLength >= 50) return;

    final songsRemaining = queueLength - queueIndex - 1;
    if (songsRemaining >= recommendTopUpRemaining ||
        _lastSeedSongId == currentSong.playableId) {
      return;
    }

    log?.call(
      'Only $songsRemaining songs remaining after "${currentSong.title}", adding recommendations',
    );
    _lastSeedSongId = currentSong.playableId;
    final requestGen = ++_generation;

    final delay = songsRemaining == 0
        ? Duration.zero
        : const Duration(milliseconds: 500);

    _timer?.cancel();
    _timer = Timer(delay, () async {
      if (isClosed() ||
          requestGen != _generation ||
          currentSongGetter()?.playableId != currentSong.playableId) {
        return;
      }

      log?.call('Fetching recommendations for: ${currentSong.title}');
      await fetchAndAppend(
        currentSong,
        requestGen,
        isClosed: isClosed,
        onRecommendations: onRecommendations,
        log: log,
      );
    });
  }

  Future<void> fetchAndAppend(
    Song seedSong,
    int requestGen, {
    required bool Function() isClosed,
    required void Function(List<Song> songs) onRecommendations,
    void Function(String message)? log,
  }) async {
    final recommendationService = _recommendationService;
    if (recommendationService == null || _isFetching) return;

    _isFetching = true;
    try {
      final recommendations = await recommendationService
          .getRecommendations(
            currentSong: seedSong,
            limit: recommendationBatchSize,
          )
          .timeout(const Duration(seconds: 15));

      if (isClosed() || requestGen != _generation) return;

      if (recommendations.isNotEmpty) {
        onRecommendations(recommendations);
        return;
      }

      log?.call('RecommendationService returned 0, trying repository fallback');
      final fallback = await _musicRepository
          .getRecommendations(
            limit: recommendationBatchSize,
          )
          .timeout(const Duration(seconds: 15));

      if (isClosed() || requestGen != _generation) return;

      fallback.fold(
        (failure) => log?.call(
          'Repository recommendation fallback failed: ${failure.message}',
        ),
        (songs) {
          if (!isClosed() && songs.isNotEmpty && requestGen == _generation) {
            log?.call(
              'Repository recommendation fallback returned ${songs.length} songs',
            );
            onRecommendations(songs);
          }
        },
      );
    } catch (e) {
      log?.call('✗ Error adding recommendations: $e');
    } finally {
      _isFetching = false;
    }
  }

  void dispose() {
    cancelPending();
  }
}
