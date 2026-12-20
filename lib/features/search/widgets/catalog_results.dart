import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/ui/content_padding.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/catalog_result.dart';
import '../../../core/models/music_info.dart';
import '../../../core/models/online_collection_kind.dart';
import '../../../core/models/search_category.dart';
import '../../../core/ui/expressive_loading_status.dart';
import '../../../core/ui/animated_empty_state.dart';
import '../../../core/ui/container_transform.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/spring_artwork_hero.dart';
import '../../../core/ui/cover_image_source.dart';
import '../../discovery/discovery_controller.dart';
import '../../downloads/download_progress.dart';
import '../../shell/shell_bottom_area.dart';
import '../search_controller.dart';
import 'search_result_tile.dart';
import '../../discovery/widgets/playlist_square_grid.dart';
import '../../songs/widgets/songs_placeholders.dart';
import '../../../core/ui/app_corner.dart';

class CatalogResults extends ConsumerWidget {
  const CatalogResults({
    super.key,
    required this.state,
    required this.scrollController,
    required this.onDownload,
    required this.onPlay,
    required this.onAddToPlaylist,
  });
  final SearchState state;
  final ScrollController scrollController;
  final ValueChanged<MusicInfo> onDownload;
  final ValueChanged<MusicInfo> onPlay;
  final ValueChanged<MusicInfo> onAddToPlaylist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final response = state.response;
    if (state.loading) {
      return const ExpressiveLoadingStatus(
        title: '正在搜索',
        subtitle: '正在寻找与你有关的音乐',
      );
    }
    if (response == null || !response.hasResults) {
      return _SearchEmpty(
        message: state.error ?? response?.notices.firstOrNull ?? '试试更换关键词或音乐平台',
        title: state.error != null || response?.notices.isNotEmpty == true
            ? '暂时无法显示结果'
            : '没有找到结果',
        onRetry: () => ref.read(searchControllerProvider.notifier).retry(),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final children = <Widget>[
      if (response.notices.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(appRectRadius),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      response.notices.join('；'),
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TvButtonFocus(
                    onPressed: () =>
                        ref.read(searchControllerProvider.notifier).retry(),
                    borderRadius: BorderRadius.circular(appRectRadius),
                    child: TextButton(
                      onPressed: () =>
                          ref.read(searchControllerProvider.notifier).retry(),
                      child: const Text('重试'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ];
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final category = state.category;
    final entries = response.catalog[category] ?? const <CatalogItem>[];
    final isSongs = category == SearchCategory.songs;
    final isArtists = category == SearchCategory.artists;
    final isSquareGrid =
        category == SearchCategory.playlists ||
        category == SearchCategory.albums;
    if (isSongs ? response.list.isNotEmpty : entries.isNotEmpty) {
      if (isSongs) {
        final tiles = [
          for (var i = 0; i < response.list.length; i++)
            _SongResult(
              music: response.list[i],
              onDownload: onDownload,
              onPlay: onPlay,
              onAdd: onAddToPlaylist,
              reverseActions: landscape && i.isOdd,
            ),
        ];
        // 横屏：歌曲结果参照列表页的歌曲列表双列显示；竖屏单列。
        if (landscape) {
          children.addAll(_twoColumnRows(tiles));
        } else {
          children.addAll(_singleColumnRows(tiles));
        }
      } else if (isArtists) {
        // 艺人列表：横屏双列、竖屏单列，与歌曲列表保持一致。
        final tiles = [
          for (final item in entries) CatalogResultTile(item: item),
        ];
        if (landscape) {
          children.addAll(_twoColumnRows(tiles));
        } else {
          children.addAll(_singleColumnRows(tiles));
        }
      } else if (isSquareGrid) {
        // 歌单、专辑结果用歌单格子样式：竖屏 3 列、横屏 4 列。
        children.add(_buildSquareGrid(context, entries, category));
      } else {
        for (final item in entries) {
          children.add(CatalogResultTile(item: item));
        }
      }
    }
    final canLoadMore =
        response.allPage > state.page && !state.loading && !state.loadingMore;
    void triggerLoadMore() {
      if (ref.read(searchControllerProvider).loadingMore) return;
      unawaited(ref.read(searchControllerProvider.notifier).loadMore());
    }

    // 列表末尾追加「正在加载」占位；焦点移到末尾几项时也触发加载下一页。
    final itemWidgets = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      final isNearEnd = i >= children.length - 2;
      if (isNearEnd) {
        itemWidgets.add(
          Focus(
            canRequestFocus: false,
            onFocusChange: (hasFocus) {
              if (hasFocus) triggerLoadMore();
            },
            child: children[i],
          ),
        );
      } else {
        itemWidgets.add(children[i]);
      }
    }
    if (state.loadingMore) {
      itemWidgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.primary,
              ),
            ),
          ),
        ),
      );
    } else if (canLoadMore) {
      // 保底：即使列表不足以滚动，也能自动补下一页。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!scrollController.hasClients) return;
        if (scrollController.position.maxScrollExtent <= 0) triggerLoadMore();
      });
    }

    final side = contentSidePadding(context);
    final start = contentLeftPadding(context);
    final loadedCount = response.visibleCount;
    final list = NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis != Axis.vertical) return false;
        final metrics = notification.metrics;
        if (metrics.maxScrollExtent - metrics.pixels <= 320) {
          triggerLoadMore();
        }
        return false;
      },
      child: ListView.builder(
        controller: scrollController,
        padding: EdgeInsets.fromLTRB(
          start,
          0,
          side,
          ShellBottomArea.contentPadding(context, 156),
        ),
        itemCount: itemWidgets.length,
        itemBuilder: (_, index) => itemWidgets[index],
      ),
    );
    // 「歌单 · 已加载 30 项」等分类统计固定在分类标签下方这一行，
    // 不随结果列表滚动；没有搜索结果时不显示。
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (loadedCount > 0)
          Padding(
            padding: EdgeInsets.fromLTRB(start + 4, 2, side + 4, 10),
            child: Text(
              '${state.category.label} · 已加载 $loadedCount 项',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
            ),
          ),
        Expanded(child: list),
      ],
    );
  }

  /// 单列排布：行间补列表页同款分隔线（竖屏歌曲、艺人列表）。
  List<Widget> _singleColumnRows(List<Widget> tiles) {
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i++) {
      rows.add(tiles[i]);
      if (i + 1 < tiles.length) rows.add(const SongListDivider());
    }
    return rows;
  }

  /// 两列排布：每行左右各一项，行间使用列表页同款分隔线（参照列表页歌曲列表）。
  List<Widget> _twoColumnRows(List<Widget> tiles) {
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 2) {
      final left = tiles[i];
      final right = i + 1 < tiles.length
          ? tiles[i + 1]
          : const SizedBox.shrink();
      rows.add(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: left),
                const SizedBox(width: 4),
                Expanded(child: right),
              ],
            ),
            if (i + 1 < tiles.length) const SongListDivider(),
          ],
        ),
      );
    }
    return rows;
  }

  /// 歌单格子的样式：竖屏 3 列、横屏 4 列（搜索结果的歌单 / 专辑）。
  Widget _buildSquareGrid(
    BuildContext context,
    List<CatalogItem> entries,
    SearchCategory category,
  ) {
    final isAlbum = category == SearchCategory.albums;
    return GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: playlistSquareColumns(context),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final item = entries[index];
        final source = item.summary.source;
        final id = Uri.encodeComponent(item.summary.id);
        return PlaylistSquareTile(
          key: ValueKey('search-square-${item.key}'),
          summary: item.summary,
          reveal: false,
          heroKind: isAlbum
              ? OnlineCollectionKind.album
              : OnlineCollectionKind.playlist,
          enrichCounts: !isAlbum,
          detailPath: isAlbum
              ? '/discover/albums/${source.code}/$id'
              : '/discover/playlists/${source.code}/$id',
        );
      },
    );
  }
}

