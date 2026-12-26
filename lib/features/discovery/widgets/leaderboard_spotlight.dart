import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/enums.dart';
import '../../../core/models/leaderboard_info.dart';
import '../../../core/models/online_collection_kind.dart';
import '../../../core/ui/container_transform.dart';
import '../../../core/ui/discovery_focus.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/spring_artwork_hero.dart';
import '../../shell/shell_bottom_area.dart';
import '../discovery_controller.dart';
import 'discovery_prism_surface.dart';
import 'playlist_square_grid.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import '../../../core/ui/app_corner.dart';
import '../../../theme/app_typography.dart';

/// 推荐页首排：一张通栏榜单卡 + 右侧上下两个「全部榜单 / 全部歌单」入口。
/// 横屏推荐页左侧被竖向迷你播放器占去两列后，传入 4 列宽度和尾部的歌单格。
class LeaderboardSpotlight extends ConsumerWidget {
  const LeaderboardSpotlight({
    super.key,
    required this.source,
    this.columns,
    this.trailing,
  });

  final MusicSource source;
  final int? columns;

  /// 横屏时占据首排最右侧一格的歌单卡片。
  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final boards = ref.watch(leaderboardBoardsProvider(source));
    // 电视：胶囊「推荐」确认或启动进入推荐页后，焦点直接落到榜单卡。
    if (discoveryFirstLeaderboardRequested && boards.hasValue) {
      discoveryFirstLeaderboardRequested = false;
      requestFocusWhenAttached(discoveryFirstLeaderboardFocus);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // 与歌单格子同一套排版：竖屏 3 列；横屏右侧 4 列。
        final resolvedColumns = columns ?? playlistSquareColumns(context);
        const gap = SliverPlaylistSquareGrid.gap;
        final cell =
            (constraints.maxWidth - gap * (resolvedColumns - 1)) /
            resolvedColumns;
        final stackCell = (cell - gap) / 2;
        // 封面只占 2/3 格宽，分割线落在第一格 2/3 处，右侧文字区更宽。
        final coverWidth = cell * 2 / 3;
        return SizedBox(
          height: cell,
          child: boards.when(
            loading: () => _SpotlightLoading(
              slots: 1,
              cell: cell,
              trailing: trailing != null,
            ),
            error: (_, _) => _SpotlightError(
              onRetry: () => ref.invalidate(leaderboardBoardsProvider(source)),
            ),
            data: (items) {
              final picked = _spotlightBoards(items, source, 1);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 2,
                    child: picked.isNotEmpty
                        ? _SpotlightWideCard(
                            board: picked[0],
                            coverWidth: coverWidth,
                            focusNode: discoveryFirstLeaderboardFocus,
                            focusTargets: {
                              LogicalKeyboardKey.arrowDown:
                                  discoveryPlaylistAllFocus,
                              // 推荐页最顶行：上键回到导航条「推荐」按钮。
                              LogicalKeyboardKey.arrowUp: capsuleDiscoverFocus,
                              LogicalKeyboardKey.arrowRight:
                                  discoveryLeaderboardAllFocus,
                            },
                          )
                        : const SizedBox.shrink(),
                  ),
                  const SizedBox(width: gap),
                  SizedBox(
                    width: cell,
                    child: Column(
                      children: [
                        SizedBox(
                          height: stackCell,
                          child: _AllEntryCard(
                            label: '全部榜单',
                            icon: Icons.leaderboard_rounded,
                            focusNode: discoveryLeaderboardAllFocus,
                            focusTargets: {
                              LogicalKeyboardKey.arrowDown:
                                  discoveryPlaylistAllFocus,
                              LogicalKeyboardKey.arrowLeft:
                                  discoveryFirstLeaderboardFocus,
                            },
                            onTap: () => context.push(
                              '/discover/leaderboards/${source.code}',
                            ),
                          ),
                        ),
                        const SizedBox(height: gap),
                        SizedBox(
                          height: stackCell,
                          child: _AllEntryCard(
                            label: '全部歌单',
                            icon: Icons.queue_music_rounded,
                            focusNode: discoveryPlaylistAllFocus,
                            focusTargets: {
                              LogicalKeyboardKey.arrowUp:
                                  discoveryLeaderboardAllFocus,
                              LogicalKeyboardKey.arrowDown:
                                  discoveryFirstPlaylistFocus,
                              LogicalKeyboardKey.arrowLeft:
                                  discoveryFirstLeaderboardFocus,
                            },
                            onTap: () => context.push(
                              '/discover/playlists/${source.code}',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (trailing case final trailing?) ...[
                    const SizedBox(width: gap),
                    SizedBox(width: cell, height: cell, child: trailing),
                  ],
                ],
              );
            },
          ),
        );
      },
    );
  }

  /// 榜单挑选：网易 / QQ / 酷我 / 咪咕取「新歌榜 + 热歌榜」，
  /// 酷狗取「TOP500 + 飙升榜」；先精确匹配名称再按关键字包含匹配，
  /// 找不到时回落到未占用的榜单，竖屏只取第一张。
  List<LeaderboardSummary> _spotlightBoards(
    List<LeaderboardSummary> boards,
    MusicSource source,
    int slots,
  ) {
    if (boards.isEmpty) return const [];
    final isKg = source == MusicSource.kg;
    final names = isKg ? const ['TOP500', '飙升榜'] : const ['新歌榜', '热歌榜'];
    final picked = <LeaderboardSummary>[];
    for (var i = 0; i < slots; i++) {
      final name = names[i];
      LeaderboardSummary? found;
      for (final board in boards) {
        if (board.name.toUpperCase() == name.toUpperCase()) {
          found = board;
          break;
        }
      }
      if (found == null) {
        final keyword = i == 0
            ? (isKg ? 'TOP500' : '新歌')
            : (isKg ? '飙升' : '热歌');
        for (final board in boards) {
          if (board.name.toUpperCase().contains(keyword.toUpperCase()) &&
              !picked.contains(board)) {
            found = board;
            break;
          }
        }
      }
      if (found == null) {
        for (final board in boards) {
          if (!picked.contains(board)) {
            found = board;
            break;
          }
        }
      }
      if (found == null) break;
      picked.add(found);
    }
    return picked;
  }
}

/// 通栏榜单卡：左侧封面 + 右侧标题、前三首歌曲。
class _SpotlightWideCard extends ConsumerWidget {
  const _SpotlightWideCard({
    required this.board,
    required this.coverWidth,
    this.focusNode,
    this.focusTargets,
  });

