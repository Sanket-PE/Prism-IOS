import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:rxdart/rxdart.dart';
import '../../../core/di/injection.dart';
import '../../../core/matching/search_rank_engine.dart';
import '../../../core/services/download_service.dart';
import '../../../core/services/media_resolver_service.dart';
import '../../../core/services/offline_mode_service.dart';
import '../../../core/utils/logger.dart';
import '../../../data/datasources/local/local_datasource.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/repositories/repositories.dart';
import 'search_event.dart';
import 'search_state.dart';

/// Custom event transformer for restartable debouncing
EventTransformer<E> _restartableDebounce<E>(Duration duration) {
  return (events, mapper) => events.debounceTime(duration).switchMap(mapper);
}

/// Custom event transformer for droppable pagination (drops overlapping requests)
EventTransformer<E> _droppablePagination<E>() {
  return (events, mapper) =>
      events.throttleTime(const Duration(milliseconds: 300)).exhaustMap(mapper);
}

/// BLoC for managing search functionality
class SearchBloc extends Bloc<SearchEvent, SearchState> {
  static const Duration _searchTimeout = Duration(seconds: 12);
  static const Duration _suggestionsTimeout = Duration(seconds: 6);

  final MusicRepository _musicRepository;
  final LocalDataSource _localDataSource;
  final DownloadService? _downloadService;
  final OfflineModeService? _offlineModeService;
  int _searchGeneration = 0;
  int _suggestionsGeneration = 0;

  void _recordSearchHistory(String query) {
    if (!isClosed) {
      add(AddToHistoryEvent(query));
    }
  }

  SearchBloc({
    required MusicRepository musicRepository,
    required LocalDataSource localDataSource,
    DownloadService? downloadService,
    OfflineModeService? offlineModeService,
  })  : _musicRepository = musicRepository,
        _localDataSource = localDataSource,
        _downloadService = downloadService,
        _offlineModeService = offlineModeService,
        super(const SearchState()) {
    on<SearchQueryEvent>(
      _onSearchQuery,
      transformer: _restartableDebounce(const Duration(milliseconds: 280)),
    );
    on<SearchRecognizedSongEvent>(_onSearchRecognizedSong);
    on<ClearSearchEvent>(_onClearSearch);
    on<LoadMoreResultsEvent>(
      _onLoadMoreResults,
      transformer: _droppablePagination(),
    );
    on<UpdateFilterEvent>(_onUpdateFilter);
    on<AddToHistoryEvent>(_onAddToHistory);
    on<ClearHistoryEvent>(_onClearHistory);
    on<RemoveFromHistoryEvent>(_onRemoveFromHistory);
    on<LoadSearchHistoryEvent>(_onLoadSearchHistory);
    // Use debounce transformer for suggestions to avoid excessive API calls
    on<FetchSuggestionsEvent>(
      _onFetchSuggestions,
      transformer: _restartableDebounce(const Duration(milliseconds: 350)),
    );

    // Load search history on init
    add(const LoadSearchHistoryEvent());
  }

