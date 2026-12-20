import 'package:flutter/material.dart';

import '../../../theme/app_motion.dart';
import '../../../core/ui/app_corner.dart';

/// Discovery elevated interactive surface (solid outlined card).
class DiscoveryPrismSurface extends StatelessWidget {
  const DiscoveryPrismSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.tint,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = padding == null
        ? child
        : Padding(padding: padding!, child: child);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tint ?? scheme.surfaceContainer,
        borderRadius: borderRadius ?? appRectBorderRadius,
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.28),
        ),
      ),
      child: content,
    );
  }
}

/// Small entrance motion used by discovery sections and cards.
class DiscoveryReveal extends StatelessWidget {
  const DiscoveryReveal({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.enabled = true,
  });

  final Widget child;
  final Duration delay;

  /// false 时直接出现。只在首次构建时生效：动画途中改为 false 会照常播完。
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: enabled ? 0 : 1, end: 1),
      duration: AppMotion.medium + delay,
      curve: AppMotion.emphasizedDecelerate,
      child: child,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - value)),
          child: child,
        ),
      ),
    );
  }
}
