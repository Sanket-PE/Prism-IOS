import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/lyrics/word_synced_lyric.dart';
import '../../../core/services/kids_mode_service.dart';
import '../../../core/utils/palette_generator.dart';
import '../../blocs/player/player.dart';
import '../../theme/prism_theme.dart';

/// Interactive word-synced lyrics view with real-time syllable sweep highlights.
class WordSyncedLyricsView extends StatefulWidget {
  final String rawLyrics;
  final Color? dominantColor;
  final bool isKaraokeMode;
  final double fontSize;

  const WordSyncedLyricsView({
    super.key,
    required this.rawLyrics,
    this.dominantColor,
    this.isKaraokeMode = false,
    this.fontSize = 22.0,
  });

  @override
  State<WordSyncedLyricsView> createState() => _WordSyncedLyricsViewState();
}

class _WordSyncedLyricsViewState extends State<WordSyncedLyricsView> {
  late ParsedLyrics _parsed;
  final ScrollController _scrollController = ScrollController();
  int _lastActiveIndex = -1;
  bool _isUserScrolling = false;
  Timer? _resumeAutoScrollTimer;

  @override
  void initState() {
    super.initState();
    _parsed = WordSyncedLyricParser.parse(widget.rawLyrics);
  }

  @override
  void didUpdateWidget(covariant WordSyncedLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rawLyrics != widget.rawLyrics) {
      _parsed = WordSyncedLyricParser.parse(widget.rawLyrics);
      _lastActiveIndex = -1;
    }
  }

  @override
  void dispose() {
    _resumeAutoScrollTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToIndex(int index) {
    if (!mounted ||
        _isUserScrolling ||
        !_scrollController.hasClients ||
        index < 0 ||
        index >= _parsed.lines.length) {
      return;
    }
    const estimatedLineHeight = 70.0;
    final viewportOffset = _scrollController.position.viewportDimension * 0.32;
    final targetOffset = (index * estimatedLineHeight) - viewportOffset;
    final clamped = targetOffset.clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    final duration = PrismMotion.slowOf(context);
    if (duration == Duration.zero) {
      _scrollController.jumpTo(clamped);
    } else {
      unawaited(
        _scrollController.animateTo(
          clamped,
          duration: duration,
          curve: PrismMotion.curve,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onDarkSurface = widget.isKaraokeMode || isDark;
    final baseForeground =
        onDarkSurface ? PrismColors.onScrim : theme.colorScheme.onSurface;
    final bgReference =
        onDarkSurface ? PrismColors.ink : theme.colorScheme.surface;
    final accent = PaletteColor.ensureAccessibleForeground(
      widget.dominantColor ?? theme.colorScheme.primary,
      bgReference,
      minContrast: 4.5,
    );

    if (_parsed.isEmpty) {
      return Center(
        child: Text(
          'No lyrics available',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    ValueListenable<PlaybackProgress>? listenable;
    try {
      listenable = context.read<PlayerBloc>().progressListenable;
    } catch (_) {}

    if (listenable != null) {
      return ValueListenableBuilder<PlaybackProgress>(
        valueListenable: listenable,
        builder: (context, progress, _) => _buildLyricsList(
          context,
          theme,
          progress.position,
          baseForeground,
          accent,
        ),
      );
    }

    return BlocSelector<PlayerBloc, PlayerState, Duration>(
      selector: (s) => s.position,
      builder: (context, position) => _buildLyricsList(
        context,
        theme,
        position,
        baseForeground,
        accent,
      ),
    );
  }

  Widget _buildLyricsList(
    BuildContext context,
    ThemeData theme,
    Duration position,
    Color baseForeground,
    Color accent,
  ) {
    final activeIndex = _parsed.getActiveLineIndex(position);
    final reduceMotion = PrismMotion.isReducedMotion(context);
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;

    if (activeIndex != _lastActiveIndex && activeIndex >= 0) {
      _lastActiveIndex = activeIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToIndex(activeIndex);
      });
    }

    return NotificationListener<UserScrollNotification>(
      onNotification: (notification) {
        if (notification.direction != ScrollDirection.idle) {
          _isUserScrolling = true;
          _resumeAutoScrollTimer?.cancel();
          _resumeAutoScrollTimer = Timer(const Duration(seconds: 4), () {
            _isUserScrolling = false;
          });
        }
        return false;
      },
      child: ListView.builder(
        controller: _scrollController,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.symmetric(
          horizontal: PrismSpacing.xxl,
          vertical: widget.isKaraokeMode ? 40 : 80,
        ),
        itemCount: _parsed.lines.length,
        itemBuilder: (context, index) {
          final line = _parsed.lines[index];
          final isActive = index == activeIndex;
          final distance = activeIndex < 0 ? 0 : (index - activeIndex).abs();
          final inactiveAlpha = distance == 0
              ? 1.0
              : distance == 1
                  ? 0.52
                  : distance == 2
                      ? 0.36
                      : 0.24;

          Widget lineWidget = AnimatedDefaultTextStyle(
            duration: PrismMotion.baseOf(context),
            curve: PrismMotion.curve,
            style: theme.textTheme.headlineSmall!.copyWith(
              fontSize: isActive ? widget.fontSize * 1.15 : widget.fontSize,
              fontWeight: isActive ? FontWeight.w800 : FontWeight.w500,
              color: isActive
                  ? baseForeground
                  : baseForeground.withValues(alpha: inactiveAlpha),
            ),
            child: line.hasWordTiming && isActive
                ? _buildWordHighlightedLine(
                    theme,
                    line,
                    position,
                    baseForeground,
                    accent,
                    highContrast,
                  )
                : Text(KidsModeService.instance.sanitizeText(line.text)),
          );

          if (!isActive && !reduceMotion && !highContrast && activeIndex >= 0) {
            final sigma = distance == 1 ? 0.6 : 1.35;
            lineWidget = ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: lineWidget,
            );
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _resumeAutoScrollTimer?.cancel();
              _isUserScrolling = false;
              PrismHaptics.selection();
              context.read<PlayerBloc>().add(SeekEvent(line.startTime));
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: PrismSpacing.md),
              child: lineWidget,
            ),
          );
        },
      ),
    );
  }

  Widget _buildWordHighlightedLine(
    ThemeData theme,
    LineLyric line,
    Duration position,
    Color baseForeground,
    Color accent,
    bool highContrast,
  ) {
    return Wrap(
      spacing: PrismSpacing.xs,
      runSpacing: PrismSpacing.xs,
      children: line.words.map((w) {
        final progress = w.getProgress(position);
        final isCompleted = progress >= 1.0;
        final isSinging = progress > 0.0 && progress < 1.0;
        final startStop = progress.clamp(0.0, 1.0);
        final endStop = (progress + 0.06).clamp(startStop, 1.0);

        final wordText = KidsModeService.instance.sanitizeText(w.word);
        return isSinging
            ? ShaderMask(
                shaderCallback: (bounds) {
                  return LinearGradient(
                    colors: [accent, baseForeground.withValues(alpha: 0.4)],
                    stops: [startStop, endStop],
                  ).createShader(bounds);
                },
                child: Builder(
                  builder: (context) => Text(
                    wordText,
                    style: DefaultTextStyle.of(context).style.copyWith(
                      color: baseForeground,
                      shadows: highContrast
                          ? null
                          : [
                              Shadow(
                                color: accent.withValues(alpha: 0.45),
                                blurRadius: 10,
                              ),
                            ],
                    ),
                  ),
                ),
              )
            : Builder(
                builder: (context) => Text(
                  wordText,
                  style: DefaultTextStyle.of(context).style.copyWith(
                    color: isCompleted
                        ? accent
                        : baseForeground.withValues(alpha: 0.35),
                  ),
                ),
              );
      }).toList(),
    );
  }
}