  final LeaderboardSummary board;
  final double coverWidth;
  final FocusNode? focusNode;
  final Map<LogicalKeyboardKey, FocusNode>? focusTargets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final rankColors = dark ? _rankColorsDark : _rankColors;
    final preview = ref.watch(
      leaderboardPreviewProvider((
        source: board.source,
        boardId: board.boardId,
      )),
    );
    final resolved = preview.asData?.value ?? board;
    final coverUrl =
        ref.watch(
          leaderboardArtworkProvider((
            source: board.source,
            boardId: board.boardId,
          )),
        ) ??
        board.coverUrl;
    final tracks = resolved.previewTracks.take(5).toList(growable: false);
    final path = '/discover/leaderboards/${board.source.code}/${board.boardId}';
    final radius = BorderRadius.all(Radius.circular(appRectRadius));

    void open() {
      context.push(
        path,
        extra: ContainerTransformExtra(
          resolved.copyWith(coverUrl: coverUrl),
          origin: ContainerTransformOrigin.capture(
            context,
            borderRadius: radius,
            color: scheme.surfaceContainer,
            revealPadding: ShellBottomArea.revealPaddingOf(context),
          ),
        ),
      );
    }

    return DiscoveryPrismSurface(
      key: ValueKey('leaderboard-spotlight-${board.key}'),
      borderRadius: radius,
      child: FocusableTap(
        focusNode: focusNode ?? discoveryFirstLeaderboardFocus,
        focusTargets: focusTargets,
        borderRadius: radius,
        onTap: open,
        child: Material(
          color: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          borderRadius: radius,
          child: InkWell(
            canRequestFocus: false,
            onTap: open,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: coverWidth,
                  child: SpringArtworkHero(
                    tag: onlinePlaylistArtworkHeroTag(
                      board.source,
                      board.boardId,
                      kind: OnlineCollectionKind.leaderboard,
                    ),
                    child: _SpotlightCover(coverUrl: coverUrl),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 8, 5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (tracks.isEmpty)
                          Expanded(
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: Text(
                                resolved.updateFrequency ??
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
                            ),
                          )
                        else
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) => Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: SizedBox(
                                    width: constraints.maxWidth,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        for (var i = 0; i < tracks.length; i++)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 2,
                                            ),
                                            child: Row(
                                              children: [
                                                SizedBox(
                                                  width: 18,
                                                  child: Text(
                                                    '${i + 1}',
                                                    style: TextStyle(
                                                      fontSize:
                                                          AppFontSize.body,
                                                      height: 1.1,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: rankColors[i],
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 5),
                                                Expanded(
                                                  child: Text(
                                                    '${tracks[i].name} · ${tracks[i].singer}',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: dark
                                                          ? scheme.onSurface
                                                                .withValues(
                                                                  alpha: 0.90,
                                                                )
                                                          : const Color(
                                                              0xFF1B2028,
                                                            ),
                                                      fontSize:
                                                          AppFontSize.body,
                                                      height: 1.1,
                                                      fontWeight:
                                                          FontWeight.w400,
                                                    ),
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
    );
  }
}

const List<Color> _rankColors = [
  Color(0xFF2F6BFF),
  Color(0xFF8B5CF6),
  Color(0xFF3A4453),
  Color(0xFF0EA5E9),
  Color(0xFF64748B),
];

const List<Color> _rankColorsDark = [
  Color(0xFF82B1FF),
  Color(0xFFC6A6FF),
  Color(0xFFB7C0CC),
  Color(0xFF7DD3FC),
  Color(0xFF94A3B8),
];

class _SpotlightCover extends StatelessWidget {
  const _SpotlightCover({required this.coverUrl});

  final String? coverUrl;

  @override
  Widget build(BuildContext context) {
    final url = coverUrl;
    if (url != null && url.isNotEmpty) {
      return Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF3A3F4B), Color(0xFF15171C)],
            ),
          ),
        ),
      );
    }
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3A3F4B), Color(0xFF15171C)],
        ),
      ),
    );
  }
}

