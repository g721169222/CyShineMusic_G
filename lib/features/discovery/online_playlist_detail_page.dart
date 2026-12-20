import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/device/device_profile.dart';
import '../../core/ui/discovery_focus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:prism_ui/icons/icons.dart' as glyph;

import '../../core/api/music_api.dart';
import '../shell/shell_bottom_area.dart';
import '../shell/shell_toolbar_visibility.dart';
import '../../core/models/enums.dart';
import '../../core/models/music_info.dart';
import '../../core/models/music_query.dart';
import 'widgets/collection_search_status.dart';
import '../../core/models/online_collection_kind.dart';
import '../../core/models/playlist_info.dart';
import '../../core/models/playlist_summary.dart';
import '../../core/services/app_logger.dart';
import '../../core/services/batch_download_controller.dart';
import '../../core/storage/settings_store.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/app_refresh_indicator.dart';
import '../../core/ui/app_scrollbar.dart';
import '../../core/ui/cover_placeholder.dart';
import '../../core/ui/car_display_layout.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/container_transform.dart';
import '../../core/ui/focusable_tap.dart';
import '../../core/ui/music_action_glyphs.dart';
import '../../core/ui/widgets/app_navigation_button.dart';
import '../../core/ui/widgets/batch_selection_button.dart';
import '../../core/ui/route_settle.dart';
import '../downloads/download_history_store.dart';
import '../downloads/download_progress.dart';
import '../music_sources/music_source_action_guard.dart';
import '../player/player_controller.dart';
import '../playlists/playlist_browser_sheet.dart';
import '../playlists/playlist_models.dart';
import '../playlists/playlist_store.dart';
import '../playlists/widgets/immersive_playlist_chrome.dart';
import '../playlists/widgets/add_music_to_playlist.dart';
import '../playlists/widgets/playlist_detail_actions.dart';
import '../songs/songs_toolbar_state.dart';
import '../playlists/widgets/playlist_detail_landscape_header.dart';
import '../songs/widgets/songs_placeholders.dart';
import '../shell/widgets/portrait_top_nav.dart';
import '../playlists/widgets/playlist_wide_layout.dart';
import '../search/widgets/quality_picker_sheet.dart';
import '../search/widgets/search_result_tile.dart';
import 'current_playlist_completion_loader.dart';
import 'discovery_controller.dart';
import '../../core/ui/app_corner.dart';

class OnlinePlaylistDetailPage extends ConsumerStatefulWidget {
  const OnlinePlaylistDetailPage({
    super.key,
    required this.source,
    required this.playlistId,
    this.kind = OnlineCollectionKind.playlist,
    this.summary,
  });

  final MusicSource source;
  final String playlistId;
  final OnlineCollectionKind kind;
  final PlaylistSummary? summary;

  @override
  ConsumerState<OnlinePlaylistDetailPage> createState() =>
      _OnlinePlaylistDetailPageState();
}

