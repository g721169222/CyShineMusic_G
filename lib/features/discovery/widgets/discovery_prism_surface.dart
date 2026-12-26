import 'package:flutter/material.dart';

import '../../../theme/app_motion.dart';
import '../../../core/ui/app_corner.dart';
import '../../../core/ui/widgets/app_glass_surface.dart';
import '../../../core/ui/widgets/header_control_style.dart';

/// Discovery elevated interactive surface: 关闭按钮风格时为白底细描边，
/// 标准/增强为旧版液态玻璃静态表面。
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
    return AppGlassSurface(
      borderRadius: borderRadius ?? appRectBorderRadius,
      fill: tint ?? miniPlayerSurfaceFill(context),
      border: miniPlayerSurfaceBorder(context),
      padding: padding,
      child: child,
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
