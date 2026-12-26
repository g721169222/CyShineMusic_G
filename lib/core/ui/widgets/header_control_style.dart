import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../app_corner.dart';
import '../../../theme/app_typography.dart';

/// 按钮风格「关闭」时，圆形按钮、胶囊按钮、迷你播放器与设置项格子的
/// 背景统一使用 80% 不透明度，让自适应背景能轻微透出。
const double kAppControlSurfaceOpacity = 0.8;

Color _appControlSurfaceFill(Color base) =>
    base.withValues(alpha: kAppControlSurfaceOpacity);

/// Plain header controls share the overflow button's fill and fine outline.
Color headerControlFill(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return _appControlSurfaceFill(
    scheme.brightness == Brightness.light
        ? Colors.white
        : scheme.surfaceContainerHigh,
  );
}

BorderSide headerControlBorder(BuildContext context) =>
    miniPlayerSurfaceBorder(context);

prism.ButtonStyle headerControlButtonStyle(BuildContext context) {
  if (prism.LiquidGlassScope.of(context)) return const prism.ButtonStyle();
  return prism.ButtonStyle(
    backgroundColor: WidgetStatePropertyAll(headerControlFill(context)),
    side: WidgetStatePropertyAll(headerControlBorder(context)),
  );
}

/// 迷你播放器卡片同款表面底色、细描边，供平台/歌单切换按钮、
/// 搜索框与设置页一级选项沿用。
double get miniPlayerSurfaceRadius => appRectRadius;

Color miniPlayerSurfaceFill(BuildContext context) =>
    _appControlSurfaceFill(Theme.of(context).colorScheme.surfaceContainerHigh);

BorderSide miniPlayerSurfaceBorder(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return BorderSide(
    // 浅色模式：细白卡片与浅灰背景对比很弱，用实色描边锐化交汇边缘；
    // 深色模式保持原有的细描边，黑白边界本身已有足够对比。
    color: scheme.brightness == Brightness.light
        ? scheme.outlineVariant
        : scheme.outlineVariant.withValues(alpha: 0.32),
    width: 1,
  );
}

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
  final shape = RoundedRectangleBorder(
    borderRadius:
        borderRadius ?? BorderRadius.circular(miniPlayerSurfaceRadius),
  );
  if (prism.LiquidGlassScope.of(context)) {
    return prism.ButtonStyle(shape: shape);
  }
  return prism.ButtonStyle(
    backgroundColor: WidgetStatePropertyAll(capsuleControlFill(context)),
    side: WidgetStatePropertyAll(miniPlayerSurfaceBorder(context)),
    shape: shape,
  );
}

/// 弹窗/页面统一胶囊按钮：次要操作使用卡片同款白底细描边，主操作使用主题色填充，
/// 高度与文字粗细保持一致，避免各弹窗回落到 Outlined/Filled 的默认描边与字色。
ButtonStyle capsuleSecondaryButtonStyle(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  final glass = prism.LiquidGlassScope.of(context);
  return OutlinedButton.styleFrom(
    backgroundColor: glass ? Colors.transparent : capsuleControlFill(context),
    disabledBackgroundColor: glass
        ? Colors.transparent
        : capsuleControlFill(context),
    foregroundColor: scheme.onSurface,
    disabledForegroundColor: scheme.onSurface.withValues(alpha: 0.38),
    side: glass ? BorderSide.none : miniPlayerSurfaceBorder(context),
    minimumSize: const Size(0, 48),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    shape: const StadiumBorder(),
    textStyle: const TextStyle(
      fontSize: AppFontSize.body,
      fontWeight: FontWeight.w600,
    ),
  );
}

ButtonStyle capsulePrimaryButtonStyle(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  final glass = prism.LiquidGlassScope.of(context);
  return FilledButton.styleFrom(
    backgroundColor: glass
        ? Colors.transparent
        : scheme.primary.withValues(alpha: kAppControlSurfaceOpacity),
    disabledBackgroundColor: glass
        ? Colors.transparent
        : scheme.primary.withValues(alpha: 0.55),
    foregroundColor: scheme.onPrimary,
    disabledForegroundColor: glass
        ? scheme.onPrimary.withValues(alpha: 0.56)
        : scheme.onPrimary.withValues(alpha: 0.88),
    side: glass ? BorderSide.none : null,
    minimumSize: const Size(0, 48),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    shape: const StadiumBorder(),
    textStyle: const TextStyle(
      fontSize: AppFontSize.body,
      fontWeight: FontWeight.w600,
    ),
  );
}
