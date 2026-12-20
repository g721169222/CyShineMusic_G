import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:prism_ui/icons/icons.dart' as glyph;

import '../../../core/ui/app_corner.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/music_action_glyphs.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import '../../downloads/download_progress.dart';

/// 歌曲行右侧的圆形操作按钮：取代原「⋮」弹出菜单，选项直接平铺在行尾。
///
/// [actions] 按「从右向左」的顺序传入；[reverse] 为 true（横屏两列的右列）时
/// 左右翻转，即与单列顺序相反。
class SongRowActionButtons extends StatelessWidget {
  const SongRowActionButtons({
    super.key,
    required this.actions,
    this.reverse = false,
    this.playFocusNode,
  });

  /// 在线歌曲：从右向左依次为 播放、下载、添加到歌单。
  factory SongRowActionButtons.online({
    Key? key,
    VoidCallback? onPlay,
    VoidCallback? onDownload,
    VoidCallback? onAddToPlaylist,
    DownloadTask? downloadTask,
    bool downloaded = false,
    bool reverse = false,
    FocusNode? playFocusNode,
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
      playFocusNode: playFocusNode,
      actions: [
        _action('播放', _playGlyph(), onPlay),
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

  /// 本地歌曲：从右向左依次为 播放、下一首播放、添加到歌单。
  factory SongRowActionButtons.local({
    Key? key,
    VoidCallback? onPlay,
    VoidCallback? onAddNext,
    VoidCallback? onAddToPlaylist,
    bool reverse = false,
    FocusNode? playFocusNode,
  }) => SongRowActionButtons(
    key: key,
    reverse: reverse,
    playFocusNode: playFocusNode,
    actions: [
      _action('播放', _playGlyph(), onPlay),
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

  /// 可选：给「播放」圆形按钮指定焦点节点（启动默认焦点落在首个歌曲行的播放键）。
  final FocusNode? playFocusNode;

  static const double _buttonExtent = 32;
  static const double _iconSize = 18;
  static const double _gap = 2;

  static Widget _glyphIcon(glyph.Glyph data) =>
      glyph.GlyphIcon(data, size: _iconSize);

  static Widget _playGlyph() => _glyphIcon(glyph.AppGlyphs.playPause(0));

  static SongRowAction _action(
    String tooltip,
    Widget icon,
    VoidCallback? onPressed,
  ) => SongRowAction(tooltip: tooltip, icon: icon, onPressed: onPressed);

  @override
  Widget build(BuildContext context) {
    final ordered = reverse ? actions : actions.reversed.toList();
    final playAction = actions.isEmpty ? null : actions.first;
    final children = <Widget>[];
    for (var i = 0; i < ordered.length; i++) {
      if (i > 0) children.add(const SizedBox(width: _gap));
      children.add(
        SizedBox.square(
          dimension: _buttonExtent,
          child: _SongRowActionCircle(
            action: ordered[i],
            focusNode: identical(ordered[i], playAction) ? playFocusNode : null,
          ),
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
  const _SongRowActionCircle({required this.action, this.focusNode});

  final SongRowAction action;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => FocusableTap(
    focusNode: focusNode,
    borderRadius: pillBorderRadius,
    borderPadding: 2,
    onTap: action.onPressed,
    child: ExcludeFocus(
      child: prism.TonalButtonTheme(
        size: prism.TonalButtonSize.compact,
        child: prism.ElasticPress(
          enabled: action.onPressed != null,
          child: prism.IconButton(
            tooltip: action.tooltip,
            onPressed: action.onPressed,
            style: prism.ButtonStyle.from(
              backgroundColor: capsuleControlFill(context),
              // 下载中/已下载等禁用态也保留圆形底，按钮轮廓不消失。
              disabledBackgroundColor: capsuleControlFill(context),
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
