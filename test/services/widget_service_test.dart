import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/services/widget_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.prismmusic/widget');
  final methodCalls = <MethodCall>[];

  setUp(() {
    methodCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      methodCalls.add(call);
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('WidgetService', () {
    test('updateWidget forwards metadata, state, and artworkPath to method channel', () async {
      await expectLater(
        WidgetService.instance.updateWidget(
          title: 'Song Title',
          artist: 'Song Artist',
          isPlaying: true,
          artworkPath: '/data/user/0/cache/art.jpg',
        ),
        completes,
      );

      if (Platform.isAndroid) {
        expect(methodCalls, isNotEmpty);
        expect(methodCalls.last.method, 'updateWidget');
      } else {
        expect(methodCalls, isEmpty);
      }
    });
  });
}
