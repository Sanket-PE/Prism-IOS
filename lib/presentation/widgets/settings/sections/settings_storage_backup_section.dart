import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/services/local_backup_service.dart';
import '../../../../core/services/settings_service.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/ios_support.dart';
import '../../../../domain/entities/song.dart';
import '../../../pages/downloads_page.dart';
import '../../../theme/prism_theme.dart';
import '../../prism/prism_artwork.dart';
import '../../prism/prism_sheet.dart';
import '../about_diagnostics_sheet.dart';
import '../portable_backup_sheet.dart';
import '../setting_row.dart';
import '../setting_section_card.dart';
import '../settings_dialogs.dart';

/// Downloads & Storage section.
class SettingsStorageSection extends StatelessWidget {
  const SettingsStorageSection({
    super.key,
    required this.settingsService,
    required this.cacheUsageSubtitle,
    required this.onRefreshStorageInfo,
    required this.onOpenQuotaDialog,
    required this.onChanged,
  });

  final SettingsService settingsService;
  final String? cacheUsageSubtitle;
  final VoidCallback onRefreshStorageInfo;
  final VoidCallback onOpenQuotaDialog;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final quotaMb = settingsService.downloadStorageQuotaMB;
    return SettingSectionCard(
      title: 'Data & Storage',
      subtitle: 'Downloads and cache management',
      icon: Icons.storage_outlined,
      children: [
        SettingRow(
          leading: const Icon(Icons.wifi_rounded),
          title: 'Download over Wi-Fi only',
          subtitle: settingsService.downloadWifiOnly
              ? 'Only download audio tracks when connected to Wi-Fi'
              : 'Allow downloads over cellular/mobile data networks',
          trailing: Switch.adaptive(
            value: settingsService.downloadWifiOnly,
            onChanged: (val) async {
              await settingsService.setDownloadWifiOnly(val);
              onChanged();
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.data_saver_on_rounded),
          title: 'Cellular Data Saver',
          subtitle: settingsService.cellularDataSaver
              ? 'Data saver active: conservative bitrates on mobile networks'
              : 'Prefer high quality playback regardless of network type',
          trailing: Switch.adaptive(
            value: settingsService.cellularDataSaver,
            onChanged: (val) async {
              await settingsService.setCellularDataSaver(val);
              onChanged();
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.image_outlined),
          title: 'Save Offline Artwork',
          subtitle: settingsService.offlineArtworkPersistence
              ? 'Cache high-resolution artwork for offline playback'
              : 'Save audio file only without local artwork caching',
          trailing: Switch.adaptive(
            value: settingsService.offlineArtworkPersistence,
            onChanged: (val) async {
              await settingsService.setOfflineArtworkPersistence(val);
              onChanged();
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.lyrics_outlined),
          title: 'Save Synced Lyrics',
          subtitle: settingsService.offlineLyricsPersistence
              ? 'Save word-by-word synchronized lyrics alongside audio downloads'
              : 'Download audio file only without local lyrics',
          trailing: Switch.adaptive(
            value: settingsService.offlineLyricsPersistence,
            onChanged: (val) async {
              await settingsService.setOfflineLyricsPersistence(val);
              onChanged();
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.high_quality_rounded),
          title: 'Download Audio Quality',
          subtitle: AudioQuality.fromString(
            settingsService.downloadAudioQuality,
          ).displayName,
          trailing: const Icon(
            Icons.chevron_right_rounded,
            size: PrismIconSize.md,
          ),
          onTap: () => SettingsDialogs.showDownloadQualityDialog(
            context,
            onChanged: onChanged,
          ),
        ),
        if (!IosSupport.isIos)
          SettingRow(
            leading: const Icon(Icons.folder_outlined),
            title: 'Download Folder',
            subtitle: settingsService.downloadFolderPath ?? 'Default',
            trailing: const Icon(
              Icons.chevron_right_rounded,
              size: PrismIconSize.md,
            ),
            onTap: () => SettingsDialogs.showDownloadFolderDialog(
              context,
              settingsService,
            ),
          ),
        SettingRow(
          leading: const Icon(Icons.favorite_outline_rounded),
          title: 'Auto-Download Liked Songs',
          subtitle: settingsService.autoDownloadLikedSongs
              ? 'Automatically download songs when you like them'
              : 'Do not automatically download liked songs',
          trailing: Switch.adaptive(
            value: settingsService.autoDownloadLikedSongs,
            onChanged: (val) async {
              await settingsService.setAutoDownloadLikedSongs(val);
              onChanged();
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.pie_chart_outline_rounded),
          title: 'Download Storage Quota',
          subtitle: quotaMb == 0
              ? 'Unlimited'
              : '${quotaMb >= 1024 ? (quotaMb / 1024).toStringAsFixed(0) : quotaMb} ${quotaMb >= 1024 ? 'GB' : 'MB'} max',
          trailing: const Icon(
            Icons.chevron_right_rounded,
            size: PrismIconSize.md,
          ),
          onTap: onOpenQuotaDialog,
        ),
        SettingRow(
          leading: const Icon(Icons.download_rounded),
          title: 'Downloads',
          subtitle: 'Manage downloaded songs',
          trailing: const Icon(
            Icons.chevron_right_rounded,
            size: PrismIconSize.md,
          ),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const DownloadsPage()),
            );
          },
        ),
        SettingRow(
          leading: const Icon(Icons.cleaning_services_outlined),
          title: 'Cache',
          subtitle: cacheUsageSubtitle ?? 'Clear temporary files',
          onTap: () => SettingsDialogs.showClearCacheDialog(
            context,
            onCleared: onRefreshStorageInfo,
          ),
        ),
      ],
    );
  }
}

/// Connected Devices section (Wear OS).
class SettingsConnectedDevicesSection extends StatelessWidget {
  const SettingsConnectedDevicesSection({
    super.key,
    required this.settingsService,
    required this.onChanged,
  });

