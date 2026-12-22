import 'package:flutter/material.dart';

import '../../../../core/services/kids_mode_service.dart';
import '../../../theme/prism_theme.dart';
import '../../prism/prism_sheet.dart';
import '../setting_row.dart';
import '../setting_section_card.dart';

/// Kids Mode & Safety section with PIN verification and lockout handling.
class SettingsKidsSafetySection extends StatelessWidget {
  const SettingsKidsSafetySection({
    super.key,
    required this.onChanged,
  });

  final VoidCallback onChanged;

  static final RegExp _kidsPinRegex = RegExp(r'^\d{4}$');

  static Future<String?> promptParentPin(
    BuildContext context,
    String title,
  ) async {
    final kids = KidsModeService.instance;
    if (kids.isLockedOut) {
      if (context.mounted) {
        showPrismToast(
          context,
          'Too many attempts. Try again in ${kids.remainingLockout.inSeconds}s.',
        );
      }
      return null;
    }
    final pinController = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: pinController,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 4,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '4-digit PIN',
              counterText: '',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final pin = pinController.text.trim();
                if (!_kidsPinRegex.hasMatch(pin)) {
                  showPrismToast(ctx, 'PIN must be exactly 4 digits');
                  return;
                }
                Navigator.pop(ctx, pin);
              },
              child: const Text('Confirm'),
            ),
          ],
        ),
      );
    } finally {
      pinController.dispose();
    }
  }

  static Future<void> toggleKidsMode(
    BuildContext context,
    bool enable, {
    required VoidCallback onChanged,
  }) async {
    final kids = KidsModeService.instance;
    if (enable) {
      if (!kids.hasPin) {
        await showKidsPinDialog(
          context,
          onSuccess: () {
            onChanged();
            showPrismToast(context, 'Kids Mode enabled');
          },
          onChanged: onChanged,
        );
      } else {
        await kids.setKidsModeEnabled(true);
        onChanged();
        if (context.mounted) showPrismToast(context, 'Kids Mode enabled');
      }
      return;
    }

    if (kids.hasPin) {
      if (kids.isLockedOut) {
        if (context.mounted) {
          showPrismToast(
            context,
            'Too many attempts. Try again in ${kids.remainingLockout.inSeconds}s.',
          );
        }
        return;
      }
      final pinController = TextEditingController();
      bool? success;
      try {
        success = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Enter Parent PIN'),
            content: TextField(
              controller: pinController,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 4,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '4-digit PIN',
                counterText: '',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  final ok = await kids.verifyPinAndDisable(
                    pinController.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx, ok);
                },
                child: const Text('Unlock'),
              ),
            ],
          ),
        );
      } finally {
        pinController.dispose();
      }
      if (success == true) {
        onChanged();
        if (context.mounted) showPrismToast(context, 'Kids Mode disabled');
      } else if (success == false && context.mounted) {
        showPrismToast(
          context,
          kids.isLockedOut
              ? 'Too many attempts. Try again in ${kids.remainingLockout.inSeconds}s.'
              : 'Incorrect PIN',
        );
      }
    } else {
      await kids.setKidsModeEnabled(false);
      onChanged();
      if (context.mounted) showPrismToast(context, 'Kids Mode disabled');
    }
  }

  static Future<void> showKidsPinDialog(
    BuildContext context, {
    VoidCallback? onSuccess,
    required VoidCallback onChanged,
  }) async {
    final kids = KidsModeService.instance;
    final hasExistingPin = kids.hasPin;
    final currentPinController = TextEditingController();
    final pinController = TextEditingController();
    final confirmController = TextEditingController();

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            hasExistingPin ? 'Change Parent PIN' : 'Set 4-Digit Parent PIN',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasExistingPin) ...[
                TextField(
                  controller: currentPinController,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  maxLength: 4,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Current 4-digit PIN',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: PrismSpacing.md),
              ],
              TextField(
                controller: pinController,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                autofocus: !hasExistingPin,
                decoration: const InputDecoration(
                  labelText: 'New 4-digit PIN',
                  counterText: '',
                ),
              ),
              const SizedBox(height: PrismSpacing.md),
              TextField(
                controller: confirmController,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                decoration: const InputDecoration(
                  labelText: 'Confirm 4-digit PIN',
                  counterText: '',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final currentPin = currentPinController.text.trim();
                final pin = pinController.text.trim();
                final confirm = confirmController.text.trim();
                if (hasExistingPin && !_kidsPinRegex.hasMatch(currentPin)) {
                  showPrismToast(ctx, 'Current PIN must be exactly 4 digits');
                  return;
                }
                if (!_kidsPinRegex.hasMatch(pin)) {
                  showPrismToast(ctx, 'PIN must be exactly 4 digits');
                  return;
                }
                if (pin != confirm) {
                  showPrismToast(ctx, 'PINs do not match');
                  return;
                }
                final ok = await kids.setupPinAndEnable(
                  pin,
                  currentPin: hasExistingPin ? currentPin : null,
                );
                if (ok) {
                  if (ctx.mounted) Navigator.pop(ctx);
                  onSuccess?.call();
                  onChanged();
                  if (context.mounted) {
                    showPrismToast(context, 'Parent PIN set & Kids Mode active');
                  }
                } else if (ctx.mounted) {
                  showPrismToast(
                    ctx,
                    kids.isLockedOut
                        ? 'Too many attempts. Try again in ${kids.remainingLockout.inSeconds}s.'
                        : 'Current PIN is incorrect',
                  );
                }
              },
              child: const Text('Save PIN'),
            ),
          ],
        ),
      );
    } finally {
      currentPinController.dispose();
      pinController.dispose();
      confirmController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final kids = KidsModeService.instance;
    return SettingSectionCard(
      title: 'Kids Mode & Safety',
      subtitle: 'Child-safe listening environment with PIN protection',
      icon: Icons.child_care_rounded,
      children: [
        SettingRow(
          leading: const Icon(Icons.shield_outlined),
          title: 'Kids Mode',
          subtitle: kids.isEnabled
              ? 'Active — explicit tracks blocked & safe catalog only'
              : 'Inactive — full catalog and explicit content accessible',
          trailing: Switch.adaptive(
            value: kids.isEnabled,
            onChanged: (enabled) => toggleKidsMode(
              context,
              enabled,
              onChanged: onChanged,
            ),
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.password_rounded),
          title: kids.hasPin ? 'Change Parent PIN' : 'Set 4-Digit Parent PIN',
          subtitle: kids.hasPin
              ? '4-digit PIN is active'
              : 'Set a PIN to lock Kids Mode against unauthorized exit',
          trailing: const Icon(
            Icons.chevron_right_rounded,
            size: PrismIconSize.md,
          ),
          onTap: () => showKidsPinDialog(context, onChanged: onChanged),
        ),
        SettingRow(
          leading: const Icon(Icons.explicit_outlined),
          title: 'Explicit Content Filter',
          subtitle: 'Exclude tracks marked explicit or containing profanity',
          trailing: Switch.adaptive(
            value: kids.blockExplicitTracks,
            onChanged: kids.isEnabled
                ? (enabled) async {
                    String? enteredPin;
                    if (!enabled && kids.hasPin) {
                      enteredPin = await promptParentPin(
                        context,
                        'Enter Parent PIN to disable filter',
                      );
                      if (enteredPin == null) return;
                    }
                    try {
                      await kids.setBlockExplicitTracks(
                        enabled,
                        pin: enteredPin,
                      );
                    } on StateError catch (e) {
                      if (context.mounted) showPrismToast(context, e.message);
                    }
                    onChanged();
                  }
                : null,
          ),
        ),
        SettingRow(
          leading: const Icon(Icons.subtitles_off_outlined),
          title: 'Clean Lyrics & Titles',
          subtitle:
              'Automatically mask explicit words in lyrics and song titles',
          trailing: Switch.adaptive(
            value: kids.maskExplicitLyrics,
            onChanged: kids.isEnabled
                ? (enabled) async {
                    String? enteredPin;
                    if (!enabled && kids.hasPin) {
                      enteredPin = await promptParentPin(
                        context,
                        'Enter Parent PIN to disable filter',
                      );
                      if (enteredPin == null) return;
                    }
                    try {
                      await kids.setMaskExplicitLyrics(
                        enabled,
                        pin: enteredPin,
                      );
                    } on StateError catch (e) {
                      if (context.mounted) showPrismToast(context, e.message);
                    }
                    onChanged();
                  }
                : null,
          ),
        ),
      ],
    );
  }
}
