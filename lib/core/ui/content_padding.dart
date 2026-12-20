import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../device/device_profile.dart';

const double landscapeRailMargin = 40;
const double landscapeRailGap = 10;

/// 横屏基准网格：整屏 6 列等宽格子。
const int landscapeGridColumns = 6;

/// 左侧迷你播放器占据的列数。
const int landscapeRailColumns = 2;

/// 启用左侧迷你播放器时，右侧内容区剩余的列数（6 - 2 = 4 列）。
const int landscapeContentColumns = landscapeGridColumns - landscapeRailColumns;

/// 内容左右边距：横屏统一 40（与发现页/歌曲页列表对齐），竖屏按页面传值。
double contentSidePadding(BuildContext context, {double portrait = 12}) =>
    MediaQuery.orientationOf(context) == Orientation.landscape ? 40 : portrait;

/// 平板横屏：所有页面左右边距统一 40dp，内容铺满可用宽度、不再居中限宽。
bool isTabletLandscape(BuildContext context) =>
    MediaQuery.orientationOf(context) == Orientation.landscape &&
    DeviceKindScope.maybeOf(context) == DeviceKind.tablet;

/// 横屏 6 列基准网格中单列格子的宽度。
double landscapeGridCellWidth(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  return math.max(
    80,
    (width -
            landscapeRailMargin * 2 -
            landscapeRailGap * (landscapeGridColumns - 1)) /
        landscapeGridColumns,
  );
}

/// 横屏左侧迷你播放器占据两列格子的宽度（含两列之间的一个列间距）。
double landscapeRailWidth(BuildContext context) =>
    landscapeGridCellWidth(context) * landscapeRailColumns +
    landscapeRailGap * (landscapeRailColumns - 1);

/// 横屏右侧内容区起点：迷你播放器左边缘 + 两列宽度 + 列间距。
double landscapeRailContentLeft(BuildContext context) =>
    landscapeRailMargin + landscapeRailWidth(context) + landscapeRailGap;

/// 当前主页面是否启用了左侧横屏迷你播放器，页面内容据此压缩到播放器右侧。
class LandscapeRailScope extends InheritedWidget {
  const LandscapeRailScope({
    super.key,
    required this.active,
    required super.child,
  });

  final bool active;

  static bool activeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<LandscapeRailScope>()
          ?.active ??
      false;

  @override
  bool updateShouldNotify(LandscapeRailScope oldWidget) =>
      active != oldWidget.active;
}

/// 页面内容左内边距：启用横屏左侧播放器时让出播放器占据的两列格子。
double contentLeftPadding(BuildContext context, {double portrait = 12}) =>
    LandscapeRailScope.activeOf(context)
    ? landscapeRailContentLeft(context)
    : contentSidePadding(context, portrait: portrait);
