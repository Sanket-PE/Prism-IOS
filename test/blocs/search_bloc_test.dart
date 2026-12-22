import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Either, Left, Right;
import 'package:prism_music/core/error/failures.dart';
import 'package:prism_music/domain/entities/entities.dart';
import 'package:prism_music/domain/repositories/music_repository.dart';
import 'package:prism_music/presentation/blocs/search/search_bloc.dart';
import 'package:prism_music/presentation/blocs/search/search_event.dart';
import 'package:prism_music/presentation/blocs/search/search_state.dart';

import '../helpers/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeMusicRepository musicRepo;
  late FakeLocalDataSource localDataSource;
  late SearchBloc bloc;

  setUp(() {
    musicRepo = FakeMusicRepository();
    localDataSource = FakeLocalDataSource();
    bloc = SearchBloc(
      musicRepository: musicRepo,
      localDataSource: localDataSource,
    );
  });

  tearDown(() => bloc.close());

  group('history', () {
    test('loads on creation, newest first', () async {
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(bloc.state.history, hasLength(2));
      expect(bloc.state.history.first, 'newer query');
      expect(bloc.state.historyEntries.first['id'], 'h2');
    });

    test('RemoveFromHistoryEvent drops the entry from state and storage',
        () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.historyEntries, hasLength(2));

      bloc.add(const RemoveFromHistoryEvent('h2'));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bloc.state.historyEntries, hasLength(1));
      expect(localDataSource.historyRows.containsKey('h2'), isFalse);
    });

    test('ClearHistoryEvent wipes state and storage', () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));

      bloc.add(const ClearHistoryEvent());
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bloc.state.history, isEmpty);
      expect(bloc.state.historyEntries, isEmpty);
      expect(localDataSource.historyRows, isEmpty);
    });
  });

  group('SearchQueryEvent', () {
    test('short queries short-circuit to initial without searching',
        () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));

      bloc.add(const SearchQueryEvent(query: 'a', filter: SearchFilter.songs));
      await Future<void>.delayed(const Duration(milliseconds: 500));

      expect(bloc.state.status, SearchStatus.initial);
      expect(musicRepo.searchSongsCallCount, 0);
    });

    test('debounces rapid keystrokes to the final query', () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));

      for (final query in const ['fa', 'fad', 'fade', 'faded']) {
        bloc.add(SearchQueryEvent(query: query, filter: SearchFilter.songs));
      }
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(musicRepo.searchSongsCallCount, 1);
      expect(musicRepo.lastSearchQuery, 'faded');
      expect(bloc.state.query, 'faded');
    });

    test('song search success emits results and records history', () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      musicRepo.searchResult = Right([song('s1', 'Fade To Black')]);

      bloc.add(const SearchQueryEvent(
        query: 'fade to black',
        filter: SearchFilter.songs,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(bloc.state.status, SearchStatus.success);
      expect(bloc.state.results.songs.single.id, 's1');
      expect(
        localDataSource.historyRows.values.contains('fade to black'),
        isTrue,
      );
      expect(bloc.state.history.first, 'fade to black');
    });

    test('repository failure surfaces the error message', () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      musicRepo.searchResult =
          const Left(SearchFailure(message: 'network down'));

      bloc.add(const SearchQueryEvent(
        query: 'anything',
        filter: SearchFilter.songs,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(bloc.state.status, SearchStatus.error);
      expect(bloc.state.errorMessage, 'network down');
    });

    test('universal filter routes through searchAll', () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      musicRepo.searchAllResult = Right(
        SearchResults(songs: [song('s1', 'Universal Hit')]),
      );

      bloc.add(const SearchQueryEvent(query: 'universal hit'));
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(bloc.state.status, SearchStatus.success);
      expect(bloc.state.results.songs.single.title, 'Universal Hit');
    });


  });

  group('UpdateFilterEvent', () {
    test('with no active query just updates the filter', () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));

      bloc.add(const UpdateFilterEvent(SearchFilter.albums));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bloc.state.filter, SearchFilter.albums);
      expect(musicRepo.searchSongsCallCount, 0);
    });

    test('with an active query re-runs the search under the new filter',
        () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      musicRepo.searchResult = Right([song('a1', 'Artist Song')]);
      musicRepo.artistsResult = const Right([]);

      bloc.add(const SearchQueryEvent(
        query: 'imagine',
        filter: SearchFilter.songs,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(bloc.state.results.songs.single.id, 'a1');

      musicRepo.artistsResult = Right([Artist(id: 'ar1', name: 'Imagine Fan')]);
      bloc.add(const UpdateFilterEvent(SearchFilter.artists));
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(bloc.state.filter, SearchFilter.artists);
      expect(bloc.state.status, SearchStatus.success);
      expect(bloc.state.results.artists.single.id, 'ar1');
    });

    test('rapidly switching filters respects the latest filter selection (F09)',
        () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      musicRepo.albumsResult = Right([
        Album(
          id: 'alb1',
          title: 'Imagine Album',
          artist: 'Imagine Fan',
          thumbnails: const Thumbnails(),
        ),
      ]);

      bloc.add(const SearchQueryEvent(query: 'imagine', filter: SearchFilter.songs));
      await Future<void>.delayed(const Duration(milliseconds: 400));

      bloc.add(const UpdateFilterEvent(SearchFilter.artists));
      bloc.add(const UpdateFilterEvent(SearchFilter.albums));

      await Future<void>.delayed(const Duration(milliseconds: 700));

      expect(bloc.state.filter, SearchFilter.albums);
      expect(bloc.state.status, SearchStatus.success);
      expect(bloc.state.results.albums.single.id, 'alb1');
    });
  });

  group('ClearSearchEvent', () {
    test('results and query reset, filter and history survive', () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      musicRepo.searchAllResult = Right(
        SearchResults(songs: [song('s1', 'Result')]),
      );

      bloc.add(const SearchQueryEvent(query: 'query one'));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(bloc.state.results.songs, isNotEmpty);

      bloc.add(const ClearSearchEvent());
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bloc.state.query, isEmpty);
      expect(bloc.state.results.songs, isEmpty);
      expect(bloc.state.status, SearchStatus.initial);
      expect(bloc.state.history, isNotEmpty);
    });

    test('clearing search while request is in-flight invalidates late response (F09)',
        () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      musicRepo.searchResult = Right([song('s_late', 'Late Arrival')]);

      // Trigger search with delay
      bloc.add(const SearchQueryEvent(query: 'delayed query', filter: SearchFilter.songs));
      await Future<void>.delayed(const Duration(milliseconds: 350));

      // Clear immediately while debounced/in-flight
      bloc.add(const ClearSearchEvent());
      await Future<void>.delayed(const Duration(milliseconds: 500));

      expect(bloc.state.status, SearchStatus.initial);
      expect(bloc.state.results.songs, isEmpty);
      expect(bloc.state.query, isEmpty);
    });
  });

  group('FetchSuggestionsEvent', () {
    test('empty query shows recent history entries', () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));

      bloc.add(const FetchSuggestionsEvent(''));
      await Future<void>.delayed(const Duration(milliseconds: 500));

      expect(bloc.state.historyEntries, hasLength(2));
    });

    test('long query fetches entity suggestions from the repository',
        () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      musicRepo.searchAllResult = Right(
        SearchResults(songs: [song('s1', 'Suggested Song')]),
      );

      bloc.add(const FetchSuggestionsEvent('suggested'));
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(bloc.state.entitySuggestions, isNotEmpty);
      expect(bloc.state.entitySuggestions.first.title, 'Suggested Song');
    });
  });

  group('LoadMoreResultsEvent', () {
    test('is a safe no-op when hasMore is false or status is not success', () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));

      bloc.add(const LoadMoreResultsEvent());
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(bloc.state.status, isNot(SearchStatus.loadingMore));
      expect(bloc.state.hasMore, isFalse);
    });

    test('loads next page and appends results when hasMore is true', () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final initialSongs = List.generate(30, (i) => song('song_$i', 'Song $i'));
      musicRepo.searchResult = Right(initialSongs);

      bloc.add(const SearchQueryEvent(query: 'rock', filter: SearchFilter.songs));
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(bloc.state.status, SearchStatus.success);
      expect(bloc.state.results.songs, hasLength(30));
      expect(bloc.state.hasMore, isTrue);
      expect(bloc.state.page, 1);

      final nextSongs = List.generate(10, (i) => song('song_${i + 30}', 'Song ${i + 30}'));
      musicRepo.searchResult = Right(nextSongs);

      bloc.add(const LoadMoreResultsEvent());
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(bloc.state.status, SearchStatus.success);
      expect(bloc.state.results.songs, hasLength(40));
      expect(bloc.state.hasMore, isFalse); // only 10 returned (< 30)
      expect(bloc.state.page, 2);
    });

    test('rapid successive LoadMoreResultsEvents are throttled by exhaustMap transformer', () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final initialSongs = List.generate(30, (i) => song('song_', 'Song '));
      musicRepo.searchResult = Right(initialSongs);

      bloc.add(const SearchQueryEvent(query: 'rock', filter: SearchFilter.songs));
      await Future<void>.delayed(const Duration(milliseconds: 600));

      final nextSongs = List.generate(30, (i) => song('song_', 'Song '));
      musicRepo.searchResult = Right(nextSongs);

      final callsBefore = musicRepo.searchSongsCallCount;
      // Fire multiple rapid pagination events
      bloc.add(const LoadMoreResultsEvent());
      bloc.add(const LoadMoreResultsEvent());
      bloc.add(const LoadMoreResultsEvent());

      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(musicRepo.searchSongsCallCount, callsBefore + 1);
    });
  });

  group('Batch 3D-2 SearchBloc fixes', () {
    test('FetchSuggestionsEvent does not cancel active SearchQueryEvent',
        () async {
      final delayedRepo = _DelayedSearchMusicRepository(
        delay: const Duration(milliseconds: 220),
      )..searchResult = Right([song('s_race', 'Race Winner')]);
      final localBloc = SearchBloc(
        musicRepository: delayedRepo,
        localDataSource: localDataSource,
      );
      addTearDown(localBloc.close);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      localBloc.add(const SearchQueryEvent(
        query: 'race winner',
        filter: SearchFilter.songs,
      ));
      localBloc.add(const FetchSuggestionsEvent('race winner'));

      await Future<void>.delayed(const Duration(milliseconds: 700));

      expect(localBloc.state.status, SearchStatus.success);
      expect(localBloc.state.results.songs.map((s) => s.id), ['s_race']);
    });

    test('new filtered search clears cachedAllResults from previous all search',
        () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      musicRepo.searchAllResult = Right(
        SearchResults(
          songs: [song('s_old', 'Old Song')],
          albums: [
            Album(
              id: 'alb_old',
              title: 'Old Album',
              artist: 'Old Artist',
              thumbnails: const Thumbnails(),
            ),
          ],
        ),
      );

      bloc.add(const SearchQueryEvent(
        query: 'alpha query',
        filter: SearchFilter.all,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(bloc.state.cachedAllResults, isNotNull);

      musicRepo.searchResult = Right([song('s_new', 'New Song')]);
      bloc.add(const SearchQueryEvent(
        query: 'beta query',
        filter: SearchFilter.songs,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(bloc.state.cachedAllResults, isNull);

      musicRepo.albumsResult = Right([
        Album(
          id: 'alb_beta',
          title: 'Beta Album',
          artist: 'Beta Artist',
          thumbnails: const Thumbnails(),
        ),
      ]);
      bloc.add(const UpdateFilterEvent(SearchFilter.albums));
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(bloc.state.results.albums.map((a) => a.id), ['alb_beta']);
    });

    test('successful SearchQueryEvent after error clears errorMessage to null',
        () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      musicRepo.searchResult =
          const Left(SearchFailure(message: 'temporary failure'));

      bloc.add(const SearchQueryEvent(
        query: 'first query',
        filter: SearchFilter.songs,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(bloc.state.status, SearchStatus.error);
      expect(bloc.state.errorMessage, 'temporary failure');

      musicRepo.searchResult = Right([song('s_ok', 'Recovered')]);
      bloc.add(const SearchQueryEvent(
        query: 'second query',
        filter: SearchFilter.songs,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(bloc.state.status, SearchStatus.success);
      expect(bloc.state.errorMessage, isNull);
    });

    test('LoadMoreResultsEvent sets hasMore false when page returns only duplicates',
        () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final page1 = List.generate(30, (i) => song('dup_$i', 'Dup $i'));
      musicRepo.searchResult = Right(page1);

      bloc.add(const SearchQueryEvent(
        query: 'duplicates',
        filter: SearchFilter.songs,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(bloc.state.hasMore, isTrue);

      // Return 30 items that are all already present in results
      musicRepo.searchResult = Right(page1);
      bloc.add(const LoadMoreResultsEvent());
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(bloc.state.status, SearchStatus.success);
      expect(bloc.state.results.songs, hasLength(30));
      expect(bloc.state.hasMore, isFalse);
    });

    test('AddToHistoryEvent trims whitespace before storing', () async {
      await Future<void>.delayed(const Duration(milliseconds: 50));

      bloc.add(const AddToHistoryEvent('  trimmed query  '));
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(bloc.state.history.first, 'trimmed query');
      expect(localDataSource.historyRows.values.contains('trimmed query'), isTrue);
    });
  });
}

class _DelayedSearchMusicRepository extends FakeMusicRepository {
  final Duration delay;

  _DelayedSearchMusicRepository({required this.delay});

  @override
  Future<Either<Failure, List<Song>>> searchSongs(
    String query, {
    int limit = 20,
    int offset = 0,
    String? filter,
  }) async {
    await Future<void>.delayed(delay);
    return super.searchSongs(
      query,
      limit: limit,
      offset: offset,
      filter: filter,
    );
  }
}
