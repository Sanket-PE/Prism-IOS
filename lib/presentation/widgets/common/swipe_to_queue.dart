import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/entities/song.dart';
import '../../blocs/player/player_bloc.dart';
import '../../blocs/player/player_event.dart';
import '../../theme/prism_theme.dart';
import '../prism/prism_sheet.dart';

/// Wraps a song row so swiping right adds it to "Play Next" without
/// removing it from the visible list.
class SwipeToQueueTile extends StatelessWidget {
  const SwipeToQueueTile({
    super.key,
    required this.song,
    required this.child,
  });

  final Song song;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dismissible(
      key: ValueKey('swipe_queue_${song.id}'),
      direction: DismissDirection.startToEnd,
      confirmDismiss: (_) async {
        PrismHaptics.light();
        context
            .read<PlayerBloc>()
            .add(AddToQueueEvent(song: song, playNext: true));
        showPrismToast(context, 'Playing "${song.title}" next');
        return false;
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: PrismSpacing.lg),
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
        child: Row(
          children: [
            Icon(
              Icons.playlist_play_rounded,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: PrismSpacing.sm),
            Text(
              'Play next',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
      child: child,
    );
  }
}