class _OnlinePlaylistDetailPageState
    extends ConsumerState<OnlinePlaylistDetailPage> {
  static const _summaryCacheLimit = 48;

  int _trackLimit = onlinePlaylistDetailInitialTrackLimit;
  PlaylistInfo? _lastPlaylist;
  PlaylistSummary? _summary;
  bool _saving = false;
  bool _removingFavorite = false;
  // 从卡片打开时总是从顶部开始，不恢复上次离开时的位置。
  final ScrollController _scrollController =
      ContainerTransformScrollController();
  final TextEditingController _searchController = TextEditingController();
  bool _batchMode = false;
  bool _batchSubmitting = false;
  final Set<String> _selectedTrackIds = {};
  List<MusicInfo> _visibleTracks = const [];
  LocalHistoryEntry? _batchHistory;
  late final StateController<bool> _shellToolbarController;
  bool? _toolbarVisibilityBeforeBatch;

  /// 进入动画途中拿到数据时先保持骨架，过渡结束再整页换成歌单：整页重建会
  /// 和容器变换抢帧，还会卸载正在飞行的封面 Hero。
  bool _holdSkeleton = false;
  bool _routeChecked = false;

  OnlinePlaylistIdentity get _identity =>
      (source: widget.source, id: widget.playlistId, kind: widget.kind);

  int get _savedTrackLimit =>
      ref.read(onlinePlaylistTrackLimitCacheProvider)[_identity] ??
      onlinePlaylistDetailInitialTrackLimit;

  OnlinePlaylistKey get _key => OnlinePlaylistKey(
    source: widget.source,
    id: widget.playlistId,
    kind: widget.kind,
    maxTracks: _trackLimit,
  );

  @override
  void initState() {
    super.initState();
    // 电视：详情数据加载完成后再把焦点固定到「播放全部」按钮；
    // 加载骨架期间该按钮尚未挂载，按短周期重试直到挂载并拿到焦点。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (DeviceKindScope.maybeOf(context) != DeviceKind.tv) return;
      requestFocusUntilFocused(
        detailPlayAllFocus,
        maxTries: 150,
        interval: const Duration(milliseconds: 200),
        isCancelled: () => !mounted,
      );
    });
    _shellToolbarController = ref.read(shellToolbarVisibleProvider.notifier);
    _trackLimit = _savedTrackLimit;
    _summary =
        widget.summary ??
        ref.read(onlinePlaylistSummaryCacheProvider)[_identity];
    _cacheSummary(_summary);
    _rememberCurrentSelection();
  }

  void _syncCurrentSelectionName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final current = ref.read(currentOnlinePlaylistSelectionProvider);
    if (current == null ||
        current.source != widget.source ||
        current.id != widget.playlistId ||
        current.kind != widget.kind ||
        current.name == trimmed) {
      return;
    }
    final updated = CurrentOnlinePlaylistSelection(
      source: current.source,
      id: current.id,
      kind: current.kind,
      name: trimmed,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final latest = ref.read(currentOnlinePlaylistSelectionProvider);
      if (latest == null ||
          latest.source != updated.source ||
          latest.id != updated.id ||
          latest.kind != updated.kind) {
        return;
      }
      ref.read(currentOnlinePlaylistSelectionProvider.notifier).state = updated;
    });
  }

  /// 歌单 / 榜单 / 艺人 / 专辑都一样：打开过就成为歌曲页的「当前歌单」。
  void _rememberCurrentSelection() {
    final selection = CurrentOnlinePlaylistSelection(
      source: widget.source,
      id: widget.playlistId,
      kind: widget.kind,
      name: _summary?.name,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(currentOnlinePlaylistSelectionProvider.notifier).state =
          selection;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeChecked) return;
    _routeChecked = true;
    // 数据已在缓存里时首帧就是完整页面，不需要等。
    if (ref.read(onlinePlaylistDetailProvider(_key)).hasValue) return;
    _holdSkeleton = deferUntilRouteSettled(context, () {
      if (mounted) setState(() => _holdSkeleton = false);
    });
  }

  @override
  void didUpdateWidget(covariant OnlinePlaylistDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final identityChanged =
        oldWidget.source != widget.source ||
        oldWidget.playlistId != widget.playlistId ||
        oldWidget.kind != widget.kind;
    if (identityChanged) {
      _batchSubmitting = false;
      _closeBatch();
      _trackLimit = _savedTrackLimit;
      _lastPlaylist = null;
      _searchController.clear();
      _summary =
          widget.summary ??
          ref.read(onlinePlaylistSummaryCacheProvider)[_identity];
      _saving = false;
      _removingFavorite = false;
    } else if (widget.summary != null) {
      _summary = widget.summary;
    }
    _cacheSummary(_summary);
    if (identityChanged) _rememberCurrentSelection();
  }

  void _cacheSummary(PlaylistSummary? summary) {
    if (summary == null) return;
    final cache = ref.read(onlinePlaylistSummaryCacheProvider);
    if (cache.length >= _summaryCacheLimit && !cache.containsKey(_identity)) {
      cache.remove(cache.keys.first);
    }
    cache[_identity] = summary;
  }

  @override
  void dispose() {
    _restoreToolbarAfterBatch(defer: true);
    _batchMode = false;
    _batchHistory?.remove();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String _trackKey(MusicInfo music) => '${music.source.code}:${music.id}';

  void _openBatch() {
    if (_batchMode || _visibleTracks.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _toolbarVisibilityBeforeBatch ??= _shellToolbarController.state;
    _shellToolbarController.state = false;
    setState(() {
      _batchMode = true;
      _selectedTrackIds.clear();
    });
    _batchHistory = LocalHistoryEntry(
      onRemove: () {
        _batchHistory = null;
        if (mounted && _batchMode) _closeBatch();
      },
    );
    ModalRoute.of(context)?.addLocalHistoryEntry(_batchHistory!);
  }

  void _closeBatch() {
    if (_batchSubmitting) return;
    if (_batchHistory != null) {
      _batchHistory!.remove();
      return;
    }
    if (!mounted) return;
    setState(() {
      _batchMode = false;
      _selectedTrackIds.clear();
    });
    _restoreToolbarAfterBatch();
  }

  void _restoreToolbarAfterBatch({bool defer = false}) {
    final previous = _toolbarVisibilityBeforeBatch;
    if (previous == null) return;
    _toolbarVisibilityBeforeBatch = null;
    final controller = _shellToolbarController;
    void restore() {
      if (controller.mounted) controller.state = previous;
    }

    if (defer) {
      scheduleMicrotask(restore);
    } else {
      restore();
    }
  }

  void _toggleSelection(MusicInfo music) {
    if (_batchSubmitting) return;
    final id = _trackKey(music);
    setState(() {
      if (!_selectedTrackIds.add(id)) _selectedTrackIds.remove(id);
    });
  }

  void _toggleSelectAll() {
    if (_batchSubmitting) return;
    final ids = _visibleTracks.map(_trackKey).toSet();
    final allSelected = ids.isNotEmpty && ids.every(_selectedTrackIds.contains);
    setState(() {
      _selectedTrackIds.clear();
      if (!allSelected) _selectedTrackIds.addAll(ids);
    });
  }

  Future<bool> _playSelected(
    PlaylistInfo playlist,
    List<MusicInfo> selected,
  ) async {
    final selection = PlaylistInfo(
      id: playlist.id,
      name: playlist.name,
      source: playlist.source,
      tracks: selected,
      trackCount: selected.length,
    );
    final queue = _onlinePlaylistQueue(selection, kind: widget.kind);
    if (queue.isEmpty) return false;
    return _playQueue(selection, queue.first);
  }

  List<MusicInfo> _selectedVisibleTracks() => [
    for (final music in _visibleTracks)
      if (_selectedTrackIds.contains(_trackKey(music))) music,
  ];

  /// 批量操作的公共外壳：提交期间禁用头部按钮，成功后退出批量模式。
  Future<void> _runBatchAction(
    Future<bool> Function(List<MusicInfo> selected) action,
  ) async {
    if (_batchSubmitting) return;
    final selected = _selectedVisibleTracks();
    if (selected.isEmpty) return;
    setState(() => _batchSubmitting = true);
    var finished = false;
    try {
      finished = await action(selected);
    } catch (error) {
      if (mounted) {
        showAppToast(context, '批量操作失败：$error', type: AppToastType.error);
      }
    } finally {
      if (mounted) {
        setState(() => _batchSubmitting = false);
        if (finished) _closeBatch();
      }
    }
  }

  Future<bool> _addSelectedToPlaylist(List<MusicInfo> selected) async {
    final destination = await showPlaylistBrowserSheet(
      context,
      mode: PlaylistBrowserMode.addSongs,
    );
    if (!mounted || destination == null) return false;
    const prefix = '/playlists/';
    if (!destination.startsWith(prefix)) return false;
    final playlistId = destination.substring(prefix.length);
    final store = ref.read(localPlaylistsProvider.notifier);
    final playlist = store.byId(playlistId);
    if (playlist == null) {
      showAppToast(context, '歌单不存在或已被删除', type: AppToastType.warning);
      return false;
    }
    final added = await store.addMusics(playlistId, selected);
    if (!mounted) return false;
    showAppToast(
      context,
      added == 0
          ? '所选歌曲已在「${playlist.name}」中'
          : '已加入 $added 首歌曲到「${playlist.name}」',
      type: added == 0 ? AppToastType.info : AppToastType.success,
    );
    return true;
  }

  Future<bool> _downloadSelected(
    List<MusicInfo> selected, {
    required String title,
  }) async {
    final progress = ref.read(downloadProgressProvider);
    final musics = selected
        .where((music) => !progress.isMusicBusy(music.id))
        .toList(growable: false);
    if (musics.isEmpty) {
      showAppToast(context, '所选歌曲已在下载中', type: AppToastType.info);
      return false;
    }
    final available = await ensureOnlineMusicSourcesAvailable(
      context,
      musics.map((music) => music.source),
    );
    if (!available || !mounted) return false;
    final task = ref
        .read(batchDownloadProvider.notifier)
        .create(
          musics: musics,
          title: title,
          quality: ref.read(settingsProvider).batchDownloadQuality,
          skippedCount: selected.length - musics.length,
        );
    showAppToast(
      context,
      '已创建任务 ${task.id}：${task.items.length} 首'
      '${task.skippedCount > 0 ? '，跳过 ${task.skippedCount} 首' : ''}'
      '，可在下载页管理',
      type: task.items.isEmpty ? AppToastType.warning : AppToastType.info,
      duration: const Duration(seconds: 4),
    );
    return true;
  }

  Widget _buildSearchTopBar(
    PlaylistInfo playlist,
    LocalPlaylist? saved, {
    bool onImage = false,
    bool? statusBarOnImage,
    double progress = 1,
    bool forHero = false,
  }) {
    if (_batchMode && !forHero) {
      final ids = _visibleTracks.map(_trackKey).toSet();
      final selectedCount = ids.where(_selectedTrackIds.contains).length;
      return ImmersivePlaylistTopBar(
        title: '已选中 $selectedCount 项',
        onImage: onImage,
        statusBarOnImage: statusBarOnImage,
        onBack: _batchSubmitting ? () {} : _closeBatch,
        actions: [
          BatchSelectionButton(
            allSelected: ids.isNotEmpty && selectedCount == ids.length,
            onPressed: _batchSubmitting ? null : _toggleSelectAll,
          ),
        ],
      );
    }
    return ImmersivePlaylistTopBar(
      title: playlist.name,
      onImage: onImage,
      statusBarOnImage: statusBarOnImage,
      titleOpacity: progress,
      showGradient: progress > 0,
      backdropOpacity: progress,
      // 与发现页进入的详情页保持一致：顶栏只有返回按钮，不放搜索按钮。
      onBack: null,
      actions: [
        if (saved != null && widget.kind == OnlineCollectionKind.playlist)
          ImmersiveTopIconButton(
            tooltip: '随机播放',
            icon: Icons.shuffle_rounded,
            onImage: onImage,
            onPressed: saved.tracks.length < 2
                ? null
                : () => _shuffleSavedPlaylist(saved),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // 排行榜/歌单/歌手详情固定用「封面信息在顶部」的沉浸式样式（不分栏），
    // 歌曲竖屏 1 列、横屏 2 列。
    const carPadModeEnabled = false;
    final detail = ref.watch(onlinePlaylistDetailProvider(_key));
    // 加载态与歌单共用同一棵树：数据到达时只换掉歌曲列表，头图 Hero、
    // 滚动视图和主题都原地保留，不整页重建。
    Widget loading() => _buildPlaylist(
      context,
      _placeholderPlaylist(),
      carPadModeEnabled: carPadModeEnabled,
      placeholder: true,
    );
    if (_holdSkeleton) return loading();
    final loaded = detail.asData?.value;
    if (loaded != null) {
      _lastPlaylist = _withDiscoveryArtwork(loaded);
      _syncCurrentSelectionName(_lastPlaylist!.name);
      // Restore the same cached range before PageStorage restores its offset.
      ref.read(onlinePlaylistTrackLimitCacheProvider)[_identity] = _trackLimit;
    }
    final cached = _lastPlaylist;
    if (cached != null && loaded == null) {
      final loadMoreError = detail.whenOrNull(
        error: (error, _) => _friendlyError(error),
      );
      return _buildPlaylist(
        context,
        cached,
        carPadModeEnabled: carPadModeEnabled,
        loadingMore: detail.isLoading,
        loadMoreError: loadMoreError,
      );
    }
    return detail.when(
      loading: loading,
      error: (error, _) => _DetailError(
        summary: _summary,
        source: widget.source,
        playlistId: widget.playlistId,
        kind: widget.kind,
        message: _friendlyError(error),
        onRetry: () => ref.invalidate(onlinePlaylistDetailProvider(_key)),
        carPadModeEnabled: carPadModeEnabled,
      ),
      data: (playlist) => _buildPlaylist(
        context,
        _withDiscoveryArtwork(playlist),
        carPadModeEnabled: carPadModeEnabled,
      ),
    );
  }

  /// 数据到达前由发现页摘要拼出的占位歌单，没有歌曲。
  PlaylistInfo _placeholderPlaylist() {
    final summary = _summary;
    return PlaylistInfo(
      id: widget.playlistId,
      name: summary?.name ?? '',
      source: widget.source,
      tracks: const [],
      coverUrl: summary?.coverUrl,
      creator: summary?.creator,
      description: summary?.description,
      playCount: summary?.playCount,
      trackCount: summary?.trackCount,
    );
  }

  PlaylistInfo _withDiscoveryArtwork(PlaylistInfo playlist) {
    final summary = _summary;
    if (summary == null) return playlist;
    return PlaylistInfo(
      id: playlist.id,
      name: playlist.name.isEmpty ? summary.name : playlist.name,
      source: playlist.source,
      tracks: playlist.tracks,
      coverUrl: summary.coverUrl?.trim().isNotEmpty == true
          ? summary.coverUrl
          : playlist.coverUrl,
      creator: playlist.creator,
      description: playlist.description?.trim().isNotEmpty == true
          ? playlist.description
          : summary.description,
      // 部分平台（酷我/酷狗/QQ/咪咕）的详情接口没有播放量字段，进入详情后
      // 会覆盖掉发现页摘要里已有的数字，表现为"闪一下就不见了"。这里回退。
      playCount: playlist.playCount ?? summary.playCount,
      trackCount: playlist.trackCount ?? summary.trackCount,
    );
  }

  Widget _buildPlaylist(
    BuildContext context,
    PlaylistInfo playlist, {
    required bool carPadModeEnabled,
    bool loadingMore = false,
    String? loadMoreError,
    bool placeholder = false,
  }) {
    final summary = _summary;
    final local = _findSavedPlaylist(
      ref.watch(localPlaylistsProvider),
      playlist,
      kind: widget.kind,
    );
    final searching = _searchController.text.trim().isNotEmpty;
    final visibleTracks = filterMusicByQuery(
      playlist.tracks,
      _searchController.text,
    );
    _visibleTracks = visibleTracks;
    final selectedTracks = [
      for (final music in visibleTracks)
        if (_selectedTrackIds.contains(_trackKey(music))) music,
    ];
    final playbackPlaylist = searching
        ? PlaylistInfo(
            id: playlist.id,
            name: playlist.name,
            source: playlist.source,
            tracks: visibleTracks,
            coverUrl: playlist.coverUrl,
            trackCount: visibleTracks.length,
          )
        : playlist;
    final queue = _onlinePlaylistQueue(playbackPlaylist, kind: widget.kind);

    final artworkProvider = networkPlaylistArtworkProvider(
      playlist.coverUrl,
      size: _summary == null ? 1200 : discoveryPlaylistArtworkSize,
    );
    final wide = playlistDetailUsesWideLayout(
      context,
      carPadModeEnabled: carPadModeEnabled,
    );
    final title = placeholder && playlist.name.isEmpty
        ? '${widget.kind.label}详情'
        : playlist.name;
    final metadata = placeholder
        ? summary == null
              ? '正在读取${widget.kind.label}信息'
              : _summaryMetadata(summary)
        : [
            playlist.source.label,
            if (widget.kind.isCatalog) widget.kind.label,
            if (playlist.creator?.trim().isNotEmpty == true)
              playlist.creator!.trim(),
            '${playlist.totalTracks} 首',
            if (playlist.playCount != null)
              '${_compactCount(playlist.playCount!)} 次播放',
          ].join(' · ');
    final artworkLoading = placeholder && artworkProvider == null;
    final descriptionLoading =
        placeholder && (playlist.description?.trim().isEmpty ?? true);
    final heroTag = onlinePlaylistArtworkHeroTag(
      widget.source,
      widget.playlistId,
      kind: widget.kind,
    );
    return playlistStatusBarRegion(
      context,
      // 竖屏与横屏统一：顶部导航条常驻，正文不再做沉浸式状态栏。
      immersiveStatusBar: !wide,
      child: Builder(
        builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          Future<void> refresh() async {
            ref.invalidate(onlinePlaylistDetailProvider(_key));
            await ref.read(onlinePlaylistDetailProvider(_key).future);
          }

          PlaylistDetailActions actionsWith(EdgeInsetsGeometry padding) {
            if (placeholder) {
              return PlaylistDetailActions(loading: true, padding: padding);
            }
            return PlaylistDetailActions(
              playFocusNode: detailPlayAllFocus,
              playLabel: searching ? '播放结果' : '播放全部',
              onPlay: queue.isEmpty
                  ? null
                  : () => _playQueue(playbackPlaylist, queue.first),
              onFavorite: _saving
                  ? null
                  : () => _toggleFavorite(playlist, local),
              saving: _saving,
              removingFavorite: _removingFavorite,
              saved: local != null,
              favoriteLabel: local != null
                  ? '已收藏'
                  : widget.kind == OnlineCollectionKind.artist
                  ? '收藏歌曲'
                  : '收藏${widget.kind.label}',
              padding: padding,
            );
          }

          final hasTrackFooter =
              loadingMore ||
              (loadMoreError != null &&
                  playlist.tracks.length < playlist.totalTracks);
          // 横屏（非分栏）下歌曲走两列：手机横过来时一行两首，纵向密度翻倍。
          final landscape =
              MediaQuery.orientationOf(context) == Orientation.landscape;
          final twoColumnTracks = !wide && landscape;
          // 横屏左右留白收紧到状态栏时间那条线以内，文字与按钮贴边显示。
          // 横屏左右留白统一 40dp，竖屏 20dp。
          final sidePad = landscape ? 40.0 : 20.0;
          final listPad = landscape ? 40.0 : 12.0;
          // 横屏启用左侧迷你播放器时，内容从播放器右侧两列之外开始，与列表页一致。
          final listStart = landscape
              ? contentLeftPadding(context)
              : contentLeftPadding(context, portrait: listPad);

          Widget trackCell(int index, {bool reverseActions = false}) {
            if (!searching && !_batchMode) {
              _requestMoreTracksIfNeeded(playlist, index);
            }
            final music = visibleTracks[index];
            final entry = queue.where((item) {
              final json = item.musicJson;
              return json != null && json['id'] == music.id;
            }).firstOrNull;
            return Center(
              child: ConstrainedBox(
                constraints: CarDisplayLayout.contentConstraints(
                  context,
                  maxWidth: 900,
                ),
                // 歌曲行整体不再包 FocusableTap：详情页歌曲行只保留行尾
                // 圆形操作按钮（播放/下载/添加到歌单）的焦点，整行只响应点击。
                child: _OnlinePlaylistTrackTile(
                  key: ValueKey(_trackKey(music)),
                  music: music,
                  reverseActions: reverseActions,
                  batchMode: _batchMode,
                  selected: _selectedTrackIds.contains(_trackKey(music)),
                  onToggleSelected: _batchSubmitting
                      ? null
                      : () => _toggleSelection(music),
                  onPlay: entry == null
                      ? null
                      : () => _playQueue(
                          playbackPlaylist,
                          entry,
                          playMode: searching
                              ? ref.read(settingsProvider).searchPlayMode
                              : SearchPlayMode.replaceQueue,
                        ),
                ),
              ),
            );
          }

          final trackSlivers = placeholder
              ? <Widget>[
                  SliverToBoxAdapter(
                    child: _PlaylistTracksHeading(count: playlist.trackCount),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      listStart,
                      0,
                      listPad,
                      ShellBottomArea.contentPadding(
                        context,
                        landscape ? 104 : 150,
                      ),
                    ),
                    sliver: prism.SliverPrismList(
                      itemCount: wide ? 8 : 5,
                      estimatedItemExtent: 76,
                      gap: 1,
                      itemBuilder: (_, _) => const _DetailTrackSkeleton(),
                    ),
                  ),
                ]
              : <Widget>[
                  if (searching)
                    SliverToBoxAdapter(
                      child: CollectionSearchStatus(
                        caption:
                            '找到 ${visibleTracks.length} 首${playlist.tracks.length < playlist.totalTracks ? ' · 已搜索 ${playlist.tracks.length} / ${playlist.totalTracks} 首' : ''}',
                        actionLabel: '搜索全部',
                        loading: loadingMore,
                        onSearchAll:
                            !_batchSubmitting &&
                                playlist.tracks.length < playlist.totalTracks
                            ? () {
                                if (_trackLimit == playlist.totalTracks) {
                                  ref.invalidate(
                                    onlinePlaylistDetailProvider(_key),
                                  );
                                } else {
                                  setState(
                                    () => _trackLimit = playlist.totalTracks,
                                  );
                                }
                              }
                            : null,
                      ),
                    ),
                  if (!wide)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        contentLeftPadding(context, portrait: 14),
                        0,
                        contentSidePadding(context, portrait: 14),
                        2,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: SongsListSummary(
                          count: visibleTracks.length,
                          totalCount:
                              searching ||
                                  playlist.tracks.length < playlist.totalTracks
                              ? visibleTracks.length
                              : playlist.totalTracks,
                          searching: searching,
                          sortMode: SongSortMode.added,
                          ascending: true,
                          batchMode: _batchMode,
                          showBatchButton: false,
                          batchCaption: _batchMode
                              ? (searching
                                    ? '当前可选 ${visibleTracks.length} 首'
                                    : '当前可选 ${playlist.tracks.length} / ${playlist.totalTracks} 首')
                              : null,
                          onOpenSort: () {},
                          onToggleBatch: null,
                          showSort: false,
                          collectionLabel:
                              widget.kind == OnlineCollectionKind.artist
                              ? '热门歌曲'
                              : '歌曲',
                        ),
                      ),
                    )
                  else
                    SliverToBoxAdapter(
                      child: _PlaylistTracksHeading(
                        count: visibleTracks.length,
                        total: searching
                            ? visibleTracks.length
                            : playlist.totalTracks,
                        title: widget.kind == OnlineCollectionKind.artist
                            ? '热门歌曲'
                            : '歌曲',
                        onBatch: _batchMode || visibleTracks.isEmpty
                            ? null
                            : _openBatch,
                      ),
                    ),
                  if (visibleTracks.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          searching
                              ? '没有匹配的歌曲'
                              : '这个${widget.kind.label}暂时没有可用歌曲',
                        ),
                      ),
                    )
                  else if (twoColumnTracks)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        listStart,
                        0,
                        listPad,
                        hasTrackFooter
                            ? 0
                            : _batchMode
                            ? 12
                            : ShellBottomArea.contentPadding(context, 104),
                      ),
                      sliver: SliverList.builder(
                        itemCount: (visibleTracks.length + 1) ~/ 2,
                        itemBuilder: (context, row) {
                          final left = row * 2;
                          final right = left + 1;
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Expanded(child: trackCell(left)),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: right < visibleTracks.length
                                        ? trackCell(right, reverseActions: true)
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ),
                              if (right < visibleTracks.length)
                                const SongListDivider(),
                            ],
                          );
                        },
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        listPad,
                        0,
                        listPad,
                        hasTrackFooter
                            ? 0
                            : _batchMode
                            ? 12
                            : 156,
                      ),
                      sliver: SliverList.separated(
                        itemCount: visibleTracks.length,
                        separatorBuilder: (_, _) => const SongListDivider(),
                        itemBuilder: (context, index) => trackCell(index),
                      ),
                    ),
                  if (loadingMore)
                    const SliverToBoxAdapter(child: _LoadMoreTracksIndicator())
                  else if (loadMoreError != null &&
                      playlist.tracks.length < playlist.totalTracks)
                    SliverToBoxAdapter(
                      child: _LoadMoreTracksError(
                        message: loadMoreError,
                        onRetry: () =>
                            ref.invalidate(onlinePlaylistDetailProvider(_key)),
                      ),
                    ),
                ];

          Widget? landscapeBody;
          // 竖屏与横屏统一：固定顶部行（返回 / 播放全部 / 收藏）+ 列表页布局。
          if (!wide) {
            final top = MediaQuery.viewPaddingOf(context).top;
            final contentTop = top + portraitTopNavExtent + 52;
            final favoriteLabel = local != null
                ? '已收藏'
                : widget.kind == OnlineCollectionKind.artist
                ? '收藏歌曲'
                : '收藏${widget.kind.label}';
            final VoidCallback? onPlay = placeholder || queue.isEmpty
                ? null
                : () => _playQueue(playbackPlaylist, queue.first);
            final VoidCallback? onFavorite = placeholder || _saving
                ? null
                : () => _toggleFavorite(playlist, local);
            void goBack() {
              if (context.canPop()) {
                context.pop();
                return;
              }
              context.go('/');
            }

            final ids = _visibleTracks.map(_trackKey).toSet();
            final selectedCount = ids.where(_selectedTrackIds.contains).length;
            final allSelected = ids.isNotEmpty && selectedCount == ids.length;
            final Widget? trailing =
                !_batchMode &&
                    local != null &&
                    widget.kind == OnlineCollectionKind.playlist &&
                    !placeholder
                ? ImmersiveTopIconButton(
                    tooltip: '随机播放',
                    icon: Icons.shuffle_rounded,
                    onImage: false,
                    onPressed: local.tracks.length < 2
                        ? null
                        : () => _shuffleSavedPlaylist(local),
                  )
                : null;
            // 头部圆形操作按钮：与返回按钮同款 40dp 圆底，放在返回键那一行。
            Widget batchAction({
              required String tooltip,
              required Widget icon,
              required VoidCallback? onPressed,
            }) => Padding(
              padding: const EdgeInsets.only(left: 2),
              child: SizedBox(
                width: 40,
                height: 44,
                child: FocusableTap(
                  borderRadius: pillBorderRadius,
                  onTap: onPressed,
                  child: ExcludeFocus(
                    child: AppHeaderIconButton(
                      tooltip: tooltip,
                      icon: icon,
                      onPressed: onPressed,
                    ),
                  ),
                ),
              ),
            );
            final canLoadAll =
                !_batchSubmitting &&
                !loadingMore &&
                playlist.tracks.length < playlist.totalTracks;
            void loadAllTracks() {
              if (_trackLimit == playlist.totalTracks) {
                ref.invalidate(onlinePlaylistDetailProvider(_key));
              } else {
                setState(() => _trackLimit = playlist.totalTracks);
              }
            }

            final batchActions = <Widget>[
              batchAction(
                tooltip: '加入歌单',
                icon: glyph.GlyphIcon(MusicActionGlyphs.playlistAdd, size: 24),
                onPressed: _batchSubmitting || selectedTracks.isEmpty
                    ? null
                    : () => unawaited(_runBatchAction(_addSelectedToPlaylist)),
              ),
              batchAction(
                tooltip: '下载选中',
                icon: glyph.GlyphIcon(MusicActionGlyphs.download, size: 24),
                onPressed: _batchSubmitting || selectedTracks.isEmpty
                    ? null
                    : () => unawaited(
                        _runBatchAction(
                          (selected) =>
                              _downloadSelected(selected, title: title),
                        ),
                      ),
              ),
              batchAction(
                tooltip: '播放选中',
                icon: glyph.GlyphIcon(MusicActionGlyphs.playNext, size: 24),
                onPressed: _batchSubmitting || selectedTracks.isEmpty
                    ? null
                    : () => unawaited(
                        _runBatchAction(
                          (selected) => _playSelected(playlist, selected),
                        ),
                      ),
              ),
              batchAction(
                tooltip: '加载全部',
                // 环形「加载中」图标，替代原来的向下箭头。
                icon: const Icon(Icons.refresh_rounded, size: 24),
                onPressed: canLoadAll ? loadAllTracks : null,
              ),
              batchAction(
                tooltip: allSelected ? '取消全选' : '全选',
                icon: glyph.GlyphIcon(
                  allSelected
                      ? glyph.AppGlyphs.deselect
                      : glyph.AppGlyphs.selectAll,
                  size: 24,
                ),
                onPressed: _batchSubmitting ? null : _toggleSelectAll,
              ),
            ];

            final header = PlaylistDetailLandscapeHeader(
              onBack: _batchMode
                  ? (_batchSubmitting ? () {} : _closeBatch)
                  : goBack,
              batchMode: _batchMode,
              selectedCount: selectedCount,
              allSelected: allSelected,
              onSelect: placeholder || _batchSubmitting || visibleTracks.isEmpty
                  ? null
                  : _openBatch,
              batchActions: _batchMode ? batchActions : const <Widget>[],
              loading: placeholder,
              onPlay: onPlay,
              playLabel: searching ? '播放结果' : '播放全部',
              playFocusNode: detailPlayAllFocus,
              showFavorite: true,
              favoriteLabel: _saving
                  ? (_removingFavorite ? '取消中' : '收藏中')
                  : favoriteLabel,
              onFavorite: onFavorite,
              trailing: trailing,
            );
            landscapeBody = Stack(
              fit: StackFit.expand,
              children: [
                AppScrollbar(
                  controller: _scrollController,
                  child: AppRefreshIndicator(
                    onRefresh: refresh,
                    child: CustomScrollView(
                      controller: _scrollController,
                      key: PageStorageKey(
                        'online-${widget.kind.name}-detail-${widget.source.code}-${widget.playlistId}',
                      ),
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      slivers: [
                        SliverToBoxAdapter(child: SizedBox(height: contentTop)),
                        ...trackSlivers,
                      ],
                    ),
                  ),
                ),
                Positioned(left: 0, right: 0, top: 0, child: header),
              ],
            );
          }

          return Scaffold(
            backgroundColor: scheme.surface,
            body: wide
                ? PlaylistWideBody(
                    topBar: placeholder
                        ? ImmersivePlaylistTopBar(title: title, onImage: false)
                        : _buildSearchTopBar(playbackPlaylist, local),
                    infoPane: PlaylistWideInfoPane(
                      artworkProvider: artworkProvider,
                      artworkLoading: artworkLoading,
                      scrollStorageId: _identity,
                      persistScrollOrigin: !placeholder,
                      artworkHeroTag: heroTag,
                      title: title,
                      metadata: metadata,
                      description: playlist.description,
                      descriptionLoading: descriptionLoading,
                      actions: actionsWith(const EdgeInsets.only(top: 4)),
                    ),
                    right: AppScrollbar(
                      controller: _scrollController,
                      child: AppRefreshIndicator(
                        onRefresh: refresh,
                        child: CustomScrollView(
                          controller: _scrollController,
                          key: PageStorageKey(
                            'online-${widget.kind.name}-wide-${widget.source.code}-${widget.playlistId}',
                          ),
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          slivers: trackSlivers,
                        ),
                      ),
                    ),
                  )
                : landscapeBody ??
                      ScrollingImmersivePlaylistBody(
                        title: playlist.name.trim(),
                        scrollStorageId: _identity,
                        persistScrollOrigin: !placeholder,
                        topBarBuilder: placeholder
                            ? null
                            : (context, onImage, statusBarOnImage, progress) =>
                                  _buildSearchTopBar(
                                    playbackPlaylist,
                                    local,
                                    onImage: onImage,
                                    statusBarOnImage: statusBarOnImage,
                                    progress: progress,
                                  ),
                        child: AppScrollbar(
                          controller: _scrollController,
                          child: AppRefreshIndicator(
                            onRefresh: refresh,
                            child: CustomScrollView(
                              controller: _scrollController,
                              key: PageStorageKey(
                                'online-${widget.kind.name}-${widget.source.code}-${widget.playlistId}',
                              ),
                              physics: const AlwaysScrollableScrollPhysics(
                                parent: BouncingScrollPhysics(),
                              ),
                              slivers: [
                                SliverToBoxAdapter(
                                  child: ImmersivePlaylistHeader(
                                    artworkProvider: artworkProvider,
                                    artworkLoading: artworkLoading,
                                    artworkHeroTag: heroTag,
                                    topBar: placeholder
                                        ? const ImmersivePlaylistTopBar(
                                            title: '',
                                          )
                                        : _buildSearchTopBar(
                                            playbackPlaylist,
                                            local,
                                            onImage: true,
                                            statusBarOnImage: true,
                                            progress: 0,
                                            forHero: true,
                                          ),
                                    showTopBar: false,
                                  ),
                                ),
                                SliverToBoxAdapter(
                                  child: PlaylistDetailInfo(
                                    title: title,
                                    metadata: metadata,
                                    description: playlist.description,
                                    descriptionLoading: descriptionLoading,
                                    padding: EdgeInsets.fromLTRB(
                                      sidePad,
                                      landscape ? 8 : 6,
                                      sidePad,
                                      6,
                                    ),
                                  ),
                                ),
                                SliverToBoxAdapter(
                                  child: actionsWith(
                                    EdgeInsets.fromLTRB(sidePad, 2, sidePad, 8),
                                  ),
                                ),
                                ...trackSlivers,
                              ],
                            ),
                          ),
                        ),
                      ),
          );
        },
      ),
    );
  }

  Future<void> _shuffleSavedPlaylist(LocalPlaylist playlist) async {
    final queue = [
      for (final track in playlist.tracks)
        ?track.toQueueEntry(playlistId: playlist.id),
    ];
    if (queue.length < 2) return;
    final entry = queue[math.Random().nextInt(queue.length)];
    if (!await ensureQueueEntryMusicSourceAvailable(context, entry) ||
        !mounted) {
      return;
    }
    final player = ref.read(playerControllerProvider.notifier);
    player.setPlaybackMode(PlayerPlaybackMode.shuffle);
    await player.playFromPlaylistQueue(entry, queue, playlistId: playlist.id);
  }

  Future<bool> _playQueue(
    PlaylistInfo playlist,
    DownloadHistoryEntry selectedEntry, {
    SearchPlayMode playMode = SearchPlayMode.replaceQueue,
  }) async {
    final available = await ensureQueueEntryMusicSourceAvailable(
      context,
      selectedEntry,
    );
    if (!available || !mounted) return false;

    final queue = _onlinePlaylistQueue(playlist, kind: widget.kind);
    final entry = _matchingQueueEntry(queue, selectedEntry);
    if (entry == null) return false;
    final player = ref.read(playerControllerProvider.notifier);
    switch (playMode) {
      case SearchPlayMode.insertToQueue:
        await player.insertAfterCurrentAndPlay(entry);
        return true;
      case SearchPlayMode.playSingle:
        await player.playSingleQueueEntry(entry);
        return true;
      case SearchPlayMode.replaceQueue:
        break;
    }
    final api = ref.read(musicApiProvider);

    // 在线歌单/榜单/艺人/专辑的队列必须带上队列歌单 ID：歌曲页「当前歌单」、
    // 全量补齐（加载上限）与「定位当前音乐」都靠它确认正在播放的队列属于
    // 哪一份在线歌单；漏传会让 queuePlaylistId 变成 null。
    final queueId = onlinePlaylistQueueId(
      playlist.source,
      playlist.id,
      widget.kind,
    );
    final playback = player.playFromPlaylistQueue(
      entry,
      queue,
      playlistId: queueId,
    );
    if (playlist.tracks.length < playlist.totalTracks) {
      unawaited(
        _expandOnlinePlaylistQueue(
          api: api,
          player: player,
          playlist: playlist,
          kind: widget.kind,
          initialQueue: queue,
          onExpanded: (trackCount) {
            if (!mounted) return;
            final identity = (
              source: playlist.source,
              id: playlist.id,
              kind: widget.kind,
            );
            final cached =
                ref.read(onlinePlaylistTrackLimitCacheProvider)[identity] ?? 0;
            if (trackCount > cached) {
              ref.read(onlinePlaylistTrackLimitCacheProvider)[identity] =
                  trackCount;
            }
            ref.read(currentPlaylistFullLoadRevisionProvider.notifier).state++;
          },
        ),
      );
    }
    await playback;
    return true;
  }

  Future<void> _toggleFavorite(
    PlaylistInfo playlist,
    LocalPlaylist? savedPlaylist,
  ) async {
    if (_saving) return;
    final removing = savedPlaylist != null;
    setState(() {
      _saving = true;
      _removingFavorite = removing;
    });
    try {
      final notifier = ref.read(localPlaylistsProvider.notifier);
      if (savedPlaylist == null) {
        final api = ref.read(musicApiProvider);
        final loaded = await api.getCollection(
          source: playlist.source,
          id: playlist.id,
          kind: widget.kind,
        );
        final fullPlaylist = _withDiscoveryArtwork(loaded);
        await notifier.importOnline(
          widget.kind.isCatalog
              ? PlaylistInfo(
                  id: '${widget.kind.name}:${fullPlaylist.id}',
                  name: fullPlaylist.name,
                  source: fullPlaylist.source,
                  tracks: fullPlaylist.tracks,
                  coverUrl: fullPlaylist.coverUrl,
                  creator: fullPlaylist.creator,
                  description: fullPlaylist.description,
                  trackCount: fullPlaylist.trackCount,
                )
              : fullPlaylist,
        );
      } else {
        await notifier.delete(savedPlaylist.id);
      }
      if (!mounted) return;
      showAppToast(
        context,
        removing ? '已取消收藏' : '已完整收藏到我的歌单',
        type: AppToastType.success,
      );
    } catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        '${removing ? '取消收藏' : '收藏'}失败：$error',
        type: AppToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _removingFavorite = false;
        });
      }
    }
  }

  void _requestMoreTracksIfNeeded(PlaylistInfo playlist, int index) {
    if (index < playlist.tracks.length - 6) return;
    _loadMoreTracks(playlist);
  }

  void _loadMoreTracks(PlaylistInfo playlist) {
    if (!TickerMode.valuesOf(context).enabled) return;
    if (playlist.tracks.length >= playlist.totalTracks) return;
    if (_trackLimit >= playlist.totalTracks) return;
    final next = _trackLimit + onlinePlaylistDetailTrackPageSize;
    final target = next > playlist.totalTracks ? playlist.totalTracks : next;
    if (target <= _trackLimit) return;
    final identity = _identity;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _identity != identity ||
          _batchMode ||
          !TickerMode.valuesOf(context).enabled ||
          _trackLimit >= target) {
        return;
      }
      setState(() => _trackLimit = target);
    });
  }
}