  Future<void> _onSearchQuery(
    SearchQueryEvent event,
    Emitter<SearchState> emit,
  ) async {
    final generation = ++_searchGeneration;
    final query = event.query.trim();
    Logger.root.info('SearchBloc: _onSearchQuery (queryLength=${query.length}) filter=${event.filter}');
    if (query.length < 2) {
      emit(state.copyWith(
        status: SearchStatus.initial,
        query: query,
        results: const SearchResults(),
        entitySuggestions: const [],
        clearErrorMessage: true,
        clearTopResult: true,
        clearCachedAllResults: true,
        isOfflineResults: false,
        hasMore: false,
        page: 1,
      ));
      return;
    }

    emit(state.copyWith(
      status: SearchStatus.loading,
      query: query,
      filter: event.filter,
      clearErrorMessage: true,
      clearTopResult: true,
      clearCachedAllResults: true,
      isOfflineResults: false,
    ));

    final dlService = _downloadService ??
        (getIt.isRegistered<DownloadService>()
            ? getIt<DownloadService>()
            : null);
    final offlineService = _offlineModeService ??
        (getIt.isRegistered<OfflineModeService>()
            ? getIt<OfflineModeService>()
            : OfflineModeService.instance);

    final isOffline = offlineService.isOffline;

    if (isOffline || event.filter == SearchFilter.downloads) {
      final offlineSongs = dlService?.searchDownloadedSongs(query) ?? <Song>[];
      emit(state.copyWith(
        status: SearchStatus.success,
        results: SearchResults(songs: offlineSongs),
        hasMore: false,
        page: 1,
        entitySuggestions: const [],
        isOfflineResults: true,
        clearErrorMessage: true,
        clearTopResult: true,
        clearCachedAllResults: true,
      ));
      _recordSearchHistory(query);
      return;
    }

    try {
      // Route to specific search methods based on active filter for better relevance
      switch (event.filter) {
        case SearchFilter.songs:
          Logger.root.info(
            'SearchBloc: searchSongs filter=${event.filter}',
          );
          final result = await _musicRepository
              .searchSongs(query, limit: 30)
              .timeout(_searchTimeout);
          if (emit.isDone || generation != _searchGeneration) return;
          result.fold(
            (failure) {
              if (emit.isDone || generation != _searchGeneration) return;
              emit(state.copyWith(
                status: SearchStatus.error,
                errorMessage: failure.message,
              ));
            },
            (songs) {
              if (emit.isDone || generation != _searchGeneration) return;
              final rankedSongs = SearchRankEngine.rankSongs(songs, query);
              SearchTopResult? topResult;
              if (rankedSongs.isNotEmpty) {
                topResult = SearchTopResult.song(rankedSongs.first);
                if (getIt.isRegistered<MediaResolverService>()) {
                  try {
                    getIt<MediaResolverService>().preResolveSong(rankedSongs.first);
                  } catch (_) {}
                }
              }
              emit(state.copyWith(
                status: SearchStatus.success,
                results: SearchResults(songs: rankedSongs),
                topResult: topResult,
                clearTopResult: topResult == null,
                clearCachedAllResults: true,
                clearErrorMessage: true,
                isOfflineResults: false,
                hasMore: songs.length >= 30,
                page: 1,
                entitySuggestions: const [],
              ));
              _recordSearchHistory(query);
            },
          );
          break;
        case SearchFilter.videos:
          final result = await _musicRepository
              .searchSongs(query, limit: 30, filter: 'videos')
              .timeout(_searchTimeout);
          if (emit.isDone || generation != _searchGeneration) return;
          result.fold(
            (failure) {
              if (emit.isDone || generation != _searchGeneration) return;
              emit(state.copyWith(
                status: SearchStatus.error,
                errorMessage: failure.message,
              ));
            },
            (videos) {
              if (emit.isDone || generation != _searchGeneration) return;
              emit(state.copyWith(
                status: SearchStatus.success,
                results: SearchResults(songs: videos),
                clearTopResult: true,
                clearCachedAllResults: true,
                clearErrorMessage: true,
                isOfflineResults: false,
                hasMore: videos.length >= 30,
                page: 1,
                entitySuggestions: const [],
              ));
              _recordSearchHistory(query);
            },
          );
          break;
        case SearchFilter.artists:
          final result = await _musicRepository
              .searchArtists(query, limit: 30)
              .timeout(_searchTimeout);
          if (emit.isDone || generation != _searchGeneration) return;
          result.fold(
            (failure) {
              if (emit.isDone || generation != _searchGeneration) return;
              emit(state.copyWith(
                status: SearchStatus.error,
                errorMessage: failure.message,
              ));
            },
            (artists) {
              if (emit.isDone || generation != _searchGeneration) return;
              emit(state.copyWith(
                status: SearchStatus.success,
                results: SearchResults(artists: artists),
                clearTopResult: true,
                clearCachedAllResults: true,
                clearErrorMessage: true,
                isOfflineResults: false,
                hasMore: artists.length >= 30,
                page: 1,
                entitySuggestions: const [],
              ));
              _recordSearchHistory(query);
            },
          );
          break;
        case SearchFilter.albums:
          final result = await _musicRepository
              .searchAlbums(query, limit: 30)
              .timeout(_searchTimeout);
          if (emit.isDone || generation != _searchGeneration) return;
          result.fold(
            (failure) {
              if (emit.isDone || generation != _searchGeneration) return;
              emit(state.copyWith(
                status: SearchStatus.error,
                errorMessage: failure.message,
              ));
            },
            (albums) {
              if (emit.isDone || generation != _searchGeneration) return;
              emit(state.copyWith(
                status: SearchStatus.success,
                results: SearchResults(albums: albums),
                clearTopResult: true,
                clearCachedAllResults: true,
                clearErrorMessage: true,
                isOfflineResults: false,
                hasMore: albums.length >= 30,
                page: 1,
                entitySuggestions: const [],
              ));
              _recordSearchHistory(query);
            },
          );
          break;
        case SearchFilter.playlists:
          final result = await _musicRepository
              .searchPlaylists(query, limit: 30)
              .timeout(_searchTimeout);
          if (emit.isDone || generation != _searchGeneration) return;
          result.fold(
            (failure) {
              if (emit.isDone || generation != _searchGeneration) return;
              emit(state.copyWith(
                status: SearchStatus.error,
                errorMessage: failure.message,
              ));
            },
            (playlists) {
              if (emit.isDone || generation != _searchGeneration) return;
              emit(state.copyWith(
                status: SearchStatus.success,
                results: SearchResults(playlists: playlists),
                clearTopResult: true,
                clearCachedAllResults: true,
                clearErrorMessage: true,
                isOfflineResults: false,
                hasMore: playlists.length >= 30,
                page: 1,
                entitySuggestions: const [],
              ));
              _recordSearchHistory(query);
            },
          );
          break;
        case SearchFilter.all:
          Logger.root.info(
            'SearchBloc: searchAll filter=${event.filter}',
          );
          final result = await _musicRepository
              .searchAll(query, limit: 30)
              .timeout(_searchTimeout);
          if (emit.isDone || generation != _searchGeneration) return;
          result.fold(
            (failure) {
              if (emit.isDone || generation != _searchGeneration) return;
              emit(state.copyWith(
                status: SearchStatus.error,
                errorMessage: failure.message,
              ));
            },
            (searchResults) {
              if (emit.isDone || generation != _searchGeneration) return;
              final rankedSongs = SearchRankEngine.rankSongs(searchResults.songs, query);
              final topResult = SearchRankEngine.evaluateTopResult(
                query: query,
                songs: rankedSongs,
                artists: searchResults.artists,
                albums: searchResults.albums,
                playlists: searchResults.playlists,
              );

              if (topResult?.song != null && getIt.isRegistered<MediaResolverService>()) {
                try {
                  getIt<MediaResolverService>().preResolveSong(topResult!.song!);
                } catch (_) {}
              }

              final finalResults = searchResults.copyWith(songs: rankedSongs);
              emit(state.copyWith(
                status: SearchStatus.success,
                results: finalResults,
                topResult: topResult,
                clearTopResult: topResult == null,
                cachedAllResults: finalResults,
                clearErrorMessage: true,
                isOfflineResults: false,
                hasMore: false,
                page: 1,
                entitySuggestions: const [],
              ));
              _recordSearchHistory(query);
            },
          );
          break;
        case SearchFilter.downloads:
          final offlineSongs =
              dlService?.searchDownloadedSongs(query) ?? <Song>[];
          emit(state.copyWith(
            status: SearchStatus.success,
            results: SearchResults(songs: offlineSongs),
            hasMore: false,
            page: 1,
            entitySuggestions: const [],
            isOfflineResults: true,
            clearErrorMessage: true,
            clearTopResult: true,
            clearCachedAllResults: true,
          ));
          _recordSearchHistory(query);
          break;
      }
    } catch (e) {
      if (emit.isDone || generation != _searchGeneration) return;
      final fallbackSongs =
          dlService?.searchDownloadedSongs(query) ?? <Song>[];
      if (fallbackSongs.isNotEmpty) {
        emit(state.copyWith(
          status: SearchStatus.success,
          results: SearchResults(songs: fallbackSongs),
          hasMore: false,
          page: 1,
          entitySuggestions: const [],
          isOfflineResults: true,
          clearErrorMessage: true,
          clearTopResult: true,
        ));
        _recordSearchHistory(query);
        return;
      }
      emit(state.copyWith(
        status: SearchStatus.error,
        errorMessage: e.toString(),
      ));
    }
  }

