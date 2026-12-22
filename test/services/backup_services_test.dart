import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/services/local_backup_service.dart';
import 'package:prism_music/core/services/settings_backup_service.dart';
import 'package:prism_music/core/services/settings_service.dart';

import '../helpers/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    initTestHive('backup_services_security_test');
    await SettingsService.instance.initialize();
  });

  group('LocalBackupService security validation', () {
    test('rejects payloads exceeding nesting depth 12', () {
      dynamic nested = {'leaf': 'v'};
      for (var i = 0; i < 15; i++) {
        nested = {'n': nested};
      }
      final payload = <String, dynamic>{
        'version': 2,
        'boxes': {
          'playlists': {
            'p1': nested,
          },
        },
      };
      expect(LocalBackupService.validateRestoredPayload(payload), isNull);
    });

    test('strips untrusted LAN/file URLs from restored entries', () {
      final payload = <String, dynamic>{
        'version': 2,
        'boxes': {
          'liked_songs': {
            's1': {
              'id': 's1',
              'title': 'Track',
              'thumbnailUrl': 'http://127.0.0.1:8080/evil.png',
              'artworkUrl': 'file:///etc/passwd',
              'streamUrl': 'https://i.ytimg.com/vi/abc/hqdefault.jpg',
              'thumbnails': {
                'small': 'http://192.168.1.1/lan.png',
                'medium': 'https://i.ytimg.com/vi/abc/mqdefault.jpg',
              },
            },
          },
        },
      };

      final validated = LocalBackupService.validateRestoredPayload(payload);
      expect(validated, isNotNull);
      final songMap = validated!['liked_songs']!['s1'] as Map<String, dynamic>;
      expect(songMap.containsKey('thumbnailUrl'), isFalse);
      expect(songMap.containsKey('artworkUrl'), isFalse);
      expect(songMap['streamUrl'], 'https://i.ytimg.com/vi/abc/hqdefault.jpg');
      final thumbs = songMap['thumbnails'] as Map<String, dynamic>;
      expect(thumbs.containsKey('small'), isFalse);
      expect(thumbs['medium'], 'https://i.ytimg.com/vi/abc/mqdefault.jpg');
    });
  });

  group('SettingsBackupService security validation', () {
    test('rejects >256 KB JSON and unknown schema_version', () {
      final huge = jsonEncode({
        'identifier': SettingsBackupService.backupIdentifier,
        'schema_version': 1,
        'settings': {'pad': 'A' * (260 * 1024)},
      });
      final (okHuge, errHuge, _) =
          SettingsBackupService.instance.validateSettingsJson(huge);
      expect(okHuge, isFalse);
      expect(errHuge, contains('256 KB'));

      final badVer = jsonEncode({
        'identifier': SettingsBackupService.backupIdentifier,
        'schema_version': 99,
        'settings': {},
      });
      final (okVer, errVer, _) =
          SettingsBackupService.instance.validateSettingsJson(badVer);
      expect(okVer, isFalse);
      expect(errVer, contains('schema version'));
    });

    test('clamps audio_normalization_preamp_db and prefetch_lookahead on import', () async {
      final payload = jsonEncode({
        'identifier': SettingsBackupService.backupIdentifier,
        'schema_version': 1,
        'settings': {
          'audio_normalization_preamp_db': 999.0,
          'prefetch_lookahead': 999,
          'download_storage_quota_mb': 99999999,
          'eq_bass_boost_level': -5.0,
        },
      });

      final res = await SettingsBackupService.instance.importSettingsFromJson(payload);
      expect(res.isSuccess, isTrue);
      expect(SettingsService.instance.audioNormalizationPreampDb, 12.0);
      expect(SettingsService.instance.prefetchLookahead, 5);
      expect(SettingsService.instance.downloadStorageQuotaMB, 131072);
      expect(SettingsService.instance.equalizerBassBoostLevel, 0.0);
    });
  });
}
