import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/dio_factory.dart';
import '../../core/api/music_api.dart';
import '../../core/models/enums.dart';
import '../../core/models/catalog_result.dart';
import '../../core/models/search_response.dart';
import '../../core/models/search_category.dart';
import '../../core/services/app_logger.dart';
import '../../core/storage/settings_store.dart';

class SearchQuery {
  const SearchQuery({
    required this.keyword,
    required this.source,
    required this.page,
    this.category = SearchCategory.songs,
  });

  final String keyword;
  final MusicSource source;
  final int page;
  final SearchCategory category;

  SearchQuery copyWith({
    String? keyword,
    MusicSource? source,
    int? page,
    SearchCategory? category,
  }) => SearchQuery(
    keyword: keyword ?? this.keyword,
    source: source ?? this.source,
    page: page ?? this.page,
    category: category ?? this.category,
  );

  @override
  bool operator ==(Object other) =>
      other is SearchQuery &&
      other.keyword == keyword &&
      other.source == source &&
      other.page == page &&
      other.category == category;

  @override
  int get hashCode => Object.hash(keyword, source, page, category);
}

class SearchState {
  const SearchState({
    this.keyword = '',
    this.category = SearchCategory.songs,
    this.source = MusicSource.all,
    this.page = 1,
    this.loading = false,
    this.loadingMore = false,
    this.error,
    this.response,
    this.searchActive = false,
  });

  final String keyword;
  final SearchCategory category;
  final MusicSource source;
  final int page;
  final bool loading;

  /// 正在加载下一页（向下滚动/焦点到底时追加 30 项），不遮挡已显示结果。
  final bool loadingMore;
  final String? error;
  final SearchResponse? response;
  final bool searchActive;

  /// 当前是否在显示「搜索结果」视图。只由 [searchActive] 决定：
  /// 保存着上一次的搜索（关键词 + 结果）时也可以回到发现页，
  /// 再点「搜索」就能原样看到这份结果。
  bool get isSearchActive => searchActive;

  /// 是否已经有搜索内容（关键词或结果），用于决定「搜索」按钮是否复原旧结果。
  bool get hasSearchContent => keyword.trim().isNotEmpty || response != null;

  SearchState copyWith({
    SearchCategory? category,
    String? keyword,
    MusicSource? source,
    int? page,
    bool? loading,
    bool? loadingMore,
    Object? error = _sentinel,
    Object? response = _sentinel,
    bool? searchActive,
  }) => SearchState(
    category: category ?? this.category,
    keyword: keyword ?? this.keyword,
    source: source ?? this.source,
    page: page ?? this.page,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: identical(error, _sentinel) ? this.error : error as String?,
    response: identical(response, _sentinel)
        ? this.response
        : response as SearchResponse?,
    searchActive: searchActive ?? this.searchActive,
  );

  static const _sentinel = Object();
}

/// 搜索会话的进程内快照：provider 被重建（音源状态刷新、页面重建等）时，
/// 用它把上一次的关键词与结果接回来。只有清除按钮 / 回到发现 / 重启才丢。
class SearchSessionSnapshot {
  static SearchState? state;
  static final Map<SearchQuery, SearchResponse> responses =
      <SearchQuery, SearchResponse>{};
  static final Map<SearchCategory, int> categoryPages = <SearchCategory, int>{};

  static void reset() {
    state = null;
    responses.clear();
    categoryPages.clear();
  }
}

class SearchController extends Notifier<SearchState> {
  Object? _activeRequest;
  final Map<SearchQuery, SearchResponse> _responseCache =
      <SearchQuery, SearchResponse>{};
  int _settingsRevision = 0;
  final Map<SearchCategory, int> _categoryPages = {};
  final Map<SearchQuery, Future<SearchResponse>> _inFlight =
      <SearchQuery, Future<SearchResponse>>{};

