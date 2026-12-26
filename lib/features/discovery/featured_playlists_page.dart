import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/discovery_focus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/music_api.dart';
import '../../core/models/enums.dart';
import '../../core/models/playlist_category.dart';
import '../../core/models/playlist_summary.dart';
import '../../core/ui/app_refresh_indicator.dart';
import '../../core/device/device_profile.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/car_display_layout.dart';
import '../../core/ui/focusable_tap.dart';
import '../shell/shell_bottom_area.dart';
import '../shell/widgets/portrait_top_nav.dart';
import 'widgets/landscape_page_title_row.dart';
import 'discovery_controller.dart';
import 'widgets/discovery_helpers.dart';
import 'widgets/discovery_placeholders.dart';
import 'widgets/playlist_square_grid.dart';
import '../../core/ui/app_corner.dart';
import '../../theme/app_typography.dart';

/// 「精选歌单 · 查看全部」：与官方排行榜的查看全部同构。
///
/// 平台的全部筛选方式沉到页面最顶部，筛选结果复用发现页的圆角正方形格子；
/// 原来挂在发现页右下角的分类悬浮按钮随之退场，筛选入口只保留在这里。
class FeaturedPlaylistsPage extends ConsumerStatefulWidget {
  const FeaturedPlaylistsPage({super.key, required this.source});

  final MusicSource source;

  @override
  ConsumerState<FeaturedPlaylistsPage> createState() =>
      _FeaturedPlaylistsPageState();
}

class _FeaturedPlaylistsPageState extends ConsumerState<FeaturedPlaylistsPage> {
  late final ScrollController _controller;

  late String _categoryId;

  var _items = const <PlaylistSummary>[];
  var _nextPage = 2;
  var _hasMore = false;
  var _firstLoading = true;
  var _loadingMore = false;
  Object? _error;
  Object? _loadMoreError;
  var _generation = 0;
  bool _pendingInitialGridFocus = true;

  MusicSource get source => widget.source;

  /// 单页条数：竖屏 3 列 / 横屏 6 列，各 10 行。
  var _pageSize = 30;