  void _onClearSearch(
    ClearSearchEvent event,
    Emitter<SearchState> emit,
  ) {
    _searchGeneration++;
    _suggestionsGeneration++;
    emit(SearchState(
      filter: state.filter,
      history: state.history,
      historyEntries: state.historyEntries,
      page: 1,
      hasMore: false,
    ));
  }

  Future<void> _onLoadMoreResults(
    LoadMoreResultsEvent event,
    Emitter<SearchState> emit,
  ) async {
    if (!state.hasMore || state.isLoadingMore || state.query.trim().isEmpty) return;

    final generation = _searchGeneration;
    final nextPage = state.page + 1;
    final query = state.query.trim();
    emit(state.copyWith(status: SearchStatus.loadingMore));

    try {
      switch (state.filter) {
        case SearchFilter.songs:
          final offset = state.results.songs.length;
          final result = await _musicRepository
              .searchSongs(query, limit: 30, offset: offset)
              .timeout(_searchTimeout);
          if (emit.isDone || generation != _searchGeneration) return;
          result.fold(
            (failure) => emit(state.copyWith(status: SearchStatus.success, hasMore: false)),
            (moreSongs) {
              if (emit.isDone || generation != _searchGeneration) return;
              final existingIds = state.results.songs.map((s) => s.playableId).toSet();
              final newSongs = moreSongs.where((s) => !existingIds.contains(s.playableId)).toList();
              final combined = [...state.results.songs, ...newSongs];
              emit(state.copyWith(
                status: SearchStatus.success,
                results: state.results.copyWith(songs: combined),
                hasMore: newSongs.isNotEmpty && moreSongs.length >= 30,
                page: nextPage,
              ));
            },
          );
          break;
        case SearchFilter.artists:
          final offset = state.results.artists.length;
          final result = await _musicRepository
              .searchArtists(query, limit: 30, offset: offset)
              .timeout(_searchTimeout);
          if (emit.isDone || generation != _searchGeneration) return;
          result.fold(
            (failure) => emit(state.copyWith(status: SearchStatus.success, hasMore: false)),
            (moreArtists) {
              if (emit.isDone || generation != _searchGeneration) return;
              final existingIds = state.results.artists.map((a) => a.id).toSet();
              final newArtists = moreArtists.where((a) => !existingIds.contains(a.id)).toList();
              final combined = [...state.results.artists, ...newArtists];
              emit(state.copyWith(
                status: SearchStatus.success,
                results: state.results.copyWith(artists: combined),
                hasMore: newArtists.isNotEmpty && moreArtists.length >= 30,
                page: nextPage,
              ));
            },
          );
          break;
        case SearchFilter.albums:
          final offset = state.results.albums.length;
          final result = await _musicRepository
              .searchAlbums(query, limit: 30, offset: offset)
              .timeout(_searchTimeout);
          if (emit.isDone || generation != _searchGeneration) return;
          result.fold(
            (failure) => emit(state.copyWith(status: SearchStatus.success, hasMore: false)),
            (moreAlbums) {
              if (emit.isDone || generation != _searchGeneration) return;
              final existingIds = state.results.albums.map((a) => a.id).toSet();
              final newAlbums = moreAlbums.where((a) => !existingIds.contains(a.id)).toList();
              final combined = [...state.results.albums, ...newAlbums];
              emit(state.copyWith(
                status: SearchStatus.success,
                results: state.results.copyWith(albums: combined),
                hasMore: newAlbums.isNotEmpty && moreAlbums.length >= 30,
                page: nextPage,
              ));
            },
          );
          break;
        case SearchFilter.playlists:
          final offset = state.results.playlists.length;
          final result = await _musicRepository
              .searchPlaylists(query, limit: 30, offset: offset)
              .timeout(_searchTimeout);
          if (emit.isDone || generation != _searchGeneration) return;
          result.fold(
            (failure) => emit(state.copyWith(status: SearchStatus.success, hasMore: false)),
            (morePlaylists) {
              if (emit.isDone || generation != _searchGeneration) return;
              final existingIds = state.results.playlists.map((p) => p.id).toSet();
              final newPlaylists = morePlaylists.where((p) => !existingIds.contains(p.id)).toList();
              final combined = [...state.results.playlists, ...newPlaylists];
              emit(state.copyWith(
                status: SearchStatus.success,
                results: state.results.copyWith(playlists: combined),
                hasMore: newPlaylists.isNotEmpty && morePlaylists.length >= 30,
                page: nextPage,
              ));
            },
          );
          break;
        case SearchFilter.videos:
          final offset = state.results.songs.length;
          final result = await _musicRepository
              .searchSongs(query, limit: 30, offset: offset, filter: 'videos')
              .timeout(_searchTimeout);
          if (emit.isDone || generation != _searchGeneration) return;
          result.fold(
            (failure) => emit(state.copyWith(status: SearchStatus.success, hasMore: false)),
            (moreVideos) {
              if (emit.isDone || generation != _searchGeneration) return;
              final existingIds = state.results.songs.map((s) => s.playableId).toSet();
              final newVideos = moreVideos.where((s) => !existingIds.contains(s.playableId)).toList();
              final combined = [...state.results.songs, ...newVideos];
              emit(state.copyWith(
                status: SearchStatus.success,
                results: state.results.copyWith(songs: combined),
                hasMore: newVideos.isNotEmpty && moreVideos.length >= 30,
                page: nextPage,
              ));
            },
          );
          break;
        case SearchFilter.all:
        case SearchFilter.downloads:
          emit(state.copyWith(status: SearchStatus.success, hasMore: false));
          break;
      }
    } catch (_) {
      if (emit.isDone || generation != _searchGeneration) return;
      emit(state.copyWith(status: SearchStatus.success, hasMore: false));
    }
  }

