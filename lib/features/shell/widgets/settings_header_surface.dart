import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

/// Prism UI ScaffoldBar's fading surface and 16dp overhang.
class SettingsHeaderSurface extends StatelessWidget {
  const SettingsHeaderSurface({
    super.key,
    required this.child,
    this.backgroundColor,
  });
  final Widget child;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final theme = Theme.of(context);
    final adaptiveBackground = theme.scaffoldBackgroundColor.a == 0;
    final requested =
        backgroundColor ??
        prism.SurfaceLevel.page.colorOf(prism.Theme.of(context).colorScheme);
    final resolved =
        requested.a == 0 || (adaptiveBackground && backgroundColor == null)
        ? theme.colorScheme.surface.withValues(alpha: 0.86)
        : requested;
    return prism.FloatingHeader(
      backgroundColor: resolved,
      fadeStart: top / (top + prism.pageToolbarHeight),
      overhang: 16,
      child: child,
    );
  }
}
