import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/domain/entities/entities.dart';
import 'package:prism_music/presentation/blocs/player/player_event.dart';
import 'package:prism_music/presentation/blocs/player/player_state.dart';
import 'package:prism_music/presentation/pages/home_page.dart';
import 'package:prism_music/presentation/widgets/desktop/desktop_sidebar.dart';
import 'package:prism_music/presentation/widgets/player/mini_player.dart';

import '../../helpers/fakes.dart';

Song _song(String id, String title) => Song(
      id: id,
      title: title,
      artist: 'Artist $id',
      duration: const Duration(seconds: 180),
      thumbnails: const Thumbnails(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('HomePage shell', () {
    testWidgets(
        'mobile HomePage does not rebuild MiniPlayer on PositionUpdateEvent ticks',
        (tester) async {
      final playerBloc = buildTestPlayerBloc();
      addTearDown(playerBloc.close);
      final song = _song('m1', 'Mobile Track');
      playerBloc.emit(
        PlayerState(
          status: PlayerStatus.playing,
          currentSong: song,
          queue: [song],
          queueIndex: 0,
          duration: const Duration(seconds: 180),
          position: const Duration(seconds: 10),
        ),
      );

      await pumpTestWidget(
        tester,
        HomePage(
          enableUpdateCheck: false,
          tabBuilders: [
            (_) => const Center(child: Text('Tab 0')),
            (_) => const Center(child: Text('Tab 1')),
            (_) => const Center(child: Text('Tab 2')),
            (_) => const Center(child: Text('Tab 3')),
          ],
        ),
        playerBloc: playerBloc,
        size: const Size(400, 800),
      );

      final miniElement = tester.element(find.byType(MiniPlayer));
      expect(miniElement.dirty, isFalse);

      playerBloc.add(const DurationUpdateEvent(Duration(seconds: 180)));
      playerBloc.add(const PositionUpdateEvent(Duration(seconds: 45)));
      playerBloc.add(const PositionUpdateEvent(Duration(seconds: 90)));
      await tester.pump();

      expect(miniElement.dirty, isFalse);
      final indicator = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(indicator.value, closeTo(0.5, 0.05));
    });

    testWidgets(
        'desktop wide layout renders DesktopSidebar and toggles queue panel',
        (tester) async {
      final playerBloc = buildTestPlayerBloc();
      addTearDown(playerBloc.close);
      final s1 = _song('d1', 'Desktop One');
      final s2 = _song('d2', 'Desktop Two');
      playerBloc.emit(
        PlayerState(
          status: PlayerStatus.paused,
          currentSong: s1,
          queue: [s1, s2],
          queueIndex: 0,
        ),
      );

      await pumpTestWidget(
        tester,
        HomePage(
          enableUpdateCheck: false,
          tabBuilders: [
            (_) => const Center(child: Text('Tab 0')),
            (_) => const Center(child: Text('Tab 1')),
            (_) => const Center(child: Text('Tab 2')),
            (_) => const Center(child: Text('Tab 3')),
          ],
        ),
        playerBloc: playerBloc,
        size: const Size(1360, 800),
      );

      expect(find.byType(DesktopSidebar), findsOneWidget);
      expect(find.text('Up Next'), findsOneWidget);
      expect(find.text('Desktop Two'), findsOneWidget);

      await tester.tap(find.text('Queue'));
      await tester.pump();
      expect(find.text('Up Next'), findsNothing);

      await tester.tap(find.text('Queue'));
      await tester.pump();
      expect(find.text('Up Next'), findsOneWidget);
    });
  });
}
