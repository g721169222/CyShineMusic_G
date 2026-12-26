import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/ui/discovery_focus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/enums.dart';
import '../../core/models/leaderboard_info.dart';
import '../../core/models/online_collection_kind.dart';
import '../../core/ui/app_refresh_indicator.dart';
import '../../core/device/device_profile.dart';
import '../../core/ui/container_transform.dart';
import '../../core/ui/widgets/spring_artwork_hero.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/car_display_layout.dart';
import '../shell/widgets/portrait_top_nav.dart';
import 'widgets/landscape_page_title_row.dart';
import '../shell/shell_bottom_area.dart';
import 'discovery_controller.dart';
import 'widgets/discovery_placeholders.dart';
import 'widgets/leaderboard_artwork.dart';
import 'widgets/discovery_prism_surface.dart';
import '../../core/ui/focusable_tap.dart';
import 'widgets/playlist_square_grid.dart';
import '../../core/ui/app_corner.dart';
import '../../theme/app_typography.dart';

class LeaderboardsPage extends ConsumerStatefulWidget {
  const LeaderboardsPage({super.key, required this.source});

  final MusicSource source;

  @override
  ConsumerState<LeaderboardsPage> createState() => _LeaderboardsPageState();
}

class _LeaderboardsPageState extends ConsumerState<LeaderboardsPage> {
  bool _pendingInitialGridFocus = true;
  MusicSource get source => widget.source;

