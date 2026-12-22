import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/di/injection.dart';
import 'package:prism_music/domain/entities/entities.dart';
import 'package:prism_music/domain/repositories/music_repository.dart';
import 'package:prism_music/presentation/blocs/player/player_state.dart';
import 'package:prism_music/presentation/widgets/player/layouts/canvas_player_layout.dart';
import 'package:prism_music/presentation/widgets/player/layouts/cassette_player_layout.dart';
import 'package:prism_music/presentation/widgets/player/layouts/classic_player_layout.dart';
import 'package:prism_music/presentation/widgets/player/layouts/full_bleed_player_layout.dart';
import 'package:prism_music/presentation/widgets/player/layouts/glass_player_layout.dart';
import 'package:prism_music/presentation/widgets/player/layouts/karaoke_player_layout.dart';
import 'package:prism_music/presentation/widgets/player/layouts/studio_player_layout.dart';
import 'package:prism_music/presentation/widgets/player/layouts/vinyl_player_layout.dart';

import '../helpers/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const testSong = Song(
    id: 'layout_song_1',
    title: 'Starlight Horizon',
    artist: 'Prism Ensemble',
    album: 'Neon Drift',
    duration: Duration(seconds: 240),
    thumbnails: Thumbnails(),
  );

  const playingState = PlayerState(
    status: PlayerStatus.playing,
    currentSong: testSong,
    position: Duration(seconds: 45),
    duration: Duration(seconds: 240),
  );

  setUp(() async {
    await getIt.reset();
    getIt.registerSingleton<MusicRepository>(FakeMusicRepository());
  });

  tearDown(() async {
    await getIt.reset();
  });

  Future<void> pumpLayout(WidgetTester tester, Widget layout) async {
    final playerBloc = buildTestPlayerBloc();
    addTearDown(playerBloc.close);
    playerBloc.emit(playingState);

    await pumpTestWidget(
      tester,
      Scaffold(body: layout),
      playerBloc: playerBloc,
      size: const Size(420, 860),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('ClassicPlayerLayout renders cleanly', (tester) async {
    await pumpLayout(
      tester,
      ClassicPlayerLayout(
        song: testSong,
        state: playingState,
        showLyrics: false,
        onToggleLyrics: () {},
        onArtistTap: (_) {},
        onProvenanceTap: () {},
      ),
    );
    expect(find.byType(ClassicPlayerLayout), findsOneWidget);
  });

  testWidgets('VinylPlayerLayout renders cleanly', (tester) async {
    await pumpLayout(
      tester,
      VinylPlayerLayout(
        song: testSong,
        state: playingState,
        showLyrics: false,
        onToggleLyrics: () {},
        onArtistTap: (_) {},
        onProvenanceTap: () {},
      ),
    );
    expect(find.byType(VinylPlayerLayout), findsOneWidget);
  });

  testWidgets('GlassPlayerLayout renders cleanly', (tester) async {
    await pumpLayout(
      tester,
      GlassPlayerLayout(
        song: testSong,
        state: playingState,
        dominantColor: null,
        showLyrics: false,
        onToggleLyrics: () {},
        onArtistTap: (_) {},
        onProvenanceTap: () {},
      ),
    );
    expect(find.byType(GlassPlayerLayout), findsOneWidget);
  });

  testWidgets('FullBleedPlayerLayout renders cleanly', (tester) async {
    await pumpLayout(
      tester,
      FullBleedPlayerLayout(
        song: testSong,
        state: playingState,
        dominantColor: null,
        showLyrics: false,
        onToggleLyrics: () {},
        onArtistTap: (_) {},
        onProvenanceTap: () {},
      ),
    );
    expect(find.byType(FullBleedPlayerLayout), findsOneWidget);
  });

  testWidgets('StudioPlayerLayout renders cleanly', (tester) async {
    await pumpLayout(
      tester,
      StudioPlayerLayout(
        song: testSong,
        state: playingState,
        dominantColor: null,
        showLyrics: false,
        onToggleLyrics: () {},
        onArtistTap: (_) {},
        onProvenanceTap: () {},
      ),
    );
    expect(find.byType(StudioPlayerLayout), findsOneWidget);
  });

  testWidgets('KaraokePlayerLayout renders cleanly', (tester) async {
    await pumpLayout(
      tester,
      KaraokePlayerLayout(
        song: testSong,
        state: playingState,
        dominantColor: null,
        lyricsText: '[00:01.00] Starlight',
        onExitKaraoke: () {},
      ),
    );
    expect(find.byType(KaraokePlayerLayout), findsOneWidget);
  });

  testWidgets('CanvasPlayerLayout renders cleanly', (tester) async {
    await pumpLayout(
      tester,
      CanvasPlayerLayout(
        song: testSong,
        state: playingState,
        dominantColor: null,
        showLyrics: false,
        onToggleLyrics: () {},
        onArtistTap: (_) {},
        onProvenanceTap: () {},
      ),
    );
    expect(find.byType(CanvasPlayerLayout), findsOneWidget);
  });

  testWidgets('CassettePlayerLayout renders cleanly', (tester) async {
    await pumpLayout(
      tester,
      CassettePlayerLayout(
        song: testSong,
        state: playingState,
        dominantColor: null,
        showLyrics: false,
        onToggleLyrics: () {},
        onArtistTap: (_) {},
        onProvenanceTap: () {},
      ),
    );
    expect(find.byType(CassettePlayerLayout), findsOneWidget);
  });
}
