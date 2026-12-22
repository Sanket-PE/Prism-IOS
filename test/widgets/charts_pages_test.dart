import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/di/injection.dart';
import 'package:prism_music/core/services/chart_service.dart';
import 'package:prism_music/domain/repositories/music_repository.dart';
import 'package:prism_music/presentation/blocs/player/player_bloc.dart';
import 'package:prism_music/presentation/pages/chart_page.dart';
import 'package:prism_music/presentation/pages/charts_hub_page.dart';
import 'package:prism_music/presentation/widgets/player/mini_player.dart';
import 'package:prism_music/presentation/widgets/prism/prism_states.dart';

import '../helpers/fakes.dart';

class _StubHttpClientAdapter implements HttpClientAdapter {
  _StubHttpClientAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeMusicRepository musicRepo;
  late PlayerBloc playerBloc;

  setUp(() async {
    await getIt.reset();
    ChartService.instance.resetForTesting();
    final stubDio = Dio()
      ..httpClientAdapter = _StubHttpClientAdapter(
        (options) async => ResponseBody.fromString('error', 503),
      );
    ChartService.instance.setDioForTesting(stubDio);
    musicRepo = FakeMusicRepository();
    getIt.registerSingleton<MusicRepository>(musicRepo);
    playerBloc = buildTestPlayerBloc();
  });

  tearDown(() async {
    ChartService.instance.resetForTesting();
    playerBloc.close();
    await getIt.reset();
  });

  testWidgets('hub renders chart cards, region badge, language chip & sync pill',
      (tester) async {
    await tester.pumpWidget(wrapForTests(const ChartsHubPage()));
    await tester.pump();

    expect(find.text('Billboard Hot 100'), findsWidgets);
    expect(find.text('Spotify Global Top 50'), findsWidgets);
    expect(find.text('Apple Music Top 100 (United States)'), findsWidgets);
    expect(find.text('United States'), findsOneWidget);
    expect(find.byIcon(Icons.translate_rounded), findsOneWidget);
    expect(find.text('Live Feeds'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 700));
  });

  testWidgets('hub standalone renders persistent mini player scaffold',
      (tester) async {
    await tester.pumpWidget(wrapForTests(
      const ChartsHubPage(embedded: false),
      playerBloc: playerBloc,
    ));
    await tester.pump();

    expect(find.byType(PrismPersistentMiniPlayer), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
  });

  testWidgets('chart page shows error state when live fetch fails',
      (tester) async {
    final dio = Dio()
      ..httpClientAdapter = _StubHttpClientAdapter(
        (options) async => ResponseBody.fromString('Server error', 503),
      );
    ChartService.instance.setDioForTesting(dio);

    final chart = ChartService.getAvailableCharts('US', 'United States').first;

    await tester.pumpWidget(wrapForTests(
      ChartPage(chart: chart),
      playerBloc: playerBloc,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(PrismErrorState), findsOneWidget);
  });

  testWidgets('chart page renders live songs, freshness badge and filter',
      (tester) async {
    final dio = Dio()
      ..httpClientAdapter = _StubHttpClientAdapter(
        (options) async => ResponseBody.fromString(
          jsonEncode({
            'feed': {
              'updated': '2026-12-01',
              'results': [
                {'id': '1', 'name': 'Chart Topper', 'artistName': 'Artist 1'},
                {'id': '2', 'name': 'Runner Up', 'artistName': 'Artist 2'},
                {'id': '3', 'name': 'Bronze Track', 'artistName': 'Artist 3'},
                {'id': '4', 'name': 'Fourth Track', 'artistName': 'Artist 4'},
              ],
            },
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );
    ChartService.instance.setDioForTesting(dio);

    final chart = ChartService.getAvailableCharts('US', 'United States').first;

    await tester.pumpWidget(wrapForTests(
      ChartPage(chart: chart),
      playerBloc: playerBloc,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Chart Topper'), findsOneWidget);
    expect(find.text('Runner Up'), findsOneWidget);
    expect(find.text('Fourth Track'), findsOneWidget);
    expect(find.text('Play all'), findsOneWidget);
    expect(find.textContaining('2026-12-01'), findsOneWidget);

    // Filter chart to only Fourth Track
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Fourth');
    await tester.pump();

    expect(find.text('Fourth Track'), findsOneWidget);
    expect(find.text('Chart Topper'), findsNothing);
  });
}
