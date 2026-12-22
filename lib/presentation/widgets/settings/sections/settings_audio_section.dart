import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/localization/prism_localizations.dart';
import '../../../../core/services/audio_player_service.dart';
import '../../../../core/services/permission_service.dart';
import '../../../../core/services/queue_persistence_service.dart';
import '../../../../core/services/settings_service.dart';
import '../../../../core/utils/ios_support.dart';
import '../../../blocs/player/player_bloc.dart';
import '../../../blocs/player/player_event.dart';
import '../../../blocs/player/player_state.dart';
import '../../../theme/prism_theme.dart';
import '../../equalizer/equalizer_bottom_sheet.dart';
import '../../prism/prism_sheet.dart';
import '../setting_row.dart';
import '../setting_section_card.dart';
import '../settings_dialogs.dart';

/// Audio & Playback section (Quality, EQ, Normalization, Transitions, Battery).
class SettingsAudioSection extends StatelessWidget {
  const SettingsAudioSection({
    super.key,
    required this.settingsService,
    required this.fastStartEnabled,
    required this.prefetchLookahead,
    required this.isBatteryOptimizationIgnored,
    required this.onFastStartChanged,
    required this.onPrefetchChanged,
    required this.onOpenAppLanguage,
    required this.onBatteryStatusUpdated,
    required this.onChanged,
  });

