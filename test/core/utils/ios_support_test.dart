import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:prism_music/core/services/app_update_service.dart';
import 'package:prism_music/core/utils/ios_support.dart';

const _oldRoot =
    '/var/mobile/Containers/Data/Application/11111111-2222-3333-4444-555555555555';
const _newRoot =
    '/var/mobile/Containers/Data/Application/AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE';

void main() {
  tearDown(() => IosSupport.debugIsIosOverride = null);

  group('canPlay', () {
    test('refuses WebM, Opus and Ogg on iOS only', () {
      const unsupported = ['webm', 'audio/webm; codecs="opus"', 'audio/ogg'];

      IosSupport.debugIsIosOverride = true;
      for (final type in unsupported) {
        expect(IosSupport.canPlay(type), isFalse, reason: type);
      }
      expect(IosSupport.canPlay('mp4'), isTrue);
      expect(IosSupport.canPlay('audio/mp4; codecs="mp4a.40.2"'), isTrue);
      expect(IosSupport.canPlay(null), isTrue);

      IosSupport.debugIsIosOverride = false;
      for (final type in unsupported) {
        expect(IosSupport.canPlay(type), isTrue, reason: type);
      }
    });
  });

  group('rebase', () {
    test('moves nested container paths and keeps everything else', () {
      final result = IosSupport.rebase({
        'localPath': '$_oldRoot/Documents/a.m4a',
        'title': 'Song',
        'fileSize': 42,
        'queue': [
          {'streamUrl': 'file://$_oldRoot/Documents/b.m4a'},
          {'streamUrl': 'https://example.com/c.m4a'},
        ],
      }, _newRoot);

      expect(result, {
        'localPath': '$_newRoot/Documents/a.m4a',
        'title': 'Song',
        'fileSize': 42,
        'queue': [
          {'streamUrl': 'file://$_newRoot/Documents/b.m4a'},
          {'streamUrl': 'https://example.com/c.m4a'},
        ],
      });
    });

    test('returns the same instance when nothing changes', () {
      final value = {'localPath': '$_newRoot/Documents/a.m4a'};
      expect(identical(IosSupport.rebase(value, _newRoot), value), isTrue);
      expect(IosSupport.containerRootOf('/storage/emulated/0/a.m4a'), isNull);
    });
  });

  test('stored downloads follow the app to a new container', () async {
    final dir = await Directory.systemTemp.createTemp('ios_support_test');
    addTearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    Hive.init(dir.path);
    final downloads = await Hive.openBox('downloads');
    await downloads.put('song', {'localPath': '$_oldRoot/Documents/a.m4a'});

    await IosSupport.rebaseStoredPaths(_newRoot);

    expect(
      (downloads.get('song') as Map)['localPath'],
      '$_newRoot/Documents/a.m4a',
    );
  });

  test('update check is disabled on iOS', () async {
    IosSupport.debugIsIosOverride = true;
    expect(await AppUpdateService.instance.checkForUpdate(force: true), isNull);
  });
}
