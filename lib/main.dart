import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:audio_service/audio_service.dart';
import 'package:logging/logging.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/localization/prism_localizations.dart';

import 'core/di/injection.dart';
import 'core/services/chart_service.dart';
import 'core/services/crash_reporting_service.dart';
import 'core/services/audio_player_service.dart';
import 'core/services/download_service.dart';
import 'core/services/kids_mode_service.dart';
import 'core/services/lastfm_service.dart';
import 'core/services/media_session_coordinator.dart';
import 'core/services/local_backup_service.dart';
import 'core/services/offline_mode_service.dart';
import 'core/services/prism_audio_handler.dart';
import 'core/services/recommendation_service.dart';
import 'core/services/settings_service.dart';
import 'core/services/user_profile_service.dart';
import 'core/services/wear_os_service.dart';
import 'core/services/desktop_window_service.dart';
import 'core/services/desktop_media_controls_service.dart';
import 'core/services/desktop_shortcuts_service.dart';
import 'core/utils/ios_support.dart';
import 'core/utils/logger.dart';
import 'core/utils/pii_sanitizer.dart';
import 'presentation/blocs/player/player.dart';
import 'presentation/blocs/search/search.dart';
import 'presentation/blocs/library/library.dart';
import 'presentation/blocs/theme/theme.dart';
import 'presentation/pages/home_page.dart';
import 'presentation/pages/onboarding_page.dart';

bool _loggerAttached = false;
final ValueNotifier<int> _backupRestoreEpoch = ValueNotifier<int>(0);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  DesktopMediaControlsService.instance.ensureAudioBackendInitialized();

  // Global uncaught crash & error reporting (privacy-first on-device logs & optional Sentry)
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    unawaited(
      CrashReportingService.instance.recordError(
        details.exception,
        details.stack ?? StackTrace.empty,
        context: details.context?.toString(),
      ),
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(CrashReportingService.instance.recordError(error, stack));
    return true;
  };

  // Global logging setup: active only in debug mode to prevent leaking
  // search queries, stream URLs, or internal state in release logcat.
  if (kDebugMode) {
    Logger.root.level = Level.ALL;
    if (!_loggerAttached) {
      _loggerAttached = true;
      Logger.root.onRecord.listen((record) {
        debugPrint(
          '[${record.level.name}] ${record.loggerName}: ${record.message}',
        );
        if (record.error != null) {
          debugPrint('  error: ${record.error}');
        }
        if (record.stackTrace != null) {
          debugPrint('  stack: ${record.stackTrace}');
        }
      });
    }
  } else {
    Logger.root.level = Level.OFF;
  }

  try {
    // Initialize Hive FIRST, before any services that depend on it
    await Hive.initFlutter();
    await IosSupport.prepareStorage();

    // Settings & crash reporting must be ready BEFORE DI / first frame
    await Future.wait([
      CrashReportingService.instance.initialize(),
      SettingsService.instance.initialize().timeout(const Duration(seconds: 5)),
    ]);

    // Pure/fast DI registration (SettingsService is now guaranteed ready)
    await initializeDependencies().timeout(const Duration(seconds: 8));

    // Set preferred orientations: allow all orientations on tablets/large screens,
    // while defaulting to portrait on compact phone devices.
    final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    final isTabletDevice = view != null &&
        (view.physicalSize.shortestSide / (view.devicePixelRatio > 0 ? view.devicePixelRatio : 1)) >= 600.0;

    if (isTabletDevice) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }

    runApp(const PrismMusicApp());

    // Post-frame non-blocking background initialization (FIX-01)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initializeBackgroundServices());
    });
  } catch (e, stack) {
    logError('Fatal initialization error', e, stack);
    runApp(StartupErrorApp(errorMessage: PiiSanitizer.sanitize(e.toString())));
  }
}

Future<void> _safeInit(String name, Future<void> Function() task) async {
  try {
    await task().timeout(const Duration(seconds: 8));
  } catch (e, stack) {
    logError('Background init failed ($name)', e, stack);
  }
}

