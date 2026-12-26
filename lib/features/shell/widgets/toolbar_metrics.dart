import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../shell_route_utils.dart';
import '../../../theme/app_typography.dart';

// Shared metrics consumed by the AppShell scroll reveal state machine and the
// bottom mini player slot.

const double toolbarMinActionHeight = 50;
const double toolbarActionVerticalChrome = 39;
const double toolbarLabelFontSize = AppFontSize.caption;
const double toolbarMinimumBottomInset = 10;
const double toolbarHitTestRevealThreshold = 0.02;
const double toolbarFadeRevealExtent = 0.34;
const double toolbarWideLayoutBreakpoint = 600;

bool toolbarUsesWideMetrics(Size viewport) =>
    viewport.shortestSide >= toolbarWideLayoutBreakpoint;

double toolbarHeightFor(BuildContext context) {
  final labelHeight = MediaQuery.textScalerOf(
    context,
  ).scale(toolbarLabelFontSize);
  return math.max(
        toolbarMinActionHeight,
        toolbarActionVerticalChrome + labelHeight,
      ) +
      8;
}

double toolbarOpacityFor(double reveal) {
  final fadeProgress = (reveal / toolbarFadeRevealExtent)
      .clamp(0.0, 1.0)
      .toDouble();
  return Curves.easeOut.transform(fadeProgress);
}

/// 页面所属的顶部分页索引（保留给标签位置记忆与切换判断）。
int toolbarIndexFor(String location) {
  if (isDiscoveryLocation(location)) return 0;
  if (isSongsLibraryLocation(location) || isPlaylistLocation(location)) {
    return 1;
  }
  if (location.startsWith('/settings') ||
      location == '/downloads' ||
      location == '/debug') {
    return 3;
  }
  return switch (location) {
    '/player' => 2,
    _ => 0,
  };
}