class _OnlinePlaylistTrackTile extends ConsumerStatefulWidget {
  const _OnlinePlaylistTrackTile({
    super.key,
    required this.music,
    required this.onPlay,
    required this.batchMode,
    required this.selected,
    required this.onToggleSelected,
    this.reverseActions = false,
  });

  final MusicInfo music;
  final VoidCallback? onPlay;
  final bool reverseActions;
  final bool batchMode;
  final bool selected;
  final VoidCallback? onToggleSelected;

  @override
  ConsumerState<_OnlinePlaylistTrackTile> createState() =>
      _OnlinePlaylistTrackTileState();
}

class _OnlinePlaylistTrackTileState
    extends ConsumerState<_OnlinePlaylistTrackTile> {
  late bool _fallbackRequested = _embeddedCover.isEmpty;

  String get _embeddedCover => widget.music.meta.picUrl?.trim() ?? '';

  @override
  void didUpdateWidget(covariant _OnlinePlaylistTrackTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.music.id != widget.music.id) {
      _fallbackRequested = _embeddedCover.isEmpty;
    }
  }

  void _requestFallbackCover() {
    if (_fallbackRequested || !mounted) return;
    setState(() => _fallbackRequested = true);
  }

  @override
  Widget build(BuildContext context) {
    final task = ref.watch(
      downloadProgressProvider.select(
        (value) => value.latestTaskForMusic(widget.music.id),
      ),
    );
    final fallback = _fallbackRequested
        ? ref.watch(onlineTrackCoverProvider(OnlineTrackCoverKey(widget.music)))
        : null;
    final resolved = fallback?.asData?.value?.trim() ?? '';
    final coverUrl = resolved.isNotEmpty ? resolved : _embeddedCover;
    return SearchResultTile(
      music: widget.music,
      coverUrl: coverUrl,
      coverLoading: fallback?.isLoading ?? false,
      onCoverError: _requestFallbackCover,
      downloadTask: task,
      batchMode: widget.batchMode,
      selected: widget.selected,
      onToggleSelected: widget.onToggleSelected,
      onDownload: () => showQualityPickerSheet(context, widget.music),
      onAddToPlaylist: () => showAddMusicToPlaylist(context, ref, widget.music),
      onPlay: widget.onPlay ?? () {},
      onPlayAction: widget.onPlay,
      reverseActions: widget.reverseActions,
    );
  }
}

