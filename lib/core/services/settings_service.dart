import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../utils/logger.dart';
import '../utils/path_safety.dart';

/// Country information for music region selection
class CountryInfo {
  final String code;
  final String name;
  final String flag;

  const CountryInfo({
    required this.code,
    required this.name,
    required this.flag,
  });
}

/// List of supported countries for music recommendations
const List<CountryInfo> supportedCountries = [
  CountryInfo(code: 'US', name: 'United States', flag: '🇺🇸'),
  CountryInfo(code: 'GB', name: 'United Kingdom', flag: '🇬🇧'),
  CountryInfo(code: 'IN', name: 'India', flag: '🇮🇳'),
  CountryInfo(code: 'CA', name: 'Canada', flag: '🇨🇦'),
  CountryInfo(code: 'AU', name: 'Australia', flag: '🇦🇺'),
  CountryInfo(code: 'DE', name: 'Germany', flag: '🇩🇪'),
  CountryInfo(code: 'FR', name: 'France', flag: '🇫🇷'),
  CountryInfo(code: 'JP', name: 'Japan', flag: '🇯🇵'),
  CountryInfo(code: 'KR', name: 'South Korea', flag: '🇰🇷'),
  CountryInfo(code: 'BR', name: 'Brazil', flag: '🇧🇷'),
  CountryInfo(code: 'MX', name: 'Mexico', flag: '🇲🇽'),
  CountryInfo(code: 'ES', name: 'Spain', flag: '🇪🇸'),
  CountryInfo(code: 'IT', name: 'Italy', flag: '🇮🇹'),
  CountryInfo(code: 'NL', name: 'Netherlands', flag: '🇳🇱'),
  CountryInfo(code: 'SE', name: 'Sweden', flag: '🇸🇪'),
  CountryInfo(code: 'NO', name: 'Norway', flag: '🇳🇴'),
  CountryInfo(code: 'RU', name: 'Russia', flag: '🇷🇺'),
  CountryInfo(code: 'PL', name: 'Poland', flag: '🇵🇱'),
  CountryInfo(code: 'TR', name: 'Turkey', flag: '🇹🇷'),
  CountryInfo(code: 'ID', name: 'Indonesia', flag: '🇮🇩'),
  CountryInfo(code: 'PH', name: 'Philippines', flag: '🇵🇭'),
  CountryInfo(code: 'TH', name: 'Thailand', flag: '🇹🇭'),
  CountryInfo(code: 'VN', name: 'Vietnam', flag: '🇻🇳'),
  CountryInfo(code: 'MY', name: 'Malaysia', flag: '🇲🇾'),
  CountryInfo(code: 'SG', name: 'Singapore', flag: '🇸🇬'),
  CountryInfo(code: 'ZA', name: 'South Africa', flag: '🇿🇦'),
  CountryInfo(code: 'EG', name: 'Egypt', flag: '🇪🇬'),
  CountryInfo(code: 'NG', name: 'Nigeria', flag: '🇳🇬'),
  CountryInfo(code: 'AE', name: 'United Arab Emirates', flag: '🇦🇪'),
  CountryInfo(code: 'SA', name: 'Saudi Arabia', flag: '🇸🇦'),
  CountryInfo(code: 'PK', name: 'Pakistan', flag: '🇵🇰'),
  CountryInfo(code: 'BD', name: 'Bangladesh', flag: '🇧🇩'),
  CountryInfo(code: 'AR', name: 'Argentina', flag: '🇦🇷'),
  CountryInfo(code: 'CL', name: 'Chile', flag: '🇨🇱'),
  CountryInfo(code: 'CO', name: 'Colombia', flag: '🇨🇴'),
  CountryInfo(code: 'NZ', name: 'New Zealand', flag: '🇳🇿'),
  CountryInfo(code: 'IE', name: 'Ireland', flag: '🇮🇪'),
  CountryInfo(code: 'PT', name: 'Portugal', flag: '🇵🇹'),
  CountryInfo(code: 'BE', name: 'Belgium', flag: '🇧🇪'),
  CountryInfo(code: 'AT', name: 'Austria', flag: '🇦🇹'),
  CountryInfo(code: 'CH', name: 'Switzerland', flag: '🇨🇭'),
];

/// Available layouts for the full screen player
enum PlayerUiStyle {
  classic,
  modern,
  vinyl,
  glass,
  fullBleed,
  studio,
  karaoke,
  canvas,
  cassette,
}

extension PlayerUiStyleX on PlayerUiStyle {
  /// The 6 flagship player layouts shown in Settings.
  /// Retired layouts (`classic`, `canvas`, `cassette`) automatically migrate in [fromValue].
  static const List<PlayerUiStyle> flagshipStyles = [
    PlayerUiStyle.modern,
    PlayerUiStyle.vinyl,
    PlayerUiStyle.fullBleed,
    PlayerUiStyle.glass,
    PlayerUiStyle.studio,
    PlayerUiStyle.karaoke,
  ];

  String get label => switch (this) {
        PlayerUiStyle.classic => 'Modern',
        PlayerUiStyle.modern => 'Modern',
        PlayerUiStyle.vinyl => 'Vinyl Turntable',
        PlayerUiStyle.glass => 'Frosted Glass',
        PlayerUiStyle.fullBleed => 'Full Bleed',
        PlayerUiStyle.studio => 'Studio Reference',
        PlayerUiStyle.karaoke => 'Karaoke Sing',
        PlayerUiStyle.canvas => 'Full Bleed',
        PlayerUiStyle.cassette => 'Vinyl Turntable',
      };

