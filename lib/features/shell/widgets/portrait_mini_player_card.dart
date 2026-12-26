import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../player/player_controller.dart';
import '../../player/widgets/spinning_cover_art.dart';
import '../player_transition.dart';
import '../../../core/ui/app_corner.dart';
import '../../../core/ui/discovery_focus.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/app_glass_surface.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import '../../../theme/app_typography.dart';

/// 竖屏底部的迷你播放器卡片：沿用横屏竖向迷你播放器的圆角卡片风格
/// （表面色背景、细描边），从左到右为专辑图、歌名/歌手/进度条、
/// 上一首/播放/下一首；专辑图形状跟随播放页专辑图设置。
class PortraitMiniPlayerCard extends ConsumerWidget {
  const PortraitMiniPlayerCard({
    super.key,
    required this.width,
    required this.height,
    required this.onOpenPlayer,
  });

  final double width;
  final double height;
  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final vm = ref.watch(
      playerControllerProvider.select(
        (s) => (
          track: s.track,
          playing: s.playing,
          loading: s.loading,
          buffering: s.buffering,
          ended: s.processingState == PlayerProcessingState.completed,
          canPrev: s.canPlayPrevious,
          canNext: s.canPlayNext,
        ),
      ),
    );
    final controller = ref.read(playerControllerProvider.notifier);
    final track = vm.track;
    final canControl = track != null && !vm.loading;
    final compact = width < 300;
    final coverSize = math.min(height - 12, compact ? 38.0 : 46.0);
    final skipSize = compact ? 30.0 : 34.0;
    final playSize = compact ? 36.0 : 40.0;

    final coverPlaceholder = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.album_rounded,
          size: math.max(16, coverSize * 0.42),
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
    // 遥控器：迷你播放器的专辑封面可被方向键选中，确认键打开播放页。
    final cover = TvButtonFocus(
      onPressed: onOpenPlayer,
      debugLabel: 'portrait-mini-player-cover',
      borderRadius: BorderRadius.circular(appRectRadius),
      borderPadding: 2,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onOpenPlayer,
        child: Tooltip(
          message: '打开播放页',
          child: SizedBox.square(
            dimension: coverSize,
            child: track == null
                ? coverPlaceholder
                : PlayerCoverAnchor(
                    expanded: false,
                    child: SpinningCoverArt(
                      track: track,
                      size: coverSize,
                      placeholder: coverPlaceholder,
                    ),
                  ),
          ),
        ),
      ),
    );

    final Widget playIcon;
    // 与详情页「收藏歌单」胶囊同一套前景色。
    final playFg = scheme.onSurface.withValues(alpha: canControl ? 1 : 0.42);
    if (vm.loading || vm.buffering) {
      playIcon = SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(strokeWidth: 2.2, color: playFg),
      );
    } else {
      playIcon = Icon(
        vm.ended
            ? Icons.replay_rounded
            : vm.playing
            ? Icons.pause_rounded
            : Icons.play_arrow_rounded,
        size: compact ? 20 : 23,
        color: playFg,
      );
    }

    Widget circleButton({
      required double size,
      required Widget child,
      required VoidCallback? onTap,
      required String tooltip,
      required FocusNode focusNode,
      Color? color,
      BorderSide? side,
    }) {
      final enabled = onTap != null;
      final glass = appLiquidGlassEnabled(context);
      Widget button = Material(
        color: glass
            ? Colors.transparent
            : enabled
            ? (color ?? scheme.onSurface.withValues(alpha: 0.10))
            : (color ??
                  scheme.onSurface
                      .withValues(alpha: 0.05)
                      .withValues(alpha: 0.35)),
        shape: CircleBorder(
          side: glass ? BorderSide.none : (side ?? BorderSide.none),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox.square(
            dimension: size,
            child: Center(child: child),
          ),
        ),
      );
      if (glass) {
        button = appLiveGlassSurface(
          context,
          borderRadius: BorderRadius.circular(size / 2),
          child: button,
        );
      }
      // 圆形控制按钮：遥控器选中画圆形高亮框，确认键触发；
      // 左右键在上一首/播放暂停/下一首之间顺序移动，行首/行尾不向外逃逸，
      // 下键留在当前按钮上，焦点不能飞出迷你播放器控制区。
      final targets = <LogicalKeyboardKey, FocusNode>{
        LogicalKeyboardKey.arrowDown: focusNode,
      };
      if (identical(focusNode, portraitMiniPrevFocus)) {
        targets[LogicalKeyboardKey.arrowLeft] = portraitMiniPrevFocus;
        targets[LogicalKeyboardKey.arrowRight] = portraitMiniPlayFocus;
      } else if (identical(focusNode, portraitMiniPlayFocus)) {
        targets[LogicalKeyboardKey.arrowLeft] = portraitMiniPrevFocus;
        targets[LogicalKeyboardKey.arrowRight] = portraitMiniNextFocus;
      } else if (identical(focusNode, portraitMiniNextFocus)) {
        targets[LogicalKeyboardKey.arrowLeft] = portraitMiniPlayFocus;
        targets[LogicalKeyboardKey.arrowRight] = portraitMiniNextFocus;
      }
      return TvButtonFocus(
        onPressed: onTap,
        focusNode: focusNode,
        focusTargets: targets,
        borderRadius: BorderRadius.circular(size),
        borderPadding: 2,
        child: Tooltip(message: tooltip, child: button),
      );
    }

    final labels = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpenPlayer,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            track?.title ?? '暂无播放',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: track == null
                  ? scheme.onSurfaceVariant.withValues(alpha: 0.72)
                  : scheme.onSurface,
              fontSize: AppFontSize.body,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            track == null || track.artist.trim().isEmpty
                ? ' '
                : track.artist.trim(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: AppFontSize.caption,
              fontWeight: FontWeight.w400,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 5),
          const _PortraitMiniProgress(),
        ],
      ),
    );

    final body = Padding(
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
      child: Row(
        children: [
          cover,
          SizedBox(width: compact ? 8 : 10),
          Expanded(child: labels),
          const SizedBox(width: 5),
          circleButton(
            size: skipSize,
            tooltip: '上一首',
            focusNode: portraitMiniPrevFocus,
            onTap: canControl && vm.canPrev ? controller.playPrevious : null,
            color: capsuleControlFill(context),
            side: miniPlayerSurfaceBorder(context),
            child: Icon(
              Icons.skip_previous_rounded,
              size: compact ? 18 : 20,
              color: scheme.onSurface.withValues(
                alpha: canControl && vm.canPrev ? 0.9 : 0.35,
              ),
            ),
          ),
          SizedBox(width: compact ? 3 : 4),
          circleButton(
            size: playSize,
            tooltip: vm.ended
                ? '重播'
                : vm.playing
                ? '暂停'
                : '播放',
            focusNode: portraitMiniPlayFocus,
            onTap: canControl
                ? (vm.ended ? controller.replay : controller.toggle)
                : null,
            color: capsuleControlFill(context),
            side: miniPlayerSurfaceBorder(context),
            child: playIcon,
          ),
          SizedBox(width: compact ? 3 : 4),
          circleButton(
            size: skipSize,
            tooltip: '下一首',
            focusNode: portraitMiniNextFocus,
            onTap: canControl && vm.canNext ? controller.playNext : null,
            color: capsuleControlFill(context),
            side: miniPlayerSurfaceBorder(context),
            child: Icon(
              Icons.skip_next_rounded,
              size: compact ? 18 : 20,
              color: scheme.onSurface.withValues(
                alpha: canControl && vm.canNext ? 0.9 : 0.35,
              ),
            ),
          ),
        ],
      ),
    );
    final card = appLiquidGlassEnabled(context)
        ? appLiveGlassSurface(
            context,
            borderRadius: BorderRadius.circular(appRectRadius),
            child: SizedBox(width: width, height: height, child: body),
          )
        : Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              color: miniPlayerSurfaceFill(context),
              borderRadius: BorderRadius.circular(appRectRadius),
              border: Border.fromBorderSide(miniPlayerSurfaceBorder(context)),
            ),
            child: body,
          );

    final transition = PlayerTransitionScope.maybeOf(context);
    return RepaintBoundary(
      key: transition?.surfaceKey,
      child: transition == null
          ? card
          : AnimatedBuilder(
              animation: transition.progress,
              builder: (context, child) {
                final p = transition.progress.value.clamp(0.0, 1.0).toDouble();
                return Opacity(
                  opacity: 1 - PlayerMotion.interval(p, 0, 0.20),
                  child: Transform.translate(
                    offset: Offset(0, -p * (transition.travel)),
                    child: child,
                  ),
                );
              },
              child: card,
            ),
    );
  }
}