  Future<void> _onUpdateFilter(
    UpdateFilterEvent event,
    Emitter<SearchState> emit,
  ) async {
    final effectiveQuery =
        (event.query != null && event.query!.trim().isNotEmpty)
            ? event.query!.trim()
            : state.query.trim();

    // Instant in-memory slicing if cached universal bundle is available
    if (state.cachedAllResults != null &&
        effectiveQuery.isNotEmpty &&
        effectiveQuery == state.query.trim()) {
      _searchGeneration++;
      final cached = state.cachedAllResults!;
      SearchResults sliced;
      switch (event.filter) {
        case SearchFilter.all:
          sliced = cached;
          break;
        case SearchFilter.songs:
          sliced = SearchResults(songs: cached.songs);
          break;
        case SearchFilter.artists:
          sliced = SearchResults(artists: cached.artists);
          break;
        case SearchFilter.albums:
          sliced = SearchResults(albums: cached.albums);
          break;
        case SearchFilter.playlists:
          sliced = SearchResults(playlists: cached.playlists);
          break;
        case SearchFilter.videos:
          sliced = SearchResults(
            songs: cached.songs
                .where(
                  (s) =>
                      (s.youtubeId != null && s.youtubeId!.isNotEmpty) ||
                      s.source == MusicSource.youtube,
                )
                .toList(),
          );
          break;
        case SearchFilter.downloads:
          final dlService = _downloadService ??
              (getIt.isRegistered<DownloadService>() ? getIt<DownloadService>() : null);
          sliced = SearchResults(songs: dlService?.searchDownloadedSongs(effectiveQuery) ?? <Song>[]);
          break;
      }
      final keepTopResult =
          event.filter == SearchFilter.all || event.filter == SearchFilter.songs;
      emit(state.copyWith(
        filter: event.filter,
        results: sliced,
        status: SearchStatus.success,
        hasMore: false,
        page: 1,
        clearTopResult: !keepTopResult,
        clearErrorMessage: true,
        isOfflineResults: event.filter == SearchFilter.downloads,
      ));
      return;
    }

    emit(state.copyWith(filter: event.filter));
    if (effectiveQuery.length >= 2 && !isClosed) {
      add(SearchQueryEvent(query: effectiveQuery, filter: event.filter));
    }
  }

