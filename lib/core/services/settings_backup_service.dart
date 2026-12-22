import 'dart:convert';
import 'package:flutter/material.dart' show ThemeMode;
import '../utils/logger.dart';
import 'settings_service.dart';

/// Structured result of a settings backup/restore operation.
class SettingsBackupResult {
  final bool isSuccess;
  final int restoredCount;
  final String? error;
  final Map<String, dynamic>? settings;

  const SettingsBackupResult({
    required this.isSuccess,
    this.restoredCount = 0,
    this.error,
    this.settings,
  });
}

/// Service for exporting and importing Prism Music application settings
/// across devices via versioned, portable JSON backups.
class SettingsBackupService {
  SettingsBackupService._();

  static final SettingsBackupService instance = SettingsBackupService._();

  static const String backupIdentifier = 'prism_settings_backup';
  static const int currentSchemaVersion = 1;
  static const int _maxBackupBytes = 256 * 1024;

  static const Set<String> _allowedNormTargets = {'quiet', 'balanced', 'loud'};
  static const Set<String> _allowedDownloadQualities = {
    'low',
    'medium',
    'high',
    'lossless',
  };
  static const Set<String> _allowedReverbs = {
    'none',
    'SMALLROOM',
    'MEDIUMROOM',
    'LARGEROOM',
    'MEDIUMHALL',
    'LARGEHALL',
    'PLATE',
  };
  static final RegExp _localePattern = RegExp(r'^[A-Za-z]{2,5}(?:[-_][A-Za-z0-9]{2,4})?$');
  static final RegExp _langItemPattern = RegExp(r'^[A-Za-z0-9_-]{2,16}$');
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  /// Serializes all persistent user preferences into a JSON string.
  /// Sensitive credentials (e.g. Spotify secrets) are excluded by default for security.
  String exportSettingsToJson({bool includeSensitiveCredentials = false}) {
    final s = SettingsService.instance;
    final settingsMap = <String, dynamic>{
      'theme_mode': s.themeMode.name,
      'dynamic_accent': s.dynamicAccent,
      'player_ui_style': s.playerUiStyle.name,
      'fast_start_enabled': s.fastStartEnabled,
      'prefetch_lookahead': s.prefetchLookahead,
      'visualizer_style': s.visualizerStyle.name,
      'audio_normalization_enabled': s.audioNormalizationEnabled,
      'audio_normalization_target': s.audioNormalizationTarget,
      'audio_normalization_preamp_db': s.audioNormalizationPreampDb,
      'eq_preset': s.equalizerPreset,
      'eq_bass_boost_level': s.equalizerBassBoostLevel,
      'eq_treble_level': s.equalizerTrebleLevel,
      'eq_reverb': s.equalizerReverb,
      'app_language': s.appLanguage,
      'preferred_music_languages': s.preferredLanguages,
      'country_code': s.countryCode,
      'download_wifi_only': s.downloadWifiOnly,
      'cellular_data_saver': s.cellularDataSaver,
      'download_audio_quality': s.downloadAudioQuality,
      'download_storage_quota_mb': s.downloadStorageQuotaMB,
      'auto_download_liked_songs': s.autoDownloadLikedSongs,
      'sleep_timer_bedtime_mode': s.sleepTimerBedtimeMode,
      'reduced_motion_mode': s.reducedMotionMode,
      'wear_os_companion_enabled': s.isWearOsCompanionEnabled,
    };

    final payload = {
      'identifier': backupIdentifier,
      'schema_version': currentSchemaVersion,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'settings': settingsMap,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Validates a candidate JSON string without applying changes
  (bool, String?, Map<String, dynamic>?) validateSettingsJson(String jsonString) {
    if (utf8.encode(jsonString).length > _maxBackupBytes) {
      return (false, 'Settings backup exceeds maximum size (256 KB)', null);
    }
    try {
      final decoded = jsonDecode(jsonString);
      if (decoded is! Map<String, dynamic>) {
        return (false, 'Invalid backup format: root must be a JSON object', null);
      }
      if (decoded['identifier'] != backupIdentifier) {
        return (false, 'Invalid file: not a Prism Music settings backup', null);
      }
      final version = decoded['schema_version'];
      if (version is! int || version < 1 || version > currentSchemaVersion) {
        return (false, 'Unsupported settings backup schema version', null);
      }
      final rawSettings = decoded['settings'];
      if (rawSettings is! Map<String, dynamic>) {
        return (false, 'Backup contains no settings data', null);
      }
      return (true, null, rawSettings);
    } on FormatException {
      return (false, 'Corrupted JSON in settings backup', null);
    } catch (e) {
      return (false, 'Invalid settings backup payload', null);
    }
  }

  /// Imports and applies settings from a JSON string.
  /// Returns a [SettingsBackupResult] indicating success and count of restored keys.
  Future<SettingsBackupResult> importSettingsFromJson(String jsonString) async {
    final (isValid, error, settings) = validateSettingsJson(jsonString);
    if (!isValid || settings == null) {
      return SettingsBackupResult(
        isSuccess: false,
        error: error ?? 'Invalid backup payload',
      );
    }

    int restoredCount = 0;
    final s = SettingsService.instance;

    try {
      if (settings.containsKey('theme_mode')) {
        final modeName = settings['theme_mode'] as String?;
        final mode = ThemeMode.values.firstWhere(
          (m) => m.name == modeName,
          orElse: () => ThemeMode.dark,
        );
        await s.setThemeMode(mode);
        restoredCount++;
      }

      if (settings.containsKey('dynamic_accent')) {
        await s.setDynamicAccent(settings['dynamic_accent'] as bool? ?? false);
        restoredCount++;
      }

      if (settings.containsKey('player_ui_style')) {
        final style = PlayerUiStyleX.fromValue(settings['player_ui_style'] as String?);
        await s.setPlayerUiStyle(style);
        restoredCount++;
      }

      if (settings.containsKey('visualizer_style')) {
        final style = VisualizerStyleX.fromValue(settings['visualizer_style'] as String?);
        await s.setVisualizerStyle(style);
        restoredCount++;
      }

      if (settings.containsKey('fast_start_enabled')) {
        await s.setFastStartEnabled(settings['fast_start_enabled'] as bool? ?? true);
        restoredCount++;
      }

      if (settings.containsKey('prefetch_lookahead')) {
        final lookahead =
            ((settings['prefetch_lookahead'] as num?)?.toInt() ?? 2).clamp(0, 5);
        await s.setPrefetchLookahead(lookahead);
        restoredCount++;
      }

      if (settings.containsKey('audio_normalization_enabled')) {
        await s.setAudioNormalizationEnabled(settings['audio_normalization_enabled'] as bool? ?? true);
        restoredCount++;
      }

      if (settings.containsKey('audio_normalization_target')) {
        final rawTarget = settings['audio_normalization_target']?.toString().trim().toLowerCase() ?? 'balanced';
        final target = _allowedNormTargets.contains(rawTarget) ? rawTarget : 'balanced';
        await s.setAudioNormalizationTarget(target);
        restoredCount++;
      }

      if (settings.containsKey('audio_normalization_preamp_db')) {
        final preamp =
            ((settings['audio_normalization_preamp_db'] as num?)?.toDouble() ?? 0.0)
                .clamp(-12.0, 12.0);
        await s.setAudioNormalizationPreampDb(preamp);
        restoredCount++;
      }

      if (settings.containsKey('eq_preset')) {
        var preset = (settings['eq_preset']?.toString() ?? 'Normal')
            .replaceAll(_controlChars, '')
            .trim();
        if (preset.length > 40) preset = preset.substring(0, 40);
        await s.setEqualizerPreset(preset.isNotEmpty ? preset : 'Normal');
        restoredCount++;
      }

      if (settings.containsKey('eq_bass_boost_level')) {
        final bass =
            ((settings['eq_bass_boost_level'] as num?)?.toDouble() ?? 0.5)
                .clamp(0.0, 1.0);
        await s.setEqualizerBassBoostLevel(bass);
        restoredCount++;
      }

      if (settings.containsKey('eq_treble_level')) {
        final treble =
            ((settings['eq_treble_level'] as num?)?.toDouble() ?? 0.5)
                .clamp(0.0, 1.0);
        await s.setEqualizerTrebleLevel(treble);
        restoredCount++;
      }

      if (settings.containsKey('eq_reverb')) {
        final rawReverb = settings['eq_reverb']?.toString().trim() ?? 'none';
        final reverb = _allowedReverbs.contains(rawReverb) ? rawReverb : 'none';
        await s.setEqualizerReverb(reverb);
        restoredCount++;
      }

      if (settings.containsKey('app_language')) {
        final rawLang = settings['app_language']?.toString().trim() ?? 'en';
        final lang = _localePattern.hasMatch(rawLang) ? rawLang : 'en';
        await s.setAppLanguage(lang);
        restoredCount++;
      }

      if (settings.containsKey('preferred_music_languages')) {
        final langs = (settings['preferred_music_languages'] as List?)
                ?.take(20)
                .map((e) => e.toString().trim())
                .where((e) => _langItemPattern.hasMatch(e))
                .toList() ??
            <String>[];
        await s.setPreferredLanguages(langs.isNotEmpty ? langs : ['en']);
        restoredCount++;
      }

      if (settings.containsKey('country_code')) {
        final rawCountry = settings['country_code']?.toString().trim() ?? 'US';
        final country = _localePattern.hasMatch(rawCountry) ? rawCountry : 'US';
        await s.setCountryCode(country);
        restoredCount++;
      }

      if (settings.containsKey('download_wifi_only')) {
        await s.setDownloadWifiOnly(settings['download_wifi_only'] as bool? ?? true);
        restoredCount++;
      }

      if (settings.containsKey('cellular_data_saver')) {
        await s.setCellularDataSaver(settings['cellular_data_saver'] as bool? ?? false);
        restoredCount++;
      }

      if (settings.containsKey('download_audio_quality')) {
        final rawQuality = settings['download_audio_quality']?.toString().trim().toLowerCase() ?? 'high';
        final quality = _allowedDownloadQualities.contains(rawQuality) ? rawQuality : 'high';
        await s.setDownloadAudioQuality(quality);
        restoredCount++;
      }

      if (settings.containsKey('download_storage_quota_mb')) {
        final rawQuota = (settings['download_storage_quota_mb'] as num?)?.toInt() ?? 0;
        final quota = rawQuota == 0 ? 0 : rawQuota.clamp(256, 131072);
        await s.setDownloadStorageQuotaMB(quota);
        restoredCount++;
      }

      if (settings.containsKey('auto_download_liked_songs')) {
        await s.setAutoDownloadLikedSongs(settings['auto_download_liked_songs'] as bool? ?? false);
        restoredCount++;
      }

      if (settings.containsKey('sleep_timer_bedtime_mode')) {
        await s.setSleepTimerBedtimeMode(settings['sleep_timer_bedtime_mode'] as bool? ?? false);
        restoredCount++;
      }

      if (settings.containsKey('reduced_motion_mode')) {
        await s.setReducedMotionMode(settings['reduced_motion_mode'] as bool? ?? false);
        restoredCount++;
      }

      if (settings.containsKey('wear_os_companion_enabled')) {
        await s.setWearOsCompanionEnabled(settings['wear_os_companion_enabled'] as bool? ?? true);
        restoredCount++;
      }

      return SettingsBackupResult(
        isSuccess: true,
        restoredCount: restoredCount,
        settings: settings,
      );
    } catch (e) {
      logError('SettingsBackupService: Import error', e);
      return SettingsBackupResult(
        isSuccess: false,
        restoredCount: restoredCount,
        error: 'Failed to apply settings backup',
      );
    }
  }
}