/// 「全部榜单 / 全部歌单」入口：与歌单格子同样的圆角卡片样式。
class _AllEntryCard extends StatelessWidget {
  const _AllEntryCard({
    required this.label,
    required this.icon,
    required this.onTap,
    this.focusNode,
    this.focusTargets,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final FocusNode? focusNode;
  final Map<LogicalKeyboardKey, FocusNode>? focusTargets;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    // 小图标跟随主题色彩（强调色）。
    final iconColor = scheme.primary;
    final labelColor = dark ? scheme.onSurface : const Color(0xFF101317);
    final chevronColor = dark
        ? scheme.onSurfaceVariant
        : const Color(0xFF8A94A3);
    // 与迷你播放器卡片同底色、同描边、同投影。
    final radius = appRectBorderRadius;
    return DiscoveryPrismSurface(
      borderRadius: radius,
      tint: miniPlayerSurfaceFill(context),
      child: FocusableTap(
        focusNode: focusNode,
        focusTargets: focusTargets,
        borderRadius: radius,
        onTap: onTap,
        child: Material(
          color: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          borderRadius: radius,
          child: InkWell(
            canRequestFocus: false,
            onTap: onTap,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 16, color: iconColor),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: labelColor,
                                fontSize: AppFontSize.body,
                                height: 1.1,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: chevronColor,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SpotlightLoading extends StatelessWidget {
  const _SpotlightLoading({
    required this.slots,
    required this.cell,
    this.trailing = false,
  });

  final int slots;
  final double cell;
  final bool trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget block() => Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(appRectRadius),
      ),
    );
    return Row(
      children: [
        for (var i = 0; i < slots; i++) ...[
          Expanded(flex: 2, child: block()),
          const SizedBox(width: 10),
        ],
        SizedBox(width: cell, child: block()),
        if (trailing) ...[
          const SizedBox(width: 10),
          SizedBox(width: cell, child: block()),
        ],
      ],
    );
  }
}

class _SpotlightError extends StatelessWidget {
  const _SpotlightError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FilledButton.tonalIcon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh_rounded),
        label: const Text('重新加载排行榜'),
      ),
    );
  }
}