  Future<void> _onSearchRecognizedSong(
    SearchRecognizedSongEvent event,
    Emitter<SearchState> emit,
  ) async {
    final query = '${event.title} ${event.artist}'.trim();
    if (query.isNotEmpty && !isClosed) {
      add(SearchQueryEvent(query: query, filter: SearchFilter.all));
    }
  }

  Future<void> _onAddToHistory(
    AddToHistoryEvent event,
    Emitter<SearchState> emit,
  ) async {
    final trimmed = event.query.trim();
    if (trimmed.isEmpty) return;

    try {
      // Save to persistent storage
      await _localDataSource.addSearchHistory(trimmed);

      // Reload history to reflect changes
      final historyEntries = await _localDataSource.getSearchHistory(limit: 20);
      if (emit.isDone) return;

      // Also update legacy history list
      final updatedHistory = [
        trimmed,
        ...state.history.where((q) => q.toLowerCase() != trimmed.toLowerCase()),
      ].take(10).toList();

      emit(state.copyWith(
        history: updatedHistory,
        historyEntries: historyEntries,
      ));
    } catch (e) {
      logError('SearchBloc: Error saving search history', e);
    }
  }

  Future<void> _onClearHistory(
    ClearHistoryEvent event,
    Emitter<SearchState> emit,
  ) async {
    try {
      await _localDataSource.clearSearchHistory();
      if (emit.isDone) return;
      emit(state.copyWith(
        history: const [],
        historyEntries: const [],
      ));
    } catch (e) {
      logError('SearchBloc: Error clearing search history', e);
    }
  }

