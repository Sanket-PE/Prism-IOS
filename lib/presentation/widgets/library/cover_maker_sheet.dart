import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/entities/playlist.dart';
import '../../blocs/library/library_bloc.dart';
import '../../blocs/library/library_event.dart';
import '../../theme/prism_theme.dart';
import '../prism/prism_sheet.dart';

/// Lets the user pick a custom gradient/icon cover preset or enter a custom
/// image URL for a playlist, persisting via [UpdatePlaylistCoverEvent].
class CoverMakerSheet extends StatefulWidget {
  const CoverMakerSheet({super.key, required this.playlist});

  final Playlist playlist;

  static Future<void> show(BuildContext context, Playlist playlist) {
    return showPrismSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => BlocProvider.value(
        value: context.read<LibraryBloc>(),
        child: CoverMakerSheet(playlist: playlist),
      ),
    );
  }

  @override
  State<CoverMakerSheet> createState() => _CoverMakerSheetState();
}

class _CoverMakerSheetState extends State<CoverMakerSheet> {
  late final TextEditingController _urlController;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(
      text: widget.playlist.customCoverUrl ?? '',
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _applyCover(String? url) {
    context.read<LibraryBloc>().add(
          UpdatePlaylistCoverEvent(
            playlistId: widget.playlist.id,
            customCoverUrl: url?.trim().isEmpty == true ? null : url?.trim(),
          ),
        );
    Navigator.of(context).pop();
    showPrismToast(context, 'Playlist cover updated');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        PrismSpacing.gutter,
        PrismSpacing.sm,
        PrismSpacing.gutter,
        PrismSpacing.xl + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Playlist Cover', style: theme.textTheme.titleLarge),
          const SizedBox(height: PrismSpacing.sm),
          Text(
            'Paste an artwork URL or reset to automatic track collage.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: PrismSpacing.md),
          TextField(
            controller: _urlController,
            decoration: InputDecoration(
              labelText: 'Cover Image URL',
              hintText: 'https://…',
              filled: true,
              fillColor: theme.colorScheme.surfaceContainerHigh,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(PrismRadius.md),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: PrismSpacing.md),
          Row(
            children: [
              TextButton(
                onPressed: () => _applyCover(null),
                child: const Text('Use Auto Collage'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => _applyCover(_urlController.text),
                child: const Text('Save Cover'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
