import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/content_padding.dart';
import '../../../core/ui/app_corner.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/app_navigation_button.dart';
import '../../../theme/app_motion.dart';
import '../../settings/settings_section.dart';
import '../../songs/songs_toolbar_state.dart';
import '../../discovery/discovery_controller.dart';
import '../../playlists/widgets/expanding_header_search.dart';
import '../../playlists/widgets/playlist_management_menu.dart';
import '../shell_route_utils.dart';
import 'library_view_menu.dart';
import 'portrait_top_nav.dart';
import 'scrolling_page_header.dart';
import 'settings_header_surface.dart';

class ShellHeader extends ConsumerWidget {
  const ShellHeader({
    super.key,
    required this.location,
    required this.playlistBackLocation,
    this.scrollOffset = 0,
    this.floating = false,
  });

  final String location;
  final String playlistBackLocation;
  final double scrollOffset;
  final bool floating;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = shellSchemeFor(location, Theme.of(context).colorScheme);
    final top = MediaQuery.viewPaddingOf(context).top;
    final leaderboardDetail =
        location.startsWith('/discover/leaderboards/') &&
        location.split('/').length > 4;
    final onlineCollectionDetail =
        location.startsWith('/discover/playlists/') || leaderboardDetail;
    final compact =
        location == '/' ||
        isSongsLibraryLocation(location) ||
        onlineCollectionDetail;
    final currentOnlineSelection = ref.watch(
      currentOnlinePlaylistSelectionProvider,
    );
    final hasCurrentOnlineSelection =
        (ref.watch(songsLibraryShowsCurrentOnlineProvider) ??
            (currentOnlineSelection != null)) &&
        currentOnlineSelection != null;
    final headerTitle =
        location == '/songs/search' &&
            (hasCurrentOnlineSelection ||
                ref.watch(songsLibraryPlaylistIdProvider) != null)
        ? '搜索歌单歌曲'
        : _titleFor(location);
    final settingsParent = settingsParentLocation(location);
    final downloadsBackLocation = location == '/downloads'
        ? ref.watch(downloadsBackLocationProvider)
        : null;
    final parentLocation =
        settingsParent ??
        switch (location) {
          '/downloads' => downloadsBackLocation,
          '/playlists' || '/songs/search' => '/songs',
          _ => null,
        };

    final songsToolbar = isSongsLibraryLocation(location)
        ? ref.watch(songsToolbarStateProvider)
        : null;
    if (location == '/songs' ||
        (location == '/songs/search' && songsToolbar?.attached == true)) {
      final landscape =
          MediaQuery.orientationOf(context) == Orientation.landscape;
      final portraitNav = topTextNavEnabled(context);
      // 竖屏：导航条由壳层悬浮绘制，这里只留出它的高度。
      final header = Column(
        children: [
          if (portraitNav)
            SizedBox(height: top + portraitTopNavExtent)
          else
            ShellSectionHeader(
              title: '列表',
              compact: true,
              fontSize: 22,
              horizontalPadding: landscape ? 40 : 14,
            ),
          Padding(
            // 竖屏：歌单切换按钮（40 高）在 44 高的行内居中，行顶留 8 使按钮
            // 顶边与推荐页新歌榜格子对齐；横屏保持原来的 2。
            padding: EdgeInsets.fromLTRB(
              landscape ? contentLeftPadding(context) : 14,
              portraitNav ? 8 : 2,
              landscape ? 40 : 14,
              4,
            ),
            child: SongsHeader(state: songsToolbar!, scheme: scheme),
          ),
        ],
      );
      if (floating) {
        return _FloatingHeaderBackdrop(
          height:
              top +
              (portraitNav ? portraitTopNavExtent + 52 : kSectionHeaderExtent),
          child: header,
        );
      }
      return header;
    }

