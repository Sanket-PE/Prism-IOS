import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/di/injection.dart';
import 'package:prism_music/presentation/pages/charts_hub_page.dart';
import 'package:prism_music/presentation/pages/home_tab.dart';
import 'package:prism_music/presentation/pages/library_tab.dart';
import 'package:prism_music/presentation/pages/settings_page.dart';

import '../helpers/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await getIt.reset();
    initTestHive('responsive_360');
  });

  tearDown(() async {
    await getIt.reset();
  });

  Future<void> pumpAt360dp(
    WidgetTester tester,
    Widget child,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpTestWidget(
      tester,
      child,
      size: const Size(360, 640),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('HomeTab renders without overflow at 360x640 with 1.3x text scale',
      (tester) async {
    registerTestGetIt(
      musicRepository: FakeMusicRepository(),
      recommendationService: FakeRecommendationService(),
    );
    await pumpAt360dp(tester, const HomeTab());
  });

  testWidgets('ChartsHubPage renders without overflow at 360x640 with 1.3x text scale',
      (tester) async {
    await pumpAt360dp(tester, const ChartsHubPage(embedded: true));
  });

  testWidgets('LibraryTab renders without overflow at 360x640 with 1.3x text scale',
      (tester) async {
    await pumpAt360dp(tester, const LibraryTab());
  });

  testWidgets('SettingsPage renders without overflow at 360x640 with 1.3x text scale',
      (tester) async {
    await pumpAt360dp(tester, const SettingsPage());
  });
}
