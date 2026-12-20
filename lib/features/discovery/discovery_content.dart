import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shell/widgets/scrolling_page_header.dart';

import '../../core/api/music_api.dart';
import '../../core/models/enums.dart';
import '../../core/models/playlist_summary.dart';
import '../../core/ui/car_display_layout.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/discovery_focus.dart';
import '../../theme/app_motion.dart';
import '../shell/shell_bottom_area.dart';
import 'discovery_browse_cache.dart';
import 'discovery_controller.dart';
import 'widgets/discovery_helpers.dart';
import 'widgets/discovery_placeholders.dart';
import 'widgets/discovery_source_transition.dart';
import 'widgets/leaderboard_spotlight.dart';
import 'widgets/playlist_square_grid.dart';

class DiscoveryContent extends ConsumerWidget {
  const DiscoveryContent({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref.watch(selectedDiscoverySourceProvider);
    return DiscoverySourceTransition(
      source: source,
      child: _DiscoverySourcePage(key: ValueKey(source), source: source),
    );
  }
}

class _DiscoverySourcePage extends ConsumerWidget {
  const _DiscoverySourcePage({super.key, required this.source});

  final MusicSource source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoryId = ref.watch(selectedDiscoveryCategoryProvider(source));
    // 横屏：左侧播放器占两列，右侧首排尾格 + 4 列 × 2 行共 9 张；
    // 竖屏保持 3 列 × 4 行。
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final pageSize = landscape ? 9 : playlistSquarePageSize(context);
    final query = (source: source, limit: pageSize);
    // 分类切换只更新精选歌单，排行榜所在的页面骨架保持挂载。
    return _DiscoveryList(
      source: source,
      categoryId: categoryId,
      browseCache: ref.watch(discoveryBrowseCacheProvider),
      featured: ref.watch(featuredPlaylistsProvider(query)),
      onRetry: () => ref.invalidate(featuredPlaylistsProvider),
      // 发现页首页只展示固定的 5 行（横屏 2 行），不做上拉加载；
      // 完整分页在「查看全部」目录页中进行。
      enablePagination: false,
      onLoadMore: (page) => ref
          .read(musicApiProvider)
          .featuredPlaylists(
            source: source,
            page: page,
            limit: pageSize,
            categoryId: categoryId,
          ),
    );
  }
}

class _DiscoveryList extends StatefulWidget {
  const _DiscoveryList({
    required this.source,
    required this.categoryId,
    required this.browseCache,
    required this.featured,
    required this.onRetry,
    required this.onLoadMore,
    this.enablePagination = true,
  });

  /// 是否允许在首页上拉追加歌单。发现页固定行数时关闭。
  final bool enablePagination;

  final MusicSource source;
  final String categoryId;
  final DiscoveryBrowseCache browseCache;

  /// 当前分类的首页数据；loading / error 只影响歌单区块。
  final AsyncValue<List<PlaylistSummary>> featured;
  final VoidCallback onRetry;
  final Future<List<PlaylistSummary>> Function(int page) onLoadMore;

  @override
  State<_DiscoveryList> createState() => _DiscoveryListState();
}

class _DiscoveryListState extends State<_DiscoveryList> {
  late final ScrollController _scrollController;
  late List<PlaylistSummary> _items;
  double _scrollOffset = 0;
  int _requestGeneration = 0;
  bool _scrollResetPending = false;
  var _nextPage = 2;
  var _loadingMore = false;
  var _hasMore = true;
  Object? _loadMoreError;

  /// 只认已到达的数据；分类切换期间 provider 处于 loading，此时不分页。
  List<PlaylistSummary>? get _loadedItems =>
      widget.featured.isLoading ? null : widget.featured.asData?.value;