class _DetailError extends StatelessWidget {
  const _DetailError({
    required this.summary,
    required this.source,
    required this.playlistId,
    required this.kind,
    required this.message,
    required this.onRetry,
    required this.carPadModeEnabled,
  });

  final PlaylistSummary? summary;
  final MusicSource source;
  final String playlistId;
  final OnlineCollectionKind kind;
  final String message;
  final VoidCallback onRetry;
  final bool carPadModeEnabled;

  @override
  Widget build(BuildContext context) {
    final item = summary;
    final artworkProvider = networkPlaylistArtworkProvider(
      item?.coverUrl,
      size: discoveryPlaylistArtworkSize,
    );
    final wide = playlistDetailUsesWideLayout(
      context,
      carPadModeEnabled: carPadModeEnabled,
    );
    final detailLabel = '${kind.label}详情';
    final title = item?.name ?? detailLabel;
    final metadata = item == null ? source.label : _summaryMetadata(item);
    final errorContent = Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          28,
          24,
          28,
          ShellBottomArea.contentPadding(context, 140),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 44),
            const SizedBox(height: 14),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 14),
            IconButton.filledTonal(
              tooltip: '重试',
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
      ),
    );
    return playlistStatusBarRegion(
      context,
      immersiveStatusBar: !wide,
      child: Builder(
        builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          return Scaffold(
            backgroundColor: scheme.surface,
            body: wide
                ? PlaylistWideBody(
                    topBar: ImmersivePlaylistTopBar(
                      title: title,
                      onImage: false,
                    ),
                    infoPane: PlaylistWideInfoPane(
                      artworkProvider: artworkProvider,
                      scrollStorageId: (
                        source: source,
                        id: playlistId,
                        kind: kind,
                      ),
                      persistScrollOrigin: false,
                      artworkHeroTag: onlinePlaylistArtworkHeroTag(
                        source,
                        playlistId,
                        kind: kind,
                      ),
                      title: title,
                      metadata: metadata,
                      description: item?.description,
                    ),
                    right: errorContent,
                  )
                : ScrollingImmersivePlaylistBody(
                    title: item?.name.trim() ?? '',
                    scrollStorageId: (
                      source: source,
                      id: playlistId,
                      kind: kind,
                    ),
                    persistScrollOrigin: false,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      slivers: [
                        SliverToBoxAdapter(
                          child: ImmersivePlaylistHeader(
                            artworkProvider: artworkProvider,
                            artworkHeroTag: onlinePlaylistArtworkHeroTag(
                              source,
                              playlistId,
                              kind: kind,
                            ),
                            topBar: const ImmersivePlaylistTopBar(title: ''),
                            showTopBar: false,
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: PlaylistDetailInfo(
                            title: title,
                            metadata: metadata,
                            description: item?.description,
                          ),
                        ),
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: errorContent,
                        ),
                      ],
                    ),
                  ),
          );
        },
      ),
    );
  }
}

