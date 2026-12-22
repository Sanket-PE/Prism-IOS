import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../blocs/player/player_bloc.dart';
import '../../blocs/player/player_event.dart';
import '../../blocs/player/player_state.dart';
import '../../theme/prism_theme.dart';
import '../prism/prism_sheet.dart';

/// Interactive Speed & Tempo studio sheet with one-tap presets.
class SpeedPitchSheet extends StatelessWidget {
  const SpeedPitchSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showPrismSheet<void>(
      context: context,
      builder: (_) => BlocProvider.value(
        value: context.read<PlayerBloc>(),
        child: const SpeedPitchSheet(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return BlocBuilder<PlayerBloc, PlayerState>(
      buildWhen: (prev, curr) => prev.playbackSpeed != curr.playbackSpeed,
      builder: (context, state) {
        final speed = state.playbackSpeed.clamp(0.5, 2.0);
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            PrismSpacing.gutter,
            PrismSpacing.sm,
            PrismSpacing.gutter,
            PrismSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Playback Speed', style: theme.textTheme.titleLarge),
                  const Spacer(),
                  Text(
                    '${speed.toStringAsFixed(2)}x',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: PrismSpacing.md),
              Slider(
                value: speed,
                min: 0.5,
                max: 2.0,
                divisions: 30,
                label: '${speed.toStringAsFixed(2)}x',
                onChanged: (v) {
                  PrismHaptics.selection();
                  context.read<PlayerBloc>().add(SetPlaybackSpeedEvent(v));
                },
              ),
              const SizedBox(height: PrismSpacing.sm),
              Wrap(
                spacing: PrismSpacing.sm,
                runSpacing: PrismSpacing.sm,
                children: [
                  for (final preset in const <(String, double)>[
                    ('Slowed 0.85x', 0.85),
                    ('Normal 1.0x', 1.0),
                    ('Podcast 1.25x', 1.25),
                    ('Nightcore 1.35x', 1.35),
                    ('Fast 1.5x', 1.5),
                  ])
                    ChoiceChip(
                      label: Text(preset.$1),
                      selected: (speed - preset.$2).abs() < 0.02,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: (_) {
                        PrismHaptics.light();
                        context
                            .read<PlayerBloc>()
                            .add(SetPlaybackSpeedEvent(preset.$2));
                      },
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