Future<void> _initializeBackgroundServices() async {
  try {
    final audioPlayerService = getIt<AudioPlayerService>();
    final audioHandler = PrismAudioHandler(audioPlayerService.player);
    try {
      await AudioService.init(
        builder: () => audioHandler,
        config: const AudioServiceConfig(
          androidNotificationChannelId:
              'com.prismmusic.app.channel.audio.playback.v2',
          androidNotificationChannelName: 'Prism Music',
          androidNotificationChannelDescription:
              'Now-playing controls and media session for Prism Music',
          notificationColor: Color(0xFF8B7BFF),
          androidNotificationIcon: 'drawable/ic_notification',
          androidNotificationOngoing: false,
          androidStopForegroundOnPause: true,
          artDownscaleWidth: 512,
          artDownscaleHeight: 512,
        ),
      ).timeout(const Duration(seconds: 8));
      MediaSessionCoordinator.instance.attachHandler(audioHandler);
    } catch (e) {
      logDebug('AudioService init bypassed or unhandled on this platform: $e');
    }

    WearOsService.instance.initialize(playerService: audioPlayerService);

    await Future.wait([
      _safeInit('DownloadService', () => getIt<DownloadService>().initialize()),
      _safeInit('OfflineModeService', () => getIt<OfflineModeService>().initialize()),
      _safeInit('RecommendationService', () => getIt<RecommendationService>().initialize()),
      _safeInit('KidsModeService', () => KidsModeService.instance.initialize()),
      _safeInit('UserProfileService', () => UserProfileService.instance.initialize()),
      _safeInit('LastFmService', () => getIt<LastFmService>().initialize()),
      _safeInit('ChartService', () => ChartService.instance.init()),
    ]);

    try {
      ChartService.instance.startAutoSync(
        getRegionCode: () => SettingsService.instance.countryCode,
        getRegionName: () => SettingsService.instance.selectedCountry.name,
        getPreferredLanguages: () => SettingsService.instance.preferredLanguages,
      );
    } catch (e, stack) {
      logError('ChartService.startAutoSync failed', e, stack);
    }

    // Restore user library from the on-device backup (survives uninstall).
    try {
      final restored = await LocalBackupService.instance
          .restoreIfNeeded()
          .timeout(const Duration(seconds: 5));
      if (restored) {
        _backupRestoreEpoch.value++;
      }
    } catch (e) {
      logDebug('Backup restore skipped due to timeout or error: $e');
    }
  } catch (e, stack) {
    logError('Background services initialization error', e, stack);
  }
}

/// Fallback recovery screen when unexpected fatal error occurs during startup (M27)
class StartupErrorApp extends StatelessWidget {
  final String errorMessage;

  const StartupErrorApp({super.key, required this.errorMessage});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Prism Music Recovery',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D0D12),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF8B7BFF),
          surface: Color(0xFF181822),
        ),
      ),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Color(0xFFFF6B6B),
                  size: 64,
                ),
                const SizedBox(height: 20),
                const Text(
                  'Prism Music Startup Issue',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                const Text(
                  'The application encountered a problem during initialization. Your downloads and library data are preserved.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Color(0xFFB0B0C0),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF181822),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF2E2E3E)),
                  ),
                  child: Text(
                    errorMessage,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: Color(0xFFFF9E9E),
                    ),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () async {
                      try {
                        await getIt.reset();
                      } catch (_) {}
                      main();
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Retry Startup'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF8B7BFF),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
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

/// The main Prism Music application widget
class PrismMusicApp extends StatelessWidget {
  const PrismMusicApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<ThemeBloc>(create: (_) => getIt<ThemeBloc>()),
        BlocProvider<PlayerBloc>.value(value: getIt<PlayerBloc>()),
        BlocProvider<SearchBloc>(create: (_) => getIt<SearchBloc>()),
        BlocProvider<LibraryBloc>(
          create: (_) {
            final bloc = getIt<LibraryBloc>()..add(const LoadLibraryEvent());
            void onRestore() => bloc.add(const LoadLibraryEvent());
            _backupRestoreEpoch.addListener(onRestore);
            return bloc;
          },
        ),
      ],
      child: BlocListener<PlayerBloc, PlayerState>(
        listenWhen: (prev, curr) =>
            prev.currentSong != curr.currentSong || prev.status != curr.status,
        listener: (context, state) {
          DesktopWindowService.instance.updateWindowTitle(
            song: state.currentSong,
            isPlaying: state.status == PlayerStatus.playing,
          );
        },
        child: BlocBuilder<ThemeBloc, ThemeState>(
          builder: (context, themeState) {
            final currentLang = SettingsService.instance.appLanguage;
            return MaterialApp(
              title: 'Prism Music',
              debugShowCheckedModeBanner: false,
              locale: Locale(currentLang),
              supportedLocales: PrismLocalizations.supportedLocales,
              localizationsDelegates: const [
                PrismLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: themeState.lightTheme,
              darkTheme: themeState.darkTheme,
              themeMode: themeState.themeMode,
              builder: (context, child) {
                return DesktopShortcutsWrapper(
                  service: getIt<DesktopShortcutsService>(),
                  child: child ?? const SizedBox.shrink(),
                );
              },
              home: SettingsService.instance.onboardingComplete
                  ? const HomePage()
                  : const OnboardingPage(),
            );
          },
        ),
      ),
    );
  }
}