  /// 电视：从发现页「查看全部」进来、榜单数据就绪后，焦点默认落第一格。
  void _scheduleInitialGridFocus() {
    if (!_pendingInitialGridFocus) return;
    _pendingInitialGridFocus = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (DeviceKindScope.maybeOf(context) == DeviceKind.tv) {
        PlayerFocusRelay.focusWhenReady(leaderboardsGridFirstFocusKey);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final boards = ref.watch(leaderboardBoardsProvider(source));
    final carPadModeEnabled = CarDisplayLayout.wideOf(context);
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    // 竖屏与横屏统一：顶部导航条常驻，内容从导航条下方开始，
    // 榜单格子按推荐页的圆角正方形格子从上到下排列（竖屏 3 列、横屏 4 列）。
    return Scaffold(
      body: Builder(
        builder: (context) => _buildBoards(
          context,
          ref,
          boards,
          carPadModeEnabled: carPadModeEnabled,
          landscape: landscape,
        ),
      ),
    );
  }

  Widget _buildBoards(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<LeaderboardSummary>> boards, {
    required bool carPadModeEnabled,
    bool landscape = false,
  }) {
    return boards.when(
      loading: () => const DiscoveryLoading(),
      error: (error, _) => DiscoveryError(
        message: error.toString().replaceFirst('Exception: ', ''),
        onRetry: () => ref.invalidate(leaderboardBoardsProvider(source)),
      ),
      data: (allItems) {
        final items = allItems;
        if (items.isNotEmpty) _scheduleInitialGridFocus();
        final topInset = MediaQuery.viewPaddingOf(context).top;
        final headerTop =
            topInset +
            (landscape ? portraitContentTopExtent : portraitTopNavExtent + 8);
        const titleRowHeight = 48.0;
        final headerHeight = headerTop + titleRowHeight;
        final titlePadding = EdgeInsets.fromLTRB(
          contentLeftPadding(context, portrait: 14),
          0,
          contentSidePadding(context, portrait: 14),
          0,
        );
        void goBack() {
          if (context.canPop()) {
            context.pop();
            return;
          }
          context.go('/');
        }

        return Stack(
          children: [
            Positioned.fill(
              child: AppRefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(leaderboardBoardsProvider(source));
                  await ref.read(leaderboardBoardsProvider(source).future);
                },
                child: CustomScrollView(
                  key: PageStorageKey('leaderboards-${source.code}-scroll'),
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  slivers: [
                    SliverToBoxAdapter(child: SizedBox(height: headerHeight)),
                    SliverToBoxAdapter(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: CarDisplayLayout.contentConstraints(
                            context,
                            maxWidth: 1040,
                          ),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              landscape
                                  ? contentLeftPadding(context, portrait: 14)
                                  : contentSidePadding(context, portrait: 14),
                              6,
                              contentSidePadding(context, portrait: 14),
                              16,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(
                                      appRectRadius,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.leaderboard_rounded,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSecondaryContainer,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${source.label}排行榜',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '收录 ${items.length} 个榜单 · 实时掌握流行趋势',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (items.isEmpty)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: Text('没有找到匹配的排行榜')),
                        ),
                      ),
                    SliverLayoutBuilder(
                      builder: (context, constraints) {
                        // 与发现页精选歌单一致：竖屏 3 列、横屏 6 列（满宽无左栏），圆角正方形。
                        final columns = playlistSquareColumns(context);
                        final startPad = contentLeftPadding(context);
                        final endPad = contentSidePadding(context);
                        return SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            startPad,
                            0,
                            endPad,
                            ShellBottomArea.contentPadding(context, 156),
                          ),
                          sliver: SliverGrid.builder(
                            itemCount: items.length,
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  mainAxisSpacing: 10,
                                  crossAxisSpacing: 10,
                                  childAspectRatio: 1,
                                ),
                            itemBuilder: (context, index) =>
                                _LeaderboardGridCard(
                                  board: items[index],
                                  index: index,
                                  relayKey: index == 0
                                      ? leaderboardsGridFirstFocusKey
                                      : null,
                                  // 第一排上键回顶栏返回键。
                                  upRelayKey: index < columns
                                      ? leaderboardsTopBackFocusKey
                                      : null,
                                ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: headerTop,
              left: titlePadding.left,
              right: titlePadding.right,
              child: LandscapePageTitleRow(
                title: '排行榜',
                backRelayKey: leaderboardsTopBackFocusKey,
                onBack: goBack,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LeaderboardGridCard extends ConsumerWidget {
  const _LeaderboardGridCard({
    required this.board,
    required this.index,
    this.relayKey,
    this.upRelayKey,
  });

  final LeaderboardSummary board;
  final int index;
  final String? relayKey;

  /// 非空时：上键按名称跳到该焦点位（顶栏返回键）。
  final String? upRelayKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final scrimBottom = dark
        ? scheme.surfaceContainer
        : const Color(0xFFFFFFFF);
    final scrimTop = dark
        ? scrimBottom.withValues(alpha: 0)
        : const Color(0x00FFFFFF);
    final identity = (source: board.source, boardId: board.boardId);
    final preview = ref
        .watch(leaderboardPreviewProvider(identity))
        .asData
        ?.value;
    final coverUrl =
        ref.watch(leaderboardArtworkProvider(identity)) ?? board.coverUrl;
    final resolved = (preview ?? board).copyWith(coverUrl: coverUrl);
    final radius = BorderRadius.all(Radius.circular(appRectRadius));
    return DiscoveryReveal(
      delay: Duration(milliseconds: (index % 9) * 26),
      child: DiscoveryPrismSurface(
        key: ValueKey('leaderboard-card-${board.key}'),
        borderRadius: radius,
        child: FocusableTap(
          focusNode: index == 0 ? leaderboardsFirstFocus : null,
          relayKey: relayKey,
          keyActions: upRelayKey == null
              ? null
              : {
                  LogicalKeyboardKey.arrowUp: () =>
                      PlayerFocusRelay.focus(upRelayKey!),
                },
          borderRadius: radius,
          onTap: () => context.push(
            '/discover/leaderboards/${board.source.code}/${board.boardId}',
            extra: ContainerTransformExtra(
              resolved,
              origin: ContainerTransformOrigin.capture(
                context,
                borderRadius: radius,
                color: scheme.surfaceContainer,
                revealPadding: ShellBottomArea.revealPaddingOf(context),
              ),
            ),
          ),
          child: Material(
            color: Colors.transparent,
            clipBehavior: Clip.antiAlias,
            borderRadius: radius,
            child: InkWell(
              // 焦点由外层 FocusableTap 承担，避免双重高亮。
              canRequestFocus: false,
              onTap: () => context.push(
                '/discover/leaderboards/${board.source.code}/${board.boardId}',
                extra: ContainerTransformExtra(
                  resolved,
                  origin: ContainerTransformOrigin.capture(
                    context,
                    borderRadius: radius,
                    color: scheme.surfaceContainer,
                    revealPadding: ShellBottomArea.revealPaddingOf(context),
                  ),
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SpringArtworkHero(
                    tag: onlinePlaylistArtworkHeroTag(
                      board.source,
                      board.boardId,
                      kind: OnlineCollectionKind.leaderboard,
                    ),
                    child: HeroArtworkShape(
                      borderRadius: radius,
                      child: LeaderboardArtwork(
                        name: board.name,
                        index: index,
                        coverUrl: coverUrl,
                      ),
                    ),
                  ),
                  // 文字衬板渐变：浅色模式由透明渐白，深色模式由透明渐变为
                  // 卡片深色表面，保证封面与文字在深色界面下协调可读。
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [scrimTop, scrimBottom],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 2,
                    right: 2,
                    bottom: 2,
                    // 文字板与发现页榜单格子完全一致：8/7 内边距、
                    // 标题两行 14sp/w700、副行 11sp/w500。
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 35,
                            child: Align(
                              alignment: Alignment.bottomLeft,
                              child: Text(
                                board.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: dark
                                      ? scheme.onSurface
                                      : const Color(0xFF101317),
                                  fontSize: AppFontSize.body,
                                  height: 1.26,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            board.updateFrequency ??
                                '${board.source.label} · 实时更新',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: dark
                                  ? scheme.onSurfaceVariant
                                  : const Color(0xFF5A6472),
                              fontSize: AppFontSize.caption,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
