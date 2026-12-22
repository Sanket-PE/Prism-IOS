import 'package:flutter/material.dart';
import '../../theme/prism_theme.dart';

/// Segmented pill switch for switching between Audio (Song) and Video mode.
class SongVideoToggle extends StatelessWidget {
  final bool isVideoMode;
  final bool isVideoAvailable;
  final ValueChanged<bool> onToggle;

  const SongVideoToggle({
    super.key,
    required this.isVideoMode,
    required this.isVideoAvailable,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    if (!isVideoAvailable && !isVideoMode) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final scheme = Theme.of(context).colorScheme;
    final activeBg = isDark
        ? PrismColors.onScrim.withValues(alpha: 0.2)
        : scheme.surface;
    final activeFg = isDark ? PrismColors.onScrim : scheme.onSurface;
    final inactiveFg = isDark
        ? PrismColors.onScrim.withValues(alpha: 0.65)
        : scheme.onSurfaceVariant;
    final disabledFg = isDark
        ? PrismColors.onScrim.withValues(alpha: 0.28)
        : scheme.onSurfaceVariant.withValues(alpha: 0.38);

    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark
            ? PrismColors.onScrim.withValues(alpha: 0.08)
            : scheme.onSurface.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? PrismColors.onScrim.withValues(alpha: 0.12)
              : scheme.outlineVariant.withValues(alpha: 0.4),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Song (Audio) Tab
          GestureDetector(
            onTap: isVideoMode ? () => onToggle(false) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: !isVideoMode ? activeBg : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.music_note_rounded,
                    size: 14,
                    color: !isVideoMode ? activeFg : inactiveFg,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Song',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: !isVideoMode ? FontWeight.w600 : FontWeight.normal,
                      color: !isVideoMode ? activeFg : inactiveFg,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Video Tab
          GestureDetector(
            onTap: isVideoAvailable && !isVideoMode ? () => onToggle(true) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: isVideoMode ? activeBg : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.smart_display_rounded,
                    size: 14,
                    color: isVideoMode
                        ? activeFg
                        : (isVideoAvailable ? inactiveFg : disabledFg),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Video',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isVideoMode ? FontWeight.w600 : FontWeight.normal,
                      color: isVideoMode
                          ? activeFg
                          : (isVideoAvailable ? inactiveFg : disabledFg),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