  @override
  SearchState build() {
    if (SearchSessionSnapshot.responses.isNotEmpty) {
      _responseCache.addAll(SearchSessionSnapshot.responses);
    }
    if (SearchSessionSnapshot.categoryPages.isNotEmpty) {
      _categoryPages.addAll(SearchSessionSnapshot.categoryPages);
    }
    // ignore: deprecated_member_use
    ref.listenSelf((previous, next) => SearchSessionSnapshot.state = next);
    ref.onDispose(() {
      _activeRequest = null;
      _settingsRevision++;
      _responseCache.clear();
      _inFlight.clear();
    });
    ref.listen<Set<MusicSource>>(effectiveSearchSourcesProvider, (
      previous,
      next,
    ) {
      _activeRequest = Object();
      _settingsRevision++;
      _categoryPages.clear();
      _inFlight.clear();
      _responseCache.removeWhere(
        (query, _) =>
            query.source == MusicSource.all ||
            (query.source != MusicSource.all && !next.contains(query.source)),
      );
      final hasSearch = state.hasSearchContent;
      final activeSource = hasSearch
          ? _sourceEnabled(state.source, next)
                ? state.source
                : _defaultSearchSource(next)
          : _defaultSearchSource(next);
      final keyword = state.keyword;
      final shouldResearch =
          hasSearch &&
          activeSource != state.source &&
          keyword.trim().isNotEmpty;
      // 音源状态刷新（启动检查、开关音源）不应把已有结果清空：保留旧结果，
      // 新结果回来后再替换，避免切页面时出现空白。
      state = state.copyWith(
        source: activeSource,
        page: 1,
        loading: false,
        error: null,
      );
      if (shouldResearch) {
        unawaited(search(keyword: keyword, source: activeSource));
      }
    });
    ref.listen<MusicSource>(
      settingsProvider.select((settings) => settings.defaultSearchSource),
      (previous, next) {
        if (state.hasSearchContent) return;
        final source = _defaultSearchSource();
        if (state.source == source) return;
        state = state.copyWith(source: source);
      },
    );
    ref.listen<List<MusicSource>>(
      settingsProvider.select((settings) => settings.discoverySourceOrder),
      (previous, next) {
        if (state.source == MusicSource.all) _activeRequest = Object();
        _settingsRevision++;
        _categoryPages.clear();
        _inFlight.clear();
        _responseCache.removeWhere(
          (query, _) => query.source == MusicSource.all,
        );
        if (state.isSearchActive &&
            state.source == MusicSource.all &&
            state.keyword.trim().isNotEmpty) {
          unawaited(search(keyword: state.keyword, source: MusicSource.all));
        }
      },
    );
    final restored = SearchSessionSnapshot.state;
    if (restored != null) {
      // 快照里可能残留着「加载中」，复原时必须落回静止态。
      return restored.copyWith(loading: false, loadingMore: false, error: null);
    }
    return SearchState(source: _defaultSearchSource());
  }

  void setSource(MusicSource source) {
    final enabled = ref.read(effectiveSearchSourcesProvider);
    if (source != MusicSource.all && !enabled.contains(source)) return;
    if (source == state.source) return;
    _categoryPages.clear();
    state = state.copyWith(source: source);
    if (state.keyword.trim().isNotEmpty) {
      search(keyword: state.keyword, source: source, page: 1);
    }
  }

  void setCategory(SearchCategory category) {
    if (category == state.category) return;
    // 每个分类都从第一页（前 30 项）重新开始，之后滚动到底逐页追加。
    _categoryPages.clear();
    state = state.copyWith(
      category: category,
      page: 1,
      loadingMore: false,
      response: null,
      error: null,
    );
    if (state.keyword.isNotEmpty) {
      unawaited(search(keyword: state.keyword, page: 1));
    }
  }

