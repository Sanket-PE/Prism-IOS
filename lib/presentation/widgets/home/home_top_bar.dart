import 'package:flutter/material.dart';

import '../../../core/services/living_time_service.dart';
import '../../../core/services/user_profile_service.dart';
import '../../../core/utils/palette_generator.dart';
import '../../../domain/entities/user_profile.dart';
import '../../theme/prism_theme.dart';
import '../prism/prism_artwork.dart';
import '../profile/profile_switcher_sheet.dart';

/// Top bar for the Home tab with brand mark, quick actions, and profile switcher.
class HomeTopBar extends StatelessWidget {
  const HomeTopBar({
    super.key,
    required this.onSettings,
    required this.onCustomize,
  });

  final VoidCallback onSettings;
  final VoidCallback onCustomize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = context.prismSpec;
    final initialProfile = UserProfileService.instance.getActiveProfile();

    return Row(
      children: [
        const PrismLogoMark(size: 34),
        const SizedBox(width: PrismSpacing.md),
        Expanded(
          child: Text(
            'Prism',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.headlineSmall,
          ),
        ),
        const SizedBox(width: PrismSpacing.xs),
        IconButton(
          onPressed: onCustomize,
          tooltip: 'Customize Home',
          icon: const Icon(Icons.tune_rounded, size: PrismIconSize.md),
        ),
        IconButton(
          onPressed: onSettings,
          tooltip: 'Settings',
          icon: const Icon(Icons.settings_rounded, size: PrismIconSize.md),
        ),
        StreamBuilder<UserProfile>(
          stream: UserProfileService.instance.activeProfileStream,
          initialData: initialProfile,
          builder: (context, snapshot) {
            final profile = snapshot.data ?? initialProfile;
            return Semantics(
              button: true,
              label: 'Profile: ${profile.name}',
              child: Tooltip(
                message: 'Profile: ${profile.name}',
                child: InkWell(
                  borderRadius: BorderRadius.circular(PrismRadius.pill),
                  onTap: () => ProfileSwitcherSheet.show(context),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Center(
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Color(profile.avatarColorValue),
                          shape: BoxShape.circle,
                          border: Border.all(color: spec.hairline, width: 1.5),
                        ),
                        child: Center(
                          child: Text(
                            profile.avatarEmoji,
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Greeting block that opens the day: date overline, phase greeting and
/// the soundscape tagline washed by its hue.
class HomeGreetingHeader extends StatelessWidget {
  const HomeGreetingHeader({super.key, required this.showPhase});

  final bool showPhase;

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final soundscape = LivingTimeService.instance.getSoundscape();
    final safePhaseAccent = PaletteColor.ensureAccessibleForeground(
      soundscape.primaryAccent,
      theme.colorScheme.surface,
      minContrast: 4.5,
    );
    final now = DateTime.now();
    final dateLabel = '${_weekdays[now.weekday - 1]}  ·  '
        '${_months[now.month - 1]} ${now.day}';

    return Container(
      margin: const EdgeInsets.fromLTRB(0, PrismSpacing.lg, 0, 0),
      padding: const EdgeInsets.fromLTRB(
        PrismSpacing.gutter,
        PrismSpacing.lg,
        PrismSpacing.gutter,
        PrismSpacing.lg,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            soundscape.primaryAccent.withValues(alpha: 0.10),
            Colors.transparent,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  dateLabel.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PrismText.overline(context)?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (showPhase) ...[
                const SizedBox(width: PrismSpacing.sm),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: safePhaseAccent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: PrismSpacing.xs + 2),
                Flexible(
                  child: Text(
                    soundscape.uppercaseTagline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PrismText.overline(context)?.copyWith(
                      color: safePhaseAccent,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: PrismSpacing.xs + 2),
          Text(
            soundscape.greeting,
            style: theme.textTheme.headlineMedium,
          ),
          if (showPhase && soundscape.subtitle.isNotEmpty) ...[
            const SizedBox(height: PrismSpacing.xxs + 1),
            Text(
              soundscape.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