  Future<void> _onRemoveFromHistory(
    RemoveFromHistoryEvent event,
    Emitter<SearchState> emit,
  ) async {
    try {
      await _localDataSource.removeSearchHistory(event.id);
      if (emit.isDone) return;

      // Remove from current state
      final updatedEntries = state.historyEntries
          .where((entry) => entry['id'] != event.id && entry['query'] != event.id)
          .toList();

      final updatedHistory = state.history
          .where((q) => q != event.id)
          .toList();

      emit(state.copyWith(
        history: updatedHistory,
        historyEntries: updatedEntries,
      ));
    } catch (e) {
      logError('SearchBloc: Error removing search history', e);
    }
  }

  Future<void> _onLoadSearchHistory(
    LoadSearchHistoryEvent event,
    Emitter<SearchState> emit,
  ) async {
    try {
      final historyEntries = await _localDataSource.getSearchHistory(limit: 20);
      if (emit.isDone) return;
      final history = historyEntries.map((e) => e['query'] ?? '').where((q) => q.isNotEmpty).toList();

      emit(state.copyWith(
        historyEntries: historyEntries,
        history: history,
      ));
    } catch (e) {
      logError('SearchBloc: Error loading search history', e);
    }
  }

  Future<void> _onFetchSuggestions(
    FetchSuggestionsEvent event,
    Emitter<SearchState> emit,
  ) async {
    final generation = ++_suggestionsGeneration;
    final query = event.query.trim();

    // If query is empty, show recent history
    if (query.isEmpty) {
      try {
        final historyEntries = await _localDataSource.getSearchHistory(limit: 10);
        if (emit.isDone || generation != _suggestionsGeneration) return;
        emit(state.copyWith(
          status: SearchStatus.initial,
          query: '',
          results: const SearchResults(),
          historyEntries: historyEntries,
          entitySuggestions: const [],
          clearErrorMessage: true,
          clearTopResult: true,
          clearCachedAllResults: true,
          isOfflineResults: false,
        ));
      } catch (e) {
        logError('SearchBloc: Error loading history for suggestions', e);
      }
      return;
    }

    // If query is too short, just show matching history and clear older search results
    if (query.length < 2) {
      try {
        final pastSearches = await _localDataSource.getSimilarSearches(query, limit: 5);
        if (emit.isDone || generation != _suggestionsGeneration) return;
        emit(state.copyWith(
          status: SearchStatus.initial,
          query: query,
          results: const SearchResults(),
          historyEntries: pastSearches,
          entitySuggestions: const [],
          clearErrorMessage: true,
          clearTopResult: true,
          clearCachedAllResults: true,
          isOfflineResults: false,
        ));
      } catch (e) {
        logError('SearchBloc: Error loading similar searches', e);
      }
      return;
    }

    try {
      // Fetch in parallel: past searches + entity suggestions from repository search
      final results = await Future.wait([
        _localDataSource.getSimilarSearches(query, limit: 3),
        _fetchEntitySuggestions(query),
      ]);

      if (emit.isDone || generation != _suggestionsGeneration) return;

      final pastSearches = results[0] as List<Map<String, String>>;
      final entitySuggestions = results[1] as List<EntitySuggestion>;

      emit(state.copyWith(
        historyEntries: pastSearches,
        entitySuggestions: entitySuggestions,
      ));
    } catch (e) {
      logError('SearchBloc: Error fetching suggestions', e);
    }
  }