  final SettingsService settingsService;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return SettingSectionCard(
      title: 'Connected Devices',
      subtitle: 'Smartwatch controls and companion integration',
      icon: Icons.watch_rounded,
      children: [
        SettingRow(
          leading: const Icon(Icons.watch_rounded),
          title: 'Wear OS Companion',
          subtitle: 'Sync playback controls and track metadata to smartwatch',
          trailing: Switch.adaptive(
            value: settingsService.isWearOsCompanionEnabled,
            onChanged: (val) async {
              await settingsService.setWearOsCompanionEnabled(val);
              onChanged();
            },
          ),
        ),
      ],
    );
  }
}

/// Backup & Privacy section.
class SettingsBackupPrivacySection extends StatelessWidget {
  const SettingsBackupPrivacySection({
    super.key,
    required this.settingsService,
    required this.autoBackupEnabled,
    required this.sharedBackupEnabled,
    required this.latestBackupInfo,
    required this.crashReportCount,
    required this.formatBackupDate,
    required this.onAutoBackupChanged,
    required this.onSharedBackupChanged,
    required this.onRefreshBackupInfo,
    required this.onExportBackup,
    required this.onExportSettings,
    required this.onImportSettings,
    required this.onOpenCrashLogs,
    required this.onConfirmDeleteBackup,
    required this.onChanged,
  });