  static PlayerUiStyle fromValue(String? value) {
    return switch (value) {
      'classic' => PlayerUiStyle.modern,
      'canvas' => PlayerUiStyle.fullBleed,
      'cassette' => PlayerUiStyle.vinyl,
      _ => PlayerUiStyle.values.firstWhere(
          (style) => style.name == value,
          orElse: () => PlayerUiStyle.modern,
        ),
    };
  }
}

/// Visualization modes available for the audio visualizer
enum VisualizerStyle { bars, wave, pulse, off }

extension VisualizerStyleX on VisualizerStyle {
  String get label => switch (this) {
        VisualizerStyle.bars => 'Spectrum Bars',
        VisualizerStyle.wave => 'Waveform',
        VisualizerStyle.pulse => 'Radial Pulse',
        VisualizerStyle.off => 'Off',
      };

  static VisualizerStyle fromValue(String? value) {
    return VisualizerStyle.values.firstWhere(
      (style) => style.name == value,
      orElse: () => VisualizerStyle.bars,
    );
  }
}

/// Identifiers for customizable sections on the Home feed
enum HomeSectionId {
  hero('Quick Play & Greeting', 'Quick play hero banner at top'),
  moodChips('Quick Mood Filter', 'Instant in-feed genre and energy filter bar'),
  dailyMixes('Made For You', 'Algorithmic Daily Mix 1..6 clustered on your device'),
  livingPhase('Living Time Soundscape', 'Contextual soundscape and taglines tailored to time of day'),
  pinnedPlaylists('Pinned Playlists', 'Favorite playlists pinned to Home'),
  jumpBackIn('Jump Back In', 'Continue from recently played tracks'),
  recommended('Recommended For You', 'Personalized algorithm picks'),
  newAlbums('From Your Artists', 'Fresh album releases from artists you play'),
  trending('Trending Now', 'Top trending tracks for your region'),
  charts('Top Charts', 'Billboard and regional charts'),
  likedThisMonth('Liked This Month', 'Songs added to your likes in the last 30 days'),
  unplayedDownloads('Unplayed Downloads', 'Downloaded offline songs you have not played yet'),
  curatedMoods('Made For Your Mood', 'Hand-picked mood and genre mixes'),
  historyPrompt('Listening History', 'Bottom shortcut to recent listening history');

  final String label;
  final String description;
  const HomeSectionId(this.label, this.description);
}

/// Service for managing app settings with persistence
class SettingsService {
  static const String _boxName = 'app_settings';
  static const String _homeSectionsConfigKey = 'home_sections_config';
  static const String _homeSectionsOrderKey = 'home_sections_order';
  static const String _pinnedPlaylistIdsKey = 'pinned_playlist_ids';
  static const String _playerUiStyleKey = 'player_ui_style';
  static const String _fastStartKey = 'fast_start_enabled';
  static const String _prefetchLookaheadKey = 'prefetch_lookahead';
  static const String _downloadFolderKey = 'download_folder_path';
  static const String _themeModeKey = 'theme_mode';
  static const String _dynamicAccentKey = 'dynamic_accent';
  static const String _layoutModeKey = 'layout_mode';
  static const String _onboardingCompleteKey = 'onboarding_complete';
  static const String _autoBackupKey = 'auto_backup_enabled';
  static const String _sharedBackupKey = 'shared_backup_enabled';
  static const String _autoPlayKey = 'auto_play_enabled';
  static const String _preferredLanguagesKey = 'preferred_music_languages';
  static const String _notInterestedSongsKey = 'not_interested_songs';
  static const String _notInterestedArtistsKey = 'not_interested_artists';
  static const String _eqPresetKey = 'eq_preset';
  static const String _eqBassBoostLevelKey = 'eq_bass_boost_level';
  static const String _eqTrebleLevelKey = 'eq_treble_level';
  static const String _eqReverbKey = 'eq_reverb';
  static const String _customEqPresetsKey = 'custom_eq_presets';
  static const String _perSongEqKey = 'per_song_eq';
  static const String _spotifyClientIdKey = 'spotify_client_id';
  static const String _spotifyClientSecretKey = 'spotify_client_secret';
  static const String _restoreQueueOnLaunchKey = 'restore_queue_on_launch';
  static const String _excludeIncognitoQueueKey = 'exclude_incognito_queue';
  static const String _appLanguageKey = 'app_language';
  static const String _downloadWifiOnlyKey = 'download_wifi_only';
  static const String _downloadAudioQualityKey = 'download_audio_quality';
  static const String _autoDownloadLikedSongsKey = 'auto_download_liked_songs';
  static const String _downloadStorageQuotaMBKey = 'download_storage_quota_mb';
  static const String _sleepTimerBedtimeModeKey = 'sleep_timer_bedtime_mode';
  static const String _cellularDataSaverKey = 'cellular_data_saver';
  static const String _offlineArtworkPersistenceKey = 'offline_artwork_persistence';
  static const String _offlineLyricsPersistenceKey = 'offline_lyrics_persistence';
  static const String _reducedMotionModeKey = 'reduced_motion_mode';
  static const String _telemetryConsentKey = 'telemetry_consent';
  static const String _crashReportingEnabledKey = 'crash_reporting_enabled';
  static const String _sentryDsnKey = 'sentry_dsn';
  static const String _forceOfflineModeKey = 'force_offline_mode';
  static const String _audioNormalizationEnabledKey = 'audio_normalization_enabled';
  static const String _audioNormalizationTargetKey = 'audio_normalization_target';
  static const String _audioNormalizationPreampDbKey = 'audio_normalization_preamp_db';
  static const String _wearOsCompanionKey = 'wear_os_companion_enabled';
  static const String _visualizerStyleKey = 'visualizer_style';
  static const String _lastUpdateCheckKey = 'last_update_check_epoch';
  static const String _excludedAudioFoldersKey = 'excluded_audio_folders';
  static const String _includedAudioFoldersKey = 'included_audio_folders';
  static SettingsService? _instance;
  
