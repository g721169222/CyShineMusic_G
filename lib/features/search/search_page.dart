import 'dart:async';

import 'package:flutter/material.dart' hide SearchController;
import 'package:flutter/material.dart' as material show SearchController;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/debug/debug_paint_guard.dart';
import '../../core/device/device_profile.dart';

import '../../core/models/music_info.dart';
import '../../core/models/search_response.dart';
import '../../core/storage/settings_store.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/discovery_focus.dart';
import '../discovery/discovery_content.dart';
import '../discovery/discovery_controller.dart';
import '../music_sources/music_source_action_guard.dart';
import '../player/player_controller.dart';
import '../playlists/playlist_models.dart';
import '../playlists/widgets/add_music_to_playlist.dart';
import '../shell/widgets/portrait_top_nav.dart';
import '../shell/widgets/scrolling_page_header.dart';
import '../shell/widgets/shell_header.dart';
import 'search_controller.dart';
import 'search_history_store.dart';
import 'widgets/quality_picker_sheet.dart';
import 'widgets/catalog_results.dart';
import 'widgets/search_field.dart';
import 'widgets/search_filters.dart';
import 'widgets/tv_search_keyboard.dart';
import '../../theme/app_typography.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  late final material.SearchController _controller;
  late final ScrollController _resultsScrollController;
  AppToastHandle? _searchErrorToast;
  // 兜底：只要拿到过一次结果就留住，任何页面切换都不会让结果区变空白。
  SearchResponse? _stickyResponse;

  @override
  void initState() {
    super.initState();
    _controller = material.SearchController();
    // Loading replaces the list. Each new result starts at the top instead of
    // restoring the previous list's PageStorage offset when it reattaches.
    _resultsScrollController = ScrollController(keepScrollOffset: false);
    final initial = ref.read(searchControllerProvider);
    _controller.text = initial.keyword;
    _stickyResponse = initial.response;
  }

  @override
  void dispose() {
    _dismissSearchErrorToast();
    _controller.dispose();
    _resultsScrollController.dispose();
    super.dispose();
  }

  Future<void> _runSearch({
    String? keyword,
    int page = 1,
    bool scrollToTopOnSuccess = true,
    bool recordHistory = true,
  }) async {
    DebugPaintGuard.disableNow();
    final query = (keyword ?? _controller.text).trim();
    if (query.isEmpty) {
      showAppToast(context, '请输入歌曲、艺人、歌单或专辑', type: AppToastType.warning);
      return;
    }
    _controller.text = query;
    _controller.selection = TextSelection.collapsed(offset: query.length);
    if (_controller.isAttached && _controller.isOpen) {
      _controller.closeView(query);
    }
    // 电视：搜索由遥控器在搜索框/虚拟键盘上确认触发，不再主动清除焦点，
    // 否则结果出来后遥控器无焦点可用（下键从「搜索」键直接落向下方结果）。
    final isTv = DeviceKindScope.maybeOf(context) == DeviceKind.tv;
    _dismissTransientRoutes(releaseFocus: !isTv);
    if (!isTv) _releaseSearchFocus();

    if (recordHistory) {
      ref.read(searchHistoryProvider.notifier).add(query);
    }

    // 搜索结果跟随顶部平台切换按钮。
    final requestedSource = ref.read(selectedDiscoverySourceProvider);
    await ref
        .read(searchControllerProvider.notifier)
        .search(keyword: query, source: requestedSource, page: page);
    if (!scrollToTopOnSuccess || !mounted) return;

    final completedState = ref.read(searchControllerProvider);
    final response = completedState.response;
    final requestStillMatches =
        !completedState.loading &&
        completedState.error == null &&
        completedState.keyword == query &&
        completedState.source == requestedSource &&
        completedState.page == page &&
        response?.page == page;
    if (!requestStillMatches) return;

    _resetResultsScroll();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(searchControllerProvider);

    ref.listen<SearchState>(
      searchControllerProvider,
      _handleSearchStateChanged,
    );

    final searchActive = state.isSearchActive;
    final isTv = DeviceKindScope.maybeOf(context) == DeviceKind.tv;
    // 虚拟键盘：设置里「开启虚拟键盘」显式开关优先；未设置时电视默认开启、
    // 手机/平板默认隐藏。
    final virtualKeyboard = ref.watch(
      settingsProvider.select((s) => s.searchVirtualKeyboard),
    );
    final showVirtualKeyboard = virtualKeyboard ?? isTv;
    // 竖屏顶部用四个文字按钮导航（胶囊导航项已移出胶囊）。
    final portraitNav = topTextNavEnabled(context);
    // 电视：导航条「搜索」确认/下键后，搜索页切到搜索态的第一帧把焦点
    // 送到虚拟键盘首键 a；未开启虚拟键盘时退回搜索框。
    if (isTv && searchActive && searchCapsuleFocusPending) {
      searchCapsuleFocusPending = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (showVirtualKeyboard) {
          requestFocusUntilFocused(
            tvSearchKeyboardKeyFocus[0],
            maxTries: 60,
            interval: const Duration(milliseconds: 120),
          );
        } else {
          PlayerFocusRelay.focusWhenReady(searchFieldFocusKey, maxTries: 90);
        }
      });
    }
    final sticky =
        state.response ??
        (state.keyword.trim().isEmpty ? null : _stickyResponse);
    final displayState = state.response == null && sticky != null
        ? state.copyWith(response: sticky)
        : state;
    return Scaffold(
      body: RepaintBoundary(
        child: Column(
          children: [
            if (searchActive) ...[
              // 竖屏：导航条由壳层悬浮绘制，这里只留出它的高度；
              // 横屏保留「搜索」标题，平台按钮固定在搜索框右侧。
              if (portraitNav)
                SizedBox(
                  height:
                      MediaQuery.viewPaddingOf(context).top +
                      portraitTopNavExtent,
                )
              else
                ShellSectionHeader(
                  title: '搜索',
                  compact: true,
                  fontSize: AppFontSize.headline,
                  // 横屏左右边距与列表一致（40）。
                  horizontalPadding: _pageSide(context),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  contentLeftPadding(context),
                  // 搜索框上边界与推荐页新歌榜格子对齐（统一上边界）。
                  portraitContentTopGap,
                  _controlsSide(context),
                  4,
                ),
                child: Row(
                  children: [
                    Expanded(
                      key: const ValueKey('search-input-slot'),
                      child: NativeSearchField(
                        controller: _controller,
                        onSubmitted: (v) => _runSearch(keyword: v),
                        loading: state.loading,
                        // 清空输入框与结果，仍停留在搜索页。
                        onClear: _clearSearch,
                        // 输入框内按上键回到导航条「搜索」按钮；
                        // 按下键落到虚拟键盘首键 a（仅键盘显示时）。
                        upFocusNode: isTv ? capsuleSearchFocus : null,
                        downFocusNode: showVirtualKeyboard
                            ? tvSearchKeyboardKeyFocus[0]
                            : null,
                      ),
                    ),
                    if (!portraitNav) ...[
                      const SizedBox(width: 10),
                      const SearchPlatformMenu(
                        key: ValueKey('search-platform-menu-slot'),
                      ),
                    ],
                  ],
                ),
              ),
              // 搜索框下方虚拟键盘（26 字母 + 10 数字 + 退格 + 搜索）：
              // 由设置「开启虚拟键盘」控制，开启后显示、关闭后隐藏。
              if (showVirtualKeyboard)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    contentLeftPadding(context),
                    2,
                    _controlsSide(context),
                    4,
                  ),
                  child: TvSearchKeyboard(
                    onCharacter: _insertSearchCharacter,
                    onBackspace: _deleteSearchCharacter,
                    onSearch: _submitSearchFromKeyboard,
                  ),
                ),
              // 搜索记录直接显示在分类标签上面一行。
              SearchHistoryRow(
                onSelected: (keyword) => _runSearch(keyword: keyword),
              ),
              const SearchCategoryTabs(),
              const SizedBox(height: 4),
              Expanded(
                child: state.keyword.trim().isEmpty && sticky == null
                    ? const _SearchPrompt()
                    : CatalogResults(
                        state: displayState,
                        scrollController: _resultsScrollController,
                        onDownload: _openPicker,
                        onPlay: _play,
                        onAddToPlaylist: _selectPlaylistForMusic,
                      ),
              ),
            ] else ...[
              // 发现页：不再有标题、搜索框与右侧平台按钮，只留左上角平台切换。
              // 内容铺满整屏从顶栏下方划过，由渐变遮罩负责淡出，避免出现白色挡块。
              Expanded(
                // 与歌曲页同一套结构：内容滚动时头部保持在顶部渐变之上。
                child: ScrollingPageHeader(
                  topInset:
                      MediaQuery.viewPaddingOf(context).top +
                      (portraitNav
                          ? portraitContentTopExtent
                          : kSectionHeaderExtent),
                  headerBuilder: (context, offset) =>
                      _DiscoveryPlatformHeader(portraitNav: portraitNav),
                  child: const DiscoveryContent(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 电视虚拟键盘：在光标处插入一个字符（替换当前选区）。
  void _insertSearchCharacter(String character) {
    final text = _controller.text;
    final selection = _controller.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final next = text.replaceRange(start, end, character);
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + character.length),
    );
  }

  /// 电视虚拟键盘：退格删除选区或光标前一个字符（代理对/组合字符整体删除）。
  void _deleteSearchCharacter() {
    final text = _controller.text;
    if (text.isEmpty) return;
    final selection = _controller.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    if (start != end) {
      final next = text.replaceRange(start, end, '');
      _controller.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: start),
      );
      return;
    }
    if (start <= 0) return;
    final before = text.substring(0, start);
    final removed = before.characters.isEmpty
        ? 1
        : before.characters.last.length;
    final cut = start - removed;
    final next = text.replaceRange(cut, start, '');
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: cut),
    );
  }

  /// 电视虚拟键盘：点「搜索」按输入框当前内容发起搜索。
  void _submitSearchFromKeyboard() {
    unawaited(_runSearch(keyword: _controller.text));
  }

  /// 清除按钮：关键词和下面的结果一起清掉。
  void _clearSearch() {
    _controller.clear();
    _stickyResponse = null;
    ref.read(searchControllerProvider.notifier).clearResults();
    _resetResultsScroll();
  }

  Future<void> _openPicker(MusicInfo music) async {
    await showQualityPickerSheet(context, music);
  }

  Future<void> _play(MusicInfo music) async {
    final playMode = ref.read(settingsProvider).searchPlayMode;
    // Capture the visible page before awaiting the source check, since a new
    // search or page change may replace the results while it is pending.
    final results = List<MusicInfo>.of(
      ref.read(searchControllerProvider).response?.list ?? [music],
    );
    final available = await ensureOnlineMusicSourcesAvailable(context, [
      music.source,
    ]);
    if (!available || !mounted) return;
    final entry = PlaylistTrack.fromMusicInfo(
      music,
    ).toQueueEntry(playlistId: 'search');
    if (entry == null) return;
    final player = ref.read(playerControllerProvider.notifier);
    switch (playMode) {
      case SearchPlayMode.insertToQueue:
        await player.insertAfterCurrentAndPlay(entry);
        return;
      case SearchPlayMode.playSingle:
        await player.playSingleQueueEntry(entry);
        return;
      case SearchPlayMode.replaceQueue:
        break;
    }
    // Queue only metadata. The player resolves the selected song now and
    // fetches other playback URLs only when those songs are played.
    final queue = [
      for (final result in results)
        ?PlaylistTrack.fromMusicInfo(result).toQueueEntry(playlistId: 'search'),
    ];
    await player.playFromPlaylistQueue(entry, queue);
  }

  Future<void> _selectPlaylistForMusic(MusicInfo music) =>
      showAddMusicToPlaylist(context, ref, music);

  void _dismissTransientRoutes({bool releaseFocus = true}) {
    if (releaseFocus) FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(
      context,
      rootNavigator: true,
    ).popUntil((route) => route.isFirst);
  }

  void _releaseSearchFocus() {
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
    });
  }

  void _handleSearchStateChanged(SearchState? previous, SearchState next) {
    if (!mounted) return;
    if (next.response != null) _stickyResponse = next.response;
    // 只有换关键词 / 分类 / 平台，或开启新一轮搜索（page 回到 1）时才回到
    // 顶部。「加载更多」的状态流转是：
    //   (page=N, loadingMore=false) -> (page=N, loadingMore=true)
    //     -> (page=N+1, loadingMore=false, 新 response)
    // 第二次变化时 loadingMore 已经变回 false，不能用它判断「追加」，
    // 否则仍会被当成翻页变化而跳回第一条。用 page == 上一页 + 1 判断追加。
    if (previous != null) {
      final sameQuery =
          previous.keyword == next.keyword &&
          previous.category == next.category &&
          previous.source == next.source;
      final appending =
          sameQuery && next.page == previous.page + 1 && !next.loading;
      final restarted = sameQuery && next.page < previous.page;
      if (!sameQuery ||
          restarted ||
          (!appending && previous.page != next.page)) {
        _resetResultsScroll();
      }
    }
    if (next.error != null && next.error != previous?.error) {
      _dismissSearchErrorToast();
      _searchErrorToast = showAppToast(
        context,
        next.error!,
        type: AppToastType.error,
      );
    } else if (next.error == null && previous?.error != null) {
      _dismissSearchErrorToast();
    }
  }

  void _resetResultsScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_resultsScrollController.hasClients) return;
      _resultsScrollController.jumpTo(
        _resultsScrollController.position.minScrollExtent,
      );
    });
  }

  void _dismissSearchErrorToast() {
    final toast = _searchErrorToast;
    _searchErrorToast = null;
    dismissAppToast(toast, showRemoveAnimation: false);
  }
}