class _PlaylistTracksHeading extends StatelessWidget {
  const _PlaylistTracksHeading({
    this.count,
    this.total,
    this.title = '歌曲',
    this.onBatch,
  });

  final String title;
  final int? count;
  final int? total;
  final VoidCallback? onBatch;

  String get _label {
    final loaded = count;
    final all = total;
    if (loaded == null) return title;
    if (all != null && all > loaded) return '$title  $loaded/$all';
    return '$title  $loaded';
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        landscape ? contentLeftPadding(context) : 16,
        16,
        landscape ? 40 : 16,
        8,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: CarDisplayLayout.contentConstraints(
            context,
            maxWidth: 900,
          ),
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _label,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                if (onBatch != null)
                  FocusableTap(
                    borderRadius: BorderRadius.circular(appRectRadius),
                    onTap: onBatch,
                    child: ExcludeFocus(
                      child: IconButton(
                        tooltip: '批量操作',
                        onPressed: onBatch,
                        style: IconButton.styleFrom(
                          foregroundColor: Theme.of(
                            context,
                          ).colorScheme.onSurfaceVariant,
                        ),
                        icon: const Icon(Icons.checklist_rounded, size: 21),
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

class _LoadMoreTracksIndicator extends StatelessWidget {
  const _LoadMoreTracksIndicator();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        ShellBottomArea.contentPadding(context, 156),
      ),
      child: const Center(
        child: SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(strokeWidth: 2.4),
        ),
      ),
    );
  }
}

class _LoadMoreTracksError extends StatelessWidget {
  const _LoadMoreTracksError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        ShellBottomArea.contentPadding(context, 156),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: CarDisplayLayout.contentConstraints(
            context,
            maxWidth: 900,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: '重试',
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailTrackSkeleton extends StatelessWidget {
  const _DetailTrackSkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 与数据态的 SearchResultTile 行保持同宽同高（900 限宽居中、行高 62、
    // 封面 44），loading → data 切换不跳动。
    return Center(
      child: ConstrainedBox(
        constraints: CarDisplayLayout.contentConstraints(
          context,
          maxWidth: 900,
        ),
        child: SizedBox(
          key: const ValueKey('detail-track-skeleton'),
          height: 62,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 2, 2),
            child: Row(
              children: [
                const ClipRRect(
                  borderRadius: BorderRadius.all(
                    Radius.circular(kPillCornerRadius),
                  ),
                  child: SizedBox.square(
                    dimension: 44,
                    child: CoverLoadingSkeleton(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FractionallySizedBox(
                        widthFactor: 0.58,
                        child: Container(
                          height: 12,
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(
                              kPillCornerRadius,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 9),
                      FractionallySizedBox(
                        widthFactor: 0.36,
                        child: Container(
                          height: 9,
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(
                              kPillCornerRadius,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 44),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _summaryMetadata(PlaylistSummary summary) {
  return [
    summary.source.label,
    if (summary.creator?.trim().isNotEmpty == true) summary.creator!.trim(),
    if (summary.trackCount != null) '${summary.trackCount} 首',
    if (summary.playCount != null) '${_compactCount(summary.playCount!)} 次播放',
  ].join(' · ');
}

List<DownloadHistoryEntry> _onlinePlaylistQueue(
  PlaylistInfo playlist, {
  OnlineCollectionKind kind = OnlineCollectionKind.playlist,
}) {
  final queueId = 'online:${kind.name}:${playlist.source.code}:${playlist.id}';
  final queue = <DownloadHistoryEntry>[];
  for (final music in playlist.tracks) {
    final entry = PlaylistTrack.fromMusicInfo(
      music,
    ).toQueueEntry(playlistId: queueId);
    if (entry != null) queue.add(entry);
  }
  return queue;
}

DownloadHistoryEntry? _matchingQueueEntry(
  Iterable<DownloadHistoryEntry> queue,
  DownloadHistoryEntry selected,
) {
  for (final entry in queue) {
    if (entry.id == selected.id ||
        (entry.sourceCode == selected.sourceCode &&
            entry.musicId == selected.musicId)) {
      return entry;
    }
  }
  return null;
}

Future<void> _expandOnlinePlaylistQueue({
  required MusicApi api,
  required PlayerController player,
  required PlaylistInfo playlist,
  required OnlineCollectionKind kind,
  required List<DownloadHistoryEntry> initialQueue,
  void Function(int trackCount)? onExpanded,
}) async {
  try {
    final fullPlaylist = await api.getCollection(
      source: playlist.source,
      id: playlist.id,
      kind: kind,
    );
    final fullQueue = _onlinePlaylistQueue(fullPlaylist, kind: kind);
    final expanded = player.expandPlaylistQueue(
      expectedQueue: initialQueue,
      expandedQueue: fullQueue,
    );
    if (expanded) onExpanded?.call(fullPlaylist.tracks.length);
  } catch (error) {
    await AppLogger.write(
      'player',
      'expand online playlist queue failed: $error',
    );
  }
}

LocalPlaylist? _findSavedPlaylist(
  List<LocalPlaylist> playlists,
  PlaylistInfo online, {
  OnlineCollectionKind kind = OnlineCollectionKind.playlist,
}) {
  for (final playlist in playlists) {
    if (playlist.originSourceCode == online.source.code &&
        playlist.originPlaylistId ==
            (kind.isCatalog ? '${kind.name}:${online.id}' : online.id)) {
      return playlist;
    }
  }
  return null;
}

String _compactCount(int count) {
  if (count >= 100000000) {
    return '${(count / 100000000).toStringAsFixed(count >= 1000000000 ? 0 : 1)}亿';
  }
  if (count >= 10000) {
    return '${(count / 10000).toStringAsFixed(count >= 100000 ? 0 : 1)}万';
  }
  return '$count';
}

String _friendlyError(Object error) {
  final value = error.toString().replaceFirst('Exception: ', '').trim();
  return value.isEmpty ? '歌单加载失败，请稍后重试' : value;
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}