  Box? _settingsBox;
  bool _initialized = false;

  FlutterSecureStorage _secureStorage;
  String? _spotifyClientId;
  String? _spotifyClientSecret;
  String? _sentryDsn;

  // Private constructor for singleton
  SettingsService._({FlutterSecureStorage? secureStorage})
      : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  /// Get singleton instance
  static SettingsService get instance {
    _instance ??= SettingsService._();
    return _instance!;
  }

  @visibleForTesting
  static void resetForTesting({FlutterSecureStorage? secureStorage}) {
    _instance = SettingsService._(secureStorage: secureStorage);
  }

  @visibleForTesting
  void setSecureStorageForTesting(FlutterSecureStorage secureStorage) {
    _secureStorage = secureStorage;
  }

  /// Initialize the settings service
  Future<void> initialize() async {
    if (_initialized) return;
    
    try {
      if (Hive.isBoxOpen(_boxName)) {
        _settingsBox = Hive.box(_boxName);
      } else {
        _settingsBox = await Hive.openBox(_boxName);
      }
      // Load Spotify credentials from secure storage & perform transparent migration from Hive if present
      try {
        _spotifyClientId = await _secureStorage.read(key: _spotifyClientIdKey);
        _spotifyClientSecret = await _secureStorage.read(key: _spotifyClientSecretKey);

        final legacyId = _settingsBox?.get(_spotifyClientIdKey)?.toString();
        final legacySecret = _settingsBox?.get(_spotifyClientSecretKey)?.toString();

        if (legacyId != null && legacyId.isNotEmpty) {
          if (_spotifyClientId == null || _spotifyClientId!.isEmpty) {
            _spotifyClientId = legacyId.trim();
            await _secureStorage.write(key: _spotifyClientIdKey, value: _spotifyClientId!);
          }
          await _settingsBox?.delete(_spotifyClientIdKey);
        }

        if (legacySecret != null && legacySecret.isNotEmpty) {
          if (_spotifyClientSecret == null || _spotifyClientSecret!.isEmpty) {
            _spotifyClientSecret = legacySecret.trim();
            await _secureStorage.write(key: _spotifyClientSecretKey, value: _spotifyClientSecret!);
          }
          await _settingsBox?.delete(_spotifyClientSecretKey);
        }

        _sentryDsn = await _secureStorage.read(key: _sentryDsnKey);
        final legacySentryDsn = _settingsBox?.get(_sentryDsnKey)?.toString();
        if (legacySentryDsn != null && legacySentryDsn.isNotEmpty) {
          if (_sentryDsn == null || _sentryDsn!.isEmpty) {
            _sentryDsn = legacySentryDsn.trim();
            await _secureStorage.write(key: _sentryDsnKey, value: _sentryDsn!);
          }
          await _settingsBox?.delete(_sentryDsnKey);
        }
      } catch (e, stack) {
        if (e is! MissingPluginException) {
          logError('SettingsService: Error reading/migrating secure Spotify credentials', e, stack);
        }
      }

      _initialized = true;
      logDebug('SettingsService: Initialized successfully');
    } catch (e, stack) {
      logError('SettingsService: Initialization error', e, stack);
      rethrow;
    }
  }

  /// Get the selected country code (default: US)
  String get countryCode {
    try {
      return _settingsBox?.get('country_code', defaultValue: 'US') ?? 'US';
    } catch (e, stack) {
      logError('SettingsService: Error getting country code', e, stack);
      return 'US';
    }
  }

  /// Get the CountryInfo for the selected country
  CountryInfo get selectedCountry {
    final code = countryCode;
    return supportedCountries.firstWhere(
      (c) => c.code == code,
      orElse: () => supportedCountries.first,
    );
  }

  /// Set the country code
  Future<void> setCountryCode(String code) async {
    await _settingsBox?.put('country_code', code);
    logDebug('SettingsService: Country set to $code');
  }

  /// Get audio quality setting
  String get audioQuality {
    try {
      return _settingsBox?.get('audio_quality', defaultValue: 'medium') ?? 'medium';
    } catch (e) {
      return 'medium';
    }
  }

  /// Set audio quality
  Future<void> setAudioQuality(String quality) async {
    await _settingsBox?.put('audio_quality', quality);
  }

  /// Get crossfade duration in seconds
  double get crossfadeDuration {
    try {
      return _settingsBox?.get('crossfade_duration', defaultValue: 0.0) ?? 0.0;
    } catch (e) {
      return 0.0;
    }
  }

  /// Set crossfade duration
  Future<void> setCrossfadeDuration(double seconds) async {
    await _settingsBox?.put('crossfade_duration', seconds);
  }

  /// Get auto shuffle setting
  bool get autoShuffle {
    try {
      return _settingsBox?.get('auto_shuffle', defaultValue: false) ?? false;
    } catch (e) {
      return false;
    }
  }

  /// Set auto shuffle
  Future<void> setAutoShuffle(bool enabled) async {
    await _settingsBox?.put('auto_shuffle', enabled);
  }

