import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../features/shell/adaptive_app_background.dart';

/// The measured source tile retained by Prism UI's OpenContainer zoom route.
class SettingsContainerOrigin {
  const SettingsContainerOrigin(this.createRoute);

  final prism.OpenContainerRouteFactory<void> createRoute;
}

/// GoRouter keeps page identity; Prism UI owns the tile-to-page zoom motion.
class SettingsRoutePage extends Page<void> {
  const SettingsRoutePage({
    super.key,
    required this.child,
    this.isRoot = false,
    this.origin,
  });
  final Widget child;
  final bool isRoot;
  final SettingsContainerOrigin? origin;

  @override
  Route<void> createRoute(BuildContext context) => isRoot
      ? prism.HomeRoute<void>(settings: this, builder: (_) => child)
      : origin != null
      ? origin!.createRoute(this, (_) => child)
      : _SettingsCardPageRoute<void>(
          settings: this,
          builder: (_) => AdaptivePageBackdrop(child: child),
        );
}

/// 设置二级/三级页面不铺不透明页面填充，和一级设置页一样透出自适应背景。
class _SettingsCardPageRoute<T> extends prism.CardPageRoute<T> {
  _SettingsCardPageRoute({required super.builder, super.settings});

  @override
  Color settledFillOf(Color surface) => Colors.transparent;

  @override
  Color surfaceFillOf(Color surface) => Colors.transparent;
}