  final SettingsService settingsService;
  final bool fastStartEnabled;
  final int prefetchLookahead;
  final bool? isBatteryOptimizationIgnored;
  final ValueChanged<bool> onFastStartChanged;
  final ValueChanged<int> onPrefetchChanged;
  final VoidCallback onOpenAppLanguage;
  final ValueChanged<bool> onBatteryStatusUpdated;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return SettingSectionCard(
      title: 'Audio & Playback',
      subtitle: 'Quality, equalizer, and behavior',
      icon: Icons.graphic_eq_rounded,
      children: [
        BlocBuilder<PlayerBloc, PlayerState>(
          buildWhen: (prev, curr) => prev.audioQuality != curr.audioQuality,
          builder: (context, state) {
            return SettingRow(
              leading: const Icon(Icons.waves_rounded),
              title: 'Audio Quality',
              subtitle: state.audioQuality.displayName,
              onTap: () => SettingsDialogs.showAudioQualityDialog(context),
            );
          },
        ),
        if (!IosSupport.isIos)
          SettingRow(
            leading: const Icon(Icons.tune_rounded),
            title: 'Equalizer',
            subtitle: 'Customize audio output',
            trailing: const Icon(
              Icons.chevron_right_rounded,
              size: PrismIconSize.md,
            ),
            onTap: () {
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (context) => EqualizerBottomSheet(
                  equalizerService: getIt<AudioPlayerService>().equalizer,
                ),
              );
            },
          ),
        SettingRow(
          leading: const Icon(Icons.volume_up_rounded),
          title: 'Audio Normalization',
          subtitle:
              'Consistent volume (${settingsService.audioNormalizationTarget})',
          trailing: Switch.adaptive(
            value: settingsService.audioNormalizationEnabled,
            onChanged: (value) async {
              await settingsService.setAudioNormalizationEnabled(value);
              onChanged();
            },
          ),
          onTap: () =>
              SettingsDialogs.showNormalizationDialog(context, onChanged),
        ),
        SettingRow(
          leading: const Icon(Icons.bolt_rounded),
          title: 'Fast Start',
          subtitle: 'Start streams at medium quality for quicker playback',
          trailing: Switch.adaptive(
            value: fastStartEnabled,
            onChanged: (value) async {
              await settingsService.setFastStartEnabled(value);
              onFastStartChanged(value);
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.nightlight_round),
          title: 'Bedtime Mode (Sleep Timer)',
          subtitle: settingsService.sleepTimerBedtimeMode
              ? 'Gradually fades volume to zero as sleep timer expires'
              : 'Stops audio abruptly when sleep timer ends',
          trailing: Switch.adaptive(
            value: settingsService.sleepTimerBedtimeMode,
            onChanged: (val) async {
              await settingsService.setSleepTimerBedtimeMode(val);
              onChanged();
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.cloud_download_outlined),
          title: 'Prefetch Lookahead',
          subtitle: 'Prefetch the next $prefetchLookahead track(s)',
          trailing: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('0')),
              ButtonSegment(value: 1, label: Text('1')),
              ButtonSegment(value: 2, label: Text('2')),
              ButtonSegment(value: 3, label: Text('3')),
            ],
            selected: {prefetchLookahead.clamp(0, 3)},
            onSelectionChanged: (selection) async {
              final value = selection.first;
              await settingsService.setPrefetchLookahead(value);
              onPrefetchChanged(value);
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.shuffle_rounded),
          title: 'Auto Shuffle',
          subtitle: 'Shuffle queue automatically',
          trailing: Switch.adaptive(
            value: settingsService.autoShuffle,
            onChanged: (value) async {
              await settingsService.setAutoShuffle(value);
              onChanged();
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.autorenew_rounded),
          title: 'Auto-Play',
          subtitle: 'Keep playing similar songs when queue ends',
          trailing: Switch.adaptive(
            value: settingsService.autoPlay,
            onChanged: (value) async {
              await settingsService.setAutoPlay(value);
              onChanged();
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.history_toggle_off_rounded),
          title: 'Restore Queue on Launch',
          subtitle:
              'Restore previous queue safely paused without surprise playback',
          trailing: Switch.adaptive(
            value: settingsService.restoreQueueOnLaunch,
            onChanged: (value) async {
              await settingsService.setRestoreQueueOnLaunch(value);
              onChanged();
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.privacy_tip_outlined),
          title: 'Exclude Incognito Sessions',
          subtitle: 'Do not persist private listening sessions to disk',
          trailing: Switch.adaptive(
            value: settingsService.excludeIncognitoQueue,
            onChanged: (value) async {
              await settingsService.setExcludeIncognitoQueue(value);
              onChanged();
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.delete_sweep_outlined),
          title: 'Clear Saved Queue',
          subtitle: 'Erase persisted listening queue from private storage',
          trailing: TextButton(
            onPressed: () async {
              await QueuePersistenceService.instance.clearSession();
              if (!context.mounted) return;
              context.read<PlayerBloc>().add(const ClearPersistedQueueEvent());
              showPrismToast(context, 'Saved queue session cleared');
            },
            child: const Text('Clear'),
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.translate_rounded),
          title: 'App Language',
          subtitle: supportedPrismLanguages
              .firstWhere(
                (l) => l.code == settingsService.appLanguage,
                orElse: () => supportedPrismLanguages.first,
              )
              .nativeName,
          onTap: onOpenAppLanguage,
        ),
        SettingRow(
          leading: const Icon(Icons.language_rounded),
          title: 'Music Languages',
          subtitle: settingsService.preferredLanguages.join(', '),
          onTap: () => SettingsDialogs.showLanguagePreferencesDialog(
            context,
            onChanged,
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.thumb_down_outlined),
          title: 'Not Interested Feedback',
          subtitle:
              '${settingsService.notInterestedSongs.length} songs, ${settingsService.notInterestedArtists.length} artists hidden',
          onTap: () =>
              SettingsDialogs.showNotInterestedDialog(context, onChanged),
        ),
        SettingRow(
          leading: const Icon(Icons.tune_rounded),
          title: 'Track Transition (Fade Out / In)',
          subtitle: settingsService.crossfadeDuration <= 0
              ? 'Off — seamless cut between songs'
              : 'Currently ${settingsService.crossfadeDuration.toStringAsFixed(1)}s (fade out & in)',
          onTap: () async {
            await SettingsDialogs.showTrackTransitionDialog(context);
            onChanged();
          },
        ),
        if (!kIsWeb && Platform.isAndroid)
          SettingRow(
            leading: const Icon(Icons.battery_charging_full_rounded),
            title: 'Unrestricted Battery Usage',
            subtitle:
                'Prevents Android from stopping audio playback in the background',
            trailing: isBatteryOptimizationIgnored == true
                ? Icon(
                    Icons.check_circle_rounded,
                    color: context.prismSpec.success,
                    size: PrismIconSize.md,
                  )
                : TextButton(
                    onPressed: () async {
                      await PermissionService.requestIgnoreBatteryOptimizations();
                      final ignored = await PermissionService
                          .hasIgnoreBatteryOptimizations();
                      onBatteryStatusUpdated(ignored);
                    },
                    child: const Text('Optimize'),
                  ),
          ),
      ],
    );
  }
}