  Future<void> search({
    required String keyword,
    MusicSource? source,
    int page = 1,
  }) async {
    final cleaned = keyword.trim();
    if (cleaned.isEmpty) {
      state = state.copyWith(error: '请输入歌名、歌手或专辑');
      return;
    }

    final activeSource = source ?? state.source;
    if (cleaned != state.keyword || activeSource != state.source) {
      _categoryPages.clear();
    }
    final revision = _settingsRevision;
    final query = SearchQuery(
      keyword: cleaned,
      source: activeSource,
      page: page,
      category: state.category,
    );

    // Identity-only marker: the underlying SDK fan-out doesn't accept a
    // CancelToken, so we just stamp each call with a fresh Object() and
    // discard the result if a newer call has started since.
    final request = Object();
    _activeRequest = request;

    // 一律保留已有结果：新结果回来再替换，中途任何页面切换都不会变空白。
    final keepResponse = state.response != null;
    state = state.copyWith(
      keyword: cleaned,
      source: activeSource,
      page: page,
      loading: false,
      loadingMore: false,
      error: null,
      searchActive: true,
      response: keepResponse ? state.response : null,
    );

    final cached = _responseCache[query];
    if (cached != null) {
      state = state.copyWith(response: cached);
      return;
    }

    state = state.copyWith(loading: true);
    final existing = _inFlight[query];
    final future =
        existing ??
        Future<SearchResponse>.sync(
          () => ref
              .read(musicApiProvider)
              .searchContent(
                keyword: cleaned,
                source: activeSource,
                category: query.category,
                page: page,
              ),
        );
    if (existing == null) {
      _inFlight[query] = future;
    }
    unawaited(
      AppLogger.write(
        'search',
        '${existing == null ? 'START' : 'JOIN'} keyword="$cleaned" '
            'source=${activeSource.code} page=$page '
            'adapter=${currentNetworkAdapterLabel()}',
      ),
    );
    try {
      final result = await future;
      // Catalog failures are returned as notices, not thrown. Keep them
      // retryable when a user switches categories or submits the query again.
      if (revision == _settingsRevision && result.notices.isEmpty) {
        if (_responseCache.length >= 48) {
          _responseCache.remove(_responseCache.keys.first);
        }
        _responseCache[query] = result;
        SearchSessionSnapshot.responses[query] = result;
      }
      if (!identical(request, _activeRequest)) return;
      unawaited(
        AppLogger.write(
          'search',
          'OK keyword="$cleaned" source=${activeSource.code} '
              'page=$page count=${result.list.length}',
        ),
      );
      state = state.copyWith(loading: false, response: result, error: null);
    } on DioException catch (e) {
      if (!identical(request, _activeRequest)) return;
      unawaited(
        AppLogger.write(
          'search',
          'FAIL keyword="$cleaned" source=${activeSource.code} '
              'page=$page error=$e',
        ),
      );
      state = state.copyWith(loading: false, error: describeDioError(e));
    } catch (e) {
      if (!identical(request, _activeRequest)) return;
      unawaited(
        AppLogger.write(
          'search',
          'FAIL keyword="$cleaned" source=${activeSource.code} '
              'page=$page error=$e',
        ),
      );
      state = state.copyWith(loading: false, error: e.toString());
    } finally {
      if (existing == null && identical(_inFlight[query], future)) {
        _inFlight.remove(query);
      }
    }
  }

  /// 向下滚动到底 / 遥控器焦点到底时追加下一页（每页 30 项），
  /// 结果合并到当前列表末尾；已在加载或没有更多时直接忽略。
  Future<void> loadMore() async {
    final current = state;
    final prev = current.response;
    if (current.loading || current.loadingMore) return;
    if (prev == null) return;
    if (current.keyword.trim().isEmpty) return;
    if (prev.allPage <= current.page) return;
    final nextPage = current.page + 1;
    final category = current.category;
    final keyword = current.keyword.trim();
    final source = current.source;
    final request = Object();
    _activeRequest = request;
    state = current.copyWith(loadingMore: true);
    try {
      final result = await ref
          .read(musicApiProvider)
          .searchContent(
            keyword: keyword,
            source: source,
            category: category,
            page: nextPage,
          );
      if (!identical(request, _activeRequest)) return;
      final latest = state;
      final base = latest.response ?? prev;
      final merged = _mergePage(base, result, category, nextPage);
      state = latest.copyWith(
        loadingMore: false,
        page: nextPage,
        response: merged,
      );
      unawaited(
        AppLogger.write(
          'search',
          'MORE keyword="$keyword" source=${source.code} '
              'page=$nextPage count=${merged.visibleCount}',
        ),
      );
    } catch (e) {
      if (!identical(request, _activeRequest)) return;
      unawaited(
        AppLogger.write(
          'search',
          'MORE_FAIL keyword="$keyword" source=${source.code} '
              'page=$nextPage error=$e',
        ),
      );
      state = state.copyWith(loadingMore: false);
    }
  }

