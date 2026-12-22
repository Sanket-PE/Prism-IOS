import 'package:flutter/material.dart';

import '../../../../core/services/lastfm_service.dart';
import '../../../../core/services/settings_service.dart';
import '../../../../core/services/user_profile_service.dart';
import '../../../../domain/entities/user_profile.dart';
import '../../../theme/prism_theme.dart';
import '../../prism/prism_sheet.dart';
import '../../profile/profile_switcher_sheet.dart';
import '../setting_row.dart';
import '../setting_section_card.dart';
import '../settings_dialogs.dart';

/// Account & Services section (Profile, Last.fm, Spotify).
class SettingsAccountSection extends StatelessWidget {
  const SettingsAccountSection({
    super.key,
    required this.isInitialized,
    required this.lastFmService,
    required this.settingsService,
    required this.onChanged,
  });

  final bool isInitialized;
  final LastFmService lastFmService;
  final SettingsService settingsService;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SettingSectionCard(
      title: 'Account & Services',
      subtitle: 'Manage your connected integrations',
      icon: Icons.person_outline_rounded,
      children: [
        if (!isInitialized)
          const Padding(
            padding: EdgeInsets.all(PrismSpacing.lg),
            child: Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: PrismSpacing.md),
                Expanded(child: Text('Initializing...')),
              ],
            ),
          ),
        if (isInitialized) ...[
          StreamBuilder<UserProfile>(
            stream: UserProfileService.instance.activeProfileStream,
            initialData: UserProfileService.instance.getActiveProfile(),
            builder: (context, snapshot) {
              final profile = snapshot.data ??
                  UserProfileService.instance.getActiveProfile();
              return SettingRow(
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(profile.avatarColorValue),
                  child: Text(
                    profile.avatarEmoji,
                    style: theme.textTheme.labelMedium,
                  ),
                ),
                title: 'Active Profile',
                subtitle:
                    '${profile.name}${profile.isKidsMode ? ' · Kids Mode' : ''}',
                trailing: OutlinedButton(
                  onPressed: () async {
                    await ProfileSwitcherSheet.show(context);
                    onChanged();
                  },
                  child: const Text('Switch'),
                ),
              );
            },
          ),
          if (lastFmService.hasValidCredentials) ...[
            if (lastFmService.isAuthenticated) ...[
              SettingRow(
                leading: const Icon(Icons.check_circle_outline_rounded),
                title: 'Connected',
                subtitle: lastFmService.username ?? 'Last.fm',
                trailing: TextButton(
                  onPressed: () async {
                    await lastFmService.logout();
                    onChanged();
                    if (context.mounted) {
                      showPrismToast(context, 'Logged out from Last.fm');
                    }
                  },
                  child: const Text('Logout'),
                ),
              ),
              SettingRow(
                leading: const Icon(Icons.history_rounded),
                title: 'Scrobbling',
                subtitle: 'Automatically track your listening history',
                trailing: Icon(
                  Icons.check_circle_rounded,
                  color: context.prismSpec.success,
                  size: PrismIconSize.md,
                ),
              ),
            ],
            if (!lastFmService.isAuthenticated)
              SettingRow(
                leading: const Icon(Icons.music_note_rounded),
                title: 'Connect to Last.fm',
                subtitle:
                    'Track your listening history and get recommendations',
                trailing: FilledButton.tonal(
                  onPressed: () => SettingsDialogs.showLoginDialog(
                    context,
                    lastFmService,
                    onChanged,
                  ),
                  child: const Text('Login'),
                ),
              ),
            SettingRow(
              leading: const Icon(Icons.key_rounded),
              title: 'Last.fm API Credentials',
              subtitle: lastFmService.hasCustomCredentials
                  ? 'Custom API credentials configured'
                  : 'Default build-time credentials active',
              trailing: TextButton(
                onPressed: () => SettingsDialogs.showLastFmCredentialsDialog(
                  context,
                  lastFmService,
                  onChanged,
                ),
                child: const Text('Configure'),
              ),
            ),
          ] else ...[
            SettingRow(
              leading: const Icon(Icons.key_off_rounded),
              title: 'Last.fm Scrobbling',
              subtitle:
                  'API credentials required to enable Last.fm login & scrobbling',
              trailing: FilledButton.tonal(
                onPressed: () => SettingsDialogs.showLastFmCredentialsDialog(
                  context,
                  lastFmService,
                  onChanged,
                ),
                child: const Text('Configure'),
              ),
            ),
          ],
        ],
        SettingRow(
          leading: const Icon(Icons.graphic_eq_rounded),
          title: 'Spotify Integration',
          subtitle: settingsService.spotifyClientId != null
              ? 'Configured • Uncapped Web API & ISRC'
              : 'Optional • Embed fallback active (capped at 100)',
          trailing: FilledButton.tonal(
            onPressed: () => SettingsDialogs.showSpotifyCredentialsDialog(
              context,
              onChanged,
            ),
            child: Text(
              settingsService.spotifyClientId != null ? 'Edit' : 'Configure',
            ),
          ),
        ),
      ],
    );
  }
}
