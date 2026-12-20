import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings_section.dart';

// Pure route helpers shared by the AppShell state machine (app_shell.dart)
// and the extracted shell widgets (widgets/). Kept in their own file so
// widgets/ never has to import the page file.

/// 下载历史是从哪个页面打开的。设置页的「权限与下载」进入后，返回要回到
/// 该设置页，而不是歌曲页。
final downloadsBackLocationProvider = StateProvider<String>((ref) => '/songs');

ColorScheme shellSchemeFor(String location, ColorScheme fallback) {
  return fallback;
}

bool isPlaylistLocation(String location) {
  return location == '/playlists' || location.startsWith('/playlists/');
}

bool isPlaylistDetailLocation(String location) {
  return location.startsWith('/playlists/') && location != '/playlists/import';
}

bool isImmersivePlaylistDetailLocation(String location) {
  final leaderboardDetail =
      location.startsWith('/discover/leaderboards/') &&
      location.split('/').length > 4;
  return isPlaylistDetailLocation(location) ||
      location.startsWith('/discover/playlists/') ||
      location.startsWith('/discover/artists/') ||
      location.startsWith('/discover/albums/') ||
      leaderboardDetail;
}

bool isDiscoveryLocation(String location) =>
    location == '/' || location.startsWith('/discover/');

bool isSongsLibraryLocation(String location) {
  return location == '/songs' || location == '/songs/search';
}

/// 横屏下与推荐页一致显示顶部导航条和左侧迷你播放器的发现区页面：
/// 全部歌单、全部榜单、歌单详情、榜单详情、艺人详情、专辑详情。
bool isLandscapeRailDiscoveryLocation(String location) {
  final path = Uri.tryParse(location)?.path ?? location;
  if (isPlaylistDetailLocation(path)) return true;
  if (path.startsWith('/discover/playlists/')) return true;
  if (path.startsWith('/discover/leaderboards/')) return true;
  if (path.startsWith('/discover/artists/')) return true;
  if (path.startsWith('/discover/albums/')) return true;
  return false;
}

/// 横屏左侧固定竖向迷你播放器启用范围：推荐、列表、设置以及设置下所有二级/三级页，
/// 以及全部歌单、全部榜单、歌单详情、榜单详情。
bool isLandscapeRailLocation(String location) {
  final path = Uri.tryParse(location)?.path ?? location;
  return path == '/' ||
      path == '/songs' ||
      path == '/settings' ||
      path.startsWith('/settings/') ||
      path == '/downloads' ||
      path == '/debug' ||
      isLandscapeRailDiscoveryLocation(path);
}

/// 横屏下隐藏底部迷你播放器的页面：全部歌单页、全部榜单页、
/// 歌单详情页、榜单详情页、艺人详情页、专辑详情页（这些页面已改用左侧轨道播放器）。
bool isLandscapeBottomMiniPlayerHidden(String location) {
  final path = Uri.tryParse(location)?.path ?? location;
  if (path.startsWith('/discover/playlists/')) return true;
  if (path.startsWith('/discover/leaderboards/')) return true;
  if (path.startsWith('/discover/artists/')) return true;
  if (path.startsWith('/discover/albums/')) return true;
  // 本地歌单详情 `/playlists/:id`；`/playlists` 列表与导入页不算。
  return path.startsWith('/playlists/') && path != '/playlists/import';
}

/// 设置页子页面：一级 `/settings` 之外的设置下属页面（含三级页与调试日志）。
bool isSettingsSubLocation(String location) {
  final path = Uri.tryParse(location)?.path ?? location;
  return path.startsWith('/settings/') ||
      path == '/debug' ||
      path == '/downloads';
}

/// 顶部导航条渐隐遮罩所用的页面底色：设置一级与二级页面统一为页面底色。
Color shellPageBackgroundForLocation(BuildContext context, String location) =>
    Theme.of(context).scaffoldBackgroundColor;

/// 跨 tab 切换时随 `context.go` 传入的路由 extra。目标 tab 记住的可能是
/// 发现区详情页，这时它是被「切回」而不是被打开，页面应直接出现、不播放
/// 进场动画。保留的栏目通过 goBranch 切换时不需要这个标记。
class ShellTabSwitch {
  const ShellTabSwitch();
}

/// 左右滑动切页（[TabSwipeArea]）正在接管过渡时为 true。
///
/// 分支容器默认会给切页加淡入/缩放过渡：拖动时它会让「被推入的页面」先
/// 是半透明，放弃拖动时来源页又要重新淡入，而截图一撤就露出还没淡入完的
/// 页面，看起来像「闪一下再跳回去」。滑动期间把它置为 true，分支切换改成
/// 瞬时到位，整页位移完全由滑动组件负责，推回也就成了连续的推动动画。
final ValueNotifier<bool> tabSwipeMotionOverride = ValueNotifier<bool>(false);

String normalizedPlayerReturnLocation(String primary, String fallback) {
  if (isPlayerReturnLocation(primary)) return primary;
  if (isPlayerReturnLocation(fallback)) return fallback;
  return '/songs';
}

bool isPlayerReturnLocation(String location) {
  final uri = Uri.tryParse(location);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return false;
  final path = uri.path;
  if (isDiscoveryLocation(path)) return true;
  if (isPlaylistLocation(path)) return true;
  if (SettingsSection.fromLocation(path) != null) return true;
  return switch (path) {
    '/' ||
    '/downloads' ||
    '/songs' ||
    '/songs/search' ||
    '/settings' ||
    '/settings/sources' ||
    '/settings/lan-import' ||
    '/settings/download-history' ||
    '/settings/equalizer' ||
    '/debug' => true,
    _ => false,
  };
}
