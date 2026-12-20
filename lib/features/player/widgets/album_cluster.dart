import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/settings_store.dart';
import '../../../core/ui/discovery_focus.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../shell/player_pull_scope.dart';
import '../../shell/player_transition.dart';
import '../player_controller.dart';
import 'mini_lyrics_panel.dart';
import 'player_palette.dart';
import 'player_cover_actions_sheet.dart';
import 'spinning_cover_art.dart';
import '../../../core/ui/app_corner.dart';

const double _miniLyricsBottomInset = 20;

class AlbumPage extends ConsumerWidget {
  const AlbumPage({
    super.key,
    this.wide = false,
    this.onOpenLyrics,
    this.wideBandTop,
    this.wideBandBottom,
    this.wideBandEnlarge = true,
  });

  final bool wide;
  final VoidCallback? onOpenLyrics;

  /// 横屏（平板/电视）：专辑图垂直居中区间的上边界（歌名歌手文字块下边界），
  /// 相对本组件顶部的偏移，可为负。
  final double? wideBandTop;

  /// 横屏（平板/电视）：专辑图垂直居中区间的下边界（进度条轨道上边界），
  /// 相对本组件底部的偏移，正数向下。
  final double? wideBandBottom;

  /// 平板横屏：居中后再放大 1.2 倍；电视只居中、不放大。
  final bool wideBandEnlarge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(
      playerControllerProvider.select(
        (state) => (
          track: state.track,
          miniLyricsReady: !state.lyricLoading && !state.lyrics.isEmpty,
        ),
      ),
    );
    final track = player.track;
    // 尽早预留迷你歌词区（歌词还没加载完也占位），避免歌词到达时专辑图位移。
    // 迷你歌词默认常开（已从设置项移出）。
    final reserveMiniLyrics = !wide && onOpenLyrics != null;
    final showMiniLyrics = reserveMiniLyrics && player.miniLyricsReady;
    // 竖屏专辑图下方固定让出迷你歌词区（宽度与专辑图一致，三行高度随字号变化），
    // 专辑图因此整体上移，中心点落在留白上方的可视区中央。
    // 区域高度按「3 行 × 最大档字号 × 各占 2 行」固定，换字号只改变字体，
    // 专辑图位置不动。
    final miniLyricsRegion = reserveMiniLyrics ? miniLyricsRegionHeight() : 0.0;
    final reservedBottom = reserveMiniLyrics
        ? miniLyricsRegion + _miniLyricsBottomInset * 2
        : 0.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        // 圆角正方形边长与圆形直径保持一致，切换形状时中心点不动。
        // 横屏大屏（电视/平板）：专辑图在歌名歌手与控制栏之间可占更大面积，
        // 上限提高到 560，配合下方 0.87 的高度占比约为原来的 1.5 倍。
        final maxCoverSize = wide ? 560.0 : 360.0;
        final verticalPadding = wide ? 8.0 : 12.0;
        // 专辑图必须完整落在可用高度内，不能被底部进度条/裁切边界截断。
        final maxByHeight = math.max(
          0.0,
          constraints.maxHeight - verticalPadding * 2 - 2 - reservedBottom,
        );
        final double resolvedCoverSize;
        if (wide) {
          final rawCoverSize = math.min(
            math.min(constraints.maxWidth * 0.84, constraints.maxHeight * 0.87),
            maxByHeight,
          );
          final minCoverSize = math.min(160.0, maxByHeight);
          resolvedCoverSize = rawCoverSize
              .clamp(minCoverSize, math.max(minCoverSize, maxCoverSize))
              .toDouble();
        } else {
          // 竖屏：边长只跟随宽度，屏幕变矮时只压缩专辑图上方空白，
          // 不缩图、不挤压下方进度条/迷你歌词，避免控件变形移位。
          // 迷你歌词区固定为 5 行最大字号，专辑图按剩余高度重新求边长。
          final widthBased = math.min(
            constraints.maxWidth * 0.86,
            maxCoverSize,
          );
          resolvedCoverSize = math.min(
            widthBased,
            math.max(140.0, maxByHeight),
          );
        }

