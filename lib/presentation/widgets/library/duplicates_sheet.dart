import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/entities/playlist.dart';
import '../../../domain/entities/song.dart';
import '../../blocs/library/library_bloc.dart';
import '../../blocs/library/library_event.dart';
import '../../theme/prism_theme.dart';
import '../prism/prism_sheet.dart';
import '../prism/prism_song_tile.dart';
import '../prism/prism_states.dart';

/// Scans a playlist for duplicate tracks (by normalized title + artist)
/// and removes extra copies in one tap.
class DuplicatesSheet extends StatelessWidget {
  const DuplicatesSheet({super.key, required this.playlist});

  final Playlist playlist;

  static List<Song> findDuplicates(List<Song> songs) {
    final seen = <String>{};
    final dupes = <Song>[];
    for (final song in songs) {
      final key =
          '${song.title.trim().toLowerCase()}::${song.artist.trim().toLowerCase()}';
      if (!seen.add(key)) {
        dupes.add(song);
      }
    }
    return dupes;
  }

  static Future<void> show(BuildContext context, Playlist playlist) {
    return showPrismSheet<void>(
      context: context,
      builder: (_) => BlocProvider.value(
        value: context.read<LibraryBloc>(),
        child: DuplicatesSheet(playlist: playlist),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final songs = playlist.songs ?? const <Song>[];
    final dupes = findDuplicates(songs);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PrismSpacing.gutter,
        PrismSpacing.sm,
        PrismSpacing.gutter,
        PrismSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Duplicate Tracks', style: theme.textTheme.titleLarge),
              const Spacer(),
              if (dupes.isNotEmpty)
                FilledButton.tonal(
                  onPressed: () {
                    final seen = <String>{};
                    final unique = <Song>[];
                    for (final s in songs) {
                      final key =
                          '${s.title.trim().toLowerCase()}::${s.artist.trim().toLowerCase()}';
                      if (seen.add(key)) unique.add(s);
                    }
                    context.read<LibraryBloc>().add(
                          SyncPlaylistSongsEvent(
                            playlistId: playlist.id,
                            songs: unique,
                          ),
                        );
                    Navigator.of(context).pop();
                    showPrismToast(
                      context,
                      'Removed ${dupes.length} duplicate track(s)',
                    );
                  },
                  child: Text('Remove All (${dupes.length})'),
                ),
            ],
          ),
          const SizedBox(height: PrismSpacing.md),
          SizedBox(
            height: 260,
            child: dupes.isEmpty
                ? const PrismEmptyState(
                    icon: Icons.check_circle_rounded,
                    message: 'No duplicates found',
                  )
                : ListView.builder(
                    itemCount: dupes.length,
                    itemBuilder: (_, index) => PrismSongTile(
                      song: dupes[index],
                      onTap: () {},
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
