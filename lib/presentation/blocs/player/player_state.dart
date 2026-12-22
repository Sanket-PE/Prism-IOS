import 'package:equatable/equatable.dart';
import '../../../domain/entities/entities.dart';
import 'player_event.dart';

/// Player state status
enum PlayerStatus {
  initial,
  loading,
  ready,
  playing,
  paused,
  buffering,
  completed,
  error,
}

/// Granular loading stages during track startup
enum PlayerLoadingStage {
  none,
  resolving,
  buffering,
}

extension PlayerLoadingStageX on PlayerLoadingStage {
  String get displayLabel => switch (this) {
        PlayerLoadingStage.none => '',
        PlayerLoadingStage.resolving => 'Resolving audio stream…',
        PlayerLoadingStage.buffering => 'Buffering audio…',
      };
}

/// Represents the complete player state
class PlayerState extends Equatable {
  /// Current status of the player
  final PlayerStatus status;

  /// Currently playing song
  final Song? currentSong;

  /// Current playback position
  final Duration position;

  /// Buffered position
  final Duration bufferedPosition;

  /// Total duration of current song
  final Duration duration;

  /// Current volume (0.0 to 1.0)
  final double volume;

  /// Whether audio is muted
  final bool isMuted;

  /// Whether shuffle is enabled
  final bool isShuffleEnabled;

  /// Current repeat mode
  final RepeatMode repeatMode;

  /// Playback speed
  final double playbackSpeed;

  /// Current audio quality setting
  final AudioQuality audioQuality;

  /// Current stream info (bitrate, quality, codec, etc.)
  final StreamInfo? currentStreamInfo;

  /// Queue of songs
  final List<Song> queue;

  /// When the sleep timer will pause playback (null = no timer)
  final DateTime? sleepTimerEnd;

  /// Whether the sleep timer is waiting for track completion
  final bool sleepTimerEndOfTrack;

  /// Whether bedtime mode (gradual volume fade-out) is active for the current sleep timer
  final bool sleepTimerBedtimeMode;

  /// Original queue (before shuffle)
  final List<Song> originalQueue;

  /// Current index in queue
  final int queueIndex;

  /// Error message if status is error
  final String? errorMessage;

  /// Whether autoplay of recommendations is enabled
  final bool autoPlay;

  /// Whether current queue was restored from a previous session safely paused
  final bool isRestoredSession;

  /// Whether music video mode is active
  final bool isVideoMode;

  /// Video stream info (URL, codec, resolution) when video mode is active
  final StreamInfo? videoStreamInfo;

  /// Whether the video player is currently buffering
  final bool isVideoBuffering;

  /// Whether a track crossfade transition is actively occurring
  final bool isCrossfading;

  /// Granular loading stage (resolving stream vs buffering audio)
  final PlayerLoadingStage loadingStage;

  /// Transient notification message for user toasts/snackbars
  final String? playbackNotification;

  const PlayerState({
    this.status = PlayerStatus.initial,
    this.currentSong,
    this.position = Duration.zero,
    this.bufferedPosition = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 1.0,
    this.isMuted = false,
    this.isShuffleEnabled = false,
    this.repeatMode = RepeatMode.off,
    this.playbackSpeed = 1.0,
    this.audioQuality = AudioQuality.medium,
    this.currentStreamInfo,
    this.queue = const [],
    this.sleepTimerEnd,
    this.sleepTimerEndOfTrack = false,
    this.sleepTimerBedtimeMode = false,
    this.originalQueue = const [],
    this.queueIndex = 0,
    this.errorMessage,
    this.autoPlay = true,
    this.isRestoredSession = false,
    this.isVideoMode = false,
    this.videoStreamInfo,
    this.isVideoBuffering = false,
    this.isCrossfading = false,
    this.loadingStage = PlayerLoadingStage.none,
    this.playbackNotification,
  });

  /// Whether the player is currently resolving audio stream
  bool get isResolving => loadingStage == PlayerLoadingStage.resolving;

