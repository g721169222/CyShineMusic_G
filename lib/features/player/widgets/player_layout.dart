import 'package:flutter/widgets.dart';

// Horizontal insets shared by the progress track and lyric text.
const double playerCompactOuterInset = 8;
const double playerContentInset = 16;
const double playerProgressTrackInset = 4;
const double playerWideOuterInset = 40;
const double playerWideColumnGap = 24;
const double playerWideTransportMaxWidth = 560;

/// 进度条控件高度与轨道粗细：轨道在 28 高的区域内垂直居中。
const double playerProgressBarHeight = 28;
const double playerProgressTrackThickness = 4;

/// 进度条轨道上边界相对进度条控件顶部的距离。
const double playerProgressTrackTopOffset =
    (playerProgressBarHeight - playerProgressTrackThickness) / 2;

/// 播放页顶栏「歌名 + 歌手」文字块的测量锚点（放在换歌动画外层，
/// 避免 AnimatedSwitcher 过渡期间出现重复的 GlobalKey）。
final GlobalKey playerHeaderTitleArtistKey = GlobalKey(
  debugLabel: 'player-header-title-artist',
);
