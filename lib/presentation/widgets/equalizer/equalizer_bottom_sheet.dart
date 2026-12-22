import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/models/reverb_preset.dart';
import '../../../core/services/equalizer_service.dart';
import '../../../domain/entities/song.dart';
import '../../theme/prism_theme.dart';
import '../prism/prism_dialog.dart';
import 'equalizer_curve_painter.dart';

/// Equalizer bottom sheet with presets and manual controls.
class EqualizerBottomSheet extends StatefulWidget {
  final EqualizerService equalizerService;
  final Song? currentSong;

  const EqualizerBottomSheet({
    super.key,
    required this.equalizerService,
    this.currentSong,
  });

  @override
  State<EqualizerBottomSheet> createState() => _EqualizerBottomSheetState();
}

class _EqualizerBottomSheetState extends State<EqualizerBottomSheet>
    with TickerProviderStateMixin {
  late String _selectedPreset;
  late TabController _tabController;
  late AnimationController _animController;
  bool _animInitialized = false;

  late double _bassBoostLevel;
  late bool _bassBoostEnabled;
  late double _trebleLevel;
  late ReverbPreset _selectedReverb;
  bool _hasSongCustomEq = false;

  void _syncSongEqIfEnabled() {
    if (_hasSongCustomEq && widget.currentSong != null) {
      unawaited(
        widget.equalizerService.saveCurrentForSong(
          widget.currentSong!.playableId,
        ),
      );
    }
  }

  List<double> _safeBandGains() {
    final rawGains = widget.equalizerService.bandGains;
    return List<double>.generate(
      10,
      (i) => (i < rawGains.length && rawGains[i].isFinite)
          ? rawGains[i].clamp(-12.0, 12.0)
          : 0.0,
    );
  }

  @override
  void initState() {
    super.initState();
    _selectedPreset = widget.equalizerService.currentPreset;
    _tabController = TabController(length: 2, vsync: this);
    _animController = AnimationController(
      vsync: this,
      duration: PrismMotion.slow,
    );

    _bassBoostLevel = widget.equalizerService.bassBoostLevel;
    _bassBoostEnabled = widget.equalizerService.isBassBoostEnabled;
    _trebleLevel = widget.equalizerService.trebleLevel;
    _selectedReverb = widget.equalizerService.reverbPreset;
    _hasSongCustomEq = widget.currentSong != null &&
        widget.equalizerService.hasSongEqualizer(
          widget.currentSong!.playableId,
        );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_animInitialized) return;
    _animInitialized = true;
    if (PrismMotion.isReducedMotion(context)) {
      _animController.value = 1.0;
    } else {
      unawaited(_animController.forward());
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion = PrismMotion.isReducedMotion(context);

    final sheetBody = Material(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(PrismRadius.xl),
      ),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: PrismSpacing.xxl,
                vertical: PrismSpacing.md,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.equalizer_rounded,
                    color: theme.colorScheme.primary,
                    size: PrismIconSize.lg,
                  ),
                  const SizedBox(width: PrismSpacing.md),
                  Expanded(
                    child: Text(
                      'Equalizer',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Reset',
                    icon: Icon(
                      Icons.restart_alt_rounded,
                      size: PrismIconSize.md,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () async {
                      PrismHaptics.selection();
                      await widget.equalizerService.reset();
                      if (!mounted) return;
                      setState(() {
                        _selectedPreset = 'Normal';
                        _bassBoostLevel = 0.0;
                        _bassBoostEnabled = false;
                        _trebleLevel = 0.5;
                        _selectedReverb = ReverbPreset.none;
                      });
                    },
                  ),
                ],
              ),
            ),

            if (!widget.equalizerService.isSupported)
              Container(
                margin: const EdgeInsets.symmetric(
                  horizontal: PrismSpacing.xxl,
                  vertical: PrismSpacing.xs,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: PrismSpacing.md,
                  vertical: PrismSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer.withValues(
                    alpha: 0.5,
                  ),
                  borderRadius: BorderRadius.circular(PrismRadius.md),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: PrismIconSize.sm,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(width: PrismSpacing.sm),
                    Expanded(
                      child: Text(
                        widget.equalizerService.audioSessionId == 0
                            ? 'Native effects activate once playback begins on Android.'
                            : 'Native audio effects are unsupported on this session.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Tabs header
            TabBar(
              controller: _tabController,
              labelColor: theme.colorScheme.primary,
              unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
              indicatorColor: theme.colorScheme.primary,
              tabs: const [
                Tab(text: 'PRESETS'),
                Tab(text: 'MANUAL'),
              ],
            ),

            // Tab views
            Flexible(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildPresetsTab(theme),
                  _buildManualTab(theme),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (reduceMotion) {
      return sheetBody;
    }

    return AnimatedBuilder(
      animation: _animController,
      builder: (context, child) {
        return FadeTransition(
          opacity: _animController,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.2),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(
                parent: _animController,
                curve: PrismMotion.curve,
              ),
            ),
            child: child,
          ),
        );
      },
      child: sheetBody,
    );
  }

  Future<void> _showSavePresetDialog(BuildContext context) async {
    final controller = TextEditingController();
    String? name;
    try {
      name = await showDialog<String>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: const Text('Save Custom Preset'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 32,
            decoration: const InputDecoration(
              labelText: 'Preset Name',
              hintText: 'e.g., My Acoustic',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final text = controller.text.trim();
                if (text.isNotEmpty) {
                  Navigator.of(dialogCtx).pop(text);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }

    if (name != null && name.isNotEmpty) {
      await widget.equalizerService.saveCustomPreset(name);
      if (!mounted) return;
      _syncSongEqIfEnabled();
      setState(() {
        _selectedPreset = name!;
      });
    }
  }

  // ── Presets Tab ──────────────────────────────────────────────────────

  Widget _buildPresetsTab(ThemeData theme) {
    final allPresets = widget.equalizerService.allPresets;
    final presetNames = allPresets.keys.toList();

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(PrismSpacing.lg),
      children: [
        if (widget.currentSong != null) ...[
          Container(
            margin: const EdgeInsets.only(bottom: PrismSpacing.md),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(PrismRadius.md),
            ),
            child: SwitchListTile.adaptive(
              title: Text(
                'Remember EQ for this song',
                style: theme.textTheme.titleSmall,
              ),
              subtitle: Text(
                widget.currentSong!.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              secondary: Icon(
                Icons.music_note_rounded,
                color: theme.colorScheme.primary,
              ),
              value: _hasSongCustomEq,
              onChanged: (enabled) async {
                setState(() => _hasSongCustomEq = enabled);
                if (enabled) {
                  await widget.equalizerService.saveCurrentForSong(
                    widget.currentSong!.playableId,
                  );
                } else {
                  await widget.equalizerService.clearForSong(
                    widget.currentSong!.playableId,
                  );
                }
                if (!mounted) return;
                setState(() {});
              },
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.only(bottom: PrismSpacing.md),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Presets (${presetNames.length})',
                style: theme.textTheme.labelLarge,
              ),
              OutlinedButton.icon(
                icon: const Icon(
                  Icons.bookmark_add_outlined,
                  size: PrismIconSize.sm + 2,
                ),
                label: const Text('Save Preset'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _showSavePresetDialog(context),
              ),
            ],
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 1.95,
            mainAxisSpacing: PrismSpacing.md,
            crossAxisSpacing: PrismSpacing.md,
          ),
          itemCount: presetNames.length,
          itemBuilder: (context, index) {
            final presetName = presetNames[index];
            final isSelected = _selectedPreset == presetName;
            final preset = allPresets[presetName]!;

            return Material(
              color: isSelected
                  ? context.prismSpec.accentSoft
                  : theme.colorScheme.surfaceContainerHigh,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(PrismRadius.md),
                side: BorderSide(
                  color: isSelected
                      ? theme.colorScheme.primary.withValues(alpha: 0.5)
                      : context.prismSpec.hairline,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(PrismRadius.md),
                onTap: () async {
                  PrismHaptics.selection();
                  setState(() {
                    _selectedPreset = presetName;
                    _bassBoostLevel = preset.bassBoost;
                    _bassBoostEnabled = preset.bassBoost > 0.0;
                    _trebleLevel = preset.treble;
                    _selectedReverb = preset.reverb;
                  });
                  await widget.equalizerService.applyPreset(presetName);
                  if (!mounted) return;
                  _syncSongEqIfEnabled();
                },
                child: Padding(
                  padding: const EdgeInsets.all(PrismSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _getPresetIcon(presetName),
                            size: PrismIconSize.sm + 2,
                            color: isSelected
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: PrismSpacing.sm),
                          Expanded(
                            child: Text(
                              presetName,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: isSelected
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurface,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (preset.isCustom)
                            IconButton(
                              tooltip: 'Delete preset',
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: PrismIconSize.sm + 2,
                                color: theme.colorScheme.error,
                              ),
                              onPressed: () {
                                showPrismConfirmDialog(
                                  context: context,
                                  title: 'Delete Preset',
                                  message:
                                      'Delete custom preset "$presetName"?',
                                  confirmLabel: 'Delete',
                                  isDestructive: true,
                                  onConfirm: () async {
                                    await widget.equalizerService
                                        .deleteCustomPreset(presetName);
                                    if (!mounted) return;
                                    setState(() {
                                      _selectedPreset =
                                          widget.equalizerService.currentPreset;
                                    });
                                  },
                                );
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: PrismSpacing.sm),
                      SizedBox(
                        height: 26,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: EqCurvePainter(
                            gains: preset.bandGains,
                            bassBoost: preset.bassBoost,
                            treble: preset.treble,
                            color: isSelected
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  // ── Manual Tab ──────────────────────────────────────────────────────

  Widget _buildManualTab(ThemeData theme) {
    final safeGains = _safeBandGains();

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(
        horizontal: PrismSpacing.xl,
        vertical: PrismSpacing.lg,
      ),
      children: [
        _ManualSection(
          icon: Icons.graphic_eq_rounded,
          title: '10-Band Graphic Equalizer',
          trailing: TextButton.icon(
            icon: const Icon(Icons.refresh_rounded, size: PrismIconSize.xs),
            label: const Text('Flat'),
            onPressed: () async {
              PrismHaptics.selection();
              await widget.equalizerService.setAllBandGains(
                List.filled(10, 0.0),
              );
              if (!mounted) return;
              setState(() {
                _selectedPreset = widget.equalizerService.currentPreset;
              });
              _syncSongEqIfEnabled();
            },
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InteractiveEqualizerGraph(
                gains: safeGains,
                onBandChanged: (bandIndex, db) {
                  unawaited(
                    widget.equalizerService.setBandGain(bandIndex, db),
                  );
                  if (!mounted) return;
                  setState(() {
                    _selectedPreset = widget.equalizerService.currentPreset;
                  });
                },
                onChangeEnd: _syncSongEqIfEnabled,
              ),
              const SizedBox(height: PrismSpacing.md),
              SizedBox(
                height: 170,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(10, (index) {
                    final label = EqualizerService.bandLabels[index];
                    final gain = safeGains[index];

                    return Expanded(
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${gain > 0 ? "+" : ""}${gain.toStringAsFixed(0)}',
                              style: PrismText.tabular(
                                theme.textTheme.labelSmall?.copyWith(
                                  color: gain != 0
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 3,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 7,
                                  ),
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 20,
                                  ),
                                ),
                                child: Slider(
                                  value: gain,
                                  min: -12.0,
                                  max: 12.0,
                                  onChanged: (val) {
                                    unawaited(
                                      widget.equalizerService.setBandGain(
                                        index,
                                        val,
                                      ),
                                    );
                                    if (!mounted) return;
                                    setState(() {
                                      _selectedPreset =
                                          widget.equalizerService.currentPreset;
                                    });
                                  },
                                  onChangeEnd: (_) => _syncSongEqIfEnabled(),
                                ),
                              ),
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label,
                              style: PrismText.tabular(
                                theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: PrismSpacing.xs + 2),
              Center(
                child: Text(
                  '-12 dB to +12 dB biquad peaking filters',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: PrismSpacing.md + 2),

        // Bass Boost
        _ManualSection(
          icon: Icons.speaker_rounded,
          title: 'Bass Boost',
          trailing: Switch.adaptive(
            value: _bassBoostEnabled,
            onChanged: (value) async {
              setState(() => _bassBoostEnabled = value);
              await widget.equalizerService.setBassBoost(
                _bassBoostLevel,
                value,
              );
              if (!mounted) return;
              _syncSongEqIfEnabled();
            },
          ),
          child: _SliderRow(
            value: _bassBoostLevel,
            enabled: _bassBoostEnabled,
            onChanged: _bassBoostEnabled
                ? (value) => setState(() => _bassBoostLevel = value)
                : null,
            onChangeEnd: _bassBoostEnabled
                ? (value) async {
                    await widget.equalizerService.setBassBoost(value, true);
                    if (!mounted) return;
                    _syncSongEqIfEnabled();
                  }
                : null,
          ),
        ),
        const SizedBox(height: PrismSpacing.md + 2),

        // Treble
        _ManualSection(
          icon: Icons.hearing_rounded,
          title: 'Treble',
          child: _SliderRow(
            value: _trebleLevel,
            enabled: true,
            onChanged: (value) => setState(() => _trebleLevel = value),
            onChangeEnd: (value) async {
              await widget.equalizerService.setTreble(value);
              if (!mounted) return;
              _syncSongEqIfEnabled();
            },
          ),
        ),
        const SizedBox(height: PrismSpacing.md + 2),

        // Reverb
        _ManualSection(
          icon: Icons.waves_rounded,
          title: 'Reverb',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: PrismSpacing.sm,
                runSpacing: PrismSpacing.sm,
                children: ReverbPreset.values.map((preset) {
                  final isSelected = _selectedReverb == preset;
                  return ChoiceChip(
                    label: Text(preset.displayName),
                    selected: isSelected,
                    onSelected: (_) async {
                      PrismHaptics.selection();
                      setState(() => _selectedReverb = preset);
                      await widget.equalizerService.setReverb(preset);
                      if (!mounted) return;
                      _syncSongEqIfEnabled();
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: PrismSpacing.sm),
              Text(
                'Apply depth effect to audio',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  IconData _getPresetIcon(String preset) {
    switch (preset) {
      case 'Bass Boost':
        return Icons.speaker_rounded;
      case 'Treble Boost':
        return Icons.hearing_rounded;
      case 'Rock':
        return Icons.music_note_rounded;
      case 'Pop':
        return Icons.radio_rounded;
      case 'Classical':
        return Icons.piano_rounded;
      case 'Jazz':
        return Icons.album_rounded;
      case 'Electronic':
        return Icons.bolt_rounded;
      default:
        return Icons.equalizer_rounded;
    }
  }
}

class _ManualSection extends StatelessWidget {
  const _ManualSection({
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(PrismSpacing.lg + 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(PrismRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: theme.colorScheme.primary, size: PrismIconSize.md),
              const SizedBox(width: PrismSpacing.sm + 2),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: PrismSpacing.md),
          child,
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.value,
    required this.enabled,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double value;
  final bool enabled;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Slider(
            value: value.clamp(0.0, 1.0),
            min: 0.0,
            max: 1.0,
            divisions: 20,
            onChanged: enabled ? onChanged : null,
            onChangeEnd: enabled ? onChangeEnd : null,
          ),
        ),
        const SizedBox(width: PrismSpacing.md),
        SizedBox(
          width: 40,
          child: Text(
            value.toStringAsFixed(1),
            style: PrismText.tabular(theme.textTheme.bodyLarge),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}
