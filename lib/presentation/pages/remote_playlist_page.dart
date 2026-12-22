import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/di/injection.dart';
import '../../core/utils/formatters.dart';
import '../../domain/entities/playlist.dart';
import '../../domain/entities/song.dart';
import '../../domain/repositories/music_repository.dart';
import '../blocs/library/library.dart';
import '../blocs/player/player.dart';
import '../widgets/player/mini_player.dart';
import '../widgets/prism/prism_collection_header.dart';
import '../widgets/prism/prism_sheet.dart';
import '../widgets/prism/prism_skeleton.dart';
import '../widgets/prism/prism_song_tile.dart';
import '../widgets/prism/prism_states.dart';

/// Detail view for a remote (YouTube/Spotify) playlist discovered via
/// search. Loads full track data through [MusicRepository].
class RemotePlaylistPage extends StatefulWidget {
  const RemotePlaylistPage({super.key, required this.playlist});

  final Playlist playlist;

  @override
  State<RemotePlaylistPage> createState() => _RemotePlaylistPageState();
}

class _RemotePlaylistPageState extends State<RemotePlaylistPage> {
  final ScrollController _scrollController = ScrollController();
  List<Song> _songs = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 1;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.position.pixels;
    if (maxScroll - currentScroll <= 250) {
      if (!_loading && !_loadingMore && _hasMore) {
        _loadMore();
      }
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
      _hasMore = true;
    });

    try {
      final result =
          await getIt<MusicRepository>().getPlaylistDetails(widget.playlist.id, page: 1);
      if (!mounted) return;
      result.fold(
        (failure) => setState(() {
          _error = failure.message;
          _loading = false;
        }),
        (playlist) {
          final songs = playlist.songs ?? const <Song>[];
          setState(() {
            _songs = songs;
            _error = songs.isEmpty
                ? 'No tracks could be loaded for this playlist.'
                : null;
            _loading = false;
            _hasMore = songs.length >= 20;
          });
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);

    try {
      final nextPage = _page + 1;
      final result = await getIt<MusicRepository>()
          .getPlaylistDetails(widget.playlist.id, page: nextPage);
      if (!mounted) return;

      result.fold(
        (failure) {
          setState(() {
            _loadingMore = false;
            _hasMore = false;
          });
        },
        (playlist) {
          final newSongs = playlist.songs ?? const <Song>[];
          if (newSongs.isEmpty) {
            setState(() {
              _loadingMore = false;
              _hasMore = false;
            });
          } else {
            final existingIds = _songs.map((s) => s.playableId).toSet();
            final uniqueNewSongs = newSongs
                .where((s) => !existingIds.contains(s.playableId))
                .toList();

            setState(() {
              _songs = [..._songs, ...uniqueNewSongs];
              _page = nextPage;
              _loadingMore = false;
              _hasMore = newSongs.length >= 20;
            });
          }
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingMore = false;
          _hasMore = false;
        });
      }
    }
  }

  void _playAt(int index) {
    context.read<PlayerBloc>().add(
      PlaySongEvent(
        song: _songs[index],
        queue: _songs,
        queueIndex: index,
      ),
    );
  }

  void _playShuffled() {
    if (_songs.isEmpty) return;
    final shuffled = [..._songs]..shuffle();
    context.read<PlayerBloc>().add(
      PlaySongEvent(song: shuffled.first, queue: shuffled, queueIndex: 0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      bottomNavigationBar: const PrismPersistentMiniPlayer(),
      appBar: AppBar(
        title: Text(
          widget.playlist.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_songs.isNotEmpty) ...[
            BlocBuilder<LibraryBloc, LibraryState>(
              builder: (context, libState) {
                final isSaved = libState.playlists.any((p) => p.id == widget.playlist.id);
                return IconButton(
                  tooltip: isSaved ? 'Saved in library' : 'Save to library',
                  icon: Icon(isSaved
                      ? Icons.bookmark_added_rounded
                      : Icons.bookmark_add_outlined),
                  onPressed: () {
                    if (isSaved) {
                      context
                          .read<LibraryBloc>()
                          .add(DeletePlaylistEvent(widget.playlist.id));
                      showPrismToast(
                        context,
                        'Removed "${widget.playlist.name}" from library',
                      );
                    } else {
                      final toSave = widget.playlist.copyWith(
                        isUserCreated: true,
                        songs: _songs,
                      );
                      context.read<LibraryBloc>().add(SavePlaylistEvent(toSave));
                      showPrismToast(
                        context,
                        'Saved "${widget.playlist.name}" to library',
                      );
                    }
                  },
                );
              },
            ),
            IconButton(
              tooltip: 'Shuffle',
              onPressed: _playShuffled,
              icon: const Icon(Icons.shuffle_rounded),
            ),
            IconButton(
              tooltip: 'Play all',
              onPressed: () => _playAt(0),
              icon: const Icon(Icons.play_arrow_rounded),
            ),
          ],
        ],
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: PrismListSkeleton(count: 8),
            )
          : _error != null
              ? PrismErrorState(message: _error, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  color: theme.colorScheme.primary,
                  child: CustomScrollView(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    slivers: [
                      SliverToBoxAdapter(
                        child: PrismCollectionHeader(
                          title: widget.playlist.name,
                          badge: 'Remote Playlist',
                          subtitle: widget.playlist.author,
                          artworkUrl: widget.playlist.thumbnails?.medium,
                          icon: Icons.queue_music_rounded,
                          metadata:
                              '${Formatters.formatCount(_songs.length, 'song')} · from search',
                          onPlayAll: _songs.isEmpty ? null : () => _playAt(0),
                          onShuffle: _songs.isEmpty ? null : _playShuffled,
                        ),
                      ),
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(8, 0, 8, _loadingMore ? 8 : 32),
                        sliver: SliverList.builder(
                          itemCount: _songs.length,
                          itemBuilder: (context, index) {
                            final song = _songs[index];
                            return BlocBuilder<PlayerBloc, PlayerState>(
                              buildWhen: (prev, curr) =>
                                  (prev.currentSong?.id == song.id) != (curr.currentSong?.id == song.id) ||
                                  (prev.isPlaying != curr.isPlaying && curr.currentSong?.id == song.id),
                              builder: (context, playerState) => PrismSongTile(
                                song: song,
                                index: index,
                                numbered: true,
                                showOverflowAction: true,
                                isPlaying:
                                    playerState.currentSong?.id == song.id,
                                isPlayingPaused: !playerState.isPlaying,
                                onTap: () => _playAt(index),
                              ),
                            );
                          },
                        ),
                      ),
                      if (_loadingMore)
                        const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}