  /// Whether infinite autoplay/recommendations is enabled when queue ends
  bool get autoPlay {
    try {
      return _settingsBox?.get(_autoPlayKey, defaultValue: true) ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Persist autoplay preference
  Future<void> setAutoPlay(bool enabled) async {
    await _settingsBox?.put(_autoPlayKey, enabled);
  }

  /// Get user's preferred music languages (e.g. ['English', 'Hindi', 'Punjabi'])
  List<String> get preferredLanguages {
    try {
      final list = _settingsBox?.get(_preferredLanguagesKey);
      if (list is List) return List<String>.from(list);
      return const ['English', 'Hindi'];
    } catch (_) {
      return const ['English', 'Hindi'];
    }
  }

  /// Persist preferred music languages
  Future<void> setPreferredLanguages(List<String> languages) async {
    await _settingsBox?.put(_preferredLanguagesKey, languages);
  }

  /// Get set of songs marked "Not Interested"
  Set<String> get notInterestedSongs {
    try {
      final list = _settingsBox?.get(_notInterestedSongsKey);
      if (list is List) return Set<String>.from(list);
      return const {};
    } catch (_) {
      return const {};
    }
  }

  /// Mark song as not interested
  Future<void> markSongNotInterested(String songId) async {
    final set = notInterestedSongs.toSet()..add(songId);
    await _settingsBox?.put(_notInterestedSongsKey, set.toList());
  }

  /// Unmark song from not interested
  Future<void> unmarkSongNotInterested(String songId) async {
    final set = notInterestedSongs.toSet()..remove(songId);
    await _settingsBox?.put(_notInterestedSongsKey, set.toList());
  }

  /// Get set of artists marked "Not Interested"
  Set<String> get notInterestedArtists {
    try {
      final list = _settingsBox?.get(_notInterestedArtistsKey);
      if (list is List) return Set<String>.from(list);
      return const {};
    } catch (_) {
      return const {};
    }
  }

  /// Mark artist as not interested
  Future<void> markArtistNotInterested(String artist) async {
    final set = notInterestedArtists.toSet()..add(artist.trim().toLowerCase());
    await _settingsBox?.put(_notInterestedArtistsKey, set.toList());
  }

  /// Clear all not interested feedback
  Future<void> clearNotInterested() async {
    await _settingsBox?.delete(_notInterestedSongsKey);
    await _settingsBox?.delete(_notInterestedArtistsKey);
  }

  /// Get bass boost setting
  bool get bassBoostEnabled {
    try {
      return _settingsBox?.get('bass_boost', defaultValue: false) ?? false;
    } catch (e) {
      return false;
    }
  }

  /// Set bass boost
  Future<void> setBassBoost(bool enabled) async {
    await _settingsBox?.put('bass_boost', enabled);
  }

  Future<void> setBassBoostEnabled(bool enabled) async {
    await setBassBoost(enabled);
  }

  /// Get active equalizer preset name (default: Normal)
  String get equalizerPreset {
    try {
      return _settingsBox?.get(_eqPresetKey, defaultValue: 'Normal') ?? 'Normal';
    } catch (_) {
      return 'Normal';
    }
  }

  /// Persist active equalizer preset name
  Future<void> setEqualizerPreset(String preset) async {
    await _settingsBox?.put(_eqPresetKey, preset);
  }

  /// Get persisted 10-band equalizer gains (dB)
  List<double> get equalizerBandGains {
    try {
      final raw = _settingsBox?.get('equalizer_band_gains');
      if (raw is List) {
        return raw.map((e) => (e as num).toDouble()).toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Persist active 10-band equalizer gains (dB)
  Future<void> setEqualizerBandGains(List<double> gains) async {
    await _settingsBox?.put('equalizer_band_gains', gains);
  }

  /// Get active equalizer bass boost level (0.0 to 1.0)
  double get equalizerBassBoostLevel {
    try {
      return (_settingsBox?.get(_eqBassBoostLevelKey, defaultValue: 0.5) as num?)?.toDouble() ?? 0.5;
    } catch (_) {
      return 0.5;
    }
  }

  /// Persist active equalizer bass boost level
  Future<void> setEqualizerBassBoostLevel(double level) async {
    await _settingsBox?.put(_eqBassBoostLevelKey, level);
  }

  /// Get active equalizer treble level (0.0 to 1.0)
  double get equalizerTrebleLevel {
    try {
      return (_settingsBox?.get(_eqTrebleLevelKey, defaultValue: 0.5) as num?)?.toDouble() ?? 0.5;
    } catch (_) {
      return 0.5;
    }
  }

  /// Persist active equalizer treble level
  Future<void> setEqualizerTrebleLevel(double level) async {
    await _settingsBox?.put(_eqTrebleLevelKey, level);
  }

  /// Get active equalizer reverb preset name (default: none)
  String get equalizerReverb {
    try {
      return _settingsBox?.get(_eqReverbKey, defaultValue: 'none') ?? 'none';
    } catch (_) {
      return 'none';
    }
  }

  /// Persist active equalizer reverb preset name
  Future<void> setEqualizerReverb(String reverb) async {
    await _settingsBox?.put(_eqReverbKey, reverb);
  }

  /// Get custom user-created equalizer presets
  Map<String, Map<String, dynamic>> get customEqualizerPresets {
    try {
      final raw = _settingsBox?.get(_customEqPresetsKey);
      if (raw is Map) {
        return raw.map((k, v) => MapEntry(k.toString(), Map<String, dynamic>.from(v as Map)));
      }
      return {};
    } catch (_) {
      return {};
    }
  }

  /// Persist all custom user equalizer presets
  Future<void> setCustomEqualizerPresets(Map<String, Map<String, dynamic>> presets) async {
    await _settingsBox?.put(_customEqPresetsKey, presets);
  }

  /// Persist a custom user equalizer preset
  Future<void> saveCustomEqualizerPreset(String name, Map<String, dynamic> data) async {
    final current = Map<String, dynamic>.from(customEqualizerPresets);
    current[name] = data;
    await _settingsBox?.put(_customEqPresetsKey, current);
  }

  /// Delete a custom user equalizer preset
  Future<void> deleteCustomEqualizerPreset(String name) async {
    final current = Map<String, dynamic>.from(customEqualizerPresets);
    current.remove(name);
    await _settingsBox?.put(_customEqPresetsKey, current);
  }
  /// Whether loudness normalization / ReplayGain is enabled (default: true)
  bool get audioNormalizationEnabled {
    try {
      return _settingsBox?.get(_audioNormalizationEnabledKey, defaultValue: true) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> setAudioNormalizationEnabled(bool enabled) async {
    await _settingsBox?.put(_audioNormalizationEnabledKey, enabled);
  }

  /// Target loudness: 'balanced' (-14 LUFS), 'quiet' (-18 LUFS), 'loud' (-11 LUFS)
  String get audioNormalizationTarget {
    try {
      return _settingsBox?.get(_audioNormalizationTargetKey, defaultValue: 'balanced') ?? 'balanced';
    } catch (_) {
      return 'balanced';
    }
  }

  Future<void> setAudioNormalizationTarget(String target) async {
    await _settingsBox?.put(_audioNormalizationTargetKey, target);
  }

  /// Normalization pre-amp gain in dB (-12 dB to +12 dB, default: 0.0)
  double get audioNormalizationPreampDb {
    try {
      return (_settingsBox?.get(_audioNormalizationPreampDbKey, defaultValue: 0.0) as num?)?.toDouble() ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  Future<void> setAudioNormalizationPreampDb(double db) async {
    await _settingsBox?.put(_audioNormalizationPreampDbKey, db);
  }

  /// Get per-song EQ settings mapping songId -> preset / EQ data
  Map<String, Map<String, dynamic>> get perSongEqualizerPresets {
    try {
      final raw = _settingsBox?.get(_perSongEqKey);
      if (raw is Map) {
        return raw.map((k, v) => MapEntry(k.toString(), Map<String, dynamic>.from(v as Map)));
      }
      return {};
    } catch (_) {
      return {};
    }
  }

  /// Get per-song EQ setting for a specific song
  Map<String, dynamic>? getSongEqualizer(String songId) {
    if (songId.isEmpty) return null;
    return perSongEqualizerPresets[songId];
  }

  /// Save or remove per-song EQ setting
  Future<void> setSongEqualizer(String songId, Map<String, dynamic>? data) async {
    if (songId.isEmpty) return;
    final current = Map<String, dynamic>.from(perSongEqualizerPresets);
    if (data == null) {
      current.remove(songId);
    } else {
      current[songId] = data;
    }
    await _settingsBox?.put(_perSongEqKey, current);
  }

  /// Enable faster startup by initially using medium quality streams
  bool get fastStartEnabled {
    try {
      return _settingsBox?.get(_fastStartKey, defaultValue: true) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> setFastStartEnabled(bool enabled) async {
    await _settingsBox?.put(_fastStartKey, enabled);
  }

  /// Number of upcoming tracks to prefetch
  int get prefetchLookahead {
    try {
      return _settingsBox?.get(_prefetchLookaheadKey, defaultValue: 3) ?? 3;
    } catch (_) {
      return 3;
    }
  }

  Future<void> setPrefetchLookahead(int lookahead) async {
    final clamped = lookahead.clamp(0, 5); // Allow up to 5 for aggressive prefetch
    await _settingsBox?.put(_prefetchLookaheadKey, clamped);
  }

  /// Selected player UI layout
  PlayerUiStyle get playerUiStyle {
    final stored = _settingsBox?.get(
      _playerUiStyleKey,
      defaultValue: PlayerUiStyle.modern.name,
    );
    return PlayerUiStyleX.fromValue(stored as String?);
  }

  /// Persist player UI layout preference
  Future<void> setPlayerUiStyle(PlayerUiStyle style) async {
    await _settingsBox?.put(_playerUiStyleKey, style.name);
  }

  /// Listen for player layout changes to update the UI reactively
  ValueListenable<Box<dynamic>>? playerUiStyleListenable() {
    return _settingsBox?.listenable(keys: [_playerUiStyleKey]);
  }

  /// Selected theme mode (system / light / dark)
  ThemeMode get themeMode {
    final stored =
        _settingsBox?.get(_themeModeKey, defaultValue: 'system') as String?;
    return ThemeMode.values.firstWhere(
      (mode) => mode.name == stored,
      orElse: () => ThemeMode.system,
    );
  }

  /// Persist theme mode preference
  Future<void> setThemeMode(ThemeMode mode) async {
    await _settingsBox?.put(_themeModeKey, mode.name);
  }

  /// Whether the accent color adapts to the current song's artwork
  bool get dynamicAccent {
    try {
      return _settingsBox?.get(_dynamicAccentKey, defaultValue: true) ?? true;
    } catch (e) {
      return true;
    }
  }

  /// Persist dynamic accent preference
  Future<void> setDynamicAccent(bool enabled) async {
    await _settingsBox?.put(_dynamicAccentKey, enabled);
  }

  /// Selected layout mode (list / grid / minimalist)
  String get layoutMode {
    final stored = _settingsBox?.get(_layoutModeKey, defaultValue: 'list') as String?;
    return stored ?? 'list';
  }

  /// Persist layout mode preference
  Future<void> setLayoutMode(String mode) async {
    await _settingsBox?.put(_layoutModeKey, mode);
  }

  /// Whether the first-launch onboarding has been completed
  bool get onboardingComplete {
    try {
      return _settingsBox?.get(_onboardingCompleteKey, defaultValue: false) ??
          false;
    } catch (e) {
      return false;
    }
  }

  /// Persist onboarding completion
  Future<void> setOnboardingComplete() async {
    await _settingsBox?.put(_onboardingCompleteKey, true);
  }

  /// Whether the library is backed up automatically after changes.
  /// The automatic backup goes to app-private storage only.
  bool get autoBackupEnabled {
    try {
      return _settingsBox?.get(_autoBackupKey, defaultValue: true) ?? true;
    } catch (e) {
      return true;
    }
  }

  /// Persist auto-backup preference
  Future<void> setAutoBackupEnabled(bool enabled) async {
    await _settingsBox?.put(_autoBackupKey, enabled);
  }

  /// Whether an extra backup copy is kept in shared storage (public
  /// Downloads on Android). That copy survives an uninstall but is readable
  /// by other apps with storage access, so it is strictly opt-in.
  bool get sharedBackupEnabled {
    try {
      return _settingsBox?.get(_sharedBackupKey, defaultValue: false) ?? false;
    } catch (e) {
      return false;
    }
  }

  /// Persist shared-backup opt-in
  Future<void> setSharedBackupEnabled(bool enabled) async {
    await _settingsBox?.put(_sharedBackupKey, enabled);
  }

  /// Get custom download folder path (null means use default)
  String? get downloadFolderPath {
    try {
      return _settingsBox?.get(_downloadFolderKey) as String?;
    } catch (e) {
      return null;
    }
  }

  /// Set custom download folder path (rejects empty, relative, or filesystem root paths)
  Future<void> setDownloadFolderPath(String? path) async {
    if (path == null || path.trim().isEmpty) {
      await _settingsBox?.delete(_downloadFolderKey);
    } else {
      final trimmed = path.trim();
      final isAbsolute =
          trimmed.startsWith('/') || RegExp(r'^[A-Za-z]:[\\/]').hasMatch(trimmed);
      final normalized = trimmed.replaceAll(RegExp(r'[\\/]+$'), '');
      final isDriveRoot =
          normalized.isEmpty || RegExp(r'^[A-Za-z]:$').hasMatch(normalized);
      if (!isAbsolute || isDriveRoot || trimmed.contains('..')) {
        throw ArgumentError('Invalid download folder path: must be a non-root absolute directory.');
      }
      await _settingsBox?.put(_downloadFolderKey, trimmed);
    }
    DownloadPathGuard.invalidateCache();
    logDebug('SettingsService: Download folder set to ${path ?? "default"}');
  }

  /// Optional Spotify Developer Client ID for uncapped imports and ISRC metadata.
  String? get spotifyClientId => _spotifyClientId;

  /// Persist Spotify Developer Client ID.
  Future<void> setSpotifyClientId(String? id) async {
    final trimmed = id?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      _spotifyClientId = null;
      try {
        await _secureStorage.delete(key: _spotifyClientIdKey);
      } catch (e, stack) {
        logError('SettingsService: Error deleting secure Spotify Client ID', e, stack);
      }
    } else {
      _spotifyClientId = trimmed;
      try {
        await _secureStorage.write(key: _spotifyClientIdKey, value: trimmed);
      } catch (e, stack) {
        logError('SettingsService: Error saving secure Spotify Client ID', e, stack);
      }
    }
    await _settingsBox?.delete(_spotifyClientIdKey);
  }

  /// Optional Spotify Developer Client Secret for uncapped imports and ISRC metadata.
  String? get spotifyClientSecret => _spotifyClientSecret;

  /// Persist Spotify Developer Client Secret.
  Future<void> setSpotifyClientSecret(String? secret) async {
    final trimmed = secret?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      _spotifyClientSecret = null;
      try {
        await _secureStorage.delete(key: _spotifyClientSecretKey);
      } catch (e, stack) {
        logError('SettingsService: Error deleting secure Spotify Client Secret', e, stack);
      }
    } else {
      _spotifyClientSecret = trimmed;
      try {
        await _secureStorage.write(key: _spotifyClientSecretKey, value: trimmed);
      } catch (e, stack) {
        logError('SettingsService: Error saving secure Spotify Client Secret', e, stack);
      }
    }
    await _settingsBox?.delete(_spotifyClientSecretKey);
  }

  /// List of enabled home section IDs (by name).
  List<String> get enabledHomeSections {
    try {
      final raw = _settingsBox?.get(_homeSectionsConfigKey);
      if (raw is List) {
        return raw.cast<String>();
      }
      return HomeSectionId.values.map((s) => s.name).toList();
    } catch (_) {
      return HomeSectionId.values.map((s) => s.name).toList();
    }
  }

  /// Whether a specific home section is enabled.
  bool isHomeSectionEnabled(HomeSectionId section) {
    return enabledHomeSections.contains(section.name);
  }

  /// Enable or disable a specific home section.
  Future<void> setHomeSectionEnabled(HomeSectionId section, bool enabled) async {
    final current = List<String>.from(enabledHomeSections);
    if (enabled && !current.contains(section.name)) {
      current.add(section.name);
    } else if (!enabled) {
      current.remove(section.name);
    }
    await _settingsBox?.put(_homeSectionsConfigKey, current);
  }

  /// List of section IDs in user-configured display order.
  List<HomeSectionId> get homeSectionsOrder {
    try {
      final raw = _settingsBox?.get(_homeSectionsOrderKey);
      if (raw is List) {
        final saved = raw.cast<String>();
        final ordered = <HomeSectionId>[];
        for (final name in saved) {
          final match = HomeSectionId.values.where((s) => s.name == name).firstOrNull;
          if (match != null) ordered.add(match);
        }
        for (final val in HomeSectionId.values) {
          if (!ordered.contains(val)) ordered.add(val);
        }
        return ordered;
      }
      return HomeSectionId.values.toList();
    } catch (_) {
      return HomeSectionId.values.toList();
    }
  }

  /// Update the display order of home sections.
  Future<void> setHomeSectionsOrder(List<HomeSectionId> newOrder) async {
    final list = newOrder.map((s) => s.name).toList();
    await _settingsBox?.put(_homeSectionsOrderKey, list);
  }

  /// Pinned playlist IDs
  List<String> get pinnedPlaylistIds {
    try {
      final raw = _settingsBox?.get(_pinnedPlaylistIdsKey);
      if (raw is List) return raw.cast<String>();
      return const [];
    } catch (_) {
      return const [];
    }
  }

  bool isPlaylistPinned(String playlistId) => pinnedPlaylistIds.contains(playlistId);

  Future<void> togglePinPlaylist(String playlistId) async {
    final current = List<String>.from(pinnedPlaylistIds);
    if (current.contains(playlistId)) {
      current.remove(playlistId);
    } else {
      current.add(playlistId);
    }
    await _settingsBox?.put(_pinnedPlaylistIdsKey, current);
  }

  /// Reset all home sections to default (all enabled and natural order).
  Future<void> resetHomeSections() async {
    await _settingsBox?.put(
      _homeSectionsConfigKey,
      HomeSectionId.values.map((s) => s.name).toList(),
    );
    await _settingsBox?.put(
      _homeSectionsOrderKey,
      HomeSectionId.values.map((s) => s.name).toList(),
    );
  }

  /// Whether to persist and restore previous queue on app launch.
  bool get restoreQueueOnLaunch {
    try {
      return _settingsBox?.get(_restoreQueueOnLaunchKey, defaultValue: true) as bool? ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Persist restore queue on launch setting.
  Future<void> setRestoreQueueOnLaunch(bool value) async {
    await _settingsBox?.put(_restoreQueueOnLaunchKey, value);
  }

  /// Whether to exclude incognito/private listening sessions from being persisted.
  bool get excludeIncognitoQueue {
    try {
      return _settingsBox?.get(_excludeIncognitoQueueKey, defaultValue: true) as bool? ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Persist exclude incognito queue setting.
  Future<void> setExcludeIncognitoQueue(bool value) async {
    await _settingsBox?.put(_excludeIncognitoQueueKey, value);
  }

  /// Current app localization language code (default: 'en').
  String get appLanguage {
    try {
      return _settingsBox?.get(_appLanguageKey, defaultValue: 'en') as String? ?? 'en';
    } catch (_) {
      return 'en';
    }
  }

  /// Persist app localization language code.
  Future<void> setAppLanguage(String code) async {
    await _settingsBox?.put(_appLanguageKey, code);
  }

  /// Whether downloads are restricted to Wi-Fi networks only (default: true).
  bool get downloadWifiOnly {
    try {
      return _settingsBox?.get(_downloadWifiOnlyKey, defaultValue: true) as bool? ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Persist download Wi-Fi only setting.
  Future<void> setDownloadWifiOnly(bool value) async {
    await _settingsBox?.put(_downloadWifiOnlyKey, value);
  }

  /// Get download audio quality setting (default: 'high').
  String get downloadAudioQuality {
    try {
      return _settingsBox?.get(_downloadAudioQualityKey, defaultValue: 'high') as String? ?? 'high';
    } catch (_) {
      return 'high';
    }
  }

  /// Persist download audio quality setting ('low', 'medium', 'high', 'lossless').
  Future<void> setDownloadAudioQuality(String quality) async {
    await _settingsBox?.put(_downloadAudioQualityKey, quality);
  }

  /// Whether to automatically download liked songs in background (default: false).
  bool get autoDownloadLikedSongs {
    try {
      return _settingsBox?.get(_autoDownloadLikedSongsKey, defaultValue: false) as bool? ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Persist auto-download liked songs setting.
  Future<void> setAutoDownloadLikedSongs(bool value) async {
    await _settingsBox?.put(_autoDownloadLikedSongsKey, value);
  }

  /// Download storage quota in Megabytes (0 means unlimited, default: 0).
  int get downloadStorageQuotaMB {
    try {
      return _settingsBox?.get(_downloadStorageQuotaMBKey, defaultValue: 0) as int? ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Persist download storage quota in Megabytes.
  Future<void> setDownloadStorageQuotaMB(int quotaMB) async {
    await _settingsBox?.put(_downloadStorageQuotaMBKey, quotaMB);
  }

  /// Whether privacy-first crash reporting is enabled (opt-in, default: false).
  bool get crashReportingEnabled {
    try {
      return _settingsBox?.get(_crashReportingEnabledKey, defaultValue: false) as bool? ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Persist crash reporting opt-in toggle.
  Future<void> setCrashReportingEnabled(bool value) async {
    await _settingsBox?.put(_crashReportingEnabledKey, value);
  }

  /// Optional Sentry DSN endpoint for self-hosted or cloud crash reporting.
  String? get sentryDsn => _sentryDsn;

  /// Persist custom Sentry DSN in secure storage.
  Future<void> setSentryDsn(String? dsn) async {
    final trimmed = dsn?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      _sentryDsn = null;
      try {
        await _secureStorage.delete(key: _sentryDsnKey);
      } catch (e, stack) {
        if (e is! MissingPluginException) {
          logError('SettingsService: Error deleting secure Sentry DSN', e, stack);
        }
      }
      await _settingsBox?.delete(_sentryDsnKey);
    } else {
      _sentryDsn = trimmed;
      try {
        await _secureStorage.write(key: _sentryDsnKey, value: trimmed);
      } catch (e, stack) {
        if (e is! MissingPluginException) {
          logError('SettingsService: Error writing secure Sentry DSN', e, stack);
        }
      }
      await _settingsBox?.delete(_sentryDsnKey);
    }
  }

  /// Whether bedtime mode (gradual volume fade-out) is enabled for sleep timer (default: true).
  bool get sleepTimerBedtimeMode {
    try {
      return _settingsBox?.get(_sleepTimerBedtimeModeKey, defaultValue: true) as bool? ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Persist sleep timer bedtime mode setting.
  Future<void> setSleepTimerBedtimeMode(bool value) async {
    await _settingsBox?.put(_sleepTimerBedtimeModeKey, value);
  }

  /// Whether cellular data saver mode is enabled (default: false).
  bool get cellularDataSaver {
    try {
      return _settingsBox?.get(_cellularDataSaverKey, defaultValue: false) as bool? ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Persist cellular data saver mode setting.
  Future<void> setCellularDataSaver(bool value) async {
    await _settingsBox?.put(_cellularDataSaverKey, value);
  }

  /// Whether to download and persist rich offline artwork alongside audio files (default: true).
  bool get offlineArtworkPersistence {
    try {
      return _settingsBox?.get(_offlineArtworkPersistenceKey, defaultValue: true) as bool? ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Persist offline artwork persistence setting.
  Future<void> setOfflineArtworkPersistence(bool value) async {
    await _settingsBox?.put(_offlineArtworkPersistenceKey, value);
  }

  /// Whether to download and persist synchronized lyrics alongside audio files (default: true).
  bool get offlineLyricsPersistence {
    try {
      return _settingsBox?.get(_offlineLyricsPersistenceKey, defaultValue: true) as bool? ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Persist offline lyrics persistence setting.
  Future<void> setOfflineLyricsPersistence(bool value) async {
    await _settingsBox?.put(_offlineLyricsPersistenceKey, value);
  }

  /// Whether reduced motion is enabled to minimize animations (default: false).
  bool get reducedMotionMode {
    try {
      return _settingsBox?.get(_reducedMotionModeKey, defaultValue: false) as bool? ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Persist reduced motion setting.
  Future<void> setReducedMotionMode(bool value) async {
    await _settingsBox?.put(_reducedMotionModeKey, value);
  }

  /// Whether user has granted explicit opt-in consent for anonymous telemetry diagnostics (default: false).
  bool get telemetryConsent {
    try {
      return _settingsBox?.get(_telemetryConsentKey, defaultValue: false) as bool? ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Persist telemetry diagnostics consent setting.
  Future<void> setTelemetryConsent(bool value) async {
    await _settingsBox?.put(_telemetryConsentKey, value);
  }

  /// Whether user has manually forced offline mode (default: false).
  bool get forceOfflineMode {
    try {
      return _settingsBox?.get(_forceOfflineModeKey, defaultValue: false) as bool? ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Persist manual offline mode setting.
  Future<void> setForceOfflineMode(bool value) async {
    await _settingsBox?.put(_forceOfflineModeKey, value);
  }

  /// Whether Wear OS companion bridge is enabled (default: true).
  bool get isWearOsCompanionEnabled {
    try {
      return _settingsBox?.get(_wearOsCompanionKey, defaultValue: true) as bool? ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Persist Wear OS companion enabled setting.
  Future<void> setWearOsCompanionEnabled(bool value) async {
    await _settingsBox?.put(_wearOsCompanionKey, value);
  }

  /// Active visualizer style on PlayerPage (default: bars)
  VisualizerStyle get visualizerStyle {
    try {
      final value = _settingsBox?.get(_visualizerStyleKey) as String?;
      return VisualizerStyleX.fromValue(value);
    } catch (_) {
      return VisualizerStyle.bars;
    }
  }

  /// Persist visualizer style setting.
  Future<void> setVisualizerStyle(VisualizerStyle style) async {
    await _settingsBox?.put(_visualizerStyleKey, style.name);
  }

  /// Timestamp of the last successful app update check.
  DateTime? get lastUpdateCheckTime {
    try {
      final epoch = _settingsBox?.get(_lastUpdateCheckKey);
      if (epoch is int && epoch > 0) {
        return DateTime.fromMillisecondsSinceEpoch(epoch);
      }
    } catch (e, stack) {
      logError('SettingsService: Error reading lastUpdateCheckTime', e, stack);
    }
    return null;
  }

  /// Persist timestamp of the last app update check.
  Future<void> setLastUpdateCheckTime(DateTime time) async {
    try {
      await _settingsBox?.put(_lastUpdateCheckKey, time.millisecondsSinceEpoch);
    } catch (e, stack) {
      logError('SettingsService: Error saving lastUpdateCheckTime', e, stack);
    }
  }

  /// Folders excluded from local on-device music scanning.
  List<String> get excludedAudioFolders {
    try {
      final list = _settingsBox?.get(_excludedAudioFoldersKey);
      if (list is List) {
        return list.map((e) => e.toString()).toList();
      }
    } catch (e, stack) {
      logError('SettingsService: Error reading excludedAudioFolders', e, stack);
    }
    return const [
      'WhatsApp Audio',
      'WhatsApp Voice Notes',
      'CallRecordings',
      'Recordings',
      'Ringtones',
      'Notifications',
      'Alarms',
    ];
  }

  /// Persist excluded folders for local on-device music scanning.
  Future<void> setExcludedAudioFolders(List<String> folders) async {
    try {
      await _settingsBox?.put(_excludedAudioFoldersKey, folders);
    } catch (e, stack) {
      logError('SettingsService: Error saving excludedAudioFolders', e, stack);
    }
  }

  /// User-specified custom folders to include in local on-device scanning.
  List<String> get includedAudioFolders {
    try {
      final list = _settingsBox?.get(_includedAudioFoldersKey);
      if (list is List) {
        return list.map((e) => e.toString()).toList();
      }
    } catch (e, stack) {
      logError('SettingsService: Error reading includedAudioFolders', e, stack);
    }
    return const [];
  }

  /// Persist custom included folders for local on-device music scanning.
  Future<void> setIncludedAudioFolders(List<String> folders) async {
    try {
      await _settingsBox?.put(_includedAudioFoldersKey, folders);
    } catch (e, stack) {
      logError('SettingsService: Error saving includedAudioFolders', e, stack);
    }
  }
}


