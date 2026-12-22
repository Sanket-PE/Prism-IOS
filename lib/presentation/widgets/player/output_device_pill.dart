import 'package:flutter/material.dart';

import '../../../core/services/cast_service.dart';
import '../../theme/prism_theme.dart';
import '../dialogs/cast_device_picker_dialog.dart';
import '../prism/prism_glass_surface.dart';

/// Compact output device indicator pill that opens the Cast / Output picker.
class OutputDevicePill extends StatelessWidget {
  const OutputDevicePill({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCasting = CastService.instance.isCasting;
    final label = isCasting
        ? (CastService.instance.currentDevice?.name ?? 'Cast Device')
        : 'This Device';

    return InkWell(
      borderRadius: BorderRadius.circular(PrismRadius.pill),
      onTap: () {
        PrismHaptics.selection();
        showCastDevicePickerDialog(context);
      },
      child: PrismGlassSurface(
        borderRadius: BorderRadius.circular(PrismRadius.pill),
        padding: const EdgeInsets.symmetric(
          horizontal: PrismSpacing.md,
          vertical: PrismSpacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isCasting ? Icons.cast_connected_rounded : Icons.speaker_rounded,
              size: PrismIconSize.sm,
              color: isCasting
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: PrismSpacing.xs),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: isCasting
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
