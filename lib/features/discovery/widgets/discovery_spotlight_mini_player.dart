import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/app_motion.dart';
import '../../player/lyric_parser.dart';
import '../../player/player_controller.dart';
import '../../player/widgets/player_palette.dart';
import '../../player/widgets/lyric_motion.dart';
import '../../player/widgets/spinning_cover_art.dart';
import '../../search/search_controller.dart';
import '../../shell/player_transition.dart';
import '../../shell/shell_navigation.dart';
import '../../shell/widgets/portrait_top_nav.dart';
import '../../../core/ui/app_corner.dart';
import '../../../core/ui/discovery_focus.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/app_glass_surface.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import '../../../theme/app_typography.dart';

/// 横屏推荐页最左侧两列的竖向迷你播放器（宽度等于两列格子加列间距）：
/// 从上到下依次为专辑图、歌名、歌手名、迷你歌词栏（按剩余高度自适应行数）、
/// 进度条、上一首/播放/下一首；进度条与播放按键跟随卡片下边界排布。
class DiscoverySpotlightMiniPlayer extends ConsumerWidget {
  const DiscoverySpotlightMiniPlayer({super.key});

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
    // 封面上键回到顶部导航条里当前页面对应的按钮。
    final location = GoRouterState.of(context).uri.toString();
    final searchActive = ref.watch(
      searchControllerProvider.select((s) => s.isSearchActive),
    );
    final navNode = portraitTabFocusNode(
      portraitTabFor(location: location, searchActive: searchActive),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : width * 2.4;
        // 横屏基准网格 6 列，本卡片占 2 列（比单列宽约 1.7 倍）：
        // 宽卡片按比例放大封面、字号和按键，窄卡片保持原来的紧凑尺寸。
        final roomy = width >= 200;
        final pad = roomy ? 16.0 : 12.0;
        final coverSize = math.max(
          64.0,
          math.min(width - pad * 2, height * 0.34),
        );

        final coverPlaceholder = ColoredBox(
          color: scheme.surfaceContainerHighest,
          child: Center(
            child: Icon(
              Icons.album_rounded,
              size: math.max(22, coverSize * 0.34),
              color: scheme.onSurfaceVariant,
            ),
          ),
        );
        void openFullPlayer() {
          openPlayer(
            context,
            returnLocation: GoRouterState.of(context).uri.toString(),
          );
        }

        // 遥控器：横屏迷你播放器的专辑封面可被方向键选中，确认键打开播放页。
        final cover = TvButtonFocus(
          onPressed: openFullPlayer,
          focusNode: railMiniCoverFocus,
          focusTargets: {
            LogicalKeyboardKey.arrowUp: navNode,
            LogicalKeyboardKey.arrowDown: railMiniProgressFocus,
          },
          debugLabel: 'rail-mini-player-cover',
          borderRadius: BorderRadius.circular(appRectRadius),
          borderPadding: 2,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: openFullPlayer,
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

        // 与竖屏迷你播放器一致的按钮尺寸与间距；占 2 列时按比例放大，
        // 卡片较窄时等比缩小，保证 3 个按钮之间始终留出清晰间隔且不溢出。
        final baseSkipSize = roomy ? 38.0 : 34.0;
        final basePlaySize = roomy ? 46.0 : 40.0;
        final innerWidth = math.max(0.0, width - pad * 2);
        final gap = roomy
            ? 12.0
            : innerWidth < baseSkipSize * 2 + basePlaySize + 8
            ? 3.0
            : 4.0;
        final buttonScale = math.min(
          1.0,
          math.max(
            0.0,
            (innerWidth - gap * 2) / (baseSkipSize * 2 + basePlaySize),
          ),
        );
        final skipSize = baseSkipSize * buttonScale;
        final playSize = basePlaySize * buttonScale;
        final skipIconSize = ((roomy ? 25.0 : 23.0) * buttonScale)
            .clamp(14.0, 25.0)
            .toDouble();
        final playIconSize = ((roomy ? 30.0 : 28.0) * buttonScale)
            .clamp(16.0, 30.0)
            .toDouble();
        final Widget playIcon;
        // 与详情页「收藏歌单」胶囊同一套前景色。
        final playFg = scheme.onSurface.withValues(
          alpha: canControl ? 1 : 0.42,
        );
        if (vm.loading || vm.buffering) {
          playIcon = SizedBox.square(
            dimension: ((roomy ? 20.0 : 18.0) * buttonScale)
                .clamp(12.0, 20.0)
                .toDouble(),
            child: CircularProgressIndicator(strokeWidth: 2.4, color: playFg),
          );
        } else {
          playIcon = Icon(
            vm.ended
                ? Icons.replay_rounded
                : vm.playing
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded,
            size: playIconSize,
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
          // 圆形控制按钮：遥控器选中画圆形高亮框，确认键触发；上键到进度条。
          // 左键在按钮行内回退，右键依次前进；最右侧下一首的右键与
          // 专辑封面一致，返回右侧内容区；下键留在当前按钮上。
          final targets = <LogicalKeyboardKey, FocusNode>{
            LogicalKeyboardKey.arrowUp: railMiniProgressFocus,
            LogicalKeyboardKey.arrowDown: focusNode,
          };
          if (identical(focusNode, railMiniPrevFocus)) {
            targets[LogicalKeyboardKey.arrowLeft] = railMiniPrevFocus;
            targets[LogicalKeyboardKey.arrowRight] = railMiniPlayFocus;
          } else if (identical(focusNode, railMiniPlayFocus)) {
            targets[LogicalKeyboardKey.arrowLeft] = railMiniPrevFocus;
            targets[LogicalKeyboardKey.arrowRight] = railMiniNextFocus;
          } else if (identical(focusNode, railMiniNextFocus)) {
            targets[LogicalKeyboardKey.arrowLeft] = railMiniPlayFocus;
            // 不拦截右键：与专辑封面一致，交给壳层返回右侧内容区。
          }
          return TvButtonFocus(
            onPressed: onTap,
            focusNode: focusNode,
            focusable: true,
            focusTargets: targets,
            borderRadius: BorderRadius.circular(size),
            borderPadding: 2,
            child: Tooltip(message: tooltip, child: button),
          );
        }

        final content = Padding(
          padding: EdgeInsets.fromLTRB(pad, 16, pad, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: cover),
              SizedBox(height: roomy ? 14 : 16),
              Text(
                track?.title ?? '暂无播放',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: track == null
                      ? scheme.onSurfaceVariant.withValues(alpha: 0.72)
                      : scheme.onSurface,
                  fontSize: roomy ? AppFontSize.title : AppFontSize.body,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 3),
              Text(
                track == null || track.artist.trim().isEmpty
                    ? ' '
                    : track.artist.trim(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: roomy ? AppFontSize.body : AppFontSize.caption,
                  fontWeight: FontWeight.w400,
                  height: 1.25,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              // 歌手名与进度条之间的剩余高度：空间够时显示迷你歌词栏。
              // 行数按可用高度吸附到 0 / 2 / 4 / 6 行，具体规则见 _RailMiniLyrics。
              Expanded(
                child: Padding(
                  // 与进度条之间留一点呼吸距离。
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: openFullPlayer,
                    child: const _RailMiniLyrics(),
                  ),
                ),
              ),
              _SpotlightProgress(colorScheme: scheme),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  circleButton(
                    size: skipSize,
                    focusNode: railMiniPrevFocus,
                    tooltip: '上一首',
                    onTap: canControl && vm.canPrev
                        ? controller.playPrevious
                        : null,
                    color: capsuleControlFill(context),
                    side: miniPlayerSurfaceBorder(context),
                    child: Icon(
                      Icons.skip_previous_rounded,
                      size: skipIconSize,
                      color: scheme.onSurface.withValues(
                        alpha: canControl && vm.canPrev ? 0.9 : 0.35,
                      ),
                    ),
                  ),
                  SizedBox(width: gap),
                  circleButton(
                    size: playSize,
                    focusNode: railMiniPlayFocus,
                    tooltip: vm.ended
                        ? '重播'
                        : vm.playing
                        ? '暂停'
                        : '播放',
                    onTap: canControl
                        ? (vm.ended ? controller.replay : controller.toggle)
                        : null,
                    color: capsuleControlFill(context),
                    side: miniPlayerSurfaceBorder(context),
                    child: playIcon,
                  ),
                  SizedBox(width: gap),
                  circleButton(
                    size: skipSize,
                    focusNode: railMiniNextFocus,
                    tooltip: '下一首',
                    onTap: canControl && vm.canNext
                        ? controller.playNext
                        : null,
                    color: capsuleControlFill(context),
                    side: miniPlayerSurfaceBorder(context),
                    child: Icon(
                      Icons.skip_next_rounded,
                      size: skipIconSize,
                      color: scheme.onSurface.withValues(
                        alpha: canControl && vm.canNext ? 0.9 : 0.35,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

        final card = appLiquidGlassEnabled(context)
            ? appLiveGlassSurface(
                context,
                borderRadius: BorderRadius.circular(appRectRadius),
                child: SizedBox(width: width, height: height, child: content),
              )
            : Container(
                width: width,
                height: height,
                decoration: BoxDecoration(
                  color: miniPlayerSurfaceFill(context),
                  borderRadius: BorderRadius.circular(appRectRadius),
                  border: Border.fromBorderSide(
                    miniPlayerSurfaceBorder(context),
                  ),
                ),
                child: content,
              );
        final transition = PlayerTransitionScope.maybeOf(context);
        return RepaintBoundary(
          key: transition?.surfaceKey,
          child: transition == null
              ? card
              : AnimatedBuilder(
                  animation: transition.progress,
                  builder: (context, child) {
                    final p = transition.progress.value
                        .clamp(0.0, 1.0)
                        .toDouble();
                    return Opacity(
                      opacity: 1 - PlayerMotion.interval(p, 0, 0.20),
                      // 与竖屏迷你播放器保持同一套切换动画：随播放页表面
                      // 展开/收起同步上移并淡出，或回落并淡入。
                      child: Transform.translate(
                        offset: Offset(0, -p * (transition.travel)),
                        child: child,
                      ),
                    );
                  },
                  child: card,
                ),
        );
      },
    );
  }
}

/// 横屏竖向迷你播放器里的迷你歌词栏。
///
/// 字号固定 14，单条歌词超宽时自动换行、绝不省略。可用高度按整行数
/// 强制吸附到 0 / 2 / 4 / 6 行（最多 6 行）：
/// - 0 行：连 1 句完整歌词都放不下，不显示迷你歌词；
/// - 2 行：只显示当前高亮这一句；单行放得下就在 2 行区域内上下居中，
///   放不下（换行）就占满 2 行高亮显示；
/// - 4 行：高亮句落在第 2 行（换行时占第 2、3 行），上 1 行是前行、下 2 行是后行；
/// - 6 行：高亮句落在第 3 行（换行时占第 3、4 行），上 2 行是前行、下 2 行是后行。
/// 4 / 6 行模式切句时以 380ms 平滑动效滚动，高亮行首行顶边始终对齐锚点。
class _RailMiniLyrics extends ConsumerStatefulWidget {
  const _RailMiniLyrics();

  @override
  ConsumerState<_RailMiniLyrics> createState() => _RailMiniLyricsState();
}

class _RailMiniLyricsState extends ConsumerState<_RailMiniLyrics> {
  static const double _fontSize = AppFontSize.body;
  static const double _heightFactor = 1.3;
  static const Duration _scrollDuration = Duration(milliseconds: 380);
  static const int _maxRows = 6;

  final _controller = ScrollController();
  int _scrollGeneration = 0;

  KaraokeLyrics? _lyrics;
  List<double> _heights = const [];
  List<double> _prefix = const [];
  double _measuredWidth = -1;
  double _measuredScale = -1;

  // 当前布局参数：build 时写入，postFrame 定位滚动位置时读取。
  double _anchorTop = 0;
  double _pad = 0;

  int _lastActiveIndex = -1;
  double _lastScheduledWidth = -1;
  int _lastRows = -1;
  double _lastAnchorTop = -1;
  double _lastLineHeight = -1;
  KaraokeLyrics? _lastScheduledLyrics;

  @override
  void dispose() {
    _scrollGeneration++;
    _controller.dispose();
    super.dispose();
  }

  TextStyle _style(Color color, FontWeight weight) => TextStyle(
    color: color,
    fontFamilyFallback: kPlayerFontFallback,
    fontSize: _fontSize,
    fontWeight: weight,
    height: _heightFactor,
  );

  double _measureTextHeight(
    String text,
    TextStyle style,
    double width,
    TextScaler textScaler,
    TextDirection direction,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: direction,
      textScaler: textScaler,
      maxLines: null,
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  /// 逐行量出换行后的真实高度（同一样式、同一宽度）。
  void _measure(double width, TextScaler textScaler, TextDirection direction) {
    final lyrics = ref.read(playerControllerProvider).lyrics;
    final scale = textScaler.scale(1);
    if (identical(_lyrics, lyrics) &&
        _measuredWidth == width &&
        _measuredScale == scale) {
      return;
    }
    final style = _style(const Color(0xFFFFFFFF), FontWeight.w400);
    final heights = <double>[];
    final prefix = <double>[];
    var total = 0.0;
    for (final line in lyrics.lines) {
      final height = _measureTextHeight(
        line.text,
        style,
        width,
        textScaler,
        direction,
      );
      prefix.add(total);
      heights.add(height);
      total += height;
    }
    _heights = heights;
    _prefix = prefix;
    _lyrics = lyrics;
    _measuredWidth = width;
    _measuredScale = scale;
  }

  /// 高亮行首行顶边对齐到锚点：4 行模式锚点为第 2 行顶边，6 行模式为第 3 行。
  void _schedulePosition({required bool animate}) {
    final generation = ++_scrollGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _scrollGeneration) return;
      if (!_controller.hasClients) return;
      final state = ref.read(playerControllerProvider);
      final index = state.lyricLoading || state.lyrics.isEmpty
          ? -1
          : state.lyrics.activeIndex(state.position);
      if (index < 0 || index >= _prefix.length) return;
      final position = _controller.position;
      final target = _pad + _prefix[index] - _anchorTop;
      final offset = target.clamp(0.0, position.maxScrollExtent);
      final instant = !animate || lyricMotionDisabled(context);
      if (instant) {
        _controller.jumpTo(offset);
        return;
      }
      unawaited(
        _controller.animateTo(
          offset,
          duration: _scrollDuration,
          curve: AppMotion.emphasized,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final vm = ref.watch(
      playerControllerProvider.select(
        (s) => (
          lyrics: s.lyrics,
          activeIndex: s.lyricLoading || s.lyrics.isEmpty
              ? -1
              : s.lyrics.activeIndex(s.position),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (vm.activeIndex < 0 || vm.lyrics.isEmpty) {
          return const SizedBox.shrink();
        }
        final textScaler = MediaQuery.textScalerOf(context);
        final direction = Directionality.of(context);
        final lineHeight = textScaler.scale(_fontSize) * _heightFactor;
        // 按可用高度能容纳的整行数强制吸附到 0 / 2 / 4 / 6 行。
        final capacity = constraints.maxHeight <= 0
            ? 0
            : (constraints.maxHeight / lineHeight).floor();
        final rows = capacity < 2 ? 0 : math.min(_maxRows, (capacity ~/ 2) * 2);
        if (rows == 0) return const SizedBox.shrink();

        final width = math.max(1.0, constraints.maxWidth);
        _measure(width, textScaler, direction);
        final lines = vm.lyrics.lines;
        final activeIndex = vm.activeIndex.clamp(0, lines.length - 1);
        final activeStyle = _style(scheme.onSurface, FontWeight.w600);
        // 高亮句按高亮字重实测：超过 1 行即换行显示，最多占 2 行。
        final activeHeight = _measureTextHeight(
          lines[activeIndex].text,
          activeStyle,
          width,
          textScaler,
          direction,
        );
        final wrapped = activeHeight > lineHeight + 0.5;
        final displayHeight = wrapped
            ? math.min(activeHeight, lineHeight * 2)
            : lineHeight;

        if (rows == 2) {
          // 2 行模式只显示高亮这一句：单行放得下就上下居中，超出行高则占满 2 行。
          return Align(
            alignment: Alignment.center,
            child: SizedBox(
              height: lineHeight * 2,
              width: double.infinity,
              child: Align(
                alignment: wrapped ? Alignment.topCenter : Alignment.center,
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    lines[activeIndex].text,
                    key: const ValueKey('rail-mini-lyrics-single'),
                    softWrap: true,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: activeStyle,
                  ),
                ),
              ),
            ),
          );
        }

        // 4 行模式锚点为第 2 行顶边；6 行模式为第 3 行顶边。
        final anchorTop = (rows ~/ 2 - 1) * lineHeight;
        _anchorTop = anchorTop;
        _pad = lineHeight * rows;
        _maybeSchedule(activeIndex, width, rows, anchorTop, lineHeight);
        return Align(
          alignment: Alignment.center,
          child: SizedBox(
            height: lineHeight * rows,
            width: double.infinity,
            child: ClipRect(
              child: ListView.builder(
                key: const ValueKey('rail-mini-lyrics-scroll'),
                controller: _controller,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.symmetric(vertical: _pad),
                itemCount: lines.length,
                itemExtentBuilder: (index, _) =>
                    index == activeIndex ? displayHeight : _heights[index],
                // ignore: deprecated_member_use
                cacheExtent: 0,
                itemBuilder: (context, index) {
                  final active = index == activeIndex;
                  final color = active
                      ? scheme.onSurface
                      : scheme.onSurfaceVariant.withValues(alpha: 0.72);
                  return SizedBox(
                    height: active ? displayHeight : _heights[index],
                    child: _RailMiniLyricLine(
                      index: index,
                      text: lines[index].text,
                      style: _style(
                        color,
                        active ? FontWeight.w600 : FontWeight.w400,
                      ),
                      maxLines: active ? 2 : null,
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  /// 只在「高亮行变化」或「布局变化（宽度 / 行数 / 锚点 / 字号 / 歌词）」
  /// 时重新对齐，普通重建不触发滚动。
  void _maybeSchedule(
    int activeIndex,
    double width,
    int rows,
    double anchorTop,
    double lineHeight,
  ) {
    final activeChanged = activeIndex != _lastActiveIndex;
    final layoutChanged =
        width != _lastScheduledWidth ||
        rows != _lastRows ||
        anchorTop != _lastAnchorTop ||
        lineHeight != _lastLineHeight ||
        !identical(_lyrics, _lastScheduledLyrics);
    _lastActiveIndex = activeIndex;
    _lastScheduledWidth = width;
    _lastRows = rows;
    _lastAnchorTop = anchorTop;
    _lastLineHeight = lineHeight;
    _lastScheduledLyrics = _lyrics;
    if (!activeChanged && !layoutChanged) return;
    _schedulePosition(animate: activeChanged && !layoutChanged);
  }
}

/// 单行迷你歌词：超宽自动换行，不省略。
class _RailMiniLyricLine extends StatelessWidget {
  const _RailMiniLyricLine({
    required this.index,
    required this.text,
    required this.style,
    this.maxLines,
  });

  final int index;
  final String text;
  final TextStyle style;

  /// 高亮行最多占两行，超出部分省略；普通行不限制行数。
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.center,
      child: SizedBox(
        width: double.infinity,
        child: Text(
          text,
          key: ValueKey('rail-mini-lyric-line-$index'),
          softWrap: true,
          maxLines: maxLines,
          overflow: maxLines == null ? null : TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: style,
        ),
      ),
    );
  }
}

class _SpotlightProgress extends ConsumerWidget {
  const _SpotlightProgress({required this.colorScheme});

  final ColorScheme colorScheme;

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
    final timeStyle = TextStyle(
      color: colorScheme.onSurfaceVariant.withValues(alpha: 0.85),
      fontSize: AppFontSize.caption,
      fontWeight: FontWeight.w400,
      height: 1.1,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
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

    // 遥控器：横屏迷你播放器进度条可获得焦点，左右键调进度，不响应确认键。
    // 焦点框只包住进度条本身，左右两侧的时间文字不纳入焦点范围。
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FocusableTap(
          focusable: true,
          enableActivate: false,
          onTap: null,
          focusNode: railMiniProgressFocus,
          debugLabel: 'rail-mini-progress',
          borderRadius: BorderRadius.circular(kPillCornerRadius),
          borderPadding: 3,
          // 遥控器左右键都用于快退/快进，由本控件消费，焦点不会移出进度条；
          // 只有上下键会离开进度条（上=封面、下=播放/暂停）。
          keyActions: {
            LogicalKeyboardKey.arrowLeft: () => seekBy(-1),
            LogicalKeyboardKey.arrowRight: () => seekBy(1),
            LogicalKeyboardKey.arrowUp: () => railMiniCoverFocus.requestFocus(),
            LogicalKeyboardKey.arrowDown: () =>
                railMiniPlayFocus.requestFocus(),
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(kPillCornerRadius),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 3.5,
                backgroundColor: colorScheme.onSurface.withValues(alpha: 0.14),
                valueColor: AlwaysStoppedAnimation(
                  colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(_formatDuration(data.position), style: timeStyle),
            const Spacer(),
            Text(_formatDuration(data.duration), style: timeStyle),
          ],
        ),
      ],
    );
  }
}

String _formatDuration(Duration duration) {
  final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}