class _PortraitMiniProgress extends ConsumerWidget {
  const _PortraitMiniProgress();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(
      playerControllerProvider.select(
        (s) => (position: s.position, duration: s.duration),
      ),
    );
    final totalMs = data.duration.inMilliseconds;
    final progress = totalMs > 0
        ? (data.position.inMilliseconds / totalMs).clamp(0.0, 1.0).toDouble()
        : 0.0;
    final scheme = Theme.of(context).colorScheme;
    final totalMsDouble = totalMs.toDouble();
    void seekBy(int direction) {
      if (totalMs <= 0) return;
      // 与播放页进度条一致：每次调整曲目时长的 5%（至少 1 秒）。
      final stepMs = math.max(1000.0, totalMs / 20);
      final base = data.position.inMilliseconds.toDouble();
      final target = (base + direction * stepMs).clamp(0.0, totalMsDouble);
      unawaited(
        ref
            .read(playerControllerProvider.notifier)
            .seek(Duration(milliseconds: target.round())),
      );
    }

    // 遥控器：进度条可获得焦点，左右键调进度，不响应确认键。
    return FocusableTap(
      focusable: true,
      enableActivate: false,
      onTap: null,
      debugLabel: 'portrait-mini-progress',
      borderRadius: BorderRadius.circular(kPillCornerRadius),
      borderPadding: 3,
      keyActions: {
        LogicalKeyboardKey.arrowLeft: () => seekBy(-1),
        LogicalKeyboardKey.arrowRight: () => seekBy(1),
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kPillCornerRadius),
        child: LinearProgressIndicator(
          value: progress,
          minHeight: 3,
          backgroundColor: scheme.onSurface.withValues(alpha: 0.14),
          valueColor: AlwaysStoppedAnimation(scheme.onSurfaceVariant),
        ),
      ),
    );
  }
}
