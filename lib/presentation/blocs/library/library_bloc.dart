import 'dart:async';

import 'package:fpdart/fpdart.dart' show Either, Left, Right;
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/error/failures.dart';
import '../../../core/utils/cancellation_token.dart';
import '../../../core/utils/link_validation.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/repositories/repositories.dart';
import 'library_event.dart';
import 'library_state.dart';
import '../../../core/di/injection.dart';
import '../../../core/services/recommendation_service.dart';
import '../../../core/services/download_service.dart';
import '../../../core/services/settings_service.dart';

/// BLoC for managing user's local library
class LibraryBloc extends Bloc<LibraryEvent, LibraryState> {
  final LibraryRepository _libraryRepository;
  final MusicRepository _musicRepository;
  final DownloadService? _downloadService;
  static const int _libraryHistoryLimit = 500;
  ImportCancellationToken? _activeImportToken;
  int _loadGeneration = 0;

  LibraryBloc({
    required LibraryRepository libraryRepository,
    required MusicRepository musicRepository,
    DownloadService? downloadService,
  })  : _libraryRepository = libraryRepository,
        _musicRepository = musicRepository,
        _downloadService = downloadService,
        super(const LibraryState()) {
    on<LoadLibraryEvent>(_onLoadLibrary);
    on<ToggleLikeSongEvent>(_onToggleLikeSong);
    on<CreatePlaylistEvent>(_onCreatePlaylist);
    on<CreateSongRadioPlaylistEvent>(_onCreateSongRadioPlaylist);
    on<DeletePlaylistEvent>(_onDeletePlaylist);
    on<AddToPlaylistEvent>(_onAddToPlaylist);
    on<RemoveFromPlaylistEvent>(_onRemoveFromPlaylist);
    on<ImportSpotifyPlaylistEvent>(_onImportSpotifyPlaylist);
    on<ImportAppleMusicPlaylistEvent>(_onImportAppleMusicPlaylist);
    on<ImportYouTubePlaylistEvent>(_onImportYouTubePlaylist);
    on<LoadHistoryEvent>(_onLoadHistory);
    on<ClearHistoryEvent>(_onClearHistory);
    on<DownloadSongEvent>(_onDownloadSong);
    on<DeleteDownloadEvent>(_onDeleteDownload);
    on<RenamePlaylistEvent>(_onRenamePlaylist);
    on<ReorderPlaylistSongsEvent>(_onReorderPlaylistSongs);
    on<SavePlaylistEvent>(_onSavePlaylist);
    on<CancelImportEvent>(_onCancelImport);
    on<RefreshImportedPlaylistEvent>(_onRefreshImportedPlaylist);
    on<SyncPlaylistSongsEvent>(_onSyncPlaylistSongs);
    on<ToggleFavoriteArtistEvent>(_onToggleFavoriteArtist);
    on<LoadFavoriteArtistsEvent>(_onLoadFavoriteArtists);
    on<RemoveSongFromHistoryEvent>(_onRemoveSongFromHistory);
    on<TogglePinPlaylistEvent>(_onTogglePinPlaylist);
    on<UpdatePlaylistCoverEvent>(_onUpdatePlaylistCover);
  }

  void _onCancelImport(CancelImportEvent event, Emitter<LibraryState> emit) {
    _activeImportToken?.cancel();
    _activeImportToken = null;
    emit(state.copyWith(
      status: LibraryStatus.success,
      clearImportProgress: true,
      clearErrorMessage: true,
    ));
  }

  @override
  Future<void> close() {
    _activeImportToken?.cancel();
    _activeImportToken = null;
    return super.close();
  }

