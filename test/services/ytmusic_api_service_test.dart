import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/services/ytmusic_api_service.dart';

class _FakeYtMusic {
  int initCalls = 0;
  int searchCalls = 0;
  int getSongCalls = 0;
  Completer<void>? initCompleter;
  dynamic nextConstructResult;

  Future<void> initialize() async {
    initCalls++;
    if (initCompleter != null) {
      await initCompleter!.future;
    }
  }

  Future<dynamic> getSong(String videoId) async {
    getSongCalls++;
    return {'videoId': videoId, 'name': 'Test Song'};
  }

  Future<dynamic> searchSongs(String query) async {
    searchCalls++;
    return <dynamic>[
      {'videoId': 'v1', 'name': query},
    ];
  }

  Future<dynamic> constructRequest(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    return nextConstructResult;
  }
}

void main() {
  group('YtMusicApiService', () {
    test('coalesces concurrent _ytMusic.initialize() calls to 1', () async {
      final fake = _FakeYtMusic()..initCompleter = Completer<void>();
      final service = YtMusicApiService(ytMusic: fake);

      final f1 = service.getSong('abc');
      final f2 = service.getSong('def');
      final f3 = service.searchSongs('hello');

      fake.initCompleter!.complete();
      await Future.wait([f1, f2, f3]);

      expect(fake.initCalls, 1);
      expect(fake.getSongCalls, 2);
      expect(fake.searchCalls, 1);
    });

    test('malformed non-map entries in getRadioPlaylist contents and thumbnails do not throw', () async {
      final fake = _FakeYtMusic()
        ..nextConstructResult = {
          'contents': {
            'singleColumnMusicWatchNextResultsRenderer': {
              'tabbedRenderer': {
                'watchNextTabbedResultsRenderer': {
                  'tabs': [
                    {
                      'tabRenderer': {
                        'content': {
                          'musicQueueRenderer': {
                            'content': {
                              'playlistPanelRenderer': {
                                'contents': [
                                  'not_a_map',
                                  {
                                    'playlistPanelVideoRenderer': 'also_not_a_map',
                                  },
                                  {
                                    'playlistPanelVideoRenderer': {
                                      'videoId': 'ok_vid',
                                      'title': {'simpleText': 'Valid Track'},
                                      'lengthText': {'simpleText': '3:20'},
                                      'thumbnail': {
                                        'thumbnails': ['bad_thumb_string'],
                                      },
                                    },
                                  },
                                ],
                              },
                            },
                          },
                        },
                      },
                    },
                  ],
                },
              },
            },
          },
        };

      final service = YtMusicApiService(ytMusic: fake);
      final radio = await service.getRadioPlaylist('RDCLAK5uy_test');

      expect(radio['tracks'], isA<List>());
      final tracks = radio['tracks'] as List;
      expect(tracks.length, 1);
      expect((tracks.first as Map)['videoId'], 'ok_vid');
      expect((tracks.first as Map)['thumbnails'], isEmpty);
    });

    test('empty query and IDs short-circuit without calling _ytMusic', () async {
      final fake = _FakeYtMusic();
      final service = YtMusicApiService(ytMusic: fake);

      expect(await service.searchSongs('   '), isEmpty);
      expect(await service.search(''), isEmpty);
      expect(await service.getSong('  '), isEmpty);
      expect(await service.getUpNexts(''), isEmpty);
      expect(await service.getPlaylist('   '), isEmpty);
      expect(await service.getArtist(''), isEmpty);
      expect(await service.getAlbum('  '), isEmpty);
      expect(await service.getRadioPlaylist(''), isEmpty);

      expect(fake.initCalls, 0);
      expect(fake.searchCalls, 0);
      expect(fake.getSongCalls, 0);
    });
  });
}