/// 横屏与列表同宽（40），竖屏 12：搜索页控件行左右边距。
double _controlsSide(BuildContext context) => contentSidePadding(context);

/// 标题行左右边距：竖屏 18，横屏 40。
double _pageSide(BuildContext context) =>
    contentSidePadding(context, portrait: 18);

/// 推荐页顶栏：竖屏是「平台 + 搜索/推荐/列表/设置」四键导航（不再有标题）；
/// 横屏沿用「推荐」标题在上、平台切换按钮在下。
class _DiscoveryPlatformHeader extends StatelessWidget {
  const _DiscoveryPlatformHeader({required this.portraitNav});

  final bool portraitNav;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    final side = _controlsSide(context);
    if (portraitNav) {
      // 导航条由壳层悬浮绘制，内容直接从其下方滚过。
      return const SizedBox.shrink();
    }
    return FloatingHeaderScrim(
      height: top + kSectionHeaderExtent,
      child: Column(
        children: [
          ShellSectionHeader(
            title: '推荐',
            compact: true,
            fontSize: AppFontSize.headline,
            horizontalPadding: _pageSide(context),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(side, 2, side, 4),
            child: Row(
              children: [
                const SearchPlatformMenu(
                  key: ValueKey('discovery-platform-menu'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 搜索页在没输入关键词时的提示。
class _SearchPrompt extends StatelessWidget {
  const _SearchPrompt();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          contentLeftPadding(context, portrait: 32),
          0,
          contentSidePadding(context, portrait: 32),
          0,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_rounded,
              size: 44,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 14),
            Text(
              '请输入要搜索的歌曲、艺人、歌单、专辑',
              key: const ValueKey('search-empty-prompt'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontSize.body,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