  /// Whether the player is currently buffering audio bytes
  bool get isBufferingAudio => loadingStage == PlayerLoadingStage.buffering;

  /// Whether the player is currently playing
  bool get isPlaying => status == PlayerStatus.playing;

  /// Whether the player is buffering
  bool get isBuffering => status == PlayerStatus.buffering;

  /// Whether the player is loading/buffering
  bool get isLoading =>
      status == PlayerStatus.loading || status == PlayerStatus.buffering;

  /// Whether there's a next song in queue
  bool get hasNext => queueIndex < queue.length - 1;

  /// Whether there's a previous song in queue
  bool get hasPrevious => queueIndex > 0;

  /// Whether skipping forward is actionable (standard queue progression or repeat all looping)
  bool get canSkipNext =>
      hasNext || (repeatMode == RepeatMode.all && queue.isNotEmpty);

  /// Whether skipping backward is actionable (standard previous, track restart, or repeat all looping)
  bool get canSkipPrevious =>
      hasPrevious ||
      position.inSeconds > 3 ||
      (repeatMode == RepeatMode.all && queue.isNotEmpty);

  /// Whether video playback is available for current track
  bool get hasVideoAvailable {
    final song = currentSong;
    if (song == null) return false;
    if (song.youtubeId != null && song.youtubeId!.isNotEmpty) return true;
    if (song.source == MusicSource.youtube && song.id.isNotEmpty) return true;
    if (currentStreamInfo?.streamProvenance?.contains('youtube') == true) return true;
    return false;
  }

