import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:prism_ui/icons/prism_glyphs.dart' as prism_glyphs;
import 'package:prism_ui/icons/icons.dart' as glyph;

import '../../../core/ui/discovery_focus.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import '../../discovery/discovery_controller.dart';
import '../../playlists/playlist_store.dart';
import '../../songs/songs_toolbar_state.dart';
import '../../../core/ui/app_corner.dart';
import '../../../theme/app_typography.dart';

/// 列表页顶部的歌单切换按钮：标题同时作为切换入口。
///
/// 点击不再弹出菜单，而是按固定顺序逐个遍历可用歌单（末尾回到第一个）：
/// 当前歌单（存在当前在线歌单时）→ 本地歌单 → 收藏的在线歌单（按收藏顺序）。
class LibraryViewMenu extends ConsumerWidget {
  const LibraryViewMenu({
    super.key,
    required this.title,
    required this.activePlaylistId,
    required this.scheme,
    required this.onSelected,
    required this.onSelectCurrentOnline,
  });

  final String title;

  /// Currently displayed saved playlist id, or null when the local library or
  /// the current online collection is shown.
  final String? activePlaylistId;
  final ColorScheme scheme;
  final ValueChanged<String?> onSelected;
  final VoidCallback onSelectCurrentOnline;

  /// 遍历目标里的两个占位键（歌单 id 不会是空串，用空串与保留前缀区分）。
  static const String _currentOnlineTarget = '\u0000online';
  static const String _localLibraryTarget = '\u0000local';

  /// 点击遍历切换歌单：按固定顺序轮到下一个视图。
  void _cycle(BuildContext context, WidgetRef ref) {
    final playlists = ref.read(localPlaylistsProvider);
    final onlineSelection = ref.read(currentOnlinePlaylistSelectionProvider);
    final showingOnline =
        (ref.read(songsLibraryShowsCurrentOnlineProvider) ??
            (onlineSelection != null)) &&
        onlineSelection != null;
    final favoriteIds = [
      for (final playlist in playlists)
        if (playlist.isOnlineImport) playlist.id,
    ];
    final targets = <String>[
      if (onlineSelection != null) _currentOnlineTarget,
      _localLibraryTarget,
      ...favoriteIds,
    ];
    String? currentKey;
    if (showingOnline) {
      currentKey = _currentOnlineTarget;
    } else if (activePlaylistId == null) {
      currentKey = _localLibraryTarget;
    } else if (favoriteIds.contains(activePlaylistId)) {
      currentKey = activePlaylistId;
    }
    final currentIndex = currentKey == null ? -1 : targets.indexOf(currentKey);
    final next = targets[(currentIndex + 1) % targets.length];
    if (next == _currentOnlineTarget) {
      onSelectCurrentOnline();
    } else if (next == _localLibraryTarget) {
      onSelected(null);
    } else {
      onSelected(next);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = this.scheme;
    // 标题字号 14，文字区固定宽度：竖屏 6 个汉字、横屏 12 个汉字，
    // 歌单名长短都不改变按钮宽度（横屏保持原样）。
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    const fontSize = AppFontSize.body;
    final titleChars = landscape ? 12 : 6;
    final titleWidth =
        MediaQuery.textScalerOf(context).scale(fontSize) * titleChars;
    final titleText = SizedBox(
      width: titleWidth,
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.start,
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
          color: scheme.onSurface,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          height: 1.05,
        ),
      ),
    );
    void cycle() => _cycle(context, ref);
    // 与发现页平台切换按钮同一样式：同一套胶囊材质与按钮尺寸。
    final button = Semantics(
      button: true,
      hint: '切换歌单视图',
      child: ExcludeFocus(
        child: prism.TonalButtonTheme(
          size: prism.TonalButtonSize.bar,
          glass: prism.LiquidGlassScope.of(context),
          child: prism.ElasticPress(
            child: prism.IconButton(
              tooltip: '歌单：$title',
              onPressed: cycle,
              style:
                  prism.ButtonStyle(
                    // 文字区（竖屏 6 / 横屏 12 个汉字）宽 + 间距 2 + 箭头 20 + 左右内边距 24。
                    fixedSize: Size(titleWidth + 46, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    tapTargetSize: prism.TapTargetSize.shrinkWrap,
                    pressLook: prism.PressLook.none,
                  ).merge(
                    capsuleControlButtonStyle(
                      context,
                      borderRadius: pillBorderRadius,
                    ).merge(
                      prism.ButtonStyle(
                        foregroundColor: WidgetStatePropertyAll(
                          scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
              icon: ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    titleText,
                    const SizedBox(width: 2),
                    const glyph.GlyphIcon(
                      prism_glyphs.AppGlyphs.chevronDown,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // 遥控器：歌单切换按钮可被方向键选中，确认键直接切到下一个歌单
    // （电视启动进入歌曲页且没有正在播放的歌时，默认焦点落在这里）。
    return FocusableTap(
      key: const ValueKey('library-view-menu-anchor'),
      focusNode: songsPlaylistSwitchFocus,
      borderRadius: pillBorderRadius,
      onTap: cycle,
      child: DecoratedBox(
        decoration: miniPlayerControlShadowDecoration(
          context,
          radius: kPillCornerRadius,
        ),
        child: button,
      ),
    );
  }
}
