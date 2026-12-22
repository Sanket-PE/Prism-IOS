import 'dart:async';

import 'package:fpdart/fpdart.dart' show Either, Left, Right;
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/error/failures.dart';
import 'package:prism_music/core/services/settings_service.dart';
import 'package:prism_music/core/utils/cancellation_token.dart';
import 'package:prism_music/domain/entities/entities.dart';
import 'package:prism_music/presentation/blocs/library/library_bloc.dart';
import 'package:prism_music/presentation/blocs/library/library_event.dart';
import 'package:prism_music/presentation/blocs/library/library_state.dart';

import '../helpers/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeLibraryRepository libraryRepo;
  late FakeMusicRepository musicRepo;
  late LibraryBloc bloc;

  setUp(() {
    libraryRepo = FakeLibraryRepository();
    musicRepo = FakeMusicRepository();
    bloc = LibraryBloc(
      libraryRepository: libraryRepo,
      musicRepository: musicRepo,
    );
  });

  tearDown(() => bloc.close());

  group('LoadLibraryEvent', () {
    test('aggregates liked songs, playlists, history, downloads and stats',
        () async {
      final liked = [song('l1', 'Liked Song')];
      final playlists = [playlist('p1', 'My Playlist')];
      final history = [song('h1', 'History Song')];
      final recent = [song('r1', 'Recent Song')];
      final downloads = [song('d1', 'Downloaded Song')];
      libraryRepo
        ..likedSongs = liked
        ..playlists = playlists
        ..history = history
        ..recentlyPlayed = recent
        ..downloads = downloads
        ..stats = const ListeningStats(totalPlays: 12, uniqueSongs: 5);

      bloc.add(const LoadLibraryEvent());
      await waitFor(() => bloc.state.status == LibraryStatus.success);

      expect(bloc.state.likedSongs, liked);
      expect(bloc.state.playlists, playlists);
      expect(bloc.state.history, history);
      expect(bloc.state.recentlyPlayed, recent);
      expect(bloc.state.downloads, downloads);
      expect(bloc.state.stats?.totalPlays, 12);
      expect(bloc.state.likedSongIds, {'l1'});
      expect(bloc.state.downloadedSongIds, {'d1'});
    });

    test('emits error when the library cannot be read', () async {
      libraryRepo.failLoad = true;

      bloc.add(const LoadLibraryEvent());
      await waitFor(() => bloc.state.status == LibraryStatus.error);

      expect(bloc.state.errorMessage, contains('load failed'));
    });

    test('partial failure loads available sections and emits success (F06)',
        () async {
      final liked = [song('l1', 'Liked Song')];
      final history = [song('h1', 'History Song')];
      libraryRepo
        ..likedSongs = liked
        ..history = history
        ..failPlaylists = true
        ..failDownloads = true;

      bloc.add(const LoadLibraryEvent());
      await waitFor(() => bloc.state.status == LibraryStatus.success);

      expect(bloc.state.status, LibraryStatus.success);
      expect(bloc.state.likedSongs, liked);
      expect(bloc.state.history, history);
      expect(bloc.state.playlists, isEmpty);
      expect(bloc.state.downloads, isEmpty);
      expect(bloc.state.errorMessage, contains('Playlists'));
    });
  });

  group('CreatePlaylistEvent / DeletePlaylistEvent', () {
    test('create prepends the new playlist to state', () async {
      libraryRepo.createPlaylistResult =
          Right(playlist('new_1', 'Road trip', description: 'summer'));

      bloc.add(const CreatePlaylistEvent(name: 'Road trip'));
      await waitFor(() => bloc.state.playlists.isNotEmpty);

      expect(libraryRepo.createdPlaylistNames, ['Road trip']);
      expect(bloc.state.playlists.single.id, 'new_1');
    });

    test('create failure emits error status', () async {
      libraryRepo.createPlaylistResult =
          const Left(UnknownFailure(message: 'disk full'));

      bloc.add(const CreatePlaylistEvent(name: 'Nope'));
      await waitFor(() => bloc.state.status == LibraryStatus.error);

      expect(bloc.state.errorMessage, contains('disk full'));
      expect(bloc.state.playlists, isEmpty);
    });

    test('delete removes the playlist from state', () async {
      libraryRepo.playlists = [playlist('p1', 'Keep'), playlist('p2', 'Gone')];
      bloc.add(const LoadLibraryEvent());
      await waitFor(() => bloc.state.status == LibraryStatus.success);

      bloc.add(const DeletePlaylistEvent('p2'));
      await waitFor(() => bloc.state.playlists.length == 1);

      expect(libraryRepo.deletedPlaylistIds, ['p2']);
      expect(bloc.state.playlists.single.name, 'Keep');
    });
  });

  group('AddToPlaylistEvent / RemoveFromPlaylistEvent', () {
    test('add records the song then reloads the library', () async {
      libraryRepo.playlists = [playlist('p1', 'Mine')];
      bloc.add(const LoadLibraryEvent());
      await waitFor(() => bloc.state.status == LibraryStatus.success);

      bloc.add(AddToPlaylistEvent(playlistId: 'p1', song: song('s1', 'Track')));
      await waitFor(
        () => libraryRepo.songsAddedByPlaylist['p1'] != null,
      );

      expect(libraryRepo.songsAddedByPlaylist['p1']!.single.id, 's1');
    });

    test('remove records playlist and song id', () async {
      bloc.add(const RemoveFromPlaylistEvent(playlistId: 'p1', songId: 's9'));
      await waitFor(() => libraryRepo.removedSongKeys.isNotEmpty);

      expect(libraryRepo.removedSongKeys.single, 'p1/s9');
    });
  });

  group('ImportSpotifyPlaylistEvent', () {
    test('persists the playlist with all songs and reports success',
        () async {
      final imported = playlist(
        'spotify_abc',
        'Comeback Comrade',
        songs: [song('t1', 'Maya'), song('t2', 'Track Two')],
        spotifyPlaylistId: 'abc',
      );
      musicRepo.importResult = Right(imported);
      libraryRepo.createPlaylistResult = Right(playlist('local_1', 'unused'));

      final done = Completer<String?>();
      bloc.add(ImportSpotifyPlaylistEvent(
        'https://open.spotify.com/playlist/abc',
        onDone: done.complete,
      ));
      final errorMessage = await done.future;

      expect(errorMessage, isNull);
      expect(libraryRepo.createdPlaylistNames, ['Comeback Comrade']);
      expect(libraryRepo.songsAddedByPlaylist['local_1'], hasLength(2));

      final saved = bloc.state.playlists.single;
      expect(saved.id, 'local_1');
      expect(saved.songs, hasLength(2));
      expect(saved.spotifyPlaylistId, 'abc');
      expect(bloc.state.status, LibraryStatus.success);
    });

    test('reports the failure message through onDone', () async {
      musicRepo.importResult =
          const Left(ParsingFailure(message: 'Could not read playlist'));

      final done = Completer<String?>();
      bloc.add(ImportSpotifyPlaylistEvent(
        'https://open.spotify.com/playlist/bad',
        onDone: done.complete,
      ));
      final errorMessage = await done.future;

      expect(errorMessage, contains('Could not read playlist'));
      expect(bloc.state.status, LibraryStatus.error);
      expect(bloc.state.playlists, isEmpty);
    });

    test('re-import refreshes the existing playlist in place', () async {
      final existing = playlist(
        'local_old',
        'Comeback Comrade',
        songs: [song('old_1', 'Old Track')],
        spotifyPlaylistId: 'abc',
      );
      libraryRepo.playlists = [existing];
      bloc.add(const LoadLibraryEvent());
      await waitFor(() => bloc.state.status == LibraryStatus.success);

      final refreshed = playlist(
        'spotify_abc',
        'Comeback Comrade',
        songs: [song('t1', 'Maya'), song('t2', 'Track Two')],
        spotifyPlaylistId: 'abc',
      );
      musicRepo.importResult = Right(refreshed);

      final done = Completer<String?>();
      bloc.add(ImportSpotifyPlaylistEvent('url', onDone: done.complete));
      await done.future;

      // Updated in place — no second playlist created.
      expect(libraryRepo.createdPlaylistNames, isEmpty);
      expect(libraryRepo.playlistSongsUpdated['local_old'], hasLength(2));
      expect(bloc.state.playlists, hasLength(1));
      expect(bloc.state.playlists.single.songs?.first.title, 'Maya');
    });

    test('emits import progress during matching', () async {
      musicRepo.importResult = Right(
        playlist('spotify_x', 'X', songs: [song('t1', 'T')], spotifyPlaylistId: 'x'),
      );
      libraryRepo.createPlaylistResult = Right(playlist('local_1', 'X'));

      final progress = <double>[];
      final done = Completer<String?>();
      late final StreamSubscription<LibraryState> sub;
      sub = bloc.stream.listen((s) {
        final value = s.importProgress;
        if (value != null && (progress.isEmpty || progress.last != value)) {
          progress.add(value);
        }
      });

      bloc.add(ImportSpotifyPlaylistEvent('url', onDone: done.complete));
      await done.future;
      await sub.cancel();

      expect(progress, containsAllInOrder([0.0, 0.5, 1.0]));
    });

    test('emits lastImportResult and calls onResult on successful Spotify import', () async {
      final imported = playlist(
        'spotify_res',
        'Result Playlist',
        songs: [song('t1', 'Track 1')],
        spotifyPlaylistId: 'res',
      );
      final expectedResult = ImportPlaylistResult(
        playlist: imported,
        matchedTracks: imported.songs ?? const [],
        unmatchedTracks: [
          song('u1', 'Unmatched 1', artist: 'Artist 1'),
        ],
        totalSourceTracks: 2,
      );
      musicRepo.importSpotifyResult = Right(expectedResult);
      libraryRepo.createPlaylistResult = Right(playlist('local_res', 'Result Playlist'));

      final resultCompleter = Completer<ImportPlaylistResult>();
      final done = Completer<String?>();

      bloc.add(ImportSpotifyPlaylistEvent(
        'https://open.spotify.com/playlist/res',
        onDone: done.complete,
        onResult: resultCompleter.complete,
      ));

      await done.future;
      final result = await resultCompleter.future;

      expect(result.matchedCount, 1);
      expect(result.unmatchedCount, 1);
      expect(result.matchPercent, 50);
      expect(bloc.state.lastImportResult, equals(expectedResult));
    });

    test('CancelImportEvent resets import progress state', () async {
      bloc.add(const CancelImportEvent());
      await waitFor(() => bloc.state.importProgress == null);

      expect(bloc.state.status, LibraryStatus.success);
      expect(bloc.state.importProgress, isNull);
    });
  });

  group('ImportYouTubePlaylistEvent', () {
    test('persists and reports success', () async {
      musicRepo.importResult = Right(
        playlist(
          'PL123',
          'YT Playlist',
          songs: [song('y1', 'Video Song')],
          youtubePlaylistId: 'PL123',
        ),
      );
      libraryRepo.createPlaylistResult = Right(playlist('local_2', 'unused'));

      final done = Completer<String?>();
      bloc.add(ImportYouTubePlaylistEvent(
        'https://youtube.com/playlist?list=PL123',
        onDone: done.complete,
      ));
      final errorMessage = await done.future;

      expect(errorMessage, isNull);
      expect(musicRepo.lastImportUrl, contains('PL123'));
      expect(libraryRepo.songsAddedByPlaylist['local_2'], hasLength(1));
      expect(bloc.state.playlists.single.youtubePlaylistId, 'PL123');
    });

    test('persistence failure surfaces error and calls onDone with message (F07)',
        () async {
      musicRepo.importResult = Right(
        playlist(
          'PL_fail',
          'Failed Import',
          songs: [song('y1', 'Song')],
          youtubePlaylistId: 'PL_fail',
        ),
      );
      libraryRepo.saveImportedPlaylistResult =
          const Left(CacheFailure(message: 'disk write failed'));

      final done = Completer<String?>();
      bloc.add(ImportYouTubePlaylistEvent(
        'https://youtube.com/playlist?list=PL_fail',
        onDone: done.complete,
      ));
      final errorMessage = await done.future;

      expect(errorMessage, contains('disk write failed'));
      expect(bloc.state.status, LibraryStatus.error);
      expect(bloc.state.errorMessage, contains('disk write failed'));
    });

    test('invokes onResult with ImportPlaylistResult on success', () async {
      musicRepo.importResult = Right(
        playlist(
          'PL_yt',
          'YT Import',
          songs: [song('y1', 'Track 1'), song('y2', 'Track 2')],
          youtubePlaylistId: 'PL_yt',
        ),
      );

      final done = Completer<String?>();
      ImportPlaylistResult? resultReceived;
      bloc.add(ImportYouTubePlaylistEvent(
        'https://youtube.com/playlist?list=PL_yt',
        onDone: done.complete,
        onResult: (res) => resultReceived = res,
      ));
      final error = await done.future;

      expect(error, isNull);
      expect(resultReceived, isNotNull);
      expect(resultReceived!.matchedCount, 2);
      expect(bloc.state.lastImportResult?.matchedCount, 2);
    });
  });

  group('RefreshImportedPlaylistEvent', () {
    test('refreshes a Spotify imported playlist from source', () async {
      final initialPlaylist = playlist(
        'sp_local_1',
        'Spotify Hits',
        songs: [song('s1', 'Old Song')],
        spotifyPlaylistId: 'spotify_123',
      );
      libraryRepo.playlists = [initialPlaylist];
      bloc.add(const LoadLibraryEvent());
      await waitFor(() => bloc.state.playlists.isNotEmpty);

      final refreshedTracks = [
        song('s1', 'Old Song'),
        song('s2', 'New Song'),
      ];
      musicRepo.importSpotifyResult = Right(
        ImportPlaylistResult(
          playlist: playlist(
            'sp_remote',
            'Spotify Hits Updated',
            songs: refreshedTracks,
            spotifyPlaylistId: 'spotify_123',
          ),
          matchedTracks: refreshedTracks,
          unmatchedTracks: const [],
          totalSourceTracks: 2,
        ),
      );

      final done = Completer<String?>();
      ImportPlaylistResult? resultReceived;
      bloc.add(RefreshImportedPlaylistEvent(
        'sp_local_1',
        onDone: done.complete,
        onResult: (res) => resultReceived = res,
      ));
      final error = await done.future;

      expect(error, isNull);
      expect(resultReceived?.matchedCount, 2);
      expect(bloc.state.playlists.single.id, 'sp_local_1');
      expect(bloc.state.playlists.single.songs?.length, 2);
    });

    test('refreshes a YouTube imported playlist from source', () async {
      final initialPlaylist = playlist(
        'yt_local_1',
        'YT Mix',
        songs: [song('y1', 'Track 1')],
        youtubePlaylistId: 'PL_yt_1',
      );
      libraryRepo.playlists = [initialPlaylist];
      bloc.add(const LoadLibraryEvent());
      await waitFor(() => bloc.state.playlists.isNotEmpty);

      final refreshedTracks = [
        song('y1', 'Track 1'),
        song('y2', 'Track 2'),
        song('y3', 'Track 3'),
      ];
      musicRepo.importResult = Right(
        playlist(
          'yt_remote',
          'YT Mix',
          songs: refreshedTracks,
          youtubePlaylistId: 'PL_yt_1',
        ),
      );

      final done = Completer<String?>();
      ImportPlaylistResult? resultReceived;
      bloc.add(RefreshImportedPlaylistEvent(
        'yt_local_1',
        onDone: done.complete,
        onResult: (res) => resultReceived = res,
      ));
      final error = await done.future;

      expect(error, isNull);
      expect(resultReceived?.matchedCount, 3);
      expect(bloc.state.playlists.single.id, 'yt_local_1');
      expect(bloc.state.playlists.single.songs?.length, 3);
    });

    test('fails when playlist is not in library or not imported', () async {
      final done = Completer<String?>();
      bloc.add(RefreshImportedPlaylistEvent('unknown_id', onDone: done.complete));
      final error = await done.future;
      expect(error, contains('Playlist not found'));
    });
  });

  group('ToggleLikeSongEvent', () {
    test('likes an unliked song', () async {
      libraryRepo.likedSongs = [];
      bloc.add(const LoadLibraryEvent());
      await waitFor(() => bloc.state.status == LibraryStatus.success);

      bloc.add(ToggleLikeSongEvent(song('s1', 'New Like')));
      await waitFor(() => bloc.state.likedSongIds.contains('s1'));

      expect(libraryRepo.likedSaved.single.id, 's1');
    });

    test('unlikes a liked song', () async {
      libraryRepo.likedSongs = [song('s1', 'Already Liked')];
      bloc.add(const LoadLibraryEvent());
      await waitFor(() => bloc.state.status == LibraryStatus.success);

      bloc.add(ToggleLikeSongEvent(song('s1', 'Already Liked')));
      await waitFor(() => !bloc.state.likedSongIds.contains('s1'));

      expect(libraryRepo.unlikedIds, ['s1']);
      expect(bloc.state.likedSongs, isEmpty);
    });
  });

  group('DownloadSongEvent', () {
    test('downloads the file through library repository', () async {
      libraryRepo.downloadSongResult = const Right('/tmp/downloads/d9.m4a');

      bloc.add(DownloadSongEvent(song('d9', 'Offline Song')));
      await waitFor(() => bloc.state.downloadedSongIds.contains('d9'));

      expect(bloc.state.downloads.single.id, 'd9');
    });

    test('emits error when download fails', () async {
      libraryRepo.downloadSongResult =
          const Left(UnknownFailure(message: 'download failed'));

      bloc.add(DownloadSongEvent(song('bad', 'Bad Song')));
      await waitFor(() => bloc.state.status == LibraryStatus.error);

      expect(bloc.state.errorMessage, contains('download failed'));
    });
  });

  group('ToggleFavoriteArtistEvent', () {
    test('favorites an unfavorited artist and saves to repo', () async {
      const art = Artist(id: 'art1', name: 'Radiohead');

      bloc.add(const ToggleFavoriteArtistEvent(art));
      await waitFor(() => bloc.state.isArtistFavorite('art1'));

      expect(libraryRepo.favoriteArtistsSaved, contains(art));
      expect(bloc.state.favoriteArtists, contains(art));
      expect(bloc.state.favoriteArtistIds, contains('art1'));
    });

    test('unfavorites an already favorited artist', () async {
      const art = Artist(id: 'art1', name: 'Radiohead');
      libraryRepo.favoriteArtists = [art];

      bloc.add(const LoadLibraryEvent());
      await waitFor(() => bloc.state.status == LibraryStatus.success);
      expect(bloc.state.isArtistFavorite('art1'), isTrue);

      bloc.add(const ToggleFavoriteArtistEvent(art));
      await waitFor(() => !bloc.state.isArtistFavorite('art1'));

      expect(libraryRepo.favoriteArtistsRemoved, contains('art1'));
      expect(bloc.state.favoriteArtists, isEmpty);
      expect(bloc.state.favoriteArtistIds, isEmpty);
    });
  });

  group('Batch 3D-2 LibraryBloc fixes', () {
    test('CancelImportEvent cancels active ImportCancellationToken and clears progress', () async {
      final token = ImportCancellationToken();
      final completer = Completer<Either<Failure, ImportPlaylistResult>>();

      final customMusicRepo = _PendingImportMusicRepository(completer.future);
      final localBloc = LibraryBloc(
        libraryRepository: libraryRepo,
        musicRepository: customMusicRepo,
      );
      addTearDown(localBloc.close);

      localBloc.add(ImportSpotifyPlaylistEvent(
        'https://open.spotify.com/playlist/slow',
        cancelToken: token,
      ));
      await waitFor(() => localBloc.state.status == LibraryStatus.importing);

      localBloc.add(const CancelImportEvent());
      await waitFor(() => localBloc.state.status == LibraryStatus.success);

      expect(token.isCancelled, isTrue);
      expect(localBloc.state.importProgress, isNull);
      expect(localBloc.state.importCurrentTrack, isNull);
      expect(localBloc.state.importTotalTracks, isNull);
    });

    test('successful LoadLibraryEvent after error clears errorMessage to null', () async {
      libraryRepo.failLoad = true;
      bloc.add(const LoadLibraryEvent());
      await waitFor(() => bloc.state.errorMessage != null);

      libraryRepo.failLoad = false;
      libraryRepo.likedSongs = [song('s1', 'Song 1')];
      bloc.add(const LoadLibraryEvent());
      await waitFor(
        () => bloc.state.status == LibraryStatus.success && bloc.state.likedSongs.isNotEmpty,
      );

      expect(bloc.state.errorMessage, isNull);
    });

    test('concurrent ToggleLikeSongEvent rolls back only failing song A while keeping song B liked', () async {
      final customLibRepo = _SelectiveLikeFailureLibraryRepository(failSongId: 'a');
      final localBloc = LibraryBloc(
        libraryRepository: customLibRepo,
        musicRepository: musicRepo,
      );
      addTearDown(localBloc.close);

      final songA = song('a', 'Song A');
      final songB = song('b', 'Song B');

      localBloc.add(ToggleLikeSongEvent(songA));
      localBloc.add(ToggleLikeSongEvent(songB));
      await waitFor(() => customLibRepo.completedCalls == 2);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(localBloc.state.isSongLiked('a'), isFalse);
      expect(localBloc.state.isSongLiked('b'), isTrue);
    });

    test('RenamePlaylistEvent preserves isPinned == true', () async {
      final customLibRepo = _PlaylistMutationLibraryRepository();
      const pinnedId = 'pinned_pl_1';
      if (!SettingsService.instance.isPlaylistPinned(pinnedId)) {
        await SettingsService.instance.togglePinPlaylist(pinnedId);
      }
      customLibRepo.playlists = [
        playlist(pinnedId, 'Old Name').copyWith(isPinned: true),
      ];

      final localBloc = LibraryBloc(
        libraryRepository: customLibRepo,
        musicRepository: musicRepo,
      );
      addTearDown(localBloc.close);

      localBloc.add(const LoadLibraryEvent());
      await waitFor(() => localBloc.state.playlists.isNotEmpty);

      localBloc.add(const RenamePlaylistEvent(
        playlistId: pinnedId,
        name: 'New Name',
      ));
      await waitFor(() => localBloc.state.playlists.first.name == 'New Name');

      expect(localBloc.state.playlists.first.isPinned, isTrue);
    });

    test('ReorderPlaylistSongsEvent rolls back playlist order on repository failure', () async {
      final customLibRepo = _PlaylistMutationLibraryRepository()..failReorder = true;
      final s1 = song('1', 'One');
      final s2 = song('2', 'Two');
      customLibRepo.playlists = [
        playlist('pl_reorder', 'Reorder Test', songs: [s1, s2]),
      ];

      final localBloc = LibraryBloc(
        libraryRepository: customLibRepo,
        musicRepository: musicRepo,
      );
      addTearDown(localBloc.close);

      localBloc.add(const LoadLibraryEvent());
      await waitFor(() => localBloc.state.playlists.isNotEmpty);

      localBloc.add(const ReorderPlaylistSongsEvent(
        playlistId: 'pl_reorder',
        oldIndex: 0,
        newIndex: 1,
      ));
      await waitFor(() => localBloc.state.status == LibraryStatus.error);

      expect(
        localBloc.state.playlists.first.songs?.map((s) => s.id).toList(),
        ['1', '2'],
      );
    });
  });
}