  /// Progress as percentage (0.0 to 1.0)
  double get progress {
    if (duration.inMilliseconds <= 0) return 0.0;
    return (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }

  /// Buffered progress as percentage (0.0 to 1.0)
  double get bufferedProgress {
    if (duration.inMilliseconds <= 0) return 0.0;
    return (bufferedPosition.inMilliseconds / duration.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  /// Remaining time
  Duration get remaining {
    final diff = duration - position;
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Formatted position string (MM:SS)
  String get positionFormatted => _formatDuration(position);

  /// Formatted duration string (MM:SS)
  String get durationFormatted => _formatDuration(duration);

  /// Formatted remaining time string (MM:SS)
  String get remainingFormatted => _formatDuration(remaining);

  String _formatDuration(Duration d) {
    final safe = d.isNegative ? Duration.zero : d;
    final minutes = safe.inMinutes;
    final seconds = safe.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  /// Formatted provenance source label
  String get streamProvenanceLabel {
    if (currentSong?.source == MusicSource.local) return 'Offline';
    final provenance = currentStreamInfo?.streamProvenance;
    switch (provenance) {
      case 'jiosaavn_matched':
        return 'JioSaavn';
      case 'youtube_explode':
      case 'innertube':
        return 'YouTube';
      case 'piped_proxy':
        return 'Piped';
      case 'invidious_instance':
        return 'Invidious';
      default:
        if (currentSong?.source == MusicSource.jiosaavn) return 'JioSaavn';
        if (currentSong?.source == MusicSource.spotify) return 'Spotify Match';
        return 'YouTube';
    }
  }

  /// Formatted truthful audio quality tag (e.g. '320 kbps · MP4A', '160 kbps · OPUS')
  String? get streamFormatLabel {
    if (currentStreamInfo == null) return null;
    final bitrate = currentStreamInfo!.bitrate;
    final codec = currentStreamInfo!.codec.toUpperCase();
    if (bitrate > 0) {
      return '$bitrate kbps · $codec';
    }
    return codec.isNotEmpty ? codec : null;
  }

  /// Match confidence percentage (e.g. 96 for 0.96)
  int? get matchConfidencePercent {
    final conf = currentStreamInfo?.matchConfidence;
    if (conf == null) return null;
    return (conf * 100).round();
  }

  /// Whether current track was substituted via match confidence
  bool get isMatchedAlternative =>
      currentStreamInfo?.streamProvenance == 'jiosaavn_matched' &&
      matchConfidencePercent != null;

  PlayerState copyWith({
    PlayerStatus? status,
    Song? currentSong,
    bool clearCurrentSong = false,
    Duration? position,
    Duration? bufferedPosition,
    Duration? duration,
    double? volume,
    bool? isMuted,
    bool? isShuffleEnabled,
    RepeatMode? repeatMode,
    double? playbackSpeed,
    AudioQuality? audioQuality,
    StreamInfo? currentStreamInfo,
    bool clearCurrentStreamInfo = false,
    List<Song>? queue,
    List<Song>? originalQueue,
    int? queueIndex,
    String? errorMessage,
    bool clearErrorMessage = false,
    DateTime? sleepTimerEnd,
    bool? sleepTimerEndOfTrack,
    bool? sleepTimerBedtimeMode,
    bool clearSleepTimer = false,
    bool? autoPlay,
    bool? isRestoredSession,
    bool? isVideoMode,
    StreamInfo? videoStreamInfo,
    bool clearVideoStreamInfo = false,
    bool? isVideoBuffering,
    bool? isCrossfading,
    PlayerLoadingStage? loadingStage,
    String? playbackNotification,
    bool clearPlaybackNotification = false,
  }) {
    return PlayerState(
      status: status ?? this.status,
      currentSong: clearCurrentSong ? null : (currentSong ?? this.currentSong),
      position: position ?? this.position,
      bufferedPosition: bufferedPosition ?? this.bufferedPosition,
      duration: duration ?? this.duration,
      volume: volume ?? this.volume,
      isMuted: isMuted ?? this.isMuted,
      isShuffleEnabled: isShuffleEnabled ?? this.isShuffleEnabled,
      repeatMode: repeatMode ?? this.repeatMode,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      audioQuality: audioQuality ?? this.audioQuality,
      currentStreamInfo: clearCurrentStreamInfo
          ? null
          : (currentStreamInfo ?? this.currentStreamInfo),
      queue: queue ?? this.queue,
      originalQueue: originalQueue ?? this.originalQueue,
      queueIndex: queueIndex ?? this.queueIndex,
      errorMessage: clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      sleepTimerEnd:
          clearSleepTimer ? sleepTimerEnd : (sleepTimerEnd ?? this.sleepTimerEnd),
      sleepTimerEndOfTrack: sleepTimerEndOfTrack ??
          (clearSleepTimer ? false : this.sleepTimerEndOfTrack),
      sleepTimerBedtimeMode: sleepTimerBedtimeMode ??
          (clearSleepTimer ? false : this.sleepTimerBedtimeMode),
      autoPlay: autoPlay ?? this.autoPlay,
      isRestoredSession: isRestoredSession ?? this.isRestoredSession,
      isVideoMode: isVideoMode ?? this.isVideoMode,
      videoStreamInfo: clearVideoStreamInfo ? null : (videoStreamInfo ?? this.videoStreamInfo),
      isVideoBuffering: isVideoBuffering ?? this.isVideoBuffering,
      isCrossfading: isCrossfading ?? this.isCrossfading,
      loadingStage: loadingStage ?? this.loadingStage,
      playbackNotification: clearPlaybackNotification
          ? null
          : (playbackNotification ?? this.playbackNotification),
    );
  }

  @override
  List<Object?> get props => [
        status,
        currentSong,
        position,
        bufferedPosition,
        duration,
        volume,
        isMuted,
        isShuffleEnabled,
        repeatMode,
        playbackSpeed,
        audioQuality,
        currentStreamInfo,
        queue,
        sleepTimerEnd,
        sleepTimerEndOfTrack,
        sleepTimerBedtimeMode,
        originalQueue,
        queueIndex,
        errorMessage,
        autoPlay,
        isRestoredSession,
        isVideoMode,
        videoStreamInfo,
        isVideoBuffering,
        isCrossfading,
        loadingStage,
        playbackNotification,
      ];
}
