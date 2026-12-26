import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/settings_store.dart';
import '../../../theme/app_motion.dart';
import '../lyric_parser.dart';
import '../player_controller.dart';
import 'player_palette.dart';
import 'lyric_motion.dart';
import '../../../core/ui/app_corner.dart';
import '../../../theme/app_typography.dart';

/// 迷你歌词字号由播放器设置里的「迷你歌词大小」单独控制（默认 20），
/// 不再跟随歌词正文字号；行高按固定比例随字号走。
const double _miniLyricLineHeightRatio = 1.45;

/// 迷你歌词区只预留 5 行文字高度：第 3 行即高亮行（换行成两行时第 3、4 行
/// 都是高亮行），上面 2 行是前行，下面 2 行是后行。
const int _miniLyricVisibleLineCount = 5;
const Duration _miniLyricScrollDuration = Duration(milliseconds: 380);

/// 视口内外的呼吸空间，避免文字贴住裁切边缘。
const double _miniLyricViewportBleed = 4;

/// 迷你歌词区固定高度：按最大档字号（24）预留 5 行文字位置（约 182dp）。
/// 换字号只改字体，专辑图与进度条位置不再动。
double miniLyricsRegionHeight() =>
    _miniLyricVisibleLineCount *
        kMiniLyricFontSizeMax *
        _miniLyricLineHeightRatio +
    _miniLyricViewportBleed * 2;

class MiniLyricsPanel extends ConsumerWidget {
  const MiniLyricsPanel({super.key, required this.onOpenLyrics});

  final VoidCallback onOpenLyrics;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vm = ref.watch(
      playerControllerProvider.select(
        (state) => (
          lyrics: state.lyrics,
          activeIndex: state.lyricLoading || state.lyrics.isEmpty
              ? -1
              : state.lyrics.activeIndex(state.position),
        ),
      ),
    );
    if (vm.activeIndex < 0 || vm.lyrics.isEmpty) {
      return const SizedBox.shrink();
    }
    // 迷你歌词跟随竖屏播放器的歌词字体粗细/大小设置。
    final typography = ref.watch(
      settingsProvider.select(
        (settings) => (
          weight: settings.lyricFontWeight,
          size: settings.miniLyricFontSize,
        ),
      ),
    );
    final fontSize = typography.size.clamp(
      kMiniLyricFontSizeMin,
      kMiniLyricFontSizeMax,
    );

