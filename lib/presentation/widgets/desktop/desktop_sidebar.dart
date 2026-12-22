import 'package:flutter/material.dart';

import '../../pages/downloads_page.dart';
import '../../pages/liked_songs_page.dart';
import '../../pages/recently_played_page.dart';
import '../../pages/settings_page.dart';
import '../../theme/prism_theme.dart';
import '../common/adaptive_layout.dart';

/// Spatial sidebar for tablet (`720–1023dp`) and desktop (`>= 1024dp`).
class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    this.showQueueToggle = false,
    this.isQueueOpen = false,
    this.onToggleQueue,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final bool showQueueToggle;
  final bool isQueueOpen;
  final VoidCallback? onToggleQueue;

  static const _items = [
    (icon: Icons.home_rounded, label: 'Home'),
    (icon: Icons.search_rounded, label: 'Search'),
    (icon: Icons.bar_chart_rounded, label: 'Charts'),
    (icon: Icons.library_music_rounded, label: 'Library'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final spec = context.prismSpec;
    final isDesktop = AdaptiveBreakpoints.isDesktop(context);

    if (!isDesktop) {
      return NavigationRail(
        selectedIndex: currentIndex,
        onDestinationSelected: (i) {
          PrismHaptics.selection();
          onSelect(i);
        },
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: spec.accentSoft,
        labelType: NavigationRailLabelType.all,
        destinations: [
          for (final item in _items)
            NavigationRailDestination(
              icon: Icon(item.icon),
              selectedIcon: Icon(item.icon, color: scheme.primary),
              label: Text(item.label),
            ),
        ],
        trailing: Expanded(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: PrismSpacing.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showQueueToggle)
                    IconButton(
                      tooltip: isQueueOpen ? 'Hide queue' : 'Show queue',
                      onPressed: () {
                        PrismHaptics.selection();
                        onToggleQueue?.call();
                      },
                      icon: Icon(
                        Icons.queue_music_rounded,
                        color: isQueueOpen
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Settings',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsPage()),
                    ),
                    icon: Icon(
                      Icons.settings_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: scheme.surfaceContainerLow,
      child: SizedBox(
        width: 236,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            PrismSpacing.md,
            PrismSpacing.xl,
            PrismSpacing.md,
            PrismSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: PrismSpacing.sm),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    gradient: PrismColors.spectrum,
                    borderRadius: BorderRadius.circular(PrismRadius.sm),
                  ),
                  child: Icon(
                    Icons.graphic_eq_rounded,
                    size: PrismIconSize.md,
                    color: PrismColors.onScrim,
                  ),
                ),
                const SizedBox(width: PrismSpacing.md),
                Expanded(
                  child: Text(
                    'Prism Music',
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: PrismSpacing.xl),
          for (var i = 0; i < _items.length; i++)
            _SidebarTile(
              icon: _items[i].icon,
              label: _items[i].label,
              selected: i == currentIndex,
              onTap: () {
                PrismHaptics.selection();
                onSelect(i);
              },
            ),
          const SizedBox(height: PrismSpacing.xl),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: PrismSpacing.md,
              vertical: PrismSpacing.xs,
            ),
            child: Text(
              'YOUR LIBRARY',
              style: PrismText.overline(context)?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          _SidebarTile(
            icon: Icons.favorite_rounded,
            label: 'Liked Songs',
            selected: false,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const LikedSongsPage()),
            ),
          ),
          _SidebarTile(
            icon: Icons.download_done_rounded,
            label: 'Downloads',
            selected: false,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const DownloadsPage()),
            ),
          ),
          _SidebarTile(
            icon: Icons.history_rounded,
            label: 'Recently Played',
            selected: false,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RecentlyPlayedPage()),
            ),
          ),
          const Spacer(),
          if (showQueueToggle)
            _SidebarTile(
              icon: Icons.queue_music_rounded,
              label: 'Queue',
              selected: isQueueOpen,
              onTap: () {
                PrismHaptics.selection();
                onToggleQueue?.call();
              },
            ),
          _SidebarTile(
            icon: Icons.settings_rounded,
            label: 'Settings',
            selected: false,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
      ),
        ),
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final spec = context.prismSpec;

    return Padding(
      padding: const EdgeInsets.only(bottom: PrismSpacing.xs),
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(PrismRadius.md),
          child: AnimatedContainer(
            duration: PrismMotion.fastOf(context),
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(
              horizontal: PrismSpacing.md,
              vertical: PrismSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: selected ? spec.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(PrismRadius.md),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: PrismIconSize.md,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: PrismSpacing.md),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: selected ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
