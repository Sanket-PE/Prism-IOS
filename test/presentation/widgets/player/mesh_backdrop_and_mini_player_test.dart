import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/domain/entities/entities.dart';
import 'package:prism_music/presentation/blocs/player/player_bloc.dart';
import 'package:prism_music/presentation/blocs/player/player_event.dart';
import 'package:prism_music/presentation/blocs/player/player_state.dart';
import 'package:prism_music/presentation/pages/player_page.dart';
import 'package:prism_music/presentation/widgets/player/mesh_backdrop.dart';
import 'package:prism_music/presentation/widgets/player/mini_player.dart';

import '../../../helpers/fakes.dart';

Song _testSong([String id = 's1']) => Song(
      id: id,
      title: 'Test Track',
      artist: 'Test Artist',
      duration: const Duration(seconds: 200),
      thumbnails: const Thumbnails(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MeshBackdrop', () {
    testWidgets(
        'stops animating when isPlaying flips true -> false or disableAnimations is true without throwing',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MeshBackdrop(
              dominantColor: Color(0xFF6355E8),
              isPlaying: true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      var tickerMode = tester.widget<TickerMode>(
        find.descendant(
          of: find.byType(MeshBackdrop),
          matching: find.byType(TickerMode),
        ),
      );
      expect(tickerMode.enabled, isTrue);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MeshBackdrop(
              dominantColor: Color(0xFF6355E8),
              isPlaying: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      tickerMode = tester.widget<TickerMode>(
        find.descendant(
          of: find.byType(MeshBackdrop),
          matching: find.byType(TickerMode),
        ),
      );
      expect(tickerMode.enabled, isFalse);

      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: MeshBackdrop(
                dominantColor: Color(0xFF6355E8),
                isPlaying: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      tickerMode = tester.widget<TickerMode>(
        find.descendant(
          of: find.byType(MeshBackdrop),
          matching: find.byType(TickerMode),
        ),
      );
      expect(tickerMode.enabled, isFalse);
      expect(tester.takeException(), isNull);
    });
  });

  group('MiniPlayer & PrismPersistentMiniPlayer', () {
    testWidgets('MiniPlayer vertical swipe-up opens PlayerPage',
        (tester) async {
      final playerBloc = buildTestPlayerBloc();
      addTearDown(playerBloc.close);
      playerBloc.emit(
        PlayerState(
          status: PlayerStatus.paused,
          currentSong: _testSong(),
        ),
      );

      await pumpTestWidget(
        tester,
        const Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: MiniPlayer(),
          ),
        ),
        playerBloc: playerBloc,
      );

      await tester.fling(
        find.byType(MiniPlayer),
        const Offset(0, -120),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(PlayerPage), findsOneWidget);
    });

    testWidgets(
        'PrismPersistentMiniPlayer does not rebuild MiniPlayer on PositionUpdateEvent ticks',
        (tester) async {
      final playerBloc = buildTestPlayerBloc();
      addTearDown(playerBloc.close);
      final song = _testSong();
      playerBloc.emit(
        PlayerState(
          status: PlayerStatus.playing,
          currentSong: song,
          duration: const Duration(seconds: 200),
          position: const Duration(seconds: 10),
        ),
      );

      var wrapperBuilderRuns = 0;
      await pumpTestWidget(
        tester,
        Scaffold(
          body: BlocBuilder<PlayerBloc, PlayerState>(
            buildWhen: (prev, curr) =>
                (prev.currentSong != null) != (curr.currentSong != null),
            builder: (context, _) {
              wrapperBuilderRuns++;
              return const PrismPersistentMiniPlayer();
            },
          ),
        ),
        playerBloc: playerBloc,
      );

      final miniElement = tester.element(find.byType(MiniPlayer));
      final initialRuns = wrapperBuilderRuns;

      // Emit duration + multiple position-only ticks
      playerBloc.add(const DurationUpdateEvent(Duration(seconds: 200)));
      playerBloc.add(const PositionUpdateEvent(Duration(seconds: 40)));
      playerBloc.add(const PositionUpdateEvent(Duration(seconds: 80)));
      playerBloc.add(const PositionUpdateEvent(Duration(seconds: 100)));
      await tester.pump();

      expect(wrapperBuilderRuns, initialRuns);
      expect(miniElement.dirty, isFalse);

      final indicator = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(indicator.value, closeTo(0.5, 0.05));
    });
  });
}