  @override
  void initState() {
    super.initState();
    _categoryId = ref.read(selectedDiscoveryCategoryProvider(source));
    _controller = ScrollController()..addListener(_onScroll);
    // 单页条数取自屏幕方向，必须等首帧后 MediaQuery 可用再拉数据。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _pageSize = playlistSquarePageSize(context);
      _reload();
    });
  }

  @override
  void dispose() {
    _generation++;
    _controller
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    if (_controller.position.extentAfter > 600) return;
    _loadMore();
  }

  Future<void> _reload() async {
    final generation = ++_generation;
    setState(() {
      _firstLoading = true;
      _loadingMore = false;
      _error = null;
      _loadMoreError = null;
    });
    try {
      final page = await ref
          .read(musicApiProvider)
          .featuredPlaylists(
            source: source,
            page: 1,
            limit: _pageSize,
            categoryId: _categoryId,
          );
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = page;
        _nextPage = 2;
        _hasMore = page.isNotEmpty;
        _firstLoading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && generation == _generation) _fillViewport();
      });
      // 电视：从发现页「查看全部」进来、首屏数据到达后，焦点默认落第一格。
      if (_pendingInitialGridFocus && page.isNotEmpty) {
        _pendingInitialGridFocus = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || generation != _generation) return;
          if (DeviceKindScope.maybeOf(context) == DeviceKind.tv) {
            PlayerFocusRelay.focusWhenReady(featuredGridFirstFocusKey);
          }
        });
      }
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = error;
        _firstLoading = false;
      });
    }
  }

  void _fillViewport() {
    if (!_controller.hasClients) return;
    if (_controller.position.extentAfter <= 600) _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _firstLoading || !_hasMore) return;
    final generation = _generation;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final page = await ref
          .read(musicApiProvider)
          .featuredPlaylists(
            source: source,
            page: _nextPage,
            limit: _pageSize,
            categoryId: _categoryId,
          );
      if (!mounted || generation != _generation) return;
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
      if (_hasMore) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && generation == _generation) _fillViewport();
        });
      }
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() => _loadMoreError = error);
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loadingMore = false);
      }
    }
  }

  void _selectCategory(String categoryId) {
    if (categoryId == _categoryId) return;
    _categoryId = categoryId;
    ref
        .read(selectedDiscoveryCategoryProvider(source).notifier)
        .select(categoryId);
    if (_controller.hasClients) _controller.jumpTo(0);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final categories = playlistCatalogCategoriesFor(source);
    final savedCategory = ref.watch(selectedDiscoveryCategoryProvider(source));
    if (savedCategory != _categoryId) _categoryId = savedCategory;
    return _buildFixedHeader(context, categories, savedCategory);
  }

  /// 竖屏与横屏统一：顶部导航条常驻，内容从导航条下方开始，歌单格子按
  /// 推荐页的圆角正方形格子从上到下排列（竖屏 3 列、横屏 4 列）。
  Widget _buildFixedHeader(
    BuildContext context,
    List<PlaylistCatalogCategory> categories,
    String savedCategory,
  ) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final top = MediaQuery.viewPaddingOf(context).top;
    void goBack() {
      if (context.canPop()) {
        context.pop();
        return;
      }
      context.go('/');
    }

    final headerTop =
        top + (landscape ? portraitContentTopExtent : portraitTopNavExtent + 8);
    const titleRowHeight = 48.0;
    final headerHeight = headerTop + titleRowHeight;
    final titlePadding = EdgeInsets.fromLTRB(
      contentLeftPadding(context, portrait: 14),
      0,
      contentSidePadding(context, portrait: 14),
      0,
    );
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: AppRefreshIndicator(
              onRefresh: _reload,
              child: CustomScrollView(
                key: PageStorageKey('featured-playlists-${source.code}-scroll'),
                controller: _controller,
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverToBoxAdapter(child: SizedBox(height: headerHeight)),
                  if (categories.length > 1)
                    SliverToBoxAdapter(
                      child: _CategoryFilterBar(
                        categories: categories,
                        selectedId: savedCategory,
                        onSelected: _selectCategory,
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        contentLeftPadding(context, portrait: 14),
                        6,
                        contentSidePadding(context, portrait: 14),
                        14,
                      ),
                      child: _buildSummaryRow(context),
                    ),
                  ),
                  ..._buildGrid(context),
                ],
              ),
            ),
          ),
          Positioned(
            top: headerTop,
            left: titlePadding.left,
            right: titlePadding.right,
            child: LandscapePageTitleRow(
              title: '精选歌单',
              backRelayKey: featuredTopBackFocusKey,
              onBack: goBack,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.secondaryContainer,
            borderRadius: BorderRadius.circular(appRectRadius),
          ),
          child: Icon(
            Icons.library_music_rounded,
            color: Theme.of(context).colorScheme.onSecondaryContainer,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${source.label}精选歌单',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                '已收录 ${_items.length} 个歌单 · 下滑自动加载更多',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildGrid(BuildContext context) {
    if (_firstLoading) {
      return const [
        SliverToBoxAdapter(
          child: SizedBox(
            height: 320,
            child: Padding(
              padding: EdgeInsets.only(bottom: 80),
              child: DiscoveryLoading(),
            ),
          ),
        ),
      ];
    }
    final error = _error;
    if (error != null) {
      return [
        SliverToBoxAdapter(
          child: SizedBox(
            height: 360,
            child: DiscoveryError(
              message: discoveryFriendlyError(error),
              onRetry: _reload,
            ),
          ),
        ),
      ];
    }
    if (_items.isEmpty) {
      return const [
        SliverToBoxAdapter(
          child: SizedBox(
            height: 320,
            child: Padding(
              padding: EdgeInsets.only(bottom: 80),
              child: DiscoverySectionEmpty(),
            ),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
          contentLeftPadding(context),
          0,
          contentSidePadding(context),
          ShellBottomArea.contentPadding(context, 156),
        ),
        sliver: SliverPlaylistSquareGrid(
          key: ValueKey('featured-playlists-grid-${source.code}-$_categoryId'),
          items: _items,
          firstTileFocus: featuredPlaylistsFirstFocus,
          firstTileRelayKey: featuredGridFirstFocusKey,
          // 有筛选条时第一排上键回筛选条，否则回顶栏返回键。
          firstRowUpRelayKey: playlistCatalogCategoriesFor(source).length > 1
              ? featuredFilterFirstFocusKey
              : featuredTopBackFocusKey,
          maxWidth: CarDisplayLayout.contentConstraints(
            context,
            maxWidth: 1040,
          ).maxWidth,
        ),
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
    ];
  }
}

/// 平台的全部歌单筛选方式，横排贴在页面最顶部。
class _CategoryFilterBar extends StatelessWidget {
  const _CategoryFilterBar({
    required this.categories,
    required this.selectedId,
    required this.onSelected,
  });

  final List<PlaylistCatalogCategory> categories;
  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 46,
      child: ListView.separated(
        key: const ValueKey('featured-playlists-filters'),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.only(
          left: contentLeftPadding(context, portrait: 12),
          right: contentSidePadding(context, portrait: 12),
        ),
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = categories[index];
          final selected = category.id == selectedId;
          return Center(
            // 电视遥控：筛选按钮可被方向键选中，确认键切换筛选；
            // 上键去顶栏返回键，下键回歌单网格第一格。
            child: FocusableTap(
              key: ValueKey('playlist-category-focus-${category.id}'),
              relayKey: index == 0 ? featuredFilterFirstFocusKey : null,
              borderRadius: BorderRadius.circular(appRectRadius),
              keyActions: {
                LogicalKeyboardKey.arrowUp: () =>
                    PlayerFocusRelay.focus(featuredTopBackFocusKey),
                LogicalKeyboardKey.arrowDown: () =>
                    PlayerFocusRelay.focus(featuredGridFirstFocusKey),
              },
              onTap: () => onSelected(category.id),
              child: ExcludeFocus(
                child: ChoiceChip(
                  key: ValueKey('playlist-category-${category.id}'),
                  label: Text(category.label),
                  selected: selected,
                  showCheckmark: false,
                  labelStyle: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected
                        ? scheme.onSecondaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                  selectedColor: scheme.secondaryContainer,
                  backgroundColor: scheme.surfaceContainerHigh,
                  side: BorderSide(
                    color: selected
                        ? scheme.primary.withValues(alpha: 0.25)
                        : scheme.outlineVariant.withValues(alpha: 0.30),
                  ),
                  onSelected: (_) => onSelected(category.id),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
