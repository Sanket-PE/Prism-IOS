import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Keystore and Signing Security Audit', () {
    test('android/app/debug.keystore is not present in repository', () {
      final keystoreFile = File('android/app/debug.keystore');
      expect(keystoreFile.existsSync(), isFalse);
    });

    test('.gitignore excludes private keystore and properties files', () {
      final gitignoreFile = File('.gitignore');
      expect(gitignoreFile.existsSync(), isTrue);
      final content = gitignoreFile.readAsStringSync();

      expect(content, contains('key.properties'));
      expect(content, contains('*.keystore'));
      expect(content, contains('*.jks'));
      expect(content, contains('*.p12'));
    });

    test('no release keys, keystores or key.properties are tracked in git index', () {
      final result = Process.runSync('git', [
        'ls-files',
        'android/key.properties',
        '*.keystore',
        '*.jks',
        '*.p12',
      ]);
      expect(result.exitCode, equals(0));
      final trackedFiles = (result.stdout as String).trim();
      expect(trackedFiles, isEmpty,
          reason: 'No signing keys, keystores, or key.properties should ever be tracked in git: $trackedFiles');
    });
  });
}
