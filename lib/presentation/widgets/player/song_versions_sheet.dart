import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/di/injection.dart';
import '../../../domain/entities/song.dart';
import '../../../domain/repositories/music_repository.dart';
import '../../blocs/player/player_bloc.dart';
import '../../blocs/player/player_event.dart';
import '../../theme/prism_theme.dart';
import '../prism/prism_sheet.dart';
import '../prism/prism_song_tile.dart';
import '../prism/prism_states.dart';

/// Lets the listener switch between alternate versions (Live, Acoustic,
/// Slowed, Instrumental) of the currently playing song.
class SongVersionsSheet extends StatefulWidget {
  const SongVersionsSheet({super.key, required this.song});

  final Song song;

  static Future<void> show(BuildContext context, Song song) {
    return showPrismSheet<void>(
      context: context,
      builder: (_) => BlocProvider.value(
        value: context.read<PlayerBloc>(),
        child: SongVersionsSheet(song: song),
      ),
    );
  }

  @override
  State<SongVersionsSheet> createState() => _SongVersionsSheetState();
}

class _SongVersionsSheetState extends State<SongVersionsSheet> {
  static const _variants = ['Original', 'Live', 'Acoustic', 'Slowed', 'Instrumental'];
  String _selectedVariant = 'Original';
  bool _loading = true;
  String? _error;
  List<Song> _results = const [];

  @override
  void initState() {
    super.initState();
    _searchVariant(_selectedVariant);
  }

  Future<void> _searchVariant(String variant) async {
    setState(() {
      _selectedVariant = variant;
      _loading = true;
      _error = null;
    });
    try {
      final repo = getIt<MusicRepository>();
      final query = variant == 'Original'
          ? '${widget.song.title} ${widget.song.artist}'
          : '${widget.song.title} ${widget.song.artist} $variant';
      final result = await repo.searchSongs(query);
      if (!mounted) return;
      result.fold(
        (failure) => setState(() {
          _error = failure.message;
          _loading = false;
        }),
        (songs) => setState(() {
          _results = songs.take(8).toList();
          _loading = false;
        }),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          Text('Track Versions', style: theme.textTheme.titleLarge),
          const SizedBox(height: PrismSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final v in _variants) ...[
                  ChoiceChip(
                    label: Text(v),
                    selected: _selectedVariant == v,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onSelected: (_) => _searchVariant(v),
                  ),
                  const SizedBox(width: PrismSpacing.xs),
                ],
              ],
            ),
          ),
          const SizedBox(height: PrismSpacing.md),
          SizedBox(
            height: 280,
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? PrismEmptyState(
                        icon: Icons.error_outline_rounded,
                        message: _error!,
                      )
                    : _results.isEmpty
                        ? const PrismEmptyState(
                            icon: Icons.music_off_rounded,
                            message: 'No alternate versions found',
                          )
                        : ListView.builder(
                            itemCount: _results.length,
                            itemBuilder: (context, index) {
                              final item = _results[index];
                              return PrismSongTile(
                                song: item,
                                onTap: () {
                                  context.read<PlayerBloc>().add(
                                        PlaySongEvent(
                                          song: item,
                                          queue: _results,
                                          queueIndex: index,
                                        ),
                                      );
                                  Navigator.of(context).pop();
                                },
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
