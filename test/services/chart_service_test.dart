import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/di/injection.dart';
import 'package:prism_music/core/services/chart_service.dart';
import 'package:prism_music/domain/repositories/music_repository.dart';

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

ResponseBody _jsonBody(Object data, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ChartService.instance.resetForTesting();
  });

  tearDown(() {
    ChartService.instance.resetForTesting();
  });

  group('ChartService.getAvailableCharts', () {
    test('returns charts with unique ids and accurate global/regional labels',
        () {
      final charts = ChartService.getAvailableCharts('US', 'United States');
      expect(charts.length, greaterThanOrEqualTo(8));
      expect(charts.map((c) => c.id).toSet().length, charts.length);

      final appleGlobal =
          charts.firstWhere((c) => c.id == 'apple_top100_global');
      expect(appleGlobal.region, 'GLOBAL');
      expect(appleGlobal.playlistId, 'pl.d25f5d1181894928af76c85c967f8f31');

      final spotifyUs = charts.firstWhere((c) => c.id == 'spotify_top50_US');
      expect(spotifyUs.playlistId, '37i9dQZEVXbLRQDuF5jeBZ');
    });

    test('excludes unrelated language charts unless selected in preferences',
        () {
      final withoutTamil = ChartService.getAvailableCharts(
        'IN',
        'India',
        preferredLanguages: const ['English', 'Hindi'],
      );
      final idsWithout = withoutTamil.map((c) => c.id).toList();
      expect(idsWithout, contains('yt_lang_IN_hindi'));
      expect(idsWithout, isNot(contains('yt_lang_IN_tamil')));
      expect(idsWithout, isNot(contains('yt_lang_IN_telugu')));
      expect(idsWithout, isNot(contains('yt_lang_IN_bhojpuri')));

      final noLangs = ChartService.getAvailableCharts('US', 'United States');
      expect(
        noLangs.where((c) => c.id.startsWith('yt_lang_')),
        isEmpty,
      );
    });
  });

  group('Real chart parsers', () {
    test('parses Apple Marketing Tools RSS v2 with upscaled artwork', () {
      final chart =
          ChartService.getAvailableCharts('US', 'United States').first;
      final result = ChartService.parseAppleRssV2Json({
        'feed': {
          'updated': 'Tue, 1 Dec 2026 13:28:47 +0000',
          'results': [
            {
              'id': '1441164670',
              'name': 'All I Want for Christmas Is You',
              'artistName': 'Mariah Carey',
              'artworkUrl100':
                  'https://is1-ssl.mzstatic.com/image/thumb/Music/100x100bb.jpg',
            },
          ],
        },
      }, chart);

      expect(result.songs, hasLength(1));
      expect(result.songs.first.title, 'All I Want for Christmas Is You');
      expect(result.songs.first.artist, 'Mariah Carey');
      expect(result.songs.first.thumbnails.high, contains('600x600bb.'));
      expect(result.chartDate, 'Tue, 1 Dec 2026 13:28:47 +0000');
    });

    test('parses Billboard Hot 100 JSON with date, peak and delta', () {
      final chart = ChartService.getAvailableCharts('US', 'United States')
          .firstWhere((c) => c.id == 'billboard_hot100');
      final result = ChartService.parseBillboardHot100Json({
        'date': '2026-11-28',
        'data': [
          {
            'song': 'Song A',
            'artist': 'Artist A',
            'this_week': 1,
            'last_week': 3,
            'peak_position': 1,
            'weeks_on_chart': 5,
          },
          {
            'song': 'Song B',
            'artist': 'Artist B',
            'this_week': 2,
            'last_week': null,
            'peak_position': 2,
            'weeks_on_chart': 1,
          },
        ],
      }, chart);

      expect(result.chartDate, '2026-11-28');
      expect(result.songs, hasLength(2));
      expect(result.songs[0].recommendationReason, contains('▲ 2'));
      expect(result.songs[1].recommendationReason, contains('● NEW'));
    });

    test('parses Kworb WW extracting Pts (not Days) and decoding entities',
        () {
      final chart = ChartService.getAvailableCharts('US', 'United States')
          .firstWhere((c) => c.id == 'kworb_worldwide');
      const html = '''
      <table>
        <tr><td>1</td><td>=</td><td class="mp text"><div>Mariah Carey - All I Want for Christmas Is You</div></td><td>872</td><td>1</td><td class="np mini text">(x82)</td><td>13934</td><td>+1205</td></tr>
        <tr><td>2</td><td>+1</td><td class="mp text"><div>Justice &amp; SZA - Flower</div></td><td>11</td><td>1</td><td class="np mini text">(x2)</td><td>12684</td><td>+1419</td></tr>
      </table>
      ''';

      final result = ChartService.parseKworbWorldwideHtml(html, chart);
      expect(result.songs, hasLength(2));
      expect(result.songs[0].recommendationReason, contains('13934 pts'));
      expect(result.songs[0].recommendationReason, isNot(contains('872 pts')));
      expect(result.songs[1].artist, 'Justice & SZA');
      expect(result.songs[1].recommendationReason, contains('▲ 1'));
    });

    test('parses Kworb Spotify Daily HTML mirror', () {
      final chart = ChartService.getAvailableCharts('US', 'United States')
          .firstWhere((c) => c.id == 'spotify_top50_global');
      const html = '''
      <table>
        <tr><td class="np">1</td><td class="np">=</td><td class="text mp"><div><a href="../artist/1.html">Wham!</a> - <a href="../track/2.html">Last Christmas</a></div></td><td>592</td><td>1</td><td class="np mini text">(x5)</td><td>6,027,750</td></tr>
      </table>
      ''';

      final result = ChartService.parseKworbSpotifyDailyHtml(html, chart);
      expect(result.songs, hasLength(1));
      expect(result.songs.first.artist, 'Wham!');
      expect(result.songs.first.title, 'Last Christmas');
      expect(result.songs.first.recommendationReason, contains('6,027,750'));
    });

    test('parses Spotify Public Charts JSON', () {
      final chart = ChartService.getAvailableCharts('US', 'United States')
          .firstWhere((c) => c.id == 'spotify_top50_global');
      final result = ChartService.parseSpotifyPublicChartsJson({
        'chartEntryViewResponses': [
          {
            'displayChart': {'date': '2026-11-26'},
            'entries': [
              {
                'chartEntryData': {'currentRank': 1, 'previousRank': 4},
                'trackMetadata': {
                  'trackName': 'Track One',
                  'trackUri': 'spotify:track:abc123',
                  'displayImageUri': 'https://i.scdn.co/image/test',
                  'artists': [
                    {'name': 'Artist One'},
                  ],
                },
              },
            ],
          },
        ],
      }, chart);

      expect(result.chartDate, '2026-11-26');
      expect(result.songs, hasLength(1));
      expect(result.songs.first.spotifyId, 'abc123');
      expect(result.songs.first.recommendationReason, contains('▲ 3'));
    });

    test('parses YouTube FEmusic_charts and VL browse (tabs[0] fallback)', () {
      final discovered = ChartService.parseYouTubeChartsBrowseJson({
        'contents': {
          'singleColumnBrowseResultsRenderer': {
            'tabs': [
              {
                'tabRenderer': {
                  'content': {
                    'sectionListRenderer': {
                      'contents': [
                        {
                          'musicCarouselShelfRenderer': {
                            'contents': [
                              {
                                'musicTwoRowItemRenderer': {
                                  'title': {
                                    'runs': [
                                      {'text': 'Trending 20 United States'}
                                    ],
                                  },
                                  'navigationEndpoint': {
                                    'browseEndpoint': {
                                      'browseId': 'VLOLAK5uy_test_us'
                                    },
                                  },
                                },
                              },
                            ],
                          },
                        },
                      ],
                    },
                  },
                },
              },
            ],
          },
        },
      });
      expect(discovered, hasLength(1));
      expect(discovered.first.playlistId, 'OLAK5uy_test_us');
      expect(discovered.first.isTrending, isTrue);

      final songs = ChartService.parseYouTubePlaylistBrowseJson({
        'contents': {
          'twoColumnBrowseResultsRenderer': {
            'tabs': [
              {
                'tabRenderer': {
                  'content': {
                    'sectionListRenderer': {
                      'contents': [
                        {
                          'musicPlaylistShelfRenderer': {
                            'contents': [
                              {
                                'musicResponsiveListItemRenderer': {
                                  'playlistItemData': {'videoId': 'vid123'},
                                  'flexColumns': [
                                    {
                                      'musicResponsiveListItemFlexColumnRenderer':
                                          {
                                        'text': {
                                          'runs': [
                                            {'text': 'YT Hit'}
                                          ],
                                        },
                                      },
                                    },
                                    {
                                      'musicResponsiveListItemFlexColumnRenderer':
                                          {
                                        'text': {
                                          'runs': [
                                            {'text': 'YT Artist'}
                                          ],
                                        },
                                      },
                                    },
                                  ],
                                },
                              },
                            ],
                          },
                        },
                      ],
                    },
                  },
                },
              },
            ],
          },
        },
      }, 'OLAK5uy_test_us', 'Trending 20');

      expect(songs, hasLength(1));
      expect(songs.first.youtubeId, 'vid123');
      expect(songs.first.title, 'YT Hit');
    });
  });

  group('ChartService.getChartSongs live-only contract', () {
    late FakeMusicRepository musicRepo;

    setUp(() async {
      await getIt.reset();
      musicRepo = FakeMusicRepository();
      getIt.registerSingleton<MusicRepository>(musicRepo);
    });

    tearDown(() async {
      await getIt.reset();
    });

    test('caches live response and serves second call from cache', () async {
      var httpCalls = 0;
      final dio = Dio()
        ..httpClientAdapter = _StubHttpClientAdapter((options) async {
          httpCalls++;
          return _jsonBody({
            'feed': {
              'updated': '2026-12-01',
              'results': [
                {
                  'id': '1',
                  'name': 'Live Song',
                  'artistName': 'Live Artist',
                },
              ],
            },
          });
        });
      ChartService.instance.setDioForTesting(dio);

      final chart =
          ChartService.getAvailableCharts('US', 'United States').first;
      final first = await ChartService.instance.getChartSongs(chart);
      expect(first, hasLength(1));
      expect(httpCalls, 1);

      final second = await ChartService.instance.getChartSongs(chart);
      expect(second, hasLength(1));
      expect(httpCalls, 1, reason: 'second call must use cache');
    });

    test('never falls back to searchSongs when live feeds fail', () async {
      final dio = Dio()
        ..httpClientAdapter = _StubHttpClientAdapter(
          (options) async => ResponseBody.fromString('error', 503),
        );
      ChartService.instance.setDioForTesting(dio);

      final chart =
          ChartService.getAvailableCharts('US', 'United States').first;

      await expectLater(
        () => ChartService.instance.getChartSongs(chart),
        throwsA(isA<ChartFetchException>()),
      );
      expect(musicRepo.searchSongsCallCount, 0);
    });
  });
}