    if (location.startsWith('/settings') ||
        location == '/debug' ||
        location == '/downloads') {
      // 一级「设置」与全部设置子页面：顶部导航条由壳层悬浮常驻绘制；
      // 设置子页面的返回键与标题行由 ShellPageFrame 固定在导航条下方。
      final topLevel = parentLocation == null;
      if (topTextNavEnabled(context)) {
        return SizedBox(height: top + portraitTopNavExtent);
      }
      final content = topLevel
          ? ShellSectionHeader(
              title: headerTitle,
              compact: true,
              fontSize: 22,
              horizontalPadding: contentSidePadding(context, portrait: 18),
            )
          : prism.TonalButtonTheme(
              child: prism.AppBar(
                title: Text(headerTitle),
                titleTextStyle: prism.AppTextStyle.headline.of(context),
                titleSpacing: 0,
                leading: Center(
                  child: AppNavigationButton.back(
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go(parentLocation);
                      }
                    },
                  ),
                ),
              ),
            );
      return SizedBox(
        height: top + kSectionHeaderExtent,
        child: SettingsHeaderSurface(
          // 一级设置页底色与搜索页一致（电视仍显示标题）。
          backgroundColor: topLevel
              ? Theme.of(context).scaffoldBackgroundColor
              : null,
          child: content,
        ),
      );
    }

    return ShellSectionHeader(
      title: headerTitle,
      scrollOffset: scrollOffset,
      floating: floating,
      compact: compact,
      trailing: location == '/playlists'
          ? const PlaylistManagementMenu()
          : null,
      fontSize: onlineCollectionDetail ? 18 : (compact ? 22 : null),
      leading: parentLocation != null || location == '/playlists/import'
          ? AppNavigationButton.back(
              onPressed: () {
                if (parentLocation != null) {
                  context.go(parentLocation);
                } else if (context.canPop()) {
                  context.pop();
                } else {
                  context.go(playlistBackLocation);
                }
              },
            )
          : null,
    );
  }

  String _titleFor(String location) {
    final settingsSection = SettingsSection.fromLocation(location);
    if (settingsSection != null) return settingsSection.title;
    if (location == '/') return '推荐';
    if (location.startsWith('/discover/playlists/')) return '歌单详情';
    if (location.startsWith('/discover/leaderboards/')) {
      return location.split('/').length > 4 ? '榜单详情' : '排行榜';
    }
    if (location == '/playlists') return '歌单管理';
    if (location == '/playlists/import') return '导入歌单';
    if (location.startsWith('/playlists/')) return '歌单详情';
    if (location == '/songs/search') return '搜索本地歌曲';
    if (location == '/settings/sources') return '音源管理';
    if (location == '/settings/equalizer') return '均衡器';
    switch (location) {
      case '/history':
      case '/downloads':
        return '下载';
      case '/songs':
        return '列表';
      case '/player':
        return '播放';
      case '/settings':
        return '设置';
      case '/debug':
        return '调试日志';
      default:
        return '栖弦·G';
    }
  }
}

/// 分区标题行：状态栏留白 + 可选 leading + 标题。AppShell 的顶栏与自绘顶栏
/// 的发现区页面（`/` 的「发现」、排行榜列表）共用，保证同一套字号与留白。
///
/// 发现区页面自绘顶栏的原因：AppShell 对发现区全部路由不占顶栏空间，
/// 「发现 ↔ 歌单/榜单详情」之间导航器高度不变，详情页的容器变换才不会
/// 让下层列表跳动。
class ShellSectionHeader extends StatelessWidget {
  const ShellSectionHeader({
    super.key,
    required this.title,
    this.compact = false,
    this.fontSize,
    this.leading,
    this.trailing,
    this.scrollOffset = 0,
    this.floating = false,
    this.horizontalPadding = 18,
  });

  final String title;

  /// 紧凑留白（首页「发现」、歌曲库）。
  final bool compact;

  /// 为 null 时用 headlineSmall 的默认字号。
  final double? fontSize;

  final Widget? leading;
  final Widget? trailing;
  final double scrollOffset;
  final bool floating;

