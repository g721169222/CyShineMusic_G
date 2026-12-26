import 'package:flutter/material.dart';

import '../../../theme/app_motion.dart';
import '../../../core/ui/app_corner.dart';
import '../../../core/ui/widgets/app_glass_surface.dart';
import '../../../theme/app_typography.dart';

class ShellFabMenuAction extends StatelessWidget {
  const ShellFabMenuAction({
    super.key,
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onPressed,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = appLiquidGlassEnabled(context);
    final foreground = enabled || selected
        ? (glass ? scheme.onPrimary : scheme.onSecondaryContainer)
        : glass
        ? scheme.onPrimary.withValues(alpha: 0.56)
        : scheme.onSurfaceVariant.withValues(alpha: 0.38);
    final surface = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(kPillCornerRadius),
        onTap: enabled ? onPressed : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 124),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: foreground, size: 22),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                    fontSize: AppFontSize.body,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final filled = Material(
      color: glass
          ? Colors.transparent
          : enabled || selected
          ? scheme.secondaryContainer
          : scheme.surfaceContainerHighest,
      elevation: 0,
      shadowColor: scheme.shadow.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(kPillCornerRadius),
      child: surface,
    );
    final content = glass
        ? appLiveGlassSurface(
            context,
            borderRadius: BorderRadius.circular(kPillCornerRadius),
            tinted: true,
            child: filled,
          )
        : filled;
    return AnimatedOpacity(
      duration: AppMotion.short,
      opacity: enabled || selected ? 1 : 0.62,
      child: content,
    );
  }
}