class _PendingImportMusicRepository extends FakeMusicRepository {
  final Future<Either<Failure, ImportPlaylistResult>> future;
  _PendingImportMusicRepository(this.future);

  @override
  Future<Either<Failure, ImportPlaylistResult>> importSpotifyPlaylist(
    String playlistUrl, {
    void Function(double progress, int current, int total)? onProgress,
    ImportCancellationToken? cancelToken,
  }) => future;
}

class _SelectiveLikeFailureLibraryRepository extends FakeLibraryRepository {
  final String failSongId;
  int completedCalls = 0;

  _SelectiveLikeFailureLibraryRepository({required this.failSongId});

  @override
  Future<Either<Failure, void>> likeSong(Song s) async {
    if (s.id == failSongId) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
      completedCalls++;
      return const Left(CacheFailure(message: 'like failed for A'));
    }
    completedCalls++;
    return const Right(null);
  }
}

class _PlaylistMutationLibraryRepository extends FakeLibraryRepository {
  bool failReorder = false;

  @override
  Future<Either<Failure, Playlist>> updatePlaylist(
    String playlistId, {
    String? name,
    String? description,
  }) async {
    final existing = playlists.firstWhere((p) => p.id == playlistId);
    final updated = existing.copyWith(
      name: name ?? existing.name,
      description: description ?? existing.description,
    );
    return Right(updated);
  }

  @override
  Future<Either<Failure, void>> reorderPlaylistSongs(
    String playlistId,
    int oldIndex,
    int newIndex,
  ) async {
    if (failReorder) {
      return const Left(CacheFailure(message: 'reorder failed'));
    }
    return const Right(null);
  }
}