  /// 标题行左右留白：竖屏默认 18，横屏传 40 与列表左右边距对齐。
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final top = MediaQuery.viewPaddingOf(context).top;
    if (floating) {
      final progress = (scrollOffset / 56).clamp(0.0, 1.0);
      return _FloatingHeaderBackdrop(
        height: top + 88,
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, top + 10, 18, 14),
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                if (leading case final leading?) ...[
                  SizedBox.square(dimension: 48, child: Center(child: leading)),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: ClipRect(
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: 1 - progress,
                        child: Transform.translate(
                          offset: Offset(0, -scrollOffset.clamp(0.0, 32.0)),
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.headlineSmall?.copyWith(
                              color: scheme.onSurface,
                              fontSize: fontSize,
                              fontWeight: FontWeight.w600,
                              height: 1.05,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        top + (compact ? 10 : 16),
        horizontalPadding,
        compact ? 8 : 12,
      ),
      child: Row(
        children: [
          if (leading case final leading?) ...[
            leading,
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.headlineSmall?.copyWith(
                color: scheme.onSurface,
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                height: 1.05,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _FloatingHeaderBackdrop extends StatelessWidget {
  const _FloatingHeaderBackdrop({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      FloatingHeaderScrim(height: height, child: child);
}

class SongsHeader extends StatelessWidget {
  const SongsHeader({super.key, required this.state, required this.scheme});

  final SongsToolbarState state;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final title = Text(
      state.libraryTitle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
        color: scheme.onSurface,
        fontSize: 22,
        fontWeight: FontWeight.w600,
        height: 1.05,
      ),
    );

    if (state.batchMode) {
      return SizedBox(
        key: const ValueKey('songs-header-batch'),
        height: 44,
        child: Row(
          children: [
            AppNavigationButton.back(
              tooltip: '退出批量管理',
              onPressed: state.onToggleBatch,
            ),
            const SizedBox(width: 8),
            Expanded(
              // 右侧整排圆形按钮占用后标题区变窄：只按需等比缩小，不出省略号。
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AnimatedSwitcher(
                  duration: AppMotion.short,
                  child: Text(
                    '已选中 ${state.selectedCount} 项',
                    key: ValueKey(state.selectedCount),
                    maxLines: 1,
                    style: title.style,
                  ),
                ),
              ),
            ),
            ...state.batchActions,
          ],
        ),
      );
    }

    final controller = state.searchController;
    final focusNode = state.searchFocusNode;
    final hasInlineSearch = controller != null && focusNode != null;
    final closedBar = Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: LibraryViewMenu(
              title: state.libraryTitle,
              activePlaylistId: state.activePlaylistId,
              scheme: scheme,
              onSelected: state.onSelectLibraryPlaylist ?? (_) {},
              onSelectCurrentOnline: state.onSelectCurrentOnline ?? () {},
            ),
          ),
        ),
        // 本地歌单的排序圆形按钮：与返回按钮/选择按钮同款，放在顶栏右侧。
        if (state.onOpenSort case final onOpenSort?)
          SizedBox.square(
            dimension: 44,
            child: Align(
              alignment: Alignment.centerRight,
              child: FocusableTap(
                borderRadius: pillBorderRadius,
                onTap: onOpenSort,
                child: ExcludeFocus(
                  child: AppHeaderIconButton(
                    tooltip: state.sortTooltip ?? '排序',
                    onPressed: onOpenSort,
                    icon: Icon(
                      Icons.sort_rounded,
                      size: 24,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
        // 歌单管理圆形按钮：紧挨在「选择」按钮左侧，所有列表视图都可用，
        // 打开悬浮窗口管理歌单（新建 / 导入 / 重命名 / 删除）。
        if (state.showPlaylistManagement && state.onOpenPlaylists != null)
          SizedBox.square(
            dimension: 44,
            child: Align(
              alignment: Alignment.centerRight,
              child: FocusableTap(
                key: const ValueKey('songs-playlist-management'),
                borderRadius: pillBorderRadius,
                onTap: state.onOpenPlaylists,
                child: ExcludeFocus(
                  child: AppHeaderIconButton(
                    tooltip: '歌单管理',
                    onPressed: state.onOpenPlaylists,
                    icon: Icon(
                      Icons.queue_music_rounded,
                      size: 24,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
        // 右上角「选择」圆形按钮：与返回按钮同款，进入批量选择。
        if (state.onEnterBatch case final onEnterBatch?)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: SizedBox.square(
              dimension: 44,
              child: Align(
                alignment: Alignment.centerRight,
                child: FocusableTap(
                  borderRadius: pillBorderRadius,
                  onTap: onEnterBatch,
                  child: ExcludeFocus(
                    child: AppHeaderIconButton(
                      tooltip: '选择',
                      onPressed: onEnterBatch,
                      icon: Icon(
                        Icons.checklist_rounded,
                        size: 24,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    if (!hasInlineSearch) {
      return SizedBox(
        key: const ValueKey('songs-header-normal'),
        height: 44,
        child: closedBar,
      );
    }

    if (!state.searchMode) {
      return SizedBox(
        key: const ValueKey('songs-header-normal'),
        height: 44,
        child: closedBar,
      );
    }

    return SizedBox(
      key: const ValueKey('songs-header-normal'),
      height: 44,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                excluding: true,
                child: Opacity(opacity: 0, child: closedBar),
              ),
            ),
          ),
          Positioned.fill(
            child: ExpandingHeaderSearch(
              title: state.libraryTitle,
              hint: '搜索',
              collapsedContent: const SizedBox.shrink(),
              closedEndInset: 0,
              controller: controller,
              focusNode: focusNode,
              expanded: state.searchMode,
              autoFocus: state.searchAutoFocus,
              tooltip: state.searchLabel,
              onOpen: state.onSearch ?? () {},
              onClose: state.onCloseSearch ?? () {},
              onChanged: state.onSearchChanged ?? (_) {},
            ),
          ),
        ],
      ),
    );
  }
}