  final SettingsService settingsService;
  final bool autoBackupEnabled;
  final bool sharedBackupEnabled;
  final BackupSnapshotInfo? latestBackupInfo;
  final int crashReportCount;
  final String Function(DateTime) formatBackupDate;
  final ValueChanged<bool> onAutoBackupChanged;
  final ValueChanged<bool> onSharedBackupChanged;
  final Future<void> Function() onRefreshBackupInfo;
  final VoidCallback onExportBackup;
  final VoidCallback onExportSettings;
  final VoidCallback onImportSettings;
  final VoidCallback onOpenCrashLogs;
  final VoidCallback onConfirmDeleteBackup;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SettingSectionCard(
      title: 'Backup & Privacy',
      subtitle: 'Where your library backup lives',
      icon: Icons.backup_outlined,
      children: [
        SettingRow(
          leading: const Icon(Icons.backup_outlined),
          title: 'Automatic backup',
          subtitle: autoBackupEnabled
              ? 'Saves your library, history and searches after changes '
                  '(app-private storage)'
              : 'Automatic backups are off',
          trailing: Switch.adaptive(
            value: autoBackupEnabled,
            onChanged: (value) async {
              await settingsService.setAutoBackupEnabled(value);
              onAutoBackupChanged(value);
            },
          ),
        ),
        if (!IosSupport.isIos)
          SettingRow(
            leading: const Icon(Icons.folder_shared_outlined),
            title: 'Keep a copy in shared storage',
            subtitle: sharedBackupEnabled
                ? 'Extra copy in Downloads survives an uninstall — but other '
                    'apps with storage access can read it'
                : 'Off — backups stay private to the app',
            trailing: Switch.adaptive(
              value: sharedBackupEnabled,
              onChanged: (value) async {
                await settingsService.setSharedBackupEnabled(value);
                onSharedBackupChanged(value);
                if (value) await LocalBackupService.instance.backup();
              },
            ),
          ),
        SettingRow(
          leading: const Icon(Icons.info_outline_rounded),
          title: 'Backup Status',
          subtitle: latestBackupInfo != null
              ? '${latestBackupInfo!.totalItems} items · ${Formatters.formatBytes(latestBackupInfo!.fileSizeBytes)}\nLast backup: ${formatBackupDate(latestBackupInfo!.timestamp)}'
              : 'No backup snapshot found on this device',
          trailing: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: PrismSpacing.sm + 2,
              vertical: PrismSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: autoBackupEnabled
                  ? theme.colorScheme.primaryContainer
                  : theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(PrismRadius.xs + 2),
            ),
            child: Text(
              autoBackupEnabled ? 'Active' : 'Disabled',
              style: theme.textTheme.labelSmall?.copyWith(
                color: autoBackupEnabled
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.cloud_sync_outlined),
          title: 'Back up now',
          subtitle: 'Write local backup snapshot immediately',
          onTap: () async {
            final result = await LocalBackupService.instance.backup();
            if (!context.mounted) return;
            if (result.isSuccess) {
              showPrismToast(
                context,
                'Backup saved: ${result.totalItems} items (${Formatters.formatBytes(result.bytesWritten)})',
              );
            } else {
              showPrismToast(
                context,
                'Backup failed: ${result.error ?? 'unknown error'}',
              );
            }
            await onRefreshBackupInfo();
          },
        ),
        SettingRow(
          leading: const Icon(Icons.file_upload_outlined),
          title: 'Export backup',
          subtitle: 'Share or export backup JSON archive',
          onTap: onExportBackup,
        ),
        SettingRow(
          leading: const Icon(Icons.settings_backup_restore_rounded),
          title: 'Portable Backup & Restore',
          subtitle: 'Export, inspect, merge or restore library backups',
          onTap: () => showPortableBackupSheet(
            context,
            onBackupChanged: onRefreshBackupInfo,
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.tune_rounded),
          title: 'Export app settings',
          subtitle: 'Backup app preferences and configurations to JSON',
          onTap: onExportSettings,
        ),
        SettingRow(
          leading: const Icon(Icons.settings_suggest_rounded),
          title: 'Import app settings',
          subtitle: 'Restore settings and preferences from JSON',
          onTap: onImportSettings,
        ),
        SettingRow(
          leading: const Icon(Icons.bug_report_outlined),
          title: 'Anonymous Crash Reporting',
          subtitle: settingsService.crashReportingEnabled
              ? 'Sends anonymized, PII-scrubbed crash diagnostics'
              : 'Disabled — crash diagnostics are kept on-device only',
          trailing: Switch.adaptive(
            value: settingsService.crashReportingEnabled,
            onChanged: (value) async {
              await settingsService.setCrashReportingEnabled(value);
              onChanged();
            },
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.article_outlined),
          title: 'Diagnostic & Crash Logs',
          subtitle:
              'View, copy or clear local crash reports ($crashReportCount logged)',
          trailing: const Icon(
            Icons.chevron_right_rounded,
            size: PrismIconSize.md,
          ),
          onTap: onOpenCrashLogs,
        ),
        SettingRow(
          leading: Icon(
            Icons.delete_outline_rounded,
            color: theme.colorScheme.error,
          ),
          title: 'Delete backup files',
          subtitle: 'Remove all local backup snapshot files',
          onTap: onConfirmDeleteBackup,
        ),
      ],
    );
  }
}

