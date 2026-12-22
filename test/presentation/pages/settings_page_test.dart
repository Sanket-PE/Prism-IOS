import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:prism_music/core/services/kids_mode_service.dart';
import 'package:prism_music/core/services/settings_service.dart';
import 'package:prism_music/presentation/pages/settings_page.dart';

import '../../helpers/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('settings_page_test_');
    Hive.init(tempDir.path);
    await SettingsService.instance.initialize();
    await KidsModeService.instance.initialize();
    await KidsModeService.instance.setupPinAndEnable('1234');
    PackageInfo.setMockInitialValues(
      appName: 'Prism Music',
      packageName: 'com.prism.music',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {}
    }
  });

  group('SettingsPage', () {
    testWidgets(
        'searching nonexistent term renders empty state with Clear search button',
        (tester) async {
      await pumpTestWidget(
        tester,
        const SettingsPage(),
        size: const Size(600, 1200),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.enterText(find.byType(TextField), 'zzznonexistentzzz');
      await tester.pump();

      expect(
        find.text('No settings match "zzznonexistentzzz"'),
        findsOneWidget,
      );
      expect(find.text('Clear search'), findsOneWidget);

      await tester.tap(find.text('Clear search'));
      await tester.pump();

      expect(find.text('Account & Services'), findsOneWidget);
    });

    testWidgets(
        'changing Parent PIN when hasPin is true renders Current 4-digit PIN field',
        (tester) async {
      await pumpTestWidget(
        tester,
        const SettingsPage(),
        size: const Size(600, 1200),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Filter to Kids & Safety so the tile is immediately visible
      await tester.enterText(find.byType(TextField), 'kids');
      await tester.pump();

      await tester.tap(find.text('Change Parent PIN'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Current 4-digit PIN'), findsOneWidget);
      expect(find.text('New 4-digit PIN'), findsOneWidget);
      expect(find.text('Confirm 4-digit PIN'), findsOneWidget);
    });
  });
}
