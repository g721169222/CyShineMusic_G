import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../app_corner.dart';

/// Plain header controls share the overflow button's fill and fine outline.
Color headerControlFill(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return scheme.brightness == Brightness.light
      ? Colors.white
      : scheme.surfaceContainerHigh;
}

BorderSide headerControlBorder(BuildContext context) => BorderSide(
  color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.55),
  width: 0.8,
);

prism.ButtonStyle headerControlButtonStyle(BuildContext context) {
  return prism.ButtonStyle(
    backgroundColor: WidgetStatePropertyAll(headerControlFill(context)),
    side: WidgetStatePropertyAll(headerControlBorder(context)),
  );
}

/// 迷你播放器卡片同款表面底色、细描边，供平台/歌单切换按钮、
/// 搜索框与设置页一级选项沿用。
double get miniPlayerSurfaceRadius => appRectRadius;

Color miniPlayerSurfaceFill(BuildContext context) =>
    Theme.of(context).colorScheme.surfaceContainerHigh;

BorderSide miniPlayerSurfaceBorder(BuildContext context) => BorderSide(
  color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.32),
  width: 1,
);

BoxDecoration miniPlayerSurfaceDecoration(
  BuildContext context, {
  double? radius,
}) {
  return BoxDecoration(
    color: miniPlayerSurfaceFill(context),
    borderRadius: BorderRadius.circular(radius ?? appRectRadius),
    border: Border.fromBorderSide(miniPlayerSurfaceBorder(context)),
  );
}

/// 给按钮外层加与迷你播放器卡片一致的投影。
BoxDecoration miniPlayerControlShadowDecoration(
  BuildContext context, {
  double? radius,
}) {
  return BoxDecoration(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(radius ?? miniPlayerSurfaceRadius),
  );
}

/// 顶栏胶囊按钮：与迷你播放器卡片同款表面、描边和投影。
Color capsuleControlFill(BuildContext context) =>
    miniPlayerSurfaceFill(context);

prism.ButtonStyle capsuleControlButtonStyle(
  BuildContext context, {
  BorderRadius? borderRadius,
}) {
  return prism.ButtonStyle(
    backgroundColor: WidgetStatePropertyAll(capsuleControlFill(context)),
    side: WidgetStatePropertyAll(miniPlayerSurfaceBorder(context)),
    shape: RoundedRectangleBorder(
      borderRadius:
          borderRadius ?? BorderRadius.circular(miniPlayerSurfaceRadius),
    ),
  );
}
