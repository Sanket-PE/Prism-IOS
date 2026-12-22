import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/di/injection.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/crash_reporting_service.dart';
import '../../core/services/lastfm_service.dart';
import '../../core/services/local_backup_service.dart';
import '../../core/services/permission_service.dart';
import '../../core/services/recommendation_service.dart';
import '../../core/services/settings_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/services/user_profile_service.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/logger.dart';
import '../../domain/entities/user_profile.dart';
import '../theme/prism_theme.dart';
import '../widgets/dialogs/prism_update_dialog.dart';
import '../widgets/player/mini_player.dart';
import '../widgets/prism/prism_dialog.dart';
import '../widgets/prism/prism_glass_surface.dart';
import '../widgets/prism/prism_sheet.dart';
import '../widgets/prism/prism_states.dart';
import '../widgets/profile/profile_switcher_sheet.dart';
import '../widgets/settings/sections/settings_account_section.dart';
import '../widgets/settings/sections/settings_app_experience_section.dart';
import '../widgets/settings/sections/settings_audio_section.dart';
import '../widgets/settings/sections/settings_dialogs_extra.dart';
import '../widgets/settings/sections/settings_kids_safety_section.dart';
import '../widgets/settings/sections/settings_storage_backup_section.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final LastFmService _lastFmService = getIt.isRegistered<LastFmService>()
      ? getIt<LastFmService>()
      : LastFmService();
  final SettingsService _settingsService = SettingsService.instance;
  RecommendationService? _recommendationService;

  bool _isInitialized = false;
  bool _hasInitialized = false;
  String? _initError;
  bool _fastStartEnabled = true;
  bool _autoBackupEnabled = true;
  bool _sharedBackupEnabled = false;
  int _prefetchLookahead = 1;
  String _appVersion = 'Loading...';
  bool _isCheckingUpdate = false;
  BackupSnapshotInfo? _latestBackupInfo;
  String? _cacheUsageSubtitle;
  bool? _isBatteryOptimizationIgnored;
  int _crashReportCount = 0;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'All';

  static const List<String> _categories = [
    'All',
    'Audio & DSP',
    'App Experience',
    'Downloads & Storage',
    'Kids & Safety',
    'Account & Services',
    'Connected Devices',
    'Backup & Privacy',
    'About',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasInitialized) {
      _hasInitialized = true;
      unawaited(_initialize());
    }
  }

  Future<void> _initialize() async {
    try {
      await _lastFmService.initialize();
      await _settingsService.initialize();
      _fastStartEnabled = _settingsService.fastStartEnabled;
      _autoBackupEnabled = _settingsService.autoBackupEnabled;
      _sharedBackupEnabled = _settingsService.sharedBackupEnabled;
      _prefetchLookahead = _settingsService.prefetchLookahead;
      _recommendationService = getIt<RecommendationService>();
      _crashReportCount = CrashReportingService.instance.getReports().length;
      if (!kIsWeb && Platform.isAndroid) {
        _isBatteryOptimizationIgnored =
            await PermissionService.hasIgnoreBatteryOptimizations();
      }

      final packageInfo = await PackageInfo.fromPlatform();
      _appVersion = '${packageInfo.version}+${packageInfo.buildNumber}';
      _latestBackupInfo =
          await LocalBackupService.instance.getLatestBackupInfo();
      await _refreshStorageInfo();

      if (mounted) setState(() {});
    } catch (e) {
      logError('SettingsPage initialization error', e);
      _initError = e.toString();
      _recommendationService = null;
    }
    if (mounted) {
      setState(() => _isInitialized = _initError == null);
    }
  }

  Future<void> _refreshStorageInfo() async {
    try {
      final breakdown = await StorageService.instance.getStorageBreakdown();
      if (mounted) {
        setState(() {
          _cacheUsageSubtitle =
              '${Formatters.formatBytes(breakdown.cacheBytes)} temporary files';
        });
      }
    } catch (_) {}
  }

  Future<void> _refreshBackupInfo() async {
    final info = await LocalBackupService.instance.getLatestBackupInfo();
    if (mounted) setState(() => _latestBackupInfo = info);
  }

  Future<void> _exportBackup() async {
    final file = await LocalBackupService.instance.getBackupFileForExport();
    if (!mounted) return;
    if (file == null) {
      showPrismToast(context, 'Unable to create backup for export');
      return;
    }
    try {
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/json')],
        subject: 'Prism Music Backup',
        text:
            'Prism Music library backup (${_formatBackupDate(DateTime.now())})',
      );
      if (mounted) {
        showPrismToast(context, 'Backup ready for export');
      }
    } catch (e) {
      if (mounted) {
        showPrismToast(context, 'Export failed: $e');
      }
    }
  }

  void _confirmAndDeleteBackup() {
    showPrismConfirmDialog(
      context: context,
      title: 'Delete Backups',
      message:
          'Are you sure you want to delete all stored backup snapshot files from this device? This action cannot be undone.',
      confirmLabel: 'Delete',
      isDestructive: true,
      onConfirm: () async {
        final count = await LocalBackupService.instance.deleteBackupFiles();
        if (!mounted) return;
        showPrismToast(
          context,
          count > 0
              ? 'Deleted $count backup files'
              : 'No backup files were found',
        );
        await _refreshBackupInfo();
      },
    );
  }

  String _formatBackupDate(DateTime dt) {
    final local = dt.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute';
  }

  void _forceRebuild() {
    if (mounted) setState(() {});
  }

  bool _shouldShowSection(String categoryName, List<String> keywords) {
    if (_searchQuery.isNotEmpty) {
      if (categoryName.toLowerCase().contains(_searchQuery)) return true;
      for (final kw in keywords) {
        if (kw.toLowerCase().contains(_searchQuery)) return true;
      }
      return false;
    }
    if (_selectedCategory == 'All') return true;
    return _selectedCategory == categoryName;
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized && _initError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: Center(
          child: PrismErrorState(
            title: 'Could not load settings',
            message: _initError,
            onRetry: () {
              setState(() {
                _isInitialized = false;
                _initError = null;
                _hasInitialized = true;
              });
              unawaited(_initialize());
            },
          ),
        ),
      );
    }

    final showAccount = _shouldShowSection('Account & Services', const [
      'account',
      'profile',
      'lastfm',
      'last.fm',
      'scrobble',
      'login',
      'spotify',
    ]);
    final showExperience = _shouldShowSection('App Experience', const [
      'appearance',
      'theme',
      'dark',
      'light',
      'layout',
      'player',
      'accent',
      'motion',
      'region',
      'recommendation',
      'look',
      'preset',
    ]);
    final showAudio = _shouldShowSection('Audio & DSP', const [
      'audio',
      'quality',
      'equalizer',
      'eq',
      'normalization',
      'lufs',
      'volume',
      'fast start',
      'prefetch',
      'crossfade',
      'transition',
      'bedtime',
      'sleep timer',
      'incognito',
      'language',
      'battery',
      'not interested',
    ]);
    final showStorage = _shouldShowSection('Downloads & Storage', const [
      'downloads',
      'storage',
      'wifi',
      'wi-fi',
      'cellular',
      'data saver',
      'artwork',
      'lyrics',
      'quota',
      'cache',
    ]);
    final showKids = _shouldShowSection('Kids & Safety', const [
      'kids',
      'safety',
      'pin',
      'explicit',
      'parent',
      'profanity',
      'child',
    ]);
    final showDevices = _shouldShowSection('Connected Devices', const [
      'connected',
      'devices',
      'wear os',
      'wear',
      'watch',
      'companion',
    ]);
    final showBackup = _shouldShowSection('Backup & Privacy', const [
      'backup',
      'privacy',
      'export',
      'import',
      'restore',
      'crash',
      'logs',
      'sentry',
      'shared backup',
    ]);
    final showAbout = _shouldShowSection('About', const [
      'about',
      'version',
      'update',
      'license',
      'licenses',
      'github',
      'diagnostics',
    ]);
    final anyVisible = showAccount ||
        showExperience ||
        showAudio ||
        showStorage ||
        showKids ||
        showDevices ||
        showBackup ||
        showAbout;

    final theme = Theme.of(context);
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          _buildSliverAppBar(theme),
          SliverToBoxAdapter(
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      PrismSpacing.gutter,
                      PrismSpacing.md,
                      PrismSpacing.gutter,
                      PrismSpacing.xs,
                    ),
                    child: StreamBuilder<UserProfile>(
                      stream: UserProfileService.instance.activeProfileStream,
                      initialData:
                          UserProfileService.instance.getActiveProfile(),
                      builder: (context, snapshot) {
                        final profile = snapshot.data ??
                            UserProfileService.instance.getActiveProfile();
                        return InkWell(
                          borderRadius: BorderRadius.circular(PrismRadius.lg),
                          onTap: () async {
                            await ProfileSwitcherSheet.show(context);
                            _forceRebuild();
                          },
                          child: PrismGlassSurface(
                            borderRadius: BorderRadius.circular(PrismRadius.lg),
                            padding: const EdgeInsets.all(PrismSpacing.md),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor:
                                      Color(profile.avatarColorValue),
                                  child: Text(
                                    profile.avatarEmoji,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ),
                                const SizedBox(width: PrismSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        profile.name,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      Text(
                                        _cacheUsageSubtitle ??
                                            'Preferences & storage studio',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      PrismSpacing.lg,
                      PrismSpacing.md,
                      PrismSpacing.lg,
                      PrismSpacing.sm,
                    ),
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search settings...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(PrismRadius.lg),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: PrismSpacing.lg,
                          vertical: 0,
                        ),
                      ),
                      onChanged: (query) => setState(
                        () => _searchQuery = query.trim().toLowerCase(),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: PrismSpacing.lg,
                      ),
                      separatorBuilder: (_, __) =>
                          const SizedBox(width: PrismSpacing.sm),
                      itemCount: _categories.length,
                      itemBuilder: (context, i) {
                        final cat = _categories[i];
                        final isSelected = _selectedCategory == cat;
                        return ChoiceChip(
                          label: Text(cat),
                          selected: isSelected,
                          onSelected: (_) {
                            PrismHaptics.selection();
                            setState(() => _selectedCategory = cat);
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: PrismSpacing.md),
                  if (!anyVisible)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: PrismSpacing.gutter,
                        vertical: PrismSpacing.xxl,
                      ),
                      child: PrismEmptyState(
                        icon: Icons.search_off_rounded,
                        message: 'No settings match "$_searchQuery"',
                        actionLabel: 'Clear search',
                        onAction: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      ),
                    ),
                  if (showAccount) ...[
                    SettingsAccountSection(
                      isInitialized: _isInitialized,
                      lastFmService: _lastFmService,
                      settingsService: _settingsService,
                      onChanged: _forceRebuild,
                    ),
                    const SizedBox(height: PrismSpacing.lg),
                  ],
                  if (showExperience) ...[
                    SettingsAppExperienceSection(
                      isInitialized: _isInitialized,
                      settingsService: _settingsService,
                      recommendationService: _recommendationService,
                      onChanged: _forceRebuild,
                    ),
                    const SizedBox(height: PrismSpacing.lg),
                  ],
                  if (showAudio) ...[
                    SettingsAudioSection(
                      settingsService: _settingsService,
                      fastStartEnabled: _fastStartEnabled,
                      prefetchLookahead: _prefetchLookahead,
                      isBatteryOptimizationIgnored:
                          _isBatteryOptimizationIgnored,
                      onFastStartChanged: (val) =>
                          setState(() => _fastStartEnabled = val),
                      onPrefetchChanged: (val) =>
                          setState(() => _prefetchLookahead = val),
                      onOpenAppLanguage: () =>
                          SettingsDialogsExtra.showAppLanguageDialog(
                        context,
                        _settingsService,
                        onChanged: _forceRebuild,
                      ),
                      onBatteryStatusUpdated: (ignored) {
                        if (mounted) {
                          setState(
                            () => _isBatteryOptimizationIgnored = ignored,
                          );
                        }
                      },
                      onChanged: _forceRebuild,
                    ),
                    const SizedBox(height: PrismSpacing.lg),
                  ],
                  if (showStorage) ...[
                    SettingsStorageSection(
                      settingsService: _settingsService,
                      cacheUsageSubtitle: _cacheUsageSubtitle,
                      onRefreshStorageInfo: () =>
                          unawaited(_refreshStorageInfo()),
                      onOpenQuotaDialog: () =>
                          SettingsDialogsExtra.showStorageQuotaDialog(
                        context,
                        _settingsService,
                        onChanged: _forceRebuild,
                      ),
                      onChanged: _forceRebuild,
                    ),
                    const SizedBox(height: PrismSpacing.lg),
                  ],
                  if (showKids) ...[
                    SettingsKidsSafetySection(onChanged: _forceRebuild),
                    const SizedBox(height: PrismSpacing.lg),
                  ],
                  if (showDevices) ...[
                    SettingsConnectedDevicesSection(
                      settingsService: _settingsService,
                      onChanged: _forceRebuild,
                    ),
                    const SizedBox(height: PrismSpacing.lg),
                  ],
                  if (showBackup) ...[
                    SettingsBackupPrivacySection(
                      settingsService: _settingsService,
                      autoBackupEnabled: _autoBackupEnabled,
                      sharedBackupEnabled: _sharedBackupEnabled,
                      latestBackupInfo: _latestBackupInfo,
                      crashReportCount: _crashReportCount,
                      formatBackupDate: _formatBackupDate,
                      onAutoBackupChanged: (val) =>
                          setState(() => _autoBackupEnabled = val),
                      onSharedBackupChanged: (val) =>
                          setState(() => _sharedBackupEnabled = val),
                      onRefreshBackupInfo: _refreshBackupInfo,
                      onExportBackup: _exportBackup,
                      onExportSettings: () =>
                          SettingsDialogsExtra.exportSettings(context),
                      onImportSettings: () =>
                          SettingsDialogsExtra.importSettings(
                        context,
                        onRestored: _forceRebuild,
                      ),
                      onOpenCrashLogs: () =>
                          SettingsDialogsExtra.showCrashLogsSheet(
                        context,
                        onCleared: () {
                          if (mounted) setState(() => _crashReportCount = 0);
                        },
                      ),
                      onConfirmDeleteBackup: _confirmAndDeleteBackup,
                      onChanged: _forceRebuild,
                    ),
                    const SizedBox(height: PrismSpacing.lg),
                  ],
                  if (showAbout) ...[
                    SettingsAboutSection(
                      appVersion: _appVersion,
                      isCheckingUpdate: _isCheckingUpdate,
                      onCheckForUpdates: _manualCheckForUpdate,
                      onOpenUrl: _openUrl,
                    ),
                    const SizedBox(height: PrismSpacing.lg),
                  ],
                  const SizedBox(height: PrismSpacing.xxxl + PrismSpacing.lg),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: const PrismPersistentMiniPlayer(),
    );
  }

  Widget _buildSliverAppBar(ThemeData theme) {
    final connected = _lastFmService.isAuthenticated;
    final recoMode = _recommendationService?.mode;
    final isDark = theme.brightness == Brightness.dark;
    final titleColor = isDark ? PrismColors.onScrim : theme.colorScheme.onSurface;
    final subtitleColor = isDark
        ? PrismColors.onScrim.withValues(alpha: 0.85)
        : theme.colorScheme.onSurfaceVariant;

    return SliverAppBar(
      expandedHeight: 205.0,
      floating: false,
      pinned: true,
      backgroundColor: theme.colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [
                      theme.colorScheme.primary.withValues(alpha: 0.55),
                      theme.colorScheme.primary.withValues(alpha: 0.12),
                      theme.colorScheme.surface,
                    ]
                  : [
                      theme.colorScheme.primary.withValues(alpha: 0.16),
                      theme.colorScheme.primary.withValues(alpha: 0.05),
                      theme.colorScheme.surface,
                    ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              PrismSpacing.xxl,
              56,
              PrismSpacing.xxl,
              PrismSpacing.lg,
            ),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Settings',
                      style: theme.textTheme.headlineLarge?.copyWith(
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: PrismSpacing.xs),
                    Text(
                      'Tune Prism to match your mood.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: subtitleColor,
                      ),
                    ),
                    const SizedBox(height: PrismSpacing.md),
                    Wrap(
                      spacing: PrismSpacing.sm,
                      runSpacing: PrismSpacing.xs + 2,
                      children: [
                        if (_lastFmService.hasValidCredentials)
                          _PillBadge(
                            icon: connected
                                ? Icons.check_circle_rounded
                                : Icons.cloud_off_rounded,
                            text: connected ? 'Last.fm linked' : 'Last.fm offline',
                          ),
                        if (recoMode != null)
                          _PillBadge(
                            icon: Icons.auto_awesome_rounded,
                            text: 'Mode: ${recoMode.name}',
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _manualCheckForUpdate() async {
    setState(() => _isCheckingUpdate = true);
    try {
      final info = await AppUpdateService.instance.checkForUpdate(force: true);
      if (!mounted) return;

      if (info == null) {
        showPrismToast(
          context,
          AppUpdateService.instance.lastCheckError ??
              'Unable to check for updates. Please check your internet connection.',
        );
      } else if (info.hasUpdate) {
        await PrismUpdateDialog.show(context, info);
      } else {
        final buildSuffix =
            info.currentBuildNumber > 0 ? '+${info.currentBuildNumber}' : '';
        showPrismToast(
          context,
          'You are on the latest version (v${info.currentVersion}$buildSuffix)',
        );
      }
    } finally {
      if (mounted) setState(() => _isCheckingUpdate = false);
    }
  }

  Future<void> _openUrl(String urlString) async {
    final url = Uri.parse(urlString);
    try {
      final launched = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        showPrismToast(context, 'Could not open the browser');
      }
    } catch (_) {
      if (mounted) showPrismToast(context, 'Could not open the browser');
    }
  }
}

class _PillBadge extends StatelessWidget {
  const _PillBadge({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: PrismSpacing.sm + 2,
        vertical: PrismSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: isDark
            ? PrismColors.scrim.withValues(alpha: 0.22)
            : theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(PrismRadius.lg),
        border: Border.all(
          color: isDark
              ? PrismColors.onScrim.withValues(alpha: 0.25)
              : theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: PrismIconSize.xs,
            color: isDark ? PrismColors.onScrim : theme.colorScheme.primary,
          ),
          const SizedBox(width: PrismSpacing.xs + 2),
          Text(
            text,
            style: theme.textTheme.labelMedium?.copyWith(
              color: isDark ? PrismColors.onScrim : theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
