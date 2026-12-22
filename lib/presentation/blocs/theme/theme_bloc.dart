import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:prism_music/core/utils/palette_generator.dart';
import '../../../core/services/settings_service.dart';
import 'theme_event.dart';
import 'theme_state.dart';

/// BLoC for managing app theme and dynamic colors
class ThemeBloc extends Bloc<ThemeEvent, ThemeState> {
  static final Map<String, Color> _colorCache = {};
  int _colorExtractionGen = 0;

  static LayoutMode _layoutModeFromString(String name) {
    return LayoutMode.values.firstWhere(
      (m) => m.name == name,
      orElse: () => LayoutMode.list,
    );
  }

  ThemeBloc({ThemeMode initialThemeMode = ThemeMode.system})
      : super(
          ThemeState(
            themeMode: initialThemeMode,
            isDynamicColorEnabled:
                SettingsService.instance.dynamicAccent,
            layoutMode:
                _layoutModeFromString(SettingsService.instance.layoutMode),
          ),
        ) {
    on<SetThemeModeEvent>(_onSetThemeMode);
    on<UpdateDynamicColorEvent>(_onUpdateDynamicColor);
    on<ToggleDynamicColorEvent>(_onToggleDynamicColor);
    on<SetLayoutModeEvent>(_onSetLayoutMode);
    on<SetLookPresetEvent>(_onSetLookPreset);
    on<ResetThemeEvent>(_onResetTheme);
  }

  void _onSetThemeMode(
    SetThemeModeEvent event,
    Emitter<ThemeState> emit,
  ) {
    emit(state.copyWith(themeMode: event.mode));
    // Persist so the choice survives restarts.
    SettingsService.instance.setThemeMode(event.mode);
  }

  Future<void> _onUpdateDynamicColor(
    UpdateDynamicColorEvent event,
    Emitter<ThemeState> emit,
  ) async {
    if (!state.isDynamicColorEnabled) return;

    // If a direct color is provided, use it
    if (event.primaryColor != null) {
      ++_colorExtractionGen;
      if (state.primaryColor != event.primaryColor || state.isExtractingColor) {
        emit(state.copyWith(
          primaryColor: event.primaryColor,
          isExtractingColor: false,
        ));
      }
      return;
    }

    // If an image URL is provided, extract color
    final imageUrl = event.imageUrl;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      if (_colorCache.containsKey(imageUrl)) {
        ++_colorExtractionGen;
        final cached = _colorCache.remove(imageUrl)!;
        _colorCache[imageUrl] = cached; // Promote LRU
        if (state.primaryColor != cached || state.isExtractingColor) {
          emit(state.copyWith(
            primaryColor: cached,
            isExtractingColor: false,
          ));
        }
        return;
      }

      final gen = ++_colorExtractionGen;
      emit(state.copyWith(isExtractingColor: true));

      try {
        final ImageProvider provider =
            (imageUrl.startsWith('http://') || imageUrl.startsWith('https://'))
                ? CachedNetworkImageProvider(imageUrl)
                : FileImage(
                    imageUrl.startsWith('file://')
                        ? File.fromUri(Uri.parse(imageUrl))
                        : File(imageUrl),
                  );
        final paletteGenerator = await PaletteGenerator.fromImageProvider(
          provider,
          size: const Size(112, 112),
          maximumColorCount: 20,
        );

        if (emit.isDone || gen != _colorExtractionGen) return;

        // Get the dominant color or vibrant color
        Color? extractedColor = paletteGenerator.dominantColor?.color ??
            paletteGenerator.vibrantColor?.color ??
            paletteGenerator.mutedColor?.color;

        if (extractedColor != null) {
          // Ensure the color has enough saturation
          final hsl = HSLColor.fromColor(extractedColor);
          if (hsl.saturation < 0.3) {
            // If color is too muted, increase saturation
            extractedColor = hsl.withSaturation(0.5).toColor();
          }
          if (_colorCache.length >= 64) {
            _colorCache.remove(_colorCache.keys.first);
          }
          _colorCache[imageUrl] = extractedColor;
          emit(state.copyWith(
            primaryColor: extractedColor,
            isExtractingColor: false,
          ));
        } else {
          emit(state.copyWith(isExtractingColor: false));
        }
      } catch (e) {
        if (!emit.isDone && gen == _colorExtractionGen) {
          // Preserve existing accent on transient network/decode failure
          emit(state.copyWith(
            isExtractingColor: false,
          ));
        }
      }
    }
  }

  void _onToggleDynamicColor(
    ToggleDynamicColorEvent event,
    Emitter<ThemeState> emit,
  ) {
    ++_colorExtractionGen;
    final enabled = !state.isDynamicColorEnabled;
    emit(state.copyWith(
      isDynamicColorEnabled: enabled,
      isExtractingColor: false,
      primaryColor: enabled ? state.primaryColor : state.defaultPrimaryColor,
    ));
    SettingsService.instance.setDynamicAccent(enabled);
  }

  void _onSetLayoutMode(
    SetLayoutModeEvent event,
    Emitter<ThemeState> emit,
  ) {
    emit(state.copyWith(layoutMode: event.mode));
    SettingsService.instance.setLayoutMode(event.mode.name);
  }

  void _onSetLookPreset(
    SetLookPresetEvent event,
    Emitter<ThemeState> emit,
  ) {
    emit(
      state.copyWith(
        lookPresetId: event.preset,
        clearLookPreset: event.preset == null,
      ),
    );
  }

  void _onResetTheme(
    ResetThemeEvent event,
    Emitter<ThemeState> emit,
  ) {
    ++_colorExtractionGen;
    emit(const ThemeState());
    SettingsService.instance.setThemeMode(ThemeMode.system);
    SettingsService.instance.setDynamicAccent(true);
    SettingsService.instance.setLayoutMode(LayoutMode.list.name);
  }
}
