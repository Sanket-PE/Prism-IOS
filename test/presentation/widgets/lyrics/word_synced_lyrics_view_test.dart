import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/presentation/blocs/player/player_bloc.dart';
import 'package:prism_music/presentation/blocs/player/player_event.dart';
import 'package:prism_music/presentation/widgets/lyrics/word_synced_lyrics_view.dart';

import '../../../helpers/fakes.dart';

const _sampleYrcLyrics = '''
[00:01.00](0,1000,0)Hello (1000,1000,0)World
[00:04.00](0,1000,0)Second (1000,1000,0)Line
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WordSyncedLyricsView', () {
    testWidgets('renders readable non-white text in Light Mode',
        (tester) async {
      final playerBloc = buildTestPlayerBloc();
      addTearDown(playerBloc.close);
      playerBloc.add(const DurationUpdateEvent(Duration(seconds: 30)));
      playerBloc.add(const PositionUpdateEvent(Duration(milliseconds: 1200)));

      await tester.pumpWidget(
        BlocProvider<PlayerBloc>.value(
          value: playerBloc,
          child: MaterialApp(
            theme: ThemeData.light(),
            home: const Scaffold(
              body: WordSyncedLyricsView(
                rawLyrics: '[00:01.00]First line\n[00:05.00]Second line',
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final textWidget = tester.widget<AnimatedDefaultTextStyle>(
        find.byType(AnimatedDefaultTextStyle).first,
      );
      expect(textWidget.style.color, isNot(Colors.white));
      expect(
        textWidget.style.color!.computeLuminance(),
        lessThan(0.5),
      );
    });

    testWidgets(
        'handles progress >= 0.98 word sweep without LinearGradient stop assertion errors',
        (tester) async {
      final playerBloc = buildTestPlayerBloc();
      addTearDown(playerBloc.close);
      playerBloc.add(const DurationUpdateEvent(Duration(seconds: 30)));
      playerBloc.add(const PositionUpdateEvent(Duration(milliseconds: 1985)));

      await tester.pumpWidget(
        BlocProvider<PlayerBloc>.value(
          value: playerBloc,
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const Scaffold(
              body: WordSyncedLyricsView(rawLyrics: _sampleYrcLyrics),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(ShaderMask), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'respects disableAnimations and taps a lyric line to dispatch SeekEvent',
        (tester) async {
      final playerBloc = buildTestPlayerBloc();
      addTearDown(playerBloc.close);
      playerBloc.add(const DurationUpdateEvent(Duration(seconds: 30)));
      playerBloc.add(const PositionUpdateEvent(Duration(milliseconds: 1200)));

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: BlocProvider<PlayerBloc>.value(
            value: playerBloc,
            child: MaterialApp(
              theme: ThemeData.dark(),
              home: const Scaffold(
                body: WordSyncedLyricsView(
                  rawLyrics: '[00:01.00]First line\n[00:05.00]Second line',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // Reduced motion disables blur ImageFiltered
      expect(find.byType(ImageFiltered), findsNothing);

      // Tapping second line seeks to 5s
      await tester.tap(find.text('Second line'));
      await tester.pump(const Duration(milliseconds: 50));

      expect(playerBloc.state.position, const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });
  });
}
