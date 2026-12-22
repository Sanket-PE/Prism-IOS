import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/localization/prism_localizations.dart';
import '../../../../core/services/crash_reporting_service.dart';
import '../../../../core/services/settings_backup_service.dart';
import '../../../../core/services/settings_service.dart';
import '../../../theme/prism_theme.dart';
import '../../prism/prism_sheet.dart';

/// Extra dialogs & sheets used by [SettingsPage].
abstract final class SettingsDialogsExtra {
  static Future<void> exportSettings(BuildContext context) async {
    final jsonStr = SettingsBackupService.instance.exportSettingsToJson();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Export App Settings'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Your current settings and preferences have been packaged into portable JSON:',
              ),
              const SizedBox(height: PrismSpacing.md),
              Container(
                height: 140,
                padding: const EdgeInsets.all(PrismSpacing.sm),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(PrismRadius.sm),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    jsonStr,
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                        ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonStr));
              if (ctx.mounted && context.mounted) {
                Navigator.of(ctx).pop();
                showPrismToast(context, 'Settings JSON copied to clipboard');
              }
            },
            icon: const Icon(Icons.copy_rounded, size: PrismIconSize.sm + 2),
            label: const Text('Copy JSON'),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.pop(ctx);
              await Share.share(
                jsonStr,
                subject: 'Prism Music Settings Backup',
              );
            },
            icon: const Icon(Icons.share_rounded, size: PrismIconSize.sm + 2),
            label: const Text('Share'),
          ),
        ],
      ),
    );
  }

  static Future<void> importSettings(
    BuildContext context, {
    required VoidCallback onRestored,
  }) async {
    final textController = TextEditingController();
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Import App Settings'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Paste your settings backup JSON below to restore preferences across devices:',
                ),
                const SizedBox(height: PrismSpacing.md),
                TextField(
                  controller: textController,
                  maxLines: 6,
                  decoration: InputDecoration(
                    hintText: 'Paste settings JSON here',
                    border: const OutlineInputBorder(),
                    filled: true,
                    fillColor: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                  ),
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final raw = textController.text.trim();
                if (raw.isEmpty) return;
                final result =
                    await SettingsBackupService.instance.importSettingsFromJson(
                  raw,
                );
                if (ctx.mounted && context.mounted) {
                  Navigator.of(ctx).pop();
                  if (result.isSuccess) {
                    showPrismToast(
                      context,
                      'Restored ${result.restoredCount} settings successfully!',
                    );
                    onRestored();
                  } else {
                    showPrismToast(context, 'Import failed: ${result.error}');
                  }
                }
              },
              child: const Text('Restore Settings'),
            ),
          ],
        ),
      );
    } finally {
      textController.dispose();
    }
  }

  static Future<void> showAppLanguageDialog(
    BuildContext context,
    SettingsService settingsService, {
    required VoidCallback onChanged,
  }) async {
    final currentCode = settingsService.appLanguage;
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => SimpleDialog(
        title: const Text('Select App Language'),
        children: supportedPrismLanguages.map((lang) {
          final isSelected = lang.code == currentCode;
          return SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogCtx, lang.code),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lang.nativeName,
                      style: Theme.of(dialogCtx).textTheme.bodyLarge?.copyWith(
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                    ),
                    Text(
                      lang.englishName,
                      style: Theme.of(dialogCtx).textTheme.bodySmall?.copyWith(
                            color: Theme.of(dialogCtx)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
                if (isSelected)
                  Icon(
                    Icons.check_rounded,
                    color: Theme.of(dialogCtx).colorScheme.primary,
                  ),
              ],
            ),
          );
        }).toList(),
      ),
    );

    if (selected != null) {
      await settingsService.setAppLanguage(selected);
      if (!context.mounted) return;
      onChanged();
      showPrismToast(
        context,
        'App language set to ${supportedPrismLanguages.firstWhere((l) => l.code == selected).nativeName}',
      );
    }
  }

  static void showStorageQuotaDialog(
    BuildContext context,
    SettingsService settingsService, {
    required VoidCallback onChanged,
  }) {
    final options = [
      (0, 'Unlimited'),
      (1024, '1 GB'),
      (2048, '2 GB'),
      (5120, '5 GB'),
      (10240, '10 GB'),
    ];

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Download Storage Quota'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: options.map((opt) {
            final isSelected = settingsService.downloadStorageQuotaMB == opt.$1;
            return ListTile(
              title: Text(opt.$2),
              trailing: isSelected ? const Icon(Icons.check_rounded) : null,
              onTap: () async {
                await settingsService.setDownloadStorageQuotaMB(opt.$1);
                onChanged();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  static void showCrashLogsSheet(
    BuildContext context, {
    required VoidCallback onCleared,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(PrismRadius.lg),
        ),
      ),
      builder: (ctx) {
        final reports = CrashReportingService.instance.getReports();
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          builder: (sheetCtx, scrollController) {
            return Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: PrismSpacing.lg,
                vertical: PrismSpacing.md,
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.bug_report_outlined),
                      const SizedBox(width: PrismSpacing.sm),
                      Text(
                        'Local Diagnostic Logs',
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Copy all logs',
                        icon: const Icon(
                          Icons.copy_rounded,
                          size: PrismIconSize.md,
                        ),
                        onPressed: () {
                          unawaited(
                            Clipboard.setData(
                              ClipboardData(
                                text: CrashReportingService.instance
                                    .exportReportsAsText(),
                              ),
                            ),
                          );
                          showPrismToast(ctx, 'Diagnostic logs copied');
                        },
                      ),
                      IconButton(
                        tooltip: 'Clear logs',
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: PrismIconSize.md,
                        ),
                        onPressed: () async {
                          await CrashReportingService.instance.clearReports();
                          if (ctx.mounted) {
                            Navigator.of(ctx).pop();
                            showPrismToast(ctx, 'Crash logs cleared');
                          }
                          onCleared();
                        },
                      ),
                    ],
                  ),
                  const Divider(),
                  Expanded(
                    child: reports.isEmpty
                        ? const Center(
                            child: Text(
                              'No diagnostic crash logs recorded.\nYour app is running smoothly.',
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView.separated(
                            controller: scrollController,
                            itemCount: reports.length,
                            separatorBuilder: (_, __) => const Divider(),
                            itemBuilder: (_, idx) {
                              final r = reports[idx];
                              return ListTile(
                                dense: true,
                                title: Text(
                                  r.error,
                                  style: Theme.of(ctx).textTheme.titleSmall,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '${r.timestamp.toLocal().toString().split('.').first} · ${r.osPlatform}\n${r.stackTrace}',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () {
                                  showDialog<void>(
                                    context: ctx,
                                    builder: (dCtx) => AlertDialog(
                                      title: Text(r.error),
                                      content: SingleChildScrollView(
                                        child: Text(r.stackTrace),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () {
                                            unawaited(
                                              Clipboard.setData(
                                                ClipboardData(
                                                  text:
                                                      '${r.error}\n\n${r.stackTrace}',
                                                ),
                                              ),
                                            );
                                            Navigator.of(dCtx).pop();
                                            showPrismToast(
                                              ctx,
                                              'Copied to clipboard',
                                            );
                                          },
                                          child: const Text('Copy'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.of(dCtx).pop(),
                                          child: const Text('Close'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