        // 平板/电视横屏：专辑图大小由「歌手名下边界 ↔ 进度条上边界」之间
        // 余出来的空间决定（高度占满余量、上下各留 6；宽度不超过列宽 84%），
        // 并在该区间内垂直居中。
        final bandTop = wide ? wideBandTop : null;
        final bandBottom = wide ? wideBandBottom : null;
        final hasWideBand = bandTop != null && bandBottom != null;
        var coverSize = resolvedCoverSize;
        double? coverTop;
        if (hasWideBand) {
          final top = bandTop;
          final bottom = constraints.maxHeight + bandBottom;
          final usableHeight = math.max(0.0, (bottom - top) - 12);
          final widthLimit = constraints.maxWidth * 0.84;
          coverSize = math.min(usableHeight, widthLimit);
          coverTop = (top + bottom) / 2 - coverSize / 2;
        }

        Widget buildCover(double size) {
          final artwork = PlayerPullHandle(
            child: Semantics(
              label: '专辑封面',
              child: PlayerCoverAnchor(
                expanded: true,
                child: track == null
                    ? _LoadingAlbumArtwork(size: size)
                    : SpinningCoverArt(
                        track: track,
                        size: size,
                        placeholder: ColoredBox(
                          color: Colors.white.withValues(alpha: 0.34),
                          child: Center(
                            child: Icon(
                              Icons.album_rounded,
                              size: 56,
                              color: playerMuted(context),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          );
          // 横屏：专辑图不再是遥控器焦点（焦点只保留进度条与底部一行 7 键），
          // 歌曲选项/设置改由底部控制行的设置键打开。
          if (wide) {
            return SizedBox(width: size, height: size, child: artwork);
          }
          return SizedBox(
            width: size,
            height: size,
            // The tap recognizer coexists with the parent's vertical
            // pull recognizer, so dragging still dismisses the page.
            child: FocusableTap(
              // 遥控器：竖屏专辑图可被方向键选中，确认键打开当前歌曲菜单。
              borderRadius: BorderRadius.circular(appRectRadius),
              onTap: track == null
                  ? null
                  : () => unawaited(
                      showPlayerCoverActionsSheet(
                        context,
                        ref,
                        track: track,
                        wide: wide,
                      ),
                    ),
              debugLabel: playerAlbumCoverFocusKey,
              relayKey: playerAlbumCoverFocusKey,
              keyActions: {
                LogicalKeyboardKey.arrowUp: () =>
                    PlayerFocusRelay.focus(playerCoverActionsFocusKey),
                LogicalKeyboardKey.arrowDown: () =>
                    PlayerFocusRelay.focus(playerProgressFocusKey),
                LogicalKeyboardKey.arrowLeft: () {},
                LogicalKeyboardKey.arrowRight: () {},
              },
              child: artwork,
            ),
          );
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            if (hasWideBand)
              Positioned(
                left: 0,
                right: 0,
                top: coverTop!,
                height: coverSize,
                child: Center(child: buildCover(coverSize)),
              )
            else
              // 竖屏：让出底部迷你歌词区后贴底对齐，屏幕变矮时只压缩
              // 专辑图上方的空白。横屏：在标题与底部控制栏之间的剩余
              // 槽位里垂直居中，避免大屏电视上专辑图整体沉在下方。
              Padding(
                padding: EdgeInsets.only(bottom: reservedBottom),
                child: Align(
                  alignment: wide ? Alignment.center : Alignment.bottomCenter,
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: EdgeInsets.symmetric(vertical: wide ? 8 : 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [buildCover(resolvedCoverSize)],
                    ),
                  ),
                ),
              ),
            if (showMiniLyrics)
              // 区域高度固定（按最大字号预留），面板在其中上下居中，
              // 于是高亮行首行永远落在区域的上下中分线上。
              Positioned(
                left: 0,
                right: 0,
                bottom: _miniLyricsBottomInset,
                height: miniLyricsRegion,
                child: Center(
                  child: SizedBox(
                    // 显示区域与专辑图同宽。
                    width: resolvedCoverSize,
                    height: miniLyricsRegion,
                    child: MiniLyricsPanel(onOpenLyrics: onOpenLyrics!),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _LoadingAlbumArtwork extends ConsumerWidget {
  const _LoadingAlbumArtwork({required this.size});

  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final square = ref.watch(
      settingsProvider.select((settings) => settings.squareAlbumCoverEnabled),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.22),
        shape: square ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: square ? BorderRadius.circular(appRectRadius) : null,
      ),
      alignment: Alignment.center,
      child: CircularProgressIndicator(
        color: playerInk(context),
        strokeWidth: 3,
      ),
    );
  }
}
