import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:prism_music/core/services/kids_mode_service.dart';

import '../helpers/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late KidsModeService service;

  setUp(() async {
    initTestHive('kids_mode_service_test');
    if (Hive.isBoxOpen('kids_mode_box')) {
      await Hive.box('kids_mode_box').clear();
    } else {
      final box = await Hive.openBox('kids_mode_box');
      await box.clear();
    }
    service = KidsModeService.instance;
    await service.initialize();
  });

  group('KidsModeService', () {
    test('enables with valid 4-digit PIN and verifies successfully', () async {
      final success = await service.setupPinAndEnable('1234');
      expect(success, isTrue);
      expect(service.isEnabled, isTrue);
      expect(service.hasPin, isTrue);

      expect(service.verifyPin('1234'), isTrue);
      expect(service.verifyPin('9999'), isFalse);

      final disabled = await service.verifyPinAndDisable('1234');
      expect(disabled, isTrue);
      expect(service.isEnabled, isFalse);
    });

    test('refuses invalid PIN formats', () async {
      expect(await service.setupPinAndEnable('12'), isFalse);
      expect(await service.setupPinAndEnable('abcd'), isFalse);
      expect(await service.setupPinAndEnable('-123'), isFalse);
      expect(await service.setupPinAndEnable('+123'), isFalse);
    });

    test('prevents overwriting existing PIN without currentPin and locks out after 5 failed attempts', () async {
      expect(await service.setupPinAndEnable('1234'), isTrue);
      expect(await service.setupPinAndEnable('9999'), isFalse);
      expect(await service.setupPinAndEnable('9999', currentPin: '0000'), isFalse);
      expect(await service.setupPinAndEnable('5678', currentPin: '1234'), isTrue);
      expect(service.verifyPin('5678'), isTrue);

      for (var i = 0; i < 5; i++) {
        expect(await service.verifyPinAndDisable('0000'), isFalse);
      }
      expect(service.isLockedOut, isTrue);
      expect(service.remainingLockout.inSeconds, greaterThan(0));
      // Even the correct PIN is rejected while locked out
      expect(await service.verifyPinAndDisable('5678'), isFalse);
    });

    test('uses word-boundary matching, checks album, and respects maskExplicitLyrics toggle', () async {
      await service.setupPinAndEnable('5678');

      final peacock = song('s_ok', 'Peacock Cocktail', artist: 'Clean Band')
          .copyWith(album: 'Summer');
      final explicitAlbum = song('s_alb', 'Nice Track', artist: 'Good Artist')
          .copyWith(album: 'Explicit Hits');

      expect(service.isSongChildSafe(peacock), isTrue);
      expect(service.isSongChildSafe(explicitAlbum), isFalse);

      expect(
        () => service.setMaskExplicitLyrics(false),
        throwsStateError,
      );
      await service.setMaskExplicitLyrics(false, pin: '5678');
      expect(service.sanitizeText('fuck shit'), 'fuck shit');

      await service.verifyPinAndDisable('5678');
    });

    test('detects explicit songs and filters them out when enabled', () async {
      await service.setupPinAndEnable('5678');

      final cleanSong = song('s1', 'Sunny Day', artist: 'Happy Band');
      final dirtySong1 = song('s2', 'Summer Shit', artist: 'Explicit Artist');
      final dirtySong2 = song('s3', 'Clean Title', artist: 'Motherfucker Gang');

      expect(service.isSongChildSafe(cleanSong), isTrue);
      expect(service.isSongChildSafe(dirtySong1), isFalse);
      expect(service.isSongChildSafe(dirtySong2), isFalse);

      final filtered = service.filterChildSafeSongs([cleanSong, dirtySong1, dirtySong2]);
      expect(filtered, hasLength(1));
      expect(filtered.first.id, equals('s1'));

      await service.verifyPinAndDisable('5678');
      // When disabled, all songs are safe
      expect(service.filterChildSafeSongs([cleanSong, dirtySong1]), hasLength(2));
    });

    test('sanitizeText masks explicit words with asterisks when enabled', () async {
      await service.setupPinAndEnable('4321');

      final text = 'This is a fuck test with shit words';
      final clean = service.sanitizeText(text);

      expect(clean, contains('f***'));
      expect(clean, contains('s***'));
      expect(clean, isNot(contains('fuck')));
      expect(clean, isNot(contains('shit')));

      await service.verifyPinAndDisable('4321');
    });
  });
}