  Future<void> _onLoadLibrary(
    LoadLibraryEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final gen = ++_loadGeneration;
    emit(state.copyWith(
      status: LibraryStatus.loading,
      clearErrorMessage: true,
    ));

    try {
      final results = await Future.wait([
        _libraryRepository.getLikedSongs(),
        _libraryRepository.getUserPlaylists(),
        _libraryRepository.getListeningHistory(limit: _libraryHistoryLimit),
        _libraryRepository.getRecentlyPlayed(limit: _libraryHistoryLimit),
        _libraryRepository.getDownloadedSongs(),
        _libraryRepository.getListeningStats(),
        _libraryRepository.getFavoriteArtists(),
        _libraryRepository.getHistoryEntries(limit: _libraryHistoryLimit),
      ]);

      if (emit.isDone || gen != _loadGeneration) return;

      final likedResult = results[0] as Either<Failure, List<Song>>;
      final playlistsResult = results[1] as Either<Failure, List<Playlist>>;
      final historyResult = results[2] as Either<Failure, List<Song>>;
      final recentResult = results[3] as Either<Failure, List<Song>>;
      final downloadsResult = results[4] as Either<Failure, List<Song>>;
      final statsResult = results[5] as Either<Failure, ListeningStats>;
      final favoriteArtistsResult = results[6] as Either<Failure, List<Artist>>;
      final entriesResult = results[7] as Either<Failure, List<HistoryEntry>>;

      final errors = <String>[];

      final likedSongs = likedResult.fold(
        (f) {
          errors.add('Liked songs: ${f.message}');
          return state.likedSongs;
        },
        (s) => s,
      );
      final likedIds = likedSongs.map((s) => s.id).toSet();

      final rawPlaylists = playlistsResult.fold(
        (f) {
          errors.add('Playlists: ${f.message}');
          return state.playlists;
        },
        (p) => p,
      );
      final playlists = rawPlaylists.map((p) {
        final isPinned =
            p.isPinned || SettingsService.instance.isPlaylistPinned(p.id);
        return p.copyWith(isPinned: isPinned);
      }).toList();

      final history = historyResult.fold(
        (f) {
          errors.add('History: ${f.message}');
          return state.history;
        },
        (h) => h,
      );

      final recent = recentResult.fold(
        (f) {
          errors.add('Recent: ${f.message}');
          return state.recentlyPlayed;
        },
        (r) => r,
      );

      final historyEntries = entriesResult.fold(
        (f) => state.historyEntries,
        (entries) => entries,
      );

      final downloads = downloadsResult.fold(
        (f) {
          errors.add('Downloads: ${f.message}');
          return state.downloads;
        },
        (d) => d,
      );
      final downloadIds = downloads.map((s) => s.id).toSet();

      final stats = statsResult.fold(
        (f) => state.stats,
        (s) => s,
      );

      final favoriteArtists = favoriteArtistsResult.fold(
        (f) {
          errors.add('Favorite artists: ${f.message}');
          return state.favoriteArtists;
        },
        (a) => a,
      );
      final favoriteArtistIds = favoriteArtists.map((a) => a.id).toSet();

      final allFailed = likedResult.isLeft() &&
          playlistsResult.isLeft() &&
          historyResult.isLeft() &&
          recentResult.isLeft() &&
          downloadsResult.isLeft();

      if (allFailed) {
        emit(state.copyWith(
          status: LibraryStatus.error,
          errorMessage: errors.isNotEmpty ? errors.join('; ') : 'Failed to load library',
        ));
      } else {
        emit(state.copyWith(
          status: LibraryStatus.success,
          likedSongs: likedSongs,
          likedSongIds: likedIds,
          playlists: playlists,
          history: history,
          recentlyPlayed: recent,
          historyEntries: historyEntries,
          stats: stats,
          downloads: downloads,
          downloadedSongIds: downloadIds,
          favoriteArtists: favoriteArtists,
          favoriteArtistIds: favoriteArtistIds,
          errorMessage: errors.isNotEmpty ? errors.join('; ') : null,
          clearErrorMessage: errors.isEmpty,
        ));
      }
    } catch (e) {
      if (emit.isDone || gen != _loadGeneration) return;
      emit(state.copyWith(
        status: LibraryStatus.error,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onToggleLikeSong(
    ToggleLikeSongEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final isCurrentlyLiked = state.isSongLiked(event.song.id);

    if (isCurrentlyLiked) {
      final updatedLiked = state.likedSongs.where((s) => s.id != event.song.id).toList();
      final updatedIds = Set<String>.from(state.likedSongIds)..remove(event.song.id);
      emit(state.copyWith(
        likedSongs: updatedLiked,
        likedSongIds: updatedIds,
      ));

      final result = await _libraryRepository.unlikeSong(event.song.id);
      if (emit.isDone) return;
      result.fold(
        (failure) {
          final rolledBackIds = Set<String>.from(state.likedSongIds)
            ..add(event.song.id);
          final rolledBackSongs = state.likedSongIds.contains(event.song.id)
              ? state.likedSongs
              : [event.song, ...state.likedSongs];
          emit(state.copyWith(
            likedSongs: rolledBackSongs,
            likedSongIds: rolledBackIds,
            status: LibraryStatus.error,
            errorMessage: failure.message,
          ));
        },
        (_) {},
      );
    } else {
      final updatedLiked = [event.song, ...state.likedSongs];
      final updatedIds = Set<String>.from(state.likedSongIds)..add(event.song.id);
      emit(state.copyWith(
        likedSongs: updatedLiked,
        likedSongIds: updatedIds,
      ));

      final result = await _libraryRepository.likeSong(event.song);
      if (emit.isDone) return;
      result.fold(
        (failure) {
          final rolledBackSongs =
              state.likedSongs.where((s) => s.id != event.song.id).toList();
          final rolledBackIds = Set<String>.from(state.likedSongIds)
            ..remove(event.song.id);
          emit(state.copyWith(
            likedSongs: rolledBackSongs,
            likedSongIds: rolledBackIds,
            status: LibraryStatus.error,
            errorMessage: failure.message,
          ));
        },
        (_) {
          if (SettingsService.instance.autoDownloadLikedSongs) {
            final ds = _downloadService ??
                (getIt.isRegistered<DownloadService>()
                    ? getIt<DownloadService>()
                    : null);
            if (ds != null) {
              unawaited(
                ds
                    .downloadSong(event.song, priority: DownloadPriority.low)
                    .catchError((_) => false),
              );
            }
          }
        },
      );
    }
  }

  Future<void> _onLoadFavoriteArtists(
    LoadFavoriteArtistsEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final result = await _libraryRepository.getFavoriteArtists();
    result.fold(
      (failure) => emit(state.copyWith(
        status: LibraryStatus.error,
        errorMessage: failure.message,
      )),
      (artists) {
        emit(state.copyWith(
          favoriteArtists: artists,
          favoriteArtistIds: artists.map((a) => a.id).toSet(),
        ));
      },
    );
  }

  Future<void> _onToggleFavoriteArtist(
    ToggleFavoriteArtistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final isCurrentlyFav = state.isArtistFavorite(event.artist.id);

    if (isCurrentlyFav) {
      final updated = state.favoriteArtists.where((a) => a.id != event.artist.id).toList();
      final updatedIds = Set<String>.from(state.favoriteArtistIds)..remove(event.artist.id);
      emit(state.copyWith(
        favoriteArtists: updated,
        favoriteArtistIds: updatedIds,
      ));

      final result = await _libraryRepository.removeFavoriteArtist(event.artist.id);
      if (emit.isDone) return;
      result.fold(
        (failure) {
          final rolledBackIds = Set<String>.from(state.favoriteArtistIds)
            ..add(event.artist.id);
          final rolledBack = state.favoriteArtistIds.contains(event.artist.id)
              ? state.favoriteArtists
              : [event.artist, ...state.favoriteArtists];
          emit(state.copyWith(
            favoriteArtists: rolledBack,
            favoriteArtistIds: rolledBackIds,
            status: LibraryStatus.error,
            errorMessage: failure.message,
          ));
        },
        (_) {},
      );
    } else {
      final updated = [event.artist, ...state.favoriteArtists];
      final updatedIds = Set<String>.from(state.favoriteArtistIds)..add(event.artist.id);
      emit(state.copyWith(
        favoriteArtists: updated,
        favoriteArtistIds: updatedIds,
      ));

      final result = await _libraryRepository.saveFavoriteArtist(event.artist);
      if (emit.isDone) return;
      result.fold(
        (failure) {
          final rolledBack =
              state.favoriteArtists.where((a) => a.id != event.artist.id).toList();
          final rolledBackIds = Set<String>.from(state.favoriteArtistIds)
            ..remove(event.artist.id);
          emit(state.copyWith(
            favoriteArtists: rolledBack,
            favoriteArtistIds: rolledBackIds,
            status: LibraryStatus.error,
            errorMessage: failure.message,
          ));
        },
        (_) {},
      );
    }
  }

  Future<void> _onCreateSongRadioPlaylist(
    CreateSongRadioPlaylistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final playlistName = '${event.seedSong.title} Radio';
    final result = await _libraryRepository.createPlaylist(
      playlistName,
      description: 'Auto-generated radio from ${event.seedSong.artist}',
    );

    await result.fold(
      (failure) async => emit(state.copyWith(
        status: LibraryStatus.error,
        errorMessage: failure.message,
      )),
      (playlist) async {
        var songs = <Song>[event.seedSong];
        try {
          if (getIt.isRegistered<RecommendationService>()) {
            final recService = getIt<RecommendationService>();
            final generated = await recService.generateSongRadio(
              event.seedSong,
              count: 25,
            );
            if (generated.isNotEmpty) {
              songs = generated;
            }
          }
        } catch (_) {
          // Best effort
        }

        for (final song in songs) {
          await _libraryRepository.addSongToPlaylist(playlist.id, song);
        }

        final updatedPlaylist = playlist.copyWith(
          songs: songs,
          trackCount: songs.length,
        );
        final updatedPlaylists = [updatedPlaylist, ...state.playlists];
        emit(state.copyWith(playlists: updatedPlaylists));
        event.onCreated?.call(playlistName);
      },
    );
  }
  Future<void> _onCreatePlaylist(
    CreatePlaylistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final result = await _libraryRepository.createPlaylist(
      event.name,
      description: event.description,
    );

    result.fold(
      (failure) => emit(state.copyWith(
        status: LibraryStatus.error,
        errorMessage: failure.message,
      )),
      (playlist) {
        final updatedPlaylists = [playlist, ...state.playlists];
        emit(state.copyWith(playlists: updatedPlaylists));
      },
    );
  }

  Future<void> _onDeletePlaylist(
    DeletePlaylistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final result = await _libraryRepository.deletePlaylist(event.playlistId);

    result.fold(
      (failure) => emit(state.copyWith(
        status: LibraryStatus.error,
        errorMessage: failure.message,
      )),
      (_) {
        final updatedPlaylists = state.playlists
            .where((p) => p.id != event.playlistId)
            .toList();
        emit(state.copyWith(playlists: updatedPlaylists));
      },
    );
  }

  Future<void> _onAddToPlaylist(
    AddToPlaylistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final result = await _libraryRepository.addSongToPlaylist(event.playlistId, event.song);
    result.fold(
      (failure) => emit(state.copyWith(
        status: LibraryStatus.error,
        errorMessage: failure.message,
      )),
      (_) {
        if (!isClosed) add(const LoadLibraryEvent());
      },
    );
  }

  Future<void> _onRemoveFromPlaylist(
    RemoveFromPlaylistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final result = await _libraryRepository.removeSongFromPlaylist(
      event.playlistId,
      event.songId,
    );
    result.fold(
      (failure) => emit(state.copyWith(
        status: LibraryStatus.error,
        errorMessage: failure.message,
      )),
      (_) {
        if (!isClosed) add(const LoadLibraryEvent());
      },
    );
  }

  Future<void> _executePlaylistImport({
    required Emitter<LibraryState> emit,
    required ImportCancellationToken? externalToken,
    required Future<Either<Failure, ImportPlaylistResult>> Function(
      ImportCancellationToken token,
      void Function(double progress, int current, int total) onProgress,
    ) runImport,
    Playlist Function(Playlist imported)? transformBeforePersist,
    void Function(String? errorMessage)? onDone,
    void Function(ImportPlaylistResult result)? onResult,
  }) async {
    final token = externalToken ?? ImportCancellationToken();
    _activeImportToken = token;

    emit(state.copyWith(
      status: LibraryStatus.importing,
      importProgress: 0.0,
      importCurrentTrack: 0,
      clearErrorMessage: true,
    ));

    try {
      final result = await runImport(token, (progress, current, total) {
        if (emit.isDone || token.isCancelled) return;
        emit(state.copyWith(
          importProgress: progress,
          importCurrentTrack: current,
          importTotalTracks: total,
        ));
      });

      if (emit.isDone || token.isCancelled) {
        if (!emit.isDone) {
          emit(state.copyWith(
            status: LibraryStatus.success,
            clearImportProgress: true,
          ));
        }
        onDone?.call('Import cancelled');
        return;
      }

      await result.fold(
        (failure) async {
          if (emit.isDone) return;
          emit(state.copyWith(
            status: LibraryStatus.error,
            errorMessage: failure.message,
            clearImportProgress: true,
          ));
          onDone?.call(failure.message);
        },
        (importResult) async {
          final toPersist = transformBeforePersist != null
              ? transformBeforePersist(importResult.playlist)
              : importResult.playlist;
          final persistResult = await _persistImportedPlaylist(toPersist);
          if (emit.isDone) return;

          persistResult.fold(
            (failure) {
              emit(state.copyWith(
                status: LibraryStatus.error,
                errorMessage: failure.message,
                clearImportProgress: true,
              ));
              onDone?.call(failure.message);
            },
            (savedPair) {
              final (saved, isNew) = savedPair;
              final pinnedSaved = saved.copyWith(
                isPinned: SettingsService.instance.isPlaylistPinned(saved.id),
              );
              emit(state.copyWith(
                status: LibraryStatus.success,
                playlists: isNew
                    ? <Playlist>[pinnedSaved, ...state.playlists]
                    : state.playlists
                        .map((p) => p.id == pinnedSaved.id ? pinnedSaved : p)
                        .toList(),
                clearImportProgress: true,
                clearErrorMessage: true,
                lastImportResult: importResult,
              ));
              onDone?.call(null);
              onResult?.call(importResult);
            },
          );
        },
      );
    } finally {
      if (identical(_activeImportToken, token)) {
        _activeImportToken = null;
      }
    }
  }

  Future<Either<Failure, ImportPlaylistResult>> _adaptYouTubeImport(
    String url,
  ) async {
    final result = await _musicRepository.importYouTubePlaylist(url);
    return result.map((playlist) {
      final songs = playlist.songs ?? const <Song>[];
      return ImportPlaylistResult(
        playlist: playlist,
        matchedTracks: songs,
        unmatchedTracks: const [],
        totalSourceTracks: songs.length,
      );
    });
  }

  Future<void> _onImportSpotifyPlaylist(
    ImportSpotifyPlaylistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    await _executePlaylistImport(
      emit: emit,
      externalToken: event.cancelToken,
      runImport: (token, onProgress) => _musicRepository.importSpotifyPlaylist(
        event.playlistUrl,
        onProgress: onProgress,
        cancelToken: token,
      ),
      onDone: event.onDone,
      onResult: event.onResult,
    );
  }

  Future<void> _onImportAppleMusicPlaylist(
    ImportAppleMusicPlaylistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    await _executePlaylistImport(
      emit: emit,
      externalToken: event.cancelToken,
      runImport: (token, onProgress) =>
          _musicRepository.importAppleMusicPlaylist(
        event.playlistUrl,
        onProgress: onProgress,
        cancelToken: token,
      ),
      onDone: event.onDone,
      onResult: event.onResult,
    );
  }

  Future<void> _onImportYouTubePlaylist(
    ImportYouTubePlaylistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    await _executePlaylistImport(
      emit: emit,
      externalToken: event.cancelToken,
      runImport: (_, __) => _adaptYouTubeImport(event.playlistUrl),
      onDone: event.onDone,
      onResult: event.onResult,
    );
  }

  Future<void> _onRefreshImportedPlaylist(
    RefreshImportedPlaylistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final playlist =
        state.playlists.where((p) => p.id == event.playlistId).firstOrNull;
    if (playlist == null) {
      event.onDone?.call('Playlist not found');
      return;
    }

    Playlist preserveMeta(Playlist imported) => imported.copyWith(
      id: playlist.id,
      name: playlist.name,
    );

    if (playlist.appleMusicPlaylistId != null) {
      final appleUrl =
          'https://music.apple.com/playlist/${playlist.appleMusicPlaylistId}';
      await _executePlaylistImport(
        emit: emit,
        externalToken: event.cancelToken,
        runImport: (token, onProgress) =>
            _musicRepository.importAppleMusicPlaylist(
          appleUrl,
          onProgress: onProgress,
          cancelToken: token,
        ),
        transformBeforePersist: preserveMeta,
        onDone: event.onDone,
        onResult: (r) => event.onResult?.call(r),
      );
    } else if (playlist.spotifyPlaylistId != null) {
      final spotifyUrl =
          'https://open.spotify.com/playlist/${playlist.spotifyPlaylistId}';
      await _executePlaylistImport(
        emit: emit,
        externalToken: event.cancelToken,
        runImport: (token, onProgress) =>
            _musicRepository.importSpotifyPlaylist(
          spotifyUrl,
          onProgress: onProgress,
          cancelToken: token,
        ),
        transformBeforePersist: preserveMeta,
        onDone: event.onDone,
        onResult: (r) => event.onResult?.call(r),
      );
    } else if (playlist.youtubePlaylistId != null) {
      final youtubeUrl =
          'https://www.youtube.com/playlist?list=${playlist.youtubePlaylistId}';
      await _executePlaylistImport(
        emit: emit,
        externalToken: event.cancelToken,
        runImport: (_, __) => _adaptYouTubeImport(youtubeUrl),
        transformBeforePersist: preserveMeta,
        onDone: event.onDone,
        onResult: (r) => event.onResult?.call(r),
      );
    } else {
      event.onDone?.call('This playlist was not imported from an external source');
    }
  }

  Future<void> _onSyncPlaylistSongs(
    SyncPlaylistSongsEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final result = await _libraryRepository.updatePlaylistSongs(
      event.playlistId,
      event.songs,
    );

    result.fold(
      (failure) {
        emit(state.copyWith(
          status: LibraryStatus.error,
          errorMessage: failure.message,
        ));
        event.onDone?.call(failure.message);
      },
      (_) {
        final updatedPlaylists = state.playlists.map((p) {
          if (p.id == event.playlistId) {
            return p.copyWith(
              songs: event.songs,
              trackCount: event.songs.length,
              updatedAt: DateTime.now(),
            );
          }
          return p;
        }).toList();

        emit(state.copyWith(
          status: LibraryStatus.success,
          playlists: updatedPlaylists,
        ));
        event.onDone?.call(null);
      },
    );
  }

  /// Save an imported playlist into the local library so it survives app
  /// restarts. When the same Spotify/YouTube playlist was imported before,
  /// its metadata and songs are refreshed atomically.
  Future<Either<Failure, (Playlist, bool)>> _persistImportedPlaylist(Playlist playlist) async {
    final songs = playlist.songs ?? const <Song>[];

    final existing = state.playlists
        .where((p) => _matchesImport(p, playlist))
        .firstOrNull;
    if (existing != null) {
      final updated = existing.copyWith(
        name: playlist.name,
        thumbnails: playlist.thumbnails ?? existing.thumbnails,
        author: playlist.author ?? existing.author,
        description: playlist.description ?? existing.description,
        songs: songs.toList(),
        trackCount: songs.length,
        spotifyPlaylistId: playlist.spotifyPlaylistId ?? existing.spotifyPlaylistId,
        youtubePlaylistId: playlist.youtubePlaylistId ?? existing.youtubePlaylistId,
        appleMusicPlaylistId: playlist.appleMusicPlaylistId ?? existing.appleMusicPlaylistId,
        updatedAt: DateTime.now(),
      );
      final result = await _libraryRepository.saveImportedPlaylist(updated);
      return result.fold(
        (failure) => Left(failure),
        (saved) => Right((saved, false)),
      );
    }

    final toCreate = playlist.copyWith(
      songs: songs.toList(),
      trackCount: songs.length,
      updatedAt: DateTime.now(),
    );
    final createdResult = await _libraryRepository.saveImportedPlaylist(toCreate);
    return createdResult.fold(
      (failure) => Left(failure),
      (created) => Right((created, true)),
    );
  }

  /// True when [existing] is a previous import of [imported] — matched on
  /// either the persisted playlist ID or the Spotify/YouTube source id.
  bool _matchesImport(Playlist existing, Playlist imported) =>
      (imported.id.isNotEmpty && existing.id == imported.id) ||
      (imported.spotifyPlaylistId != null &&
          existing.spotifyPlaylistId == imported.spotifyPlaylistId) ||
      (imported.youtubePlaylistId != null &&
          existing.youtubePlaylistId == imported.youtubePlaylistId) ||
      (imported.appleMusicPlaylistId != null &&
          existing.appleMusicPlaylistId == imported.appleMusicPlaylistId);

  Future<void> _onLoadHistory(
    LoadHistoryEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final result = await _libraryRepository.getListeningHistory();

    result.fold(
      (failure) => null,
      (history) => emit(state.copyWith(history: history)),
    );
  }

  Future<void> _onClearHistory(
    ClearHistoryEvent event,
    Emitter<LibraryState> emit,
  ) async {
    await _libraryRepository.clearHistory();
    emit(state.copyWith(
      history: const [],
      recentlyPlayed: const [],
      historyEntries: const [],
      stats: const ListeningStats(),
    ));
  }

  Future<void> _onRemoveSongFromHistory(
    RemoveSongFromHistoryEvent event,
    Emitter<LibraryState> emit,
  ) async {
    await _libraryRepository.removeFromHistory(event.songId);
    final updatedHistory = state.history
        .where((s) => s.id != event.songId && s.playableId != event.songId)
        .toList();
    final updatedRecent = state.recentlyPlayed
        .where((s) => s.id != event.songId && s.playableId != event.songId)
        .toList();
    final updatedEntries = state.historyEntries
        .where((e) =>
            e.song.id != event.songId && e.song.playableId != event.songId)
        .toList();

    emit(state.copyWith(
      history: updatedHistory,
      recentlyPlayed: updatedRecent,
      historyEntries: updatedEntries,
    ));

    final statsResult = await _libraryRepository.getListeningStats();
    statsResult.fold((_) => null, (stats) => emit(state.copyWith(stats: stats)));
  }

  Future<void> _onDownloadSong(
    DownloadSongEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final downloadResult = await _libraryRepository.downloadSong(
      event.song,
      event.song.streamUrl ?? '',
    );

    downloadResult.fold(
      (failure) {
        emit(state.copyWith(
          status: LibraryStatus.error,
          errorMessage: failure.message,
        ));
      },
      (filePath) {
        final alreadyListed = state.downloads.any((s) => s.id == event.song.id);
        final updatedDownloads = alreadyListed
            ? state.downloads
            : [event.song, ...state.downloads];
        final updatedIds = Set<String>.from(state.downloadedSongIds)
          ..add(event.song.id);
        emit(state.copyWith(
          downloads: updatedDownloads,
          downloadedSongIds: updatedIds,
        ));
      },
    );
  }

  Future<void> _onDeleteDownload(
    DeleteDownloadEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final result = await _libraryRepository.deleteDownload(event.songId);

    result.fold(
      (failure) => null,
      (_) {
        final updatedDownloads = state.downloads
            .where((s) => s.id != event.songId)
            .toList();
        final updatedIds = Set<String>.from(state.downloadedSongIds)
          ..remove(event.songId);
        emit(state.copyWith(
          downloads: updatedDownloads,
          downloadedSongIds: updatedIds,
        ));
      },
    );
  }

  Future<void> _onRenamePlaylist(
    RenamePlaylistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final result = await _libraryRepository.updatePlaylist(
      event.playlistId,
      name: event.name,
      description: event.description,
    );
    result.fold(
      (failure) => emit(state.copyWith(errorMessage: failure.message)),
      (updated) {
        final existing =
            state.playlists.where((p) => p.id == updated.id).firstOrNull;
        final pinned = updated.copyWith(
          isPinned: (existing?.isPinned ?? false) ||
              SettingsService.instance.isPlaylistPinned(updated.id),
        );
        final updatedPlaylists = state.playlists.map((p) {
          return p.id == pinned.id ? pinned : p;
        }).toList();
        emit(state.copyWith(
          playlists: updatedPlaylists,
          clearErrorMessage: true,
        ));
      },
    );
  }

  Future<void> _onReorderPlaylistSongs(
    ReorderPlaylistSongsEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final target =
        state.playlists.where((p) => p.id == event.playlistId).firstOrNull;
    if (target == null) return;
    final originalSongs = List<Song>.from(target.songs ?? []);
    if (event.oldIndex < 0 ||
        event.oldIndex >= originalSongs.length ||
        event.newIndex < 0 ||
        event.newIndex >= originalSongs.length) {
      return;
    }

    final reorderedSongs = List<Song>.from(originalSongs);
    final song = reorderedSongs.removeAt(event.oldIndex);
    reorderedSongs.insert(event.newIndex, song);

    final updatedPlaylist = target.copyWith(songs: reorderedSongs);
    emit(state.copyWith(
      playlists: state.playlists
          .map((p) => p.id == target.id ? updatedPlaylist : p)
          .toList(),
    ));

    final result = await _libraryRepository.reorderPlaylistSongs(
      event.playlistId,
      event.oldIndex,
      event.newIndex,
    );
    if (emit.isDone) return;
    result.fold(
      (failure) {
        final reverted = target.copyWith(songs: originalSongs);
        emit(state.copyWith(
          status: LibraryStatus.error,
          errorMessage: failure.message,
          playlists: state.playlists
              .map((p) => p.id == target.id ? reverted : p)
              .toList(),
        ));
      },
      (_) {},
    );
  }

  Future<void> _onSavePlaylist(
    SavePlaylistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final result =
        await _libraryRepository.saveImportedPlaylist(event.playlist);
    result.fold(
      (failure) => emit(state.copyWith(errorMessage: failure.message)),
      (saved) {
        final exists = state.playlists.any((p) => p.id == saved.id);
        final updated = exists
            ? state.playlists.map((p) => p.id == saved.id ? saved : p).toList()
            : [saved, ...state.playlists];
        emit(state.copyWith(playlists: updated));
      },
    );
  }

  Future<void> _onTogglePinPlaylist(
    TogglePinPlaylistEvent event,
    Emitter<LibraryState> emit,
  ) async {
    await SettingsService.instance.togglePinPlaylist(event.playlistId);
    final isPinnedNow = SettingsService.instance.isPlaylistPinned(event.playlistId);
    final exists = state.playlists.any((p) => p.id == event.playlistId);
    if (!exists) return;
    final updatedPlaylists = state.playlists.map((p) {
      if (p.id == event.playlistId) {
        return p.copyWith(isPinned: isPinnedNow);
      }
      return p;
    }).toList();
    emit(state.copyWith(playlists: updatedPlaylists));
  }

  Future<void> _onUpdatePlaylistCover(
    UpdatePlaylistCoverEvent event,
    Emitter<LibraryState> emit,
  ) async {
    final rawUrl = event.customCoverUrl?.trim();
    if (rawUrl != null && rawUrl.isNotEmpty) {
      if (!isSafePublicHttpsUrl(rawUrl)) {
        emit(state.copyWith(
          status: LibraryStatus.error,
          errorMessage: 'Cover URL must be a valid public HTTPS link',
        ));
        return;
      }
    }

    final target =
        state.playlists.where((p) => p.id == event.playlistId).firstOrNull;
    if (target == null) return;

    final updated = target.copyWith(
      customCoverUrl: rawUrl,
      updatedAt: DateTime.now(),
    );
    emit(state.copyWith(
      playlists: state.playlists
          .map((p) => p.id == target.id ? updated : p)
          .toList(),
      clearErrorMessage: true,
    ));

    final result = await _libraryRepository.saveImportedPlaylist(updated);
    if (emit.isDone) return;
    result.fold(
      (failure) => emit(state.copyWith(
        playlists: state.playlists
            .map((p) => p.id == target.id ? target : p)
            .toList(),
        status: LibraryStatus.error,
        errorMessage: failure.message,
      )),
      (_) {},
    );
  }
}