/// About section.
class SettingsAboutSection extends StatelessWidget {
  const SettingsAboutSection({
    super.key,
    required this.appVersion,
    required this.isCheckingUpdate,
    required this.onCheckForUpdates,
    required this.onOpenUrl,
  });

  final String appVersion;
  final bool isCheckingUpdate;
  final VoidCallback onCheckForUpdates;
  final ValueChanged<String> onOpenUrl;

  @override
  Widget build(BuildContext context) {
    return SettingSectionCard(
      title: 'About',
      subtitle: 'Build details, diagnostics, source code & licenses',
      icon: Icons.info_outline_rounded,
      children: [
        SettingRow(
          leading: const PrismLogoMark(size: 24),
          title: 'Version',
          subtitle: 'Prism Music $appVersion',
          trailing: const Icon(Icons.copy_rounded, size: PrismIconSize.sm),
          onTap: () {
            unawaited(
              Clipboard.setData(ClipboardData(text: 'Prism Music $appVersion')),
            );
            showPrismToast(context, 'Version copied to clipboard');
          },
        ),
        if (!IosSupport.isIos)
          SettingRow(
            leading: const Icon(Icons.system_update_rounded),
            title: 'Check for Updates',
            subtitle: isCheckingUpdate
                ? 'Checking GitHub for updates...'
                : 'Check if a newer version is available',
            trailing: isCheckingUpdate
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: PrismIconSize.md),
            onTap: isCheckingUpdate ? null : onCheckForUpdates,
          ),
        SettingRow(
          leading: const Icon(Icons.code_rounded),
          title: 'Source Code',
          subtitle: 'GitHub repository (Jeswanth-009/Prism-Music)',
          trailing: const Icon(
            Icons.open_in_new_rounded,
            size: PrismIconSize.sm + 2,
          ),
          onTap: () => onOpenUrl('https://github.com/Jeswanth-009/Prism-Music'),
        ),
        SettingRow(
          leading: const Icon(Icons.bug_report_outlined),
          title: 'Support & Issues',
          subtitle: 'Report a bug or suggest improvements',
          trailing: const Icon(
            Icons.open_in_new_rounded,
            size: PrismIconSize.sm + 2,
          ),
          onTap: () =>
              onOpenUrl('https://github.com/Jeswanth-009/Prism-Music/issues'),
        ),
        SettingRow(
          leading: const Icon(Icons.description_outlined),
          title: 'Open Source Licenses',
          subtitle: 'Third-party libraries & license texts',
          trailing: const Icon(
            Icons.chevron_right_rounded,
            size: PrismIconSize.md,
          ),
          onTap: () {
            showLicensePage(
              context: context,
              applicationName: 'Prism Music',
              applicationVersion: appVersion,
              applicationIcon: const Padding(
                padding: EdgeInsets.symmetric(vertical: PrismSpacing.sm),
                child: PrismLogoMark(size: 54),
              ),
              applicationLegalese:
                  'Crafted with precision for private, offline-first music listening.',
            );
          },
        ),
        SettingRow(
          leading: const Icon(Icons.terminal_rounded),
          title: 'Diagnostics & System Info',
          subtitle: 'Platform, audio engine, cache & backup details',
          trailing: const Icon(
            Icons.chevron_right_rounded,
            size: PrismIconSize.md,
          ),
          onTap: () => showPrismDiagnosticsSheet(context),
        ),
      ],
    );
  }
}