    return appUnscaledText(
      context,
      child: Semantics(
        button: true,
        label: '打开歌词页面',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(appRectRadius),
          child: Material(
            key: const ValueKey('player-mini-lyrics-surface'),
            color: Colors.transparent,
            child: InkWell(
              key: const ValueKey('player-mini-lyrics'),
              onTap: onOpenLyrics,
              // 区域高度按最大字号预留、固定不动（专辑图不跟着字号跑）；
              // 真正可见的歌词窗口永远只有 5 行当前字号的高度，并硬裁切，
              // 多出来的前行/后行一律不显示。
              child: SizedBox(
                height: miniLyricsRegionHeight(),
                child: Center(
                  child: ClipRect(
                    child: SizedBox(
                      height:
                          _miniLyricVisibleLineCount *
                              fontSize *
                              _miniLyricLineHeightRatio +
                          _miniLyricViewportBleed * 2,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: _miniLyricViewportBleed,
                        ),
                        child: _MiniLyricsWindow(
                          lyrics: vm.lyrics,
                          activeIndex: vm.activeIndex,
                          fontWeight: typography.weight,
                          fontSize: fontSize,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 迷你歌词视口：高度固定（按最大字号预留），单条歌词允许换行、绝不截断，
/// 高亮那条的首行永远压在视口上下中分线上。行高随换行可变，所以按实测高度
/// 建可变行高的列表，滚动时保留 380ms 的平滑动画。
class _MiniLyricsWindow extends StatefulWidget {
  const _MiniLyricsWindow({
    required this.lyrics,
    required this.activeIndex,
    required this.fontWeight,
    required this.fontSize,
  });

  final KaraokeLyrics lyrics;
  final int activeIndex;
  final double fontWeight;
  final double fontSize;

  @override
  State<_MiniLyricsWindow> createState() => _MiniLyricsWindowState();
}

class _MiniLyricsWindowState extends State<_MiniLyricsWindow> {
  final _controller = ScrollController();
  int _scrollGeneration = 0;

  List<double> _heights = const [];
  List<double> _prefix = const [];
  KaraokeLyrics? _measuredLyrics;
  double _measuredWidth = -1;
  double _measuredFontSize = -1;
  double _measuredWeight = -1;
  double _measuredScale = -1;
  double _padTop = 0;

  double get _lineHeight => widget.fontSize * _miniLyricLineHeightRatio;

  @override
  void initState() {
    super.initState();
    _scheduleCenter(animate: false);
  }

  @override
  void didUpdateWidget(covariant _MiniLyricsWindow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final lyricsChanged = !identical(widget.lyrics, oldWidget.lyrics);
    if (lyricsChanged ||
        widget.fontSize != oldWidget.fontSize ||
        widget.fontWeight != oldWidget.fontWeight) {
      _scheduleCenter(animate: false);
      return;
    }
    if (widget.activeIndex != oldWidget.activeIndex) {
      _scheduleCenter(animate: true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleCenter(animate: false);
  }

  @override
  void dispose() {
    _scrollGeneration++;
    _controller.dispose();
    super.dispose();
  }

  TextStyle _lineStyle(BuildContext context, Color color, FontWeight weight) {
    return TextStyle(
      color: color,
      fontFamilyFallback: kPlayerFontFallback,
      fontSize: widget.fontSize,
      fontWeight: weight,
      fontVariations: [FontVariation.weight(widget.fontWeight)],
      height: _miniLyricLineHeightRatio,
    );
  }

  /// 逐行量出换行后的真实高度（同一样式、同一宽度），供可变行高列表使用。
  void _measure(BuildContext context, double width) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    if (identical(_measuredLyrics, widget.lyrics) &&
        _measuredWidth == width &&
        _measuredFontSize == widget.fontSize &&
        _measuredWeight == widget.fontWeight &&
        _measuredScale == scale) {
      return;
    }
    final weight = FontWeight(
      (widget.fontWeight.round() ~/ 100).clamp(1, 9) * 100,
    );
    final style = _lineStyle(context, const Color(0xFFFFFFFF), weight);
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final heights = <double>[];
    final prefix = <double>[];
    var total = 0.0;
    for (final line in widget.lyrics.lines) {
      final painter = TextPainter(
        text: TextSpan(text: line.text, style: style),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: null,
      )..layout(maxWidth: width);
      final height = painter.height;
      painter.dispose();
      prefix.add(total);
      heights.add(height);
      total += height;
    }
    _heights = heights;
    _prefix = prefix;
    _measuredLyrics = widget.lyrics;
    _measuredWidth = width;
    _measuredFontSize = widget.fontSize;
    _measuredWeight = widget.fontWeight;
    _measuredScale = scale;
  }

  /// 高亮行首行顶边 = 视口中线 - 半行高。
  void _scheduleCenter({required bool animate}) {
    final generation = ++_scrollGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _scrollGeneration) return;
      if (!_controller.hasClients) return;
      final index = widget.activeIndex;
      if (index < 0 || index >= _heights.length) return;
      final position = _controller.position;
      final lineHeight = _lineHeight;
      final target =
          _padTop +
          _prefix[index] -
          (position.viewportDimension / 2 - lineHeight / 2);
      final offset = target.clamp(0.0, position.maxScrollExtent);
      final instant = !animate || lyricMotionDisabled(context);
      if (instant) {
        _controller.jumpTo(offset);
        return;
      }
      unawaited(
        _controller.animateTo(
          offset,
          duration: _miniLyricScrollDuration,
          curve: AppMotion.emphasized,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lines = widget.lyrics.lines;
    final weight = FontWeight(
      (widget.fontWeight.round() ~/ 100).clamp(1, 9) * 100,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(1.0, constraints.maxWidth);
        _measure(context, width);
        // 上下各留「视口一半减半行高」，首尾行同样能停到中分线上。
        _padTop = math.max(0.0, (constraints.maxHeight - _lineHeight) / 2);
        return ListView.builder(
          key: const ValueKey('player-mini-lyrics-scroll'),
          controller: _controller,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(vertical: _padTop),
          itemCount: lines.length,
          itemExtentBuilder: (index, _) => _heights[index],
          // ignore: deprecated_member_use
          cacheExtent: 0,
          itemBuilder: (context, index) {
            final active = index == widget.activeIndex;
            return SizedBox(
              height: _heights[index],
              child: _MiniLyricLine(
                index: index,
                text: lines[index].text,
                color: active
                    ? scheme.onSurface
                    : scheme.onSurfaceVariant.withValues(alpha: 0.72),
                style: _lineStyle(
                  context,
                  active
                      ? scheme.onSurface
                      : scheme.onSurfaceVariant.withValues(alpha: 0.72),
                  weight,
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _MiniLyricLine extends StatelessWidget {
  const _MiniLyricLine({
    required this.index,
    required this.text,
    required this.color,
    required this.style,
  });

  final int index;
  final String text;
  final Color color;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        key: ValueKey('player-mini-lyric-line-$index'),
        softWrap: true,
        style: style,
      ),
    );
  }
}