  /// Fetch entity suggestions (songs, artists, albums) from search API
  Future<List<EntitySuggestion>> _fetchEntitySuggestions(String query) async {
    final offlineService = _offlineModeService ??
        (getIt.isRegistered<OfflineModeService>()
            ? getIt<OfflineModeService>()
            : OfflineModeService.instance);
    if (offlineService.isOffline) {
      return const [];
    }

    final suggestions = <EntitySuggestion>[];

    try {
      // Use repository-backed universal search for suggestions.
      final result = await _musicRepository
          .searchAll(query, limit: 5)
          .timeout(_suggestionsTimeout);

      result.fold(
        (failure) {
          logDebug('SearchBloc: Entity suggestion fetch failed: ${failure.message}');
        },
        (searchResults) {
          // Add top songs as suggestions
          for (final song in searchResults.songs.take(3)) {
            suggestions.add(EntitySuggestion(
              id: song.playableId,
              title: song.title,
              subtitle: song.artist,
              imageUrl: song.thumbnailUrl,
              type: EntityType.song,
            ));
          }

          // Add top artists as suggestions
          for (final artist in searchResults.artists.take(2)) {
            suggestions.add(EntitySuggestion(
              id: artist.id,
              title: artist.name,
              subtitle: 'Artist',
              imageUrl: artist.thumbnailUrl,
              type: EntityType.artist,
            ));
          }

          // Add top albums as suggestions
          for (final album in searchResults.albums.take(2)) {
            suggestions.add(EntitySuggestion(
              id: album.id,
              title: album.title,
              subtitle: album.artist,
              imageUrl: album.thumbnailUrl,
              type: EntityType.album,
            ));
          }
        },
      );
    } catch (e) {
      logError('SearchBloc: Error fetching entity suggestions', e);
    }

    return suggestions;
  }
}
