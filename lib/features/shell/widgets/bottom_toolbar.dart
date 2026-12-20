import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/app_motion.dart';
import '../../player/player_controller.dart';
import '../../playlists/playlist_detail_toolbar_state.dart';
import '../../songs/songs_toolbar_state.dart';
import '../player_pull_scope.dart';
import '../shell_navigation.dart';
import '../shell_route_utils.dart';
import '../shell_toolbar_visibility.dart';
import 'portrait_mini_player_card.dart';
import 'toolbar_metrics.dart';

/// 底部悬浮迷你播放器（竖屏/非推荐横屏）：旧的胶囊导航栏与胶囊播放器
/// 已整体移除，这里只保留一张与横屏竖向迷你播放器同风格的圆角卡片。
class BottomToolbar extends ConsumerWidget {
  const BottomToolbar({
    super.key,
    required this.location,
    required this.routeLocation,
    required this.reveal,
    required this.travelExtent,
  });

  final String location;
  final String routeLocation;
  final Animation<double> reveal;
  final double travelExtent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shellVisible = ref.watch(shellToolbarVisibleProvider);
    final playerHasContent = ref.watch(
      playerControllerProvider.select(
        (state) => state.hasTrack || state.loading,
      ),
    );
    final songsBatchMode =
        isSongsLibraryLocation(location) &&
        ref.watch(songsToolbarStateProvider.select((state) => state.batchMode));
    final playlistBatchMode =
        isPlaylistDetailLocation(location) &&
        ref.watch(
          playlistDetailToolbarStateProvider.select((state) => state.batchMode),
        );
    // 横屏推荐、列表、设置及设置下所有二级/三级页的迷你播放器固定在左侧两列，
    // 底部不再显示；全部歌单/榜单、歌单/榜单详情、艺人详情等页面横屏下
    // 也不再显示底部迷你播放器。
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    if (landscape &&
        (isLandscapeRailLocation(location) ||
            isLandscapeBottomMiniPlayerHidden(location))) {
      return const SizedBox.shrink();
    }
    final visible =
        shellVisible &&
        !songsBatchMode &&
        !playlistBatchMode &&
        (location != '/player' || !playerHasContent);

    final toolbar = SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = toolbarHeightFor(context);
          final miniPlayer = SizedBox(
            width: constraints.maxWidth,
            height: height,
            child: PortraitMiniPlayerCard(
              width: constraints.maxWidth,
              height: height,
              onOpenPlayer: () =>
                  navigateShellTo(context, routeLocation, '/player'),
            ),
          );
          final pull = PlayerPullScope.maybeOf(context);
          return Center(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragStart: pull == null ? null : (_) => pull.onStart(),
              onVerticalDragUpdate: pull == null
                  ? null
                  : (details) => pull.onUpdate(details.delta.dy),
              onVerticalDragEnd: pull == null
                  ? null
                  : (details) =>
                        pull.onEnd(details.velocity.pixelsPerSecond.dy),
              onVerticalDragCancel: pull?.onCancel,
              child: miniPlayer,
            ),
          );
        },
      ),
    );

    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : const Offset(0, 1.25),
        duration: AppMotion.medium,
        curve: AppMotion.emphasized,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: AppMotion.short,
          curve: AppMotion.emphasized,
          child: AnimatedBuilder(
            animation: reveal,
            child: toolbar,
            builder: (context, child) {
              final progress = reveal.value.clamp(0.0, 1.0).toDouble();
              final opacity = toolbarOpacityFor(progress);
              final translated = Transform.translate(
                offset: Offset(0, (1 - progress) * travelExtent),
                child: child,
              );
              return IgnorePointer(
                ignoring: progress <= toolbarHitTestRevealThreshold,
                child: Opacity(opacity: opacity, child: translated),
              );
            },
          ),
        ),
      ),
    );
  }
}