  @override
  void initState() {
    super.initState();
    _reset(_loadedItems);
    final saved = widget.browseCache.restore(
      source: widget.source,
      categoryId: widget.categoryId,
      firstPage: _loadedItems,
    );
    if (saved != null) {
      _items = saved.items;
      _nextPage = saved.nextPage;
      _hasMore = saved.hasMore;
      _scrollOffset = saved.scrollOffset;
    }
    // The offset belongs to the cached list. PageStorage must not restore an
    // old deep offset after that list was refreshed or evicted.
    _scrollController = ScrollController(
      initialScrollOffset: _scrollOffset,
      keepScrollOffset: false,
    )..addListener(_onScroll);
    _scheduleFillViewport();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) _scheduleFillViewport();
  }

  @override
  void didUpdateWidget(covariant _DiscoveryList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldItems = oldWidget.featured.isLoading
        ? null
        : oldWidget.featured.asData?.value;
    if (oldWidget.source != widget.source ||
        oldWidget.categoryId != widget.categoryId ||
        !identical(oldItems, _loadedItems)) {
      _reset(_loadedItems);
      _scrollResetPending = true;
      final generation = _requestGeneration;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || generation != _requestGeneration) return;
        _scrollResetPending = false;
        if (_scrollController.hasClients) _scrollController.jumpTo(0);
        _maybeLoadMore();
      });
      _scheduleFillViewport();
    }
  }

  @override
  void dispose() {
    _requestGeneration++;
    widget.browseCache.save(
      source: widget.source,
      categoryId: widget.categoryId,
      firstPage: _loadedItems,
      items: _items,
      nextPage: _nextPage,
      hasMore: _hasMore,
      scrollOffset: _scrollOffset,
    );
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _reset(List<PlaylistSummary>? items) {
    _requestGeneration++;
    _scrollOffset = 0;
    _items = List<PlaylistSummary>.from(items ?? const <PlaylistSummary>[]);
    _nextPage = 2;
    _loadingMore = false;
    _hasMore = items != null && items.isNotEmpty;
    _loadMoreError = null;
  }

  void _scheduleFillViewport() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadMore());
  }

  void _onScroll() {
    if (!_scrollResetPending && _scrollController.hasClients) {
      _scrollOffset = _scrollController.offset;
    }
    _maybeLoadMore();
  }

  void _maybeLoadMore() {
    if (!mounted ||
        _scrollResetPending ||
        !TickerMode.valuesOf(context).enabled ||
        !_scrollController.hasClients ||
        _scrollController.position.extentAfter > 600) {
      return;
    }
    _loadMore();
  }

  Future<void> _loadMore() async {
    if (!widget.enablePagination) return;
    if (_loadingMore || !_hasMore || _loadedItems == null) return;
    final generation = _requestGeneration;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final page = await widget.onLoadMore(_nextPage);
      if (!mounted || generation != _requestGeneration) return;
      final seen = _items.map((item) => item.key).toSet();
      final additions = [
        for (final item in page)
          if (seen.add(item.key)) item,
      ];
      setState(() {
        _items = [..._items, ...additions];
        _nextPage++;
        _hasMore = page.isNotEmpty && additions.isNotEmpty;
      });
      if (_hasMore) _scheduleFillViewport();
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _loadMoreError = error);
    } finally {
      if (mounted && generation == _requestGeneration) {
        setState(() => _loadingMore = false);
      }
    }
  }

  /// 「精选歌单」区块：加载 / 错误 / 空 / 网格。只有这一块随分类切换变化。
  /// 网格是懒加载的 sliver；加载、错误、空态放在常驻的切换器里淡入淡出。
  List<Widget> _buildFeaturedSlivers(
    double maxWidth, {
    bool landscape = false,
  }) {
    final loaded = _loadedItems;
    Widget status;
    Key key;
    if (loaded == null) {
      key = ValueKey(
        widget.featured.hasError ? 'featured-error' : 'featured-loading',
      );
      status = widget.featured.hasError && !widget.featured.isLoading
          ? DiscoverySectionError(
              message: discoveryFriendlyError(widget.featured.error!),
              onRetry: widget.onRetry,
            )
          : const DiscoverySectionLoading();
    } else if (_items.isEmpty) {
      key = const ValueKey('featured-empty');
      status = const DiscoverySectionEmpty();
    } else {
      key = ValueKey('featured-grid-${widget.categoryId}');
      status = const SizedBox.shrink();
    }
    return [
      SliverToBoxAdapter(
        key: const ValueKey('featured-status'),
        child: AnimatedSwitcher(
          duration: AppMotion.medium,
          switchInCurve: AppMotion.emphasizedDecelerate,
          switchOutCurve: AppMotion.emphasizedAccelerate,
          // 只按当前内容占位：淡出的旧状态叠在网格上，不把卡片往下推。
          layoutBuilder: (current, previous) => Stack(
            clipBehavior: Clip.none,
            children: [
              for (final child in previous)
                Positioned(top: 0, left: 0, right: 0, child: child),
              ?current,
            ],
          ),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: animation.drive(
                Tween<Offset>(begin: const Offset(0, 0.025), end: Offset.zero),
              ),
              child: child,
            ),
          ),
          child: KeyedSubtree(key: key, child: status),
        ),
      ),
      if (loaded != null && _items.isNotEmpty) ...[
        SliverPlaylistSquareGrid(
          key: ValueKey('featured-grid-${widget.categoryId}'),
          items: landscape && _items.length > 1
              ? _items.skip(1).take(8).toList(growable: false)
              : _items,
          columns: landscape ? landscapeContentColumns : null,
          animateInitialItems: false,
          maxWidth: maxWidth,
        ),
        if (_loadingMore)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: 18),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (_loadMoreError != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Center(
                child: IconButton.filledTonal(
                  tooltip: '重新加载',
                  onPressed: _loadMore,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
            ),
          ),
      ],
    ];
  }

  PlaylistSummary? get _landscapeTopItem {
    final loaded = _loadedItems;
    if (loaded == null || _items.isEmpty) return null;
    return _items.first;
  }

  Widget _landscapeTile(PlaylistSummary item, {int? gridIndex}) {
    final index = gridIndex;
    return PlaylistSquareTile(
      key: ValueKey('discovery-card-${item.key}'),
      summary: item,
      reveal: false,
      focusNode: index == 2 ? discoveryFirstPlaylistFocus : null,
      focusTargets: index != null && index < 4
          ? {LogicalKeyboardKey.arrowUp: discoveryPlaylistAllFocus}
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final constraints = CarDisplayLayout.contentConstraints(
      context,
      maxWidth: 960,
    );
    return LayoutBuilder(
      builder: (context, viewport) {
        final landscape =
            MediaQuery.orientationOf(context) == Orientation.landscape;
        final topItem = landscape ? _landscapeTopItem : null;
        final scrollView = CustomScrollView(
          key: PageStorageKey('discovery-${widget.source.code}-scroll'),
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            // 与歌曲页一致：顶栏留白由 ScrollHeaderInset 提供。
            const SliverToBoxAdapter(child: ScrollHeaderSpacer()),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                landscape ? landscapeRailContentLeft(context) : 12,
                // 上边界由统一常量 portraitContentTopExtent 给出，这里不再加间距。
                0,
                landscape ? landscapeRailMargin : 12,
                ShellBottomArea.contentPadding(context, 156),
              ),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: constraints,
                        child: LeaderboardSpotlight(
                          source: widget.source,
                          columns: landscape ? landscapeContentColumns : null,
                          trailing: landscape
                              ? (topItem == null
                                    ? const SizedBox.shrink()
                                    : _landscapeTile(topItem))
                              : null,
                        ),
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                  ..._buildFeaturedSlivers(
                    constraints.maxWidth,
                    landscape: landscape,
                  ),
                ],
              ),
            ),
          ],
        );
        return scrollView;
      },
    );
  }
}