class CatalogResultTile extends StatelessWidget {
  const CatalogResultTile({super.key, required this.item});
  final CatalogItem item;

  @override
  Widget build(BuildContext context) {
    final summary = item.summary;
    final artist = item.category == SearchCategory.artists;
    final kind = switch (item.category) {
      SearchCategory.artists => OnlineCollectionKind.artist,
      SearchCategory.albums => OnlineCollectionKind.album,
      _ => OnlineCollectionKind.playlist,
    };
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(
      artist ? kPillCornerRadius : appRectRadius,
    );
    final image = CoverImageSource.normalizeUrl(summary.coverUrl, size: 132);
    final fallback = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          artist
              ? Icons.person_rounded
              : item.category == SearchCategory.albums
              ? Icons.album_rounded
              : Icons.queue_music_rounded,
          color: scheme.onSurfaceVariant,
          size: 22,
        ),
      ),
    );
    void open() {
      final segment = item.category == SearchCategory.artists
          ? 'artists'
          : item.category == SearchCategory.albums
          ? 'albums'
          : 'playlists';
      context.push(
        '/discover/$segment/${summary.source.code}/${Uri.encodeComponent(summary.id)}',
        extra: ContainerTransformExtra(
          summary,
          origin: ContainerTransformOrigin.capture(
            context,
            borderRadius: BorderRadius.circular(appRectRadius),
            color: scheme.surface,
            revealPadding: ShellBottomArea.revealPaddingOf(context),
          ),
        ),
      );
    }

    final tile = Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(appRectRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        // 与歌曲结果行（SearchResultTile）完全同高：垂直内边距不再叠加在
        // 行高之外，切分类时缩略图与文字不会上下跳动。
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kSongRowMinHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 2, 2),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: kSongRowCoverSize,
                  child: SpringArtworkHero(
                    tag: onlinePlaylistArtworkHeroTag(
                      summary.source,
                      summary.id,
                      kind: kind,
                    ),
                    child: HeroArtworkShape(
                      borderRadius: radius,
                      child: image == null || image.isEmpty
                          ? fallback
                          // NetworkImage appends User-Agent to Dart's default,
                          // which NetEase rejects. Match the song/detail loader.
                          : CachedNetworkImage(
                              imageUrl: image,
                              httpHeaders: CoverImageSource.headersFor(image),
                              fit: BoxFit.cover,
                              memCacheWidth: 132,
                              placeholder: (_, _) => fallback,
                              errorWidget: (_, _, _) => fallback,
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      // 第二行与歌曲行同一套：平台徽标药丸 + 说明文字。
                      Row(
                        children: [
                          SourceBadge(label: summary.source.label),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              item.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                height: 1.08,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                // 与歌曲行的「⋮」按钮同一 48 宽槽位，图标中心上下对齐。
                SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 24,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // 电视：遥控器方向键选中结果卡片、确认键进入详情（非电视原样返回）。
    return TvButtonFocus(
      onPressed: open,
      borderRadius: BorderRadius.circular(appRectRadius),
      borderPadding: 2,
      child: tile,
    );
  }
}

class _SongResult extends ConsumerWidget {
  const _SongResult({
    required this.music,
    required this.onDownload,
    required this.onPlay,
    required this.onAdd,
    this.reverseActions = false,
  });
  final MusicInfo music;
  final ValueChanged<MusicInfo> onDownload, onPlay, onAdd;
  final bool reverseActions;
  @override
  Widget build(BuildContext context, WidgetRef ref) => SearchResultTile(
    music: music,
    onDownload: () => onDownload(music),
    onPlay: () => onPlay(music),
    onAddToPlaylist: () => onAdd(music),
    reverseActions: reverseActions,
    downloadTask: ref.watch(
      downloadProgressProvider.select((p) => p.latestTaskForMusic(music.id)),
    ),
  );
}

class _SearchEmpty extends StatelessWidget {
  const _SearchEmpty({
    required this.title,
    required this.message,
    required this.onRetry,
  });
  final String title, message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => AnimatedEmptyState(
    kind: title == '没有找到结果' ? EmptyStateKind.search : EmptyStateKind.cloud,
    title: title,
    message: message,
    actionLabel: '重新搜索',
    onAction: onRetry,
    bottomPadding: ShellBottomArea.contentPadding(context, 108),
  );
}
