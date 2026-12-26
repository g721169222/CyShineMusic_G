import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:prism_ui/icons/icons.dart' as glyph;

import '../../../core/ui/app_corner.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/music_action_glyphs.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import 'song_row_chrome.dart';
import '../../downloads/download_progress.dart';

/// 歌曲行右侧的圆形操作按钮：播放已移到左侧圆角矩形播放框，
/// 这里仅保留下载 / 下一首播放 / 添加到歌单等圆形按钮。
///
/// [actions] 按「从右向左」的顺序传入；[reverse] 为 true（横屏两列的右列）时
/// 左右翻转，即与单列顺序相反。
class SongRowActionButtons extends StatelessWidget {
  const SongRowActionButtons({
    super.key,
    required this.actions,
    this.reverse = false,
  });

  /// 在线歌曲：从右向左依次为 下载、添加到歌单。
  factory SongRowActionButtons.online({
    Key? key,
    VoidCallback? onDownload,
    VoidCallback? onAddToPlaylist,
    DownloadTask? downloadTask,
    bool downloaded = false,
    bool reverse = false,
  }) {
    final done = downloaded || downloadTask?.stage == DownloadStage.done;
    final busy = !done && (downloadTask?.isBusy ?? false);
    final fraction = downloadTask?.fraction;
    final downloadTooltip = done
        ? '已下载'
        : busy
        ? fraction == null
              ? '正在下载'
              : '正在下载 ${(fraction * 100).round()}%'
        : '下载';
    return SongRowActionButtons(
      key: key,
      reverse: reverse,
      actions: [
        _action(
          downloadTooltip,
          _glyphIcon(
            done ? MusicActionGlyphs.downloaded : MusicActionGlyphs.download,
          ),
          busy || done ? null : onDownload,
        ),
        _action(
          '添加到歌单',
          _glyphIcon(MusicActionGlyphs.playlistAdd),
          onAddToPlaylist,
        ),
      ],
    );
  }

  /// 本地歌曲：从右向左依次为 下一首播放、添加到歌单。
  factory SongRowActionButtons.local({
    Key? key,
    VoidCallback? onAddNext,
    VoidCallback? onAddToPlaylist,
    bool reverse = false,
  }) => SongRowActionButtons(
    key: key,
    reverse: reverse,
    actions: [
      _action('下一首播放', _glyphIcon(MusicActionGlyphs.playNext), onAddNext),
      _action(
        '添加到歌单',
        _glyphIcon(MusicActionGlyphs.playlistAdd),
        onAddToPlaylist,
      ),
    ],
  );

  final List<SongRowAction> actions;
  final bool reverse;

  static const double _buttonExtent = kSongRowActionButtonExtent;
  static const double _iconSize = 18;
  static const double _gap = kSongRowActionGap;

  static Widget _glyphIcon(glyph.Glyph data) =>
      glyph.GlyphIcon(data, size: _iconSize);

  static SongRowAction _action(
    String tooltip,
    Widget icon,
    VoidCallback? onPressed,
  ) => SongRowAction(tooltip: tooltip, icon: icon, onPressed: onPressed);

  @override
  Widget build(BuildContext context) {
    final ordered = reverse ? actions : actions.reversed.toList();
    final children = <Widget>[];
    for (var i = 0; i < ordered.length; i++) {
      if (i > 0) children.add(const SizedBox(width: _gap));
      children.add(
        SizedBox.square(
          dimension: _buttonExtent,
          child: _SongRowActionCircle(action: ordered[i]),
        ),
      );
    }
    return Row(mainAxisSize: MainAxisSize.min, children: children);
  }
}

class SongRowAction {
  const SongRowAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final Widget icon;
  final VoidCallback? onPressed;
}

class _SongRowActionCircle extends StatelessWidget {
  const _SongRowActionCircle({required this.action});

  final SongRowAction action;

  @override
  Widget build(BuildContext context) => FocusableTap(
    borderRadius: pillBorderRadius,
    borderPadding: 2,
    onTap: action.onPressed,
    child: ExcludeFocus(
      child: prism.TonalButtonTheme(
        size: prism.TonalButtonSize.compact,
        glass: prism.LiquidGlassScope.of(context),
        child: prism.ElasticPress(
          enabled: action.onPressed != null,
          child: prism.IconButton(
            tooltip: action.tooltip,
            onPressed: action.onPressed,
            style: prism.ButtonStyle.from(
              backgroundColor: prism.LiquidGlassScope.of(context)
                  ? null
                  : capsuleControlFill(context),
              // 下载中/已下载等禁用态也保留圆形底，按钮轮廓不消失。
              disabledBackgroundColor: prism.LiquidGlassScope.of(context)
                  ? null
                  : capsuleControlFill(context),
              foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
              disabledForegroundColor: Theme.of(
                context,
              ).colorScheme.onSurfaceVariant.withValues(alpha: 0.38),
              tapTargetSize: prism.TapTargetSize.shrinkWrap,
            ),
            icon: action.icon,
          ),
        ),
      ),
    ),
  );
}