  SearchResponse _mergePage(
    SearchResponse prev,
    SearchResponse next,
    SearchCategory category,
    int page,
  ) {
    if (category == SearchCategory.songs) {
      final seen = prev.list.map((m) => '${m.source.code}:${m.id}').toSet();
      final appended = next.list.where(
        (m) => seen.add('${m.source.code}:${m.id}'),
      );
      return SearchResponse(
        list: [...prev.list, ...appended],
        page: page,
        limit: next.limit,
        allPage: next.allPage,
        total: next.total > prev.total ? next.total : prev.total,
        source: next.source,
        catalog: prev.catalog,
        notices: prev.notices,
      );
    }
    final oldItems = prev.catalog[category] ?? const <CatalogItem>[];
    final seen = oldItems.map((item) => item.key).toSet();
    final added = (next.catalog[category] ?? const <CatalogItem>[])
        .where((item) => seen.add(item.key))
        .toList(growable: false);
    final mergedCatalog = Map<SearchCategory, List<CatalogItem>>.of(
      prev.catalog,
    );
    mergedCatalog[category] = [...oldItems, ...added];
    return SearchResponse(
      list: prev.list,
      page: page,
      limit: next.limit,
      allPage: next.allPage,
      total: next.total > prev.total ? next.total : prev.total,
      source: prev.source,
      catalog: mergedCatalog,
      notices: prev.notices,
    );
  }

  void retry() {
    _responseCache.remove(
      SearchQuery(
        keyword: state.keyword,
        source: state.source,
        page: state.page,
        category: state.category,
      ),
    );
    unawaited(search(keyword: state.keyword, page: state.page));
  }

  void clearError() {
    if (state.error != null) state = state.copyWith(error: null);
  }

  /// 从胶囊「搜索」进入搜索页：已经有搜索词或结果时原样保留，页面之间来回
  /// 切换不丢结果；只有搜索框右侧的清除按钮才会清空。
  void openSearchPage() {
    if (state.hasSearchContent) {
      if (!state.searchActive) state = state.copyWith(searchActive: true);
      return;
    }
    _categoryPages.clear();
    _activeRequest = Object();
    state = SearchState(
      source: _defaultSearchSource(),
      category: SearchCategory.songs,
      searchActive: true,
    );
  }

  /// 搜索框右侧的清除按钮：关键词与结果一起清空，回到输入提示。
  void clearResults() {
    _categoryPages.clear();
    _activeRequest = Object();
    _responseCache.clear();
    _inFlight.clear();
    state = SearchState(source: _defaultSearchSource(), searchActive: true);
  }

  /// 从搜索页回发现页：只切视图，**不**清空关键词与结果。
  /// 只有搜索框右侧的清除按钮（[clearResults]）才会把搜索清掉。
  void resetToDiscovery() {
    if (!state.searchActive) return;
    state = state.copyWith(searchActive: false, loading: false, error: null);
  }

  bool _sourceEnabled(MusicSource source, Set<MusicSource> enabled) =>
      source == MusicSource.all || enabled.contains(source);

  MusicSource _defaultSearchSource([Set<MusicSource>? enabledSources]) {
    final settings = ref.read(settingsProvider);
    final enabled =
        enabledSources ??
        ref.read<Set<MusicSource>>(effectiveSearchSourcesProvider);
    return settings.effectiveDefaultSearchSource(enabled);
  }
}

final searchControllerProvider =
    NotifierProvider<SearchController, SearchState>(SearchController.new);
