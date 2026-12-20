import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/saf_storage.dart';
import '../../core/services/local_audio_source.dart';
import '../../core/models/enums.dart';
import '../../core/models/online_collection_kind.dart';
import '../../core/models/playlist_info.dart';
import '../../core/services/embedded_artwork_cache.dart';
import '../../core/services/embedded_audio_tags.dart';
import '../../core/storage/settings_store.dart';
import '../../core/ui/app_scrollbar.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/app_corner.dart';
import '../../core/ui/app_refresh_indicator.dart';
import '../../core/ui/focusable_tap.dart';
import '../../core/ui/widgets/app_navigation_button.dart';
import '../../theme/app_motion.dart';
import '../discovery/current_playlist_completion_loader.dart';
import '../discovery/discovery_controller.dart';
import '../downloads/download_history_store.dart';
import '../music_sources/music_source_action_guard.dart';
import '../player/player_controller.dart';
import '../search/widgets/quality_picker_sheet.dart';
import '../playlists/playlist_browser_sheet.dart';
import '../playlists/playlist_management_page.dart';
import '../playlists/playlist_models.dart';
import '../playlists/online_playlist_updater.dart';
import '../playlists/resolved_playlist_track.dart';
import '../playlists/playlist_store.dart';
import '../shell/shell_toolbar_visibility.dart';
import '../shell/shell_bottom_area.dart';
import '../shell/widgets/scrolling_page_header.dart';
import 'local_song_scan_cache.dart';
import 'scanned_song_file.dart';
import 'song_search.dart';
import 'songs_toolbar_state.dart';
import 'songs_playback_location.dart';
import 'widgets/song_row.dart';
import '../../core/ui/discovery_focus.dart'
    show settingsThirdPageFocusRequested, songsFirstRowPlayFocus;
import 'widgets/songs_placeholders.dart';
import 'widgets/songs_sort_sheet.dart';

const _songSortModeKey = 'songs_sort_mode_v1';
const _songSortAscendingKey = 'songs_sort_ascending_v1';

class SongsPage extends ConsumerStatefulWidget {
  const SongsPage({super.key, this.searchMode = false});

  /// Initial state for restored /songs/search routes. Header searches open in place.
  final bool searchMode;

  @override
  ConsumerState<SongsPage> createState() => _SongsPageState();
}

class _SongsPageState extends ConsumerState<SongsPage> {
  SongSortMode _sortMode = SongSortMode.title;
  bool _ascending = true;
  bool _batchMode = false;
  String _searchQuery = '';
  bool _searchMode = false;
  double? _preSearchScrollOffset;
  final Object _toolbarOwner = Object();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _songsListKey = GlobalKey(debugLabel: 'songs-list');
  int _locateGeneration = 0;

  /// 「定位当前音乐」：无滑动/点击/遥控操作 N 秒后把正在播放的歌曲
  /// 滚动到屏幕显示区域的上下居中位置。用一个轻量周期计时器比对
  /// 最近一次操作时间，避免频繁重建 Timer 带来的问题。
  Timer? _focusIdleTicker;
  DateTime _lastFocusActivity = DateTime.now();
  bool _focusingCurrentSong = false;
  bool _songsVisibleBefore = false;
  String? _lastFocusViewSignature;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode(debugLabel: 'songs-search');
  bool? _toolbarVisibilityBeforeSearchFocus;
  List<DownloadHistoryEntry> _visibleSongs = const [];
  Map<String, PlaylistTrack> _visiblePlaylistTracks = const {};
  final Set<String> _selectedIds = <String>{};
  final Set<String> _updatingPlaylistIds = <String>{};
  List<ScannedSongFile>? _scannedFiles;
  String? _scanError;
  ProviderSubscription<List<String>>? _localMusicDirSubscription;
  ProviderSubscription<String?>? _queuePlaylistSubscription;
  late final StateController<SongsToolbarState> _toolbarStateController;
  late final StateController<bool> _shellToolbarController;
  late final LocalSongScanCache _scanCache;

  @override
  void initState() {
    super.initState();
    _searchMode = widget.searchMode;
    final prefs = ref.read(sharedPreferencesProvider);
    _sortMode = SongSortMode.fromCode(prefs.getString(_songSortModeKey));
    _ascending = prefs.getBool(_songSortAscendingKey) ?? true;
    _toolbarStateController = ref.read(songsToolbarStateProvider.notifier);
    _shellToolbarController = ref.read(shellToolbarVisibleProvider.notifier);
    _scanCache = ref.read(localSongScanCacheProvider);
    _seedFromScanCache();
    _scanCache.addListener(_handleScanCacheChanged);
    if (_searchMode) _enableSearchFocusHandling();
    GestureBinding.instance.pointerRouter.addGlobalRoute(
      _onFocusIdlePointerEvent,
    );
    HardwareKeyboard.instance.addHandler(_onFocusIdleKeyEvent);
    FocusManager.instance.addListener(_onFocusIdleFocusChange);
    _scrollController.addListener(_markFocusActivity);
    _focusIdleTicker = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _onFocusIdleTick(),
    );
    // 重启后内存里的「当前歌单」是空的，但队列里还留着歌单 ID：
    // 用它把「当前歌单」补回来，「定位当前音乐」才能对上队列。
    _adoptQueuePlaylistSelection();
    _queuePlaylistSubscription = ref.listenManual(
      playerControllerProvider.select(
        (state) => ref.read(playerControllerProvider.notifier).queuePlaylistId,
      ),
      (_, next) => _adoptQueuePlaylistSelection(),
    );
    _localMusicDirSubscription = ref.listenManual(
      settingsProvider.select((settings) => settings.localMusicDirs),
      (previous, next) {
        if (previous == null || previous == next) return;
        // Keep the currently rendered library in place while the new folders are
        // scanned, then swap the result in one frame. This avoids a loading
        // flash when the local music folder changes from Settings.
        unawaited(_scanCache.ensureScan(directories: next));
      },
    );
    unawaited(_initializeScan());
  }

  void _seedFromScanCache() {
    // Restore against the real list on the first frame; an empty loading frame
    // would clamp PageStorage's saved scroll offset back to zero.
    final snapshot = _scanCache.snapshot;
    if (snapshot == null ||
        !snapshot.matchesDirectories(
          ref.read(settingsProvider).localMusicDirs,
        )) {
      return;
    }
    _scannedFiles = [
      for (final file in snapshot.files) ScannedSongFile.fromSnapshot(file),
    ];
    _scanError = snapshot.error;
  }

  @override
  void didUpdateWidget(covariant SongsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchMode == widget.searchMode) return;
    _searchMode = widget.searchMode;
    if (_searchMode) {
      _enableSearchFocusHandling();
    } else {
      _disableSearchFocusHandling();
    }
  }

  Future<void> _initializeScan() async {
    await _scanCache.ensureScan(
      directories: ref.read(settingsProvider).localMusicDirs,
    );
    if (mounted) _handleScanCacheChanged();
  }

  @override
  void dispose() {
    _focusIdleTicker?.cancel();
    _focusIdleTicker = null;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _onFocusIdlePointerEvent,
    );
    HardwareKeyboard.instance.removeHandler(_onFocusIdleKeyEvent);
    FocusManager.instance.removeListener(_onFocusIdleFocusChange);
    _scrollController.removeListener(_markFocusActivity);
    _disableSearchFocusHandling(deferRestore: true);
    _scanCache.removeListener(_handleScanCacheChanged);
    _localMusicDirSubscription?.close();
    _queuePlaylistSubscription?.close();
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    final toolbarStateController = _toolbarStateController;
    final toolbarOwner = _toolbarOwner;
    scheduleMicrotask(() {
      if (!toolbarStateController.mounted) return;
      final toolbarState = toolbarStateController.state;
      if (identical(toolbarState.owner, toolbarOwner)) {
        toolbarStateController.state = const SongsToolbarState();
      }
    });
    super.dispose();
  }

  void _enableSearchFocusHandling() {
    _searchFocusNode.addListener(_handleSearchFocusChanged);
    // The shared header requests focus after its opening animation completes.
  }

  void _disableSearchFocusHandling({bool deferRestore = false}) {
    _searchFocusNode.removeListener(_handleSearchFocusChanged);
    _restoreToolbarAfterSearchFocus(deferRestore: deferRestore);
  }

  void _handleSearchFocusChanged() {
    if (!mounted || !_searchMode) return;
    if (!_searchFocusNode.hasFocus) {
      _restoreToolbarAfterSearchFocus();
      return;
    }

    _toolbarVisibilityBeforeSearchFocus ??= ref.read(
      shellToolbarVisibleProvider,
    );
    final toolbar = ref.read(shellToolbarVisibleProvider.notifier);
    if (toolbar.mounted) toolbar.state = false;
  }

  void _restoreToolbarAfterSearchFocus({bool deferRestore = false}) {
    final previous = _toolbarVisibilityBeforeSearchFocus;
    if (previous == null) return;
    _toolbarVisibilityBeforeSearchFocus = null;
    final toolbar = _shellToolbarController;
    void restore() {
      if (toolbar.mounted) toolbar.state = previous;
    }

    if (deferRestore) {
      // Disposal cannot read WidgetRef or update other widgets during unmount.
      scheduleMicrotask(restore);
    } else {
      restore();
    }
  }

  void _handleScanCacheChanged() {
    if (!mounted) return;
    final snapshot = _scanCache.snapshot;
    if (snapshot == null) return;
    final currentDirectories = ref.read(settingsProvider).localMusicDirs;
    if (!snapshot.matchesDirectories(currentDirectories)) return;

    final files = [
      for (final file in snapshot.files) ScannedSongFile.fromSnapshot(file),
    ];
    setState(() {
      _scannedFiles = files;
      _scanError = snapshot.error;
    });
  }

  Future<void> _scanLocalMusicFolder() {
    return _scanCache.refresh(
      directories: ref.read(settingsProvider).localMusicDirs,
    );
  }

  List<DownloadHistoryEntry> _songs(List<DownloadHistoryEntry> history) {
    final scannedFiles = _scannedFiles;
    if (scannedFiles == null) return const [];
    final historyByPath = <String, DownloadHistoryEntry>{};
    for (final entry in history) {
      final path = entry.savedPath;
      if (path == null || path.isEmpty) continue;
      historyByPath[_pathKey(path)] = entry;
    }

    final out = <DownloadHistoryEntry>[];
    final seen = <String>{};
    for (final file in scannedFiles) {
      final key = _pathKey(file.path);
      final tags = file.tags;
      final historyEntry = historyByPath[key];
      final entry = historyEntry == null
          ? _syntheticEntryFor(file, tags)
          : _entryWithScannedFile(historyEntry, file, tags);
      if (seen.add(key)) out.add(entry);
    }

    int compare(DownloadHistoryEntry a, DownloadHistoryEntry b) {
      switch (_sortMode) {
        case SongSortMode.title:
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case SongSortMode.artist:
          return a.singer.toLowerCase().compareTo(b.singer.toLowerCase());
        case SongSortMode.added:
          return a.createdAt.compareTo(b.createdAt);
        case SongSortMode.modified:
          return (a.modifiedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
              .compareTo(
                b.modifiedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
              );
      }
    }

    out.sort(_ascending ? compare : (a, b) => compare(b, a));
    return out;
  }

  ({
    List<DownloadHistoryEntry> songs,
    Map<String, PlaylistTrack> tracksByEntryId,
  })
  _songsForPlaylist(
    LocalPlaylist playlist,
    List<DownloadHistoryEntry> history,
  ) {
    final localIndex = LocalHistoryIndex(history);
    final songs = <DownloadHistoryEntry>[];
    final tracksByEntryId = <String, PlaylistTrack>{};
    for (final track in playlist.tracks) {
      final localEntry = localIndex.resolve(track, playlist.id);
      final entry =
          localEntry ??
          track.toQueueEntry(playlistId: playlist.id) ??
          DownloadHistoryEntry(
            id: 'playlist:${playlist.id}:${track.identityKey}',
            musicId: track.musicId,
            name: track.name,
            singer: track.singer,
            albumName: track.albumName,
            sourceCode: track.sourceCode,
            qualityCode: track.qualityCode,
            status: DownloadHistoryStatus.completed,
            createdAt: DateTime.fromMillisecondsSinceEpoch(0),
            savedPath: track.localPath,
            picUrl: track.picUrl,
            musicJson: track.musicJson,
          );
      songs.add(entry);
      tracksByEntryId[entry.id] = track;
    }
    return (
      songs: List<DownloadHistoryEntry>.unmodifiable(songs),
      tracksByEntryId: Map<String, PlaylistTrack>.unmodifiable(tracksByEntryId),
    );
  }

  ({
    List<DownloadHistoryEntry> songs,
    Map<String, PlaylistTrack> tracksByEntryId,
  })
  _songsForOnlinePlaylist(PlaylistInfo playlist, OnlineCollectionKind kind) {
    final queueId = _onlinePlaylistQueueId(playlist.source, playlist.id, kind);
    final songs = <DownloadHistoryEntry>[];
    final tracksByEntryId = <String, PlaylistTrack>{};
    for (final music in playlist.tracks) {
      final track = PlaylistTrack.fromMusicInfo(music);
      final entry = track.toQueueEntry(playlistId: queueId);
      if (entry == null) continue;
      songs.add(entry);
      tracksByEntryId[entry.id] = track;
    }
    return (
      songs: List<DownloadHistoryEntry>.unmodifiable(songs),
      tracksByEntryId: Map<String, PlaylistTrack>.unmodifiable(tracksByEntryId),
    );
  }

  String _onlinePlaylistQueueId(
    MusicSource source,
    String id,
    OnlineCollectionKind kind,
  ) => onlinePlaylistQueueId(source, id, kind);

  DownloadHistoryEntry _entryWithScannedFile(
    DownloadHistoryEntry entry,
    ScannedSongFile file,
    EmbeddedAudioTags? tags,
  ) {
    return DownloadHistoryEntry(
      id: entry.id,
      musicId: entry.musicId,
      name: _preferTag(
        tags?.title,
        entry.name.isEmpty ? file.title : entry.name,
      ),
      singer: _preferTag(tags?.artist, entry.singer),
      albumName: _preferTag(tags?.album, entry.albumName),
      sourceCode: entry.sourceCode,
      qualityCode: entry.qualityCode,
      status: entry.status,
      createdAt: file.createdAt,
      modifiedAt: file.modifiedAt,
      savedPath: file.path,
      message: entry.message,
      picUrl: entry.picUrl,
      sizeBytes: file.sizeBytes,
      musicJson: entry.musicJson,
    );
  }

  DownloadHistoryEntry _syntheticEntryFor(
    ScannedSongFile file,
    EmbeddedAudioTags? tags,
  ) {
    return DownloadHistoryEntry(
      id: 'file:${file.identityPath}',
      musicId: file.identityPath,
      name: _preferTag(tags?.title, file.title),
      singer: _preferTag(tags?.artist, file.artist),
      albumName: _preferTag(tags?.album, ''),
      sourceCode: MusicSource.all.code,
      qualityCode: file.extension.toLowerCase(),
      status: DownloadHistoryStatus.completed,
      createdAt: file.createdAt,
      modifiedAt: file.modifiedAt,
      savedPath: file.path,
      sizeBytes: file.sizeBytes,
    );
  }

  Future<void> _play(
    DownloadHistoryEntry entry,
    List<DownloadHistoryEntry> queue, {
    SearchPlayMode playMode = SearchPlayMode.replaceQueue,
  }) async {
    final path = entry.savedPath;
    final hasLocalFile =
        path != null && path.isNotEmpty && isLocalAudioSourceAvailable(path);
    final onlineSelection = ref.read(currentOnlinePlaylistSelectionProvider);
    final showingOnline =
        (ref.read(songsLibraryShowsCurrentOnlineProvider) ??
            (onlineSelection != null)) &&
        onlineSelection != null;
    final playlistId = showingOnline
        ? _onlinePlaylistQueueId(
            onlineSelection.source,
            onlineSelection.id,
            onlineSelection.kind,
          )
        : ref.read(songsLibraryPlaylistIdProvider);
    final playlistMode = playlistId != null;
    if (!hasLocalFile && (!playlistMode || entry.musicInfo == null)) {
      showAppToast(
        context,
        playlistMode ? '这首歌曲暂时无法播放' : '文件不存在，可能已被移动或删除',
        type: AppToastType.warning,
      );
      return;
    }
    final available = await ensureQueueEntryMusicSourceAvailable(
      context,
      entry,
    );
    if (!available || !mounted) return;
    if (_searchMode) {
      ref.read(songsSearchAutoFocusProvider.notifier).state = false;
      _searchFocusNode.unfocus();
      _restoreToolbarAfterSearchFocus();
    }
    final player = ref.read(playerControllerProvider.notifier);
    switch (playMode) {
      case SearchPlayMode.insertToQueue:
        await player.insertAfterCurrentAndPlay(entry);
      case SearchPlayMode.playSingle:
        await player.playSingleQueueEntry(entry);
      case SearchPlayMode.replaceQueue:
        if (playlistMode) {
          await player.playFromPlaylistQueue(
            entry,
            queue,
            playlistId: playlistId,
          );
        } else {
          await player.playFromHistoryQueue(entry, queue);
        }
    }
  }

  // ---------------------------------------------------------------------
  // 定位当前音乐（本地歌单 / 收藏歌单）：闲置自动居中
  // ---------------------------------------------------------------------

  void _onFocusIdlePointerEvent(PointerEvent event) {
    if (event is PointerDownEvent ||
        event is PointerMoveEvent ||
        event is PointerUpEvent ||
        event is PointerCancelEvent ||
        event is PointerScrollEvent ||
        event is PointerPanZoomUpdateEvent) {
      _markFocusActivity();
    }
  }

  bool _onFocusIdleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      _markFocusActivity();
    }
    return false;
  }

  void _onFocusIdleFocusChange() {
    // 遥控器/键盘方向键移动焦点都会触发。
    _markFocusActivity();
  }

  /// 任何滑动、点击、按键或遥控器焦点移动都刷新「最近一次操作时间」。
  /// 以实际正在播放的队列歌单 ID 为准同步「当前歌单」：
  /// - 刚重启时内存里没有选择，需要从队列 ID 反解；
  /// - 队列已经切到另一份在线歌单时，即使之前浏览过别的歌单也要纠正，
  ///   否则歌单切换按钮里的「当前歌单」和「定位当前音乐」会对不上。
  void _adoptQueuePlaylistSelection() {
    if (!mounted) return;
    final selection = currentOnlinePlaylistFromQueueId(
      ref.read(playerControllerProvider.notifier).queuePlaylistId,
    );
    if (selection == null) return;
    final current = ref.read(currentOnlinePlaylistSelectionProvider);
    if (current != null &&
        current.source == selection.source &&
        current.id == selection.id &&
        current.kind == selection.kind) {
      return;
    }
    final summary = ref
        .read(onlinePlaylistSummaryCacheProvider)[(
          source: selection.source,
          id: selection.id,
          kind: selection.kind,
        )];
    final next = CurrentOnlinePlaylistSelection(
      source: selection.source,
      id: selection.id,
      kind: selection.kind,
      name: summary?.name,
    );
    ref.read(currentOnlinePlaylistSelectionProvider.notifier).state = next;
  }

  void _markFocusActivity() {
    _lastFocusActivity = DateTime.now();
  }

  bool get _focusIdleEligible {
    if (!mounted) return false;
    // 实时判断页面是否在前台：切到其它底部标签或被路由/弹窗覆盖时为 false。
    if (!TickerMode.valuesOf(context).enabled) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    if (_batchMode || _searchMode) return false;
    if (ref.read(settingsProvider).focusCurrentSongSeconds <= 0) return false;
    if (ref.read(playerControllerProvider).track == null) return false;
    // 三种歌单视图都参与：当前播放的在线歌单（发现页/搜索页进入）、
    // 默认「本地歌单」（全部本地歌曲）、本地收藏/自建歌单。
    // 当前播放歌曲是否在当前列表里由定位函数按实际列表内容判断。
    return true;
  }

  /// 每 500ms 检查一次：闲置达到设定秒数就居中当前播放歌曲，然后重新计时。
  void _onFocusIdleTick() {
    if (!mounted || _focusingCurrentSong) return;
    if (!_focusIdleEligible) return;
    final seconds = ref.read(settingsProvider).focusCurrentSongSeconds;
    if (seconds <= 0) return;
    final elapsed = DateTime.now().difference(_lastFocusActivity);
    if (elapsed < Duration(seconds: seconds)) return;
    _focusingCurrentSong = true;
    unawaited(() async {
      var located = false;
      try {
        located = await _focusPlayingSongInCurrentList();
      } catch (_) {
        located = false;
      }
      _focusingCurrentSong = false;
      if (!mounted) return;
      final currentSeconds = ref.read(settingsProvider).focusCurrentSongSeconds;
      if (located) {
        _lastFocusActivity = DateTime.now();
      } else {
        // 当前列表里暂时找不到正在播放的歌曲（例如在线歌单还在加载/刷新到
        // 包含该歌曲的位置）：约 1 秒后重试，不必再等满整个周期。
        _lastFocusActivity = DateTime.now().subtract(
          Duration(seconds: currentSeconds > 1 ? currentSeconds - 1 : 0),
        );
      }
    }());
  }

  /// 把正在播放的歌曲滚动到屏幕列表显示区域的上下居中位置（静默执行）。
  ///
  /// 返回 true 表示已在当前列表中定位到目标（或已经在居中位置）。
  Future<bool> _focusPlayingSongInCurrentList() async {
    final generation = ++_locateGeneration;
    final initialPlayer = ref.read(playerControllerProvider);
    final trackId = initialPlayer.track?.id;
    if (trackId == null) return false;
    if (!_scrollController.hasClients) return false;
    final twoColumn =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    // SliverList 只构建视口附近的子项：目标尚未构建时，用已构建的「歌曲行」
    // 做锚点估算目标行位置，先跳过去让目标进入构建范围，再对真实目标行做
    // 精确居中。注意锚点必须取歌曲行子项：竖屏单列的分隔列表里奇数下标是
    // 1px 分隔线，如果误把它当锚点，行高会被估成 2px，每次只会挪一点点，
    // 表现出来就是列表反复轻微抽搐、永远滚不到目标。
    for (var attempt = 0; attempt < 10; attempt++) {
      if (!mounted || generation != _locateGeneration) return false;
      final player = ref.read(playerControllerProvider);
      if (player.track?.id != trackId) return false;
      if (!_scrollController.hasClients) return false;
      final queueEntry =
          player.queueIndex >= 0 && player.queueIndex < player.queue.length
          ? player.queue[player.queueIndex]
          : null;
      final songs = _visibleSongs;
      final index = songs.indexWhere(
        (entry) => matchesPlayingEntry(
          entry,
          queueEntry,
          player.track?.localPath,
          trackId,
        ),
      );
      // 当前播放歌曲不在当前显示的列表中：不做任何事。
      if (index < 0) return false;
      final sliver = _songsListKey.currentContext?.findRenderObject();
      if (sliver is! RenderSliverMultiBoxAdaptor) return false;
      // 横屏两列：每个子项是一行（左右各一首）；竖屏单列分隔列表里
      // 歌曲子项位于偶数下标（奇数下标是 1px 分隔线）。
      final targetChildIndex = twoColumn ? index ~/ 2 : index * 2;
      final position = _scrollController.position;
      double clampOffset(double value) => value
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble();

      RenderBox? target;
      RenderBox? firstRow;
      var firstRowIndex = 0;
      RenderBox? lastRow;
      var lastRowIndex = 0;
      var child = sliver.firstChild;
      while (child != null) {
        final data = child.parentData! as SliverMultiBoxAdaptorParentData;
        final childIndex = data.index;
        if (childIndex != null) {
          if (childIndex == targetChildIndex) target = child;
          // 歌曲行：两列时每个子项都是行；单列时只有偶数下标是歌曲行。
          if (twoColumn || childIndex.isEven) {
            final rowIndex = twoColumn ? childIndex : childIndex ~/ 2;
            if (firstRow == null) {
              firstRow = child;
              firstRowIndex = rowIndex;
            }
            lastRow = child;
            lastRowIndex = rowIndex;
          }
        }
        child = sliver.childAfter(child);
      }

      if (target != null) {
        final reveal = RenderAbstractViewport.of(
          target,
        ).getOffsetToReveal(target, 0.5);
        final targetOffset = clampOffset(reveal.offset);
        final delta = targetOffset - position.pixels;
        if (delta.abs() < 0.5) return true;
        if (disableAnimations ||
            delta.abs() > position.viewportDimension * 1.5) {
          _scrollController.jumpTo(targetOffset);
        } else {
          await _scrollController.animateTo(
            targetOffset,
            duration: AppMotion.medium,
            curve: AppMotion.emphasized,
          );
        }
        return true;
      }

      if (firstRow == null || lastRow == null) return false;
      // 用已构建的多行实测平均行距（含分隔线），比单行高度估算更准。
      double rowExtent;
      if (lastRowIndex > firstRowIndex) {
        final dy =
            lastRow.localToGlobal(Offset.zero).dy -
            firstRow.localToGlobal(Offset.zero).dy;
        rowExtent = dy / (lastRowIndex - firstRowIndex);
      } else {
        rowExtent = firstRow.size.height + (twoColumn ? 0.0 : 1.0);
      }
      if (!rowExtent.isFinite || rowExtent <= 0) return false;
      final anchorCentered = RenderAbstractViewport.of(
        firstRow,
      ).getOffsetToReveal(firstRow, 0.5).offset;
      final targetRowIndex = twoColumn ? index ~/ 2 : index;
      final estimated = clampOffset(
        anchorCentered + (targetRowIndex - firstRowIndex) * rowExtent,
      );
      if ((estimated - position.pixels).abs() < 0.5) return false;
      _scrollController.jumpTo(estimated);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return false;
    }
    return false;
  }

  Future<void> _playRandom(List<DownloadHistoryEntry> songs) async {
    final playable = songs
        .where((entry) {
          final path = entry.savedPath;
          return (path != null &&
                  path.isNotEmpty &&
                  isLocalAudioSourceAvailable(path)) ||
              entry.musicInfo != null;
        })
        .toList(growable: false);
    if (playable.isEmpty) {
      showAppToast(context, '没有可播放的本地歌曲', type: AppToastType.warning);
      return;
    }
    final shuffled = [...playable]..shuffle(math.Random());
    await _play(shuffled.first, shuffled);
  }

  void _shuffleVisibleSongs() {
    unawaited(_playRandom(_visibleSongs));
  }

  Future<void> _playSelected(List<DownloadHistoryEntry> songs) async {
    final selected = songs
        .where((entry) => _selectedIds.contains(entry.id))
        .where((entry) {
          final path = entry.savedPath;
          return (path != null &&
                  path.isNotEmpty &&
                  isLocalAudioSourceAvailable(path)) ||
              entry.musicInfo != null;
        })
        .toList(growable: false);
    if (selected.isEmpty) {
      showAppToast(context, '请先选择可播放的歌曲', type: AppToastType.warning);
      return;
    }
    setState(() {
      _selectedIds.clear();
      _batchMode = false;
    });
    await _play(selected.first, selected);
  }

  Future<void> _addNext(DownloadHistoryEntry entry) async {
    final path = entry.savedPath;
    final hasLocalFile =
        path != null && path.isNotEmpty && isLocalAudioSourceAvailable(path);
    if (!hasLocalFile && entry.musicInfo == null) {
      showAppToast(context, '文件不存在，无法加入队列', type: AppToastType.warning);
      return;
    }
    final available = await ensureQueueEntryMusicSourceAvailable(
      context,
      entry,
    );
    if (!available || !mounted) return;
    await ref.read(playerControllerProvider.notifier).enqueueNext(entry);
    if (!mounted) return;
    showAppToast(context, '已添加到下一首播放', type: AppToastType.success);
  }

  Future<void> _addSongToPlaylist(
    DownloadHistoryEntry entry,
    LocalPlaylist playlist,
  ) async {
    try {
      final added = await ref.read(localPlaylistsProvider.notifier).addEntries(
        playlist.id,
        [entry],
      );
      if (!mounted) return;
      if (added == 0) {
        showAppToast(
          context,
          '歌曲已在「${playlist.name}」中',
          type: AppToastType.info,
        );
        return;
      }
      showAppToast(
        context,
        '已添加到「${playlist.name}」',
        type: AppToastType.success,
      );
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, '添加到歌单失败：$error', type: AppToastType.error);
    }
  }

  Future<void> _selectPlaylistForSong(DownloadHistoryEntry entry) async {
    final destination = await showPlaylistBrowserSheet(
      context,
      mode: PlaylistBrowserMode.addSongs,
    );
    if (!mounted || destination == null) return;

    const prefix = '/playlists/';
    if (!destination.startsWith(prefix)) return;
    final playlistId = destination.substring(prefix.length);
    LocalPlaylist? playlist;
    for (final candidate in ref.read(localPlaylistsProvider)) {
      if (candidate.id == playlistId) {
        playlist = candidate;
        break;
      }
    }
    if (playlist == null) {
      showAppToast(context, '歌单不存在或已被删除', type: AppToastType.warning);
      return;
    }
    await _addSongToPlaylist(entry, playlist);
  }

  bool _deletingFiles = false;

  Future<void> _deleteSong(DownloadHistoryEntry entry) => _deleteSongs([entry]);

  Future<void> _deleteSongs(List<DownloadHistoryEntry> entries) async {
    if (_deletingFiles) return;
    final paths = entries
        .map((e) => e.savedPath)
        .whereType<String>()
        .where((p) => p.isNotEmpty)
        .toSet();
    if (paths.isEmpty) return;
    _deletingFiles = true;
    final history = ref.read(downloadHistoryProvider);
    final historyNotifier = ref.read(downloadHistoryProvider.notifier);
    final playlists = ref.read(localPlaylistsProvider.notifier);
    final scanCache = _scanCache;
    final wasBatch = _batchMode;
    try {
      final result = await SafStorage.deleteFiles(paths);
      final deletedKeys = result.deletedPaths.map(_pathKey).toSet();
      if (deletedKeys.isNotEmpty) {
        for (final path in result.deletedPaths) {
          await playlists.removeLocalPathFromAll(
            path,
            pathKey: scanCache.pathKey,
          );
          _forgetTagCache(path);
        }
        await historyNotifier.removeMany([
          for (final item in history)
            if (item.savedPath != null &&
                deletedKeys.contains(_pathKey(item.savedPath!)))
              item.id,
        ]);
        await scanCache.flush();
        if (mounted && wasBatch) {
          setState(() {
            _selectedIds
              ..clear()
              ..addAll(
                entries
                    .where(
                      (entry) =>
                          entry.savedPath != null &&
                          !deletedKeys.contains(_pathKey(entry.savedPath!)),
                    )
                    .map((e) => e.id),
              );
            _batchMode = _selectedIds.isNotEmpty;
          });
        }
      }
      if (!mounted) return;
      if (result.failed.isNotEmpty) {
        showAppToast(
          context,
          '已删除 ${deletedKeys.length} 个文件，${result.failed.length} 个失败：${result.failed.values.first}',
          type: deletedKeys.isEmpty ? AppToastType.error : AppToastType.warning,
        );
      } else if (result.cancelled) {
        showAppToast(
          context,
          deletedKeys.isEmpty ? '已取消删除' : '已删除 ${deletedKeys.length} 个文件，其余已取消',
        );
      } else {
        showAppToast(
          context,
          '已删除 ${deletedKeys.length} 个文件',
          type: AppToastType.success,
        );
      }
    } catch (error) {
      if (mounted) {
        showAppToast(context, '删除失败：$error', type: AppToastType.error);
      }
    } finally {
      _deletingFiles = false;
    }
  }

  Future<void> _removePlaylistTrack(
    LocalPlaylist playlist,
    PlaylistTrack track,
  ) async {
    final removed = await ref
        .read(localPlaylistsProvider.notifier)
        .removeTrack(playlist.id, track.id);
    if (!mounted || !removed) return;
    setState(
      () => _selectedIds.removeWhere(
        (entryId) => _visiblePlaylistTracks[entryId]?.id == track.id,
      ),
    );
    showAppToast(context, '已从歌单移除', type: AppToastType.success);
  }

  Future<void> _removeSelectedFromPlaylist(
    LocalPlaylist playlist,
    List<DownloadHistoryEntry> songs,
  ) async {
    final selectedEntries = songs
        .where((entry) => _selectedIds.contains(entry.id))
        .toList(growable: false);
    final trackIds = <String>{};
    for (final entry in selectedEntries) {
      final track = _visiblePlaylistTracks[entry.id];
      if (track != null) trackIds.add(track.id);
    }
    if (trackIds.isEmpty) {
      showAppToast(context, '请先选择要移出的歌曲', type: AppToastType.warning);
      return;
    }
    final removed = await ref
        .read(localPlaylistsProvider.notifier)
        .removeTracks(playlist.id, trackIds);
    if (!mounted || removed == 0) return;
    setState(() {
      _selectedIds.clear();
      _batchMode = false;
    });
    showAppToast(context, '已从歌单移出 $removed 首歌曲', type: AppToastType.success);
  }

  Future<void> _openPlaylists() async {
    final destination = await showPlaylistManagementWindow(context);
    if (!mounted || destination == null) return;
    context.go(destination);
  }

  void _openHistory() {
    // 下载历史是设置页「权限与下载」下的三级页面，返回时回到当前列表页。
    settingsThirdPageFocusRequested = true;
    unawaited(context.push('/settings/download-history'));
  }

  void _openSearch() {
    if (_searchMode) return;
    _preSearchScrollOffset = _scrollController.hasClients
        ? _scrollController.offset
        : null;
    ref.read(songsSearchAutoFocusProvider.notifier).state = true;
    _enableSearchFocusHandling();
    setState(() {
      _searchMode = true;
      _batchMode = false;
      _selectedIds.clear();
    });
  }

  void _closeSearch() {
    if (!_searchMode) return;
    _disableSearchFocusHandling();
    _searchFocusNode.unfocus();
    _searchController.clear();
    setState(() {
      _searchMode = false;
      _searchQuery = '';
      _selectedIds.clear();
    });
    final previousOffset = _preSearchScrollOffset;
    _preSearchScrollOffset = null;
    if (previousOffset != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_searchMode && _scrollController.hasClients) {
          _scrollController.jumpTo(
            previousOffset.clamp(0, _scrollController.position.maxScrollExtent),
          );
        }
      });
    }
    // Keep old links/restored search routes working; new searches stay in place.
    if (widget.searchMode) context.go('/songs');
  }

  Future<void> _updatePlaylist(LocalPlaylist playlist) async {
    if (_updatingPlaylistIds.contains(playlist.id)) return;
    setState(() => _updatingPlaylistIds.add(playlist.id));
    try {
      final result = await ref
          .read(onlinePlaylistUpdaterProvider)
          .update(
            playlist: playlist,
            store: ref.read(localPlaylistsProvider.notifier),
          );
      if (!mounted) return;
      showAppToast(
        context,
        onlinePlaylistUpdateMessage(result),
        type: AppToastType.success,
      );
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, '更新歌单失败：$error', type: AppToastType.error);
    } finally {
      if (mounted) setState(() => _updatingPlaylistIds.remove(playlist.id));
    }
  }

  /// 当前歌单的加载上限：已补齐过的按补齐后的数量取（队列里也留着这个数量，
  /// 重启后不会退回默认的 40 首）。
  int _onlinePlaylistLoadLimit(CurrentOnlinePlaylistSelection selection) {
    final identity = (
      source: selection.source,
      id: selection.id,
      kind: selection.kind,
    );
    final cached =
        ref.read(onlinePlaylistTrackLimitCacheProvider)[identity] ??
        onlinePlaylistDetailInitialTrackLimit;
    final player = ref.read(playerControllerProvider);
    final queueId = onlinePlaylistQueueId(
      selection.source,
      selection.id,
      selection.kind,
    );
    final queueLimit =
        ref.read(playerControllerProvider.notifier).queuePlaylistId == queueId
        ? player.queue.length
        : 0;
    return math.max(cached, queueLimit);
  }

  bool _isShowingCurrentOnline() {
    final selection = ref.read(currentOnlinePlaylistSelectionProvider);
    return (ref.read(songsLibraryShowsCurrentOnlineProvider) ??
            (selection != null)) &&
        selection != null;
  }

  void _selectLibraryPlaylist(String? playlistId) {
    final normalized = playlistId?.trim();
    final nextId = normalized == null || normalized.isEmpty ? null : normalized;
    final wasShowingOnline = _isShowingCurrentOnline();
    if (wasShowingOnline) {
      ref.read(songsLibraryShowsCurrentOnlineProvider.notifier).state = false;
    }
    if (!wasShowingOnline &&
        ref.read(songsLibraryPlaylistIdProvider) == nextId) {
      return;
    }
    ref.read(songsLibraryPlaylistIdProvider.notifier).select(nextId);
    if (_searchMode) _preSearchScrollOffset = 0;
    setState(() {
      _selectedIds.clear();
      _batchMode = false;
    });
  }

  void _selectCurrentOnline() {
    if (_isShowingCurrentOnline()) return;
    ref.read(songsLibraryShowsCurrentOnlineProvider.notifier).state = true;
    if (_searchMode) _preSearchScrollOffset = 0;
    setState(() {
      _selectedIds.clear();
      _batchMode = false;
    });
  }

  void _setSort(SongSortMode mode, bool ascending) {
    if (!mounted || (_sortMode == mode && _ascending == ascending)) return;
    setState(() {
      _sortMode = mode;
      _ascending = ascending;
    });
    unawaited(_persistSongSortPreferences());
  }

  Future<void> _openSortSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final toolbar = ref.read(shellToolbarVisibleProvider.notifier);
    final wasToolbarVisible = ref.read(shellToolbarVisibleProvider);
    toolbar.state = false;
    try {
      await showSongsSortSheet(
        context: context,
        initialMode: _sortMode,
        initialAscending: _ascending,
        onChanged: _setSort,
      );
    } finally {
      if (toolbar.mounted) toolbar.state = wasToolbarVisible;
    }
  }

  void _updateSearchQuery(String query) {
    if (_searchQuery == query) return;
    setState(() {
      _searchQuery = query;
      if (_batchMode) _selectedIds.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _searchMode && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
  }

  Future<void> _persistSongSortPreferences() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await Future.wait([
      prefs.setString(_songSortModeKey, _sortMode.code),
      prefs.setBool(_songSortAscendingKey, _ascending),
    ]);
  }

  void _toggleVisibleSelection() {
    _toggleSelectAll(_visibleSongs);
  }

  Future<void> _addSelectedToPlaylist(List<DownloadHistoryEntry> songs) async {
    final selected = songs
        .where((entry) => _selectedIds.contains(entry.id))
        .toList(growable: false);
    if (selected.isEmpty) {
      showAppToast(context, '请先选择歌曲', type: AppToastType.warning);
      return;
    }
    final destination = await showPlaylistBrowserSheet(
      context,
      mode: PlaylistBrowserMode.addSongs,
    );
    if (!mounted || destination == null) return;
    const prefix = '/playlists/';
    if (!destination.startsWith(prefix)) return;
    final playlistId = destination.substring(prefix.length);
    final added = await ref
        .read(localPlaylistsProvider.notifier)
        .addEntries(playlistId, selected);
    if (!mounted) return;
    if (added == 0) {
      showAppToast(context, '所选歌曲已在这个歌单中', type: AppToastType.info);
      return;
    }
    setState(() {
      _selectedIds.clear();
      _batchMode = false;
    });
    showAppToast(context, '已加入 $added 首歌曲', type: AppToastType.success);
  }

  String _pathKey(String path) => _scanCache.pathKey(path);

  void _forgetTagCache(String path) {
    EmbeddedArtworkCache.evictPath(path);
  }

  void _toggleBatchMode() {
    _setBatchMode(!_batchMode);
  }

  void _setBatchMode(bool enabled) {
    if (_batchMode == enabled) return;
    _searchFocusNode.unfocus();
    setState(() {
      _batchMode = enabled;
      if (!enabled) _selectedIds.clear();
    });
  }

  void _toggleSelection(DownloadHistoryEntry entry) {
    setState(() {
      if (!_selectedIds.add(entry.id)) _selectedIds.remove(entry.id);
    });
  }

  void _toggleSelectAll(List<DownloadHistoryEntry> songs) {
    if (songs.isEmpty) return;
    final ids = {for (final entry in songs) entry.id};
    setState(() {
      final selectedCount = _selectedIds.where(ids.contains).length;
      if (selectedCount == ids.length) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(ids);
      }
    });
  }

  Future<void> _confirmDeleteSelected(List<DownloadHistoryEntry> songs) async {
    final selected = songs
        .where((entry) => _selectedIds.contains(entry.id))
        .toList(growable: false);
    if (selected.isEmpty) {
      showAppToast(context, '请先选择要删除的歌曲', type: AppToastType.warning);
      return;
    }

    await _deleteSongs(selected);
  }

  void _syncToolbarState({
    required String libraryTitle,
    required String? activePlaylistId,
    required int songCount,
    required int selectedCount,
    required LocalPlaylist? activePlaylist,
    required bool searchAutoFocus,
    VoidCallback? onEnterBatch,
    VoidCallback? onOpenSort,
    String? sortTooltip,
    List<Widget> batchActions = const <Widget>[],
  }) {
    if (!TickerMode.valuesOf(context).enabled ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final allSelected = songCount > 0 && selectedCount == songCount;
    final canUpdatePlaylist = activePlaylist?.isOnlineImport == true;
    final updatingPlaylist =
        activePlaylist != null &&
        _updatingPlaylistIds.contains(activePlaylist.id);
    // 歌单管理入口在所有列表视图都保留（本地歌单、当前在线歌单、收藏歌单），
    // 通过悬浮窗口统一新建/导入/管理。
    const showPlaylistManagement = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !TickerMode.valuesOf(context).enabled ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      final current = ref.read(songsToolbarStateProvider);
      if (current.matchesView(
        owner: _toolbarOwner,
        libraryTitle: libraryTitle,
        activePlaylistId: activePlaylistId,
        songCount: songCount,
        selectedCount: selectedCount,
        allSelected: allSelected,
        batchMode: _batchMode,
        searchMode: _searchMode,
        searchAutoFocus: searchAutoFocus,
        canUpdatePlaylist: canUpdatePlaylist,
        updatingPlaylist: updatingPlaylist,
        showPlaylistManagement: showPlaylistManagement,
        canSort: onOpenSort != null,
      )) {
        return;
      }
      ref.read(songsToolbarStateProvider.notifier).state = SongsToolbarState(
        owner: _toolbarOwner,
        libraryTitle: libraryTitle,
        activePlaylistId: activePlaylistId,
        songCount: songCount,
        selectedCount: selectedCount,
        allSelected: allSelected,
        batchMode: _batchMode,
        searchMode: _searchMode,
        searchAutoFocus: searchAutoFocus,
        onSelectLibraryPlaylist: _selectLibraryPlaylist,
        onSelectCurrentOnline: _selectCurrentOnline,
        onOpenPlaylists: _openPlaylists,
        onSearch: _openSearch,
        onCloseSearch: _closeSearch,
        onSearchChanged: _updateSearchQuery,
        searchController: _searchController,
        searchFocusNode: _searchFocusNode,
        onShuffle: _shuffleVisibleSongs,
        onOpenHistory: _openHistory,
        onUpdatePlaylist: canUpdatePlaylist
            ? () => _updatePlaylist(activePlaylist!)
            : null,
        updatingPlaylist: updatingPlaylist,
        showPlaylistManagement: showPlaylistManagement,
        onToggleBatch: _toggleBatchMode,
        onEnterBatch: onEnterBatch,
        onOpenSort: onOpenSort,
        sortTooltip: sortTooltip,
        onToggleSelectAll: _toggleVisibleSelection,
        batchActions: batchActions,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final playlists = ref.watch(localPlaylistsProvider);
    final onlineSelection = ref.watch(currentOnlinePlaylistSelectionProvider);
    // 当前歌单播完一首后会被补齐成全量，这里跟着重建以使用新的加载上限。
    ref.watch(currentPlaylistFullLoadRevisionProvider);
    final currentOnlineMode =
        (ref.watch(songsLibraryShowsCurrentOnlineProvider) ??
            (onlineSelection != null)) &&
        onlineSelection != null;
    final selectedPlaylistId = ref.watch(songsLibraryPlaylistIdProvider);
    LocalPlaylist? selectedPlaylist;
    if (!currentOnlineMode && selectedPlaylistId != null) {
      for (final playlist in playlists) {
        if (playlist.id == selectedPlaylistId) {
          selectedPlaylist = playlist;
          break;
        }
      }
      if (selectedPlaylist == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              ref.read(songsLibraryPlaylistIdProvider) != selectedPlaylistId) {
            return;
          }
          ref.read(songsLibraryPlaylistIdProvider.notifier).select(null);
        });
      }
    }
    final localPlaylistMode = selectedPlaylist != null;
    final playlistMode = currentOnlineMode || localPlaylistMode;
    final history = ref.watch(downloadHistoryProvider);
    final onlineLimit = onlineSelection == null
        ? onlinePlaylistDetailInitialTrackLimit
        : _onlinePlaylistLoadLimit(onlineSelection);
    final onlineDetail = onlineSelection == null
        ? null
        : ref.watch(
            onlinePlaylistDetailProvider(
              onlineSelection.key(maxTracks: onlineLimit),
            ),
          );
    final onlinePlaylist = onlineDetail?.asData?.value;
    final playlistSongs = localPlaylistMode
        ? _songsForPlaylist(selectedPlaylist, history)
        : null;
    final onlineSongs = currentOnlineMode && onlinePlaylist != null
        ? _songsForOnlinePlaylist(onlinePlaylist, onlineSelection.kind)
        : null;
    final allSongs = currentOnlineMode
        ? (onlineSongs?.songs ?? const <DownloadHistoryEntry>[])
        : (playlistSongs?.songs ?? _songs(history));
    _visiblePlaylistTracks = playlistSongs?.tracksByEntryId ?? const {};
    final songs = _searchMode
        ? filterSongsByQuery(allSongs, _searchQuery)
        : allSongs;
    final scanning = !playlistMode && _scannedFiles == null;
    final onlineLoading =
        currentOnlineMode &&
        onlineDetail?.isLoading == true &&
        !(onlineDetail?.hasValue ?? false);
    final onlineFailed =
        currentOnlineMode &&
        onlineDetail?.hasError == true &&
        !(onlineDetail?.hasValue ?? false);
    final onlineTitle = () {
      final loadedName = onlinePlaylist?.name.trim();
      if (loadedName != null && loadedName.isNotEmpty) return loadedName;
      final selectedName = onlineSelection?.name?.trim();
      if (selectedName != null && selectedName.isNotEmpty) return selectedName;
      return '当前歌单';
    }();
    final playbackIdentity = ref.watch(
      playerControllerProvider.select((state) {
        final queueIndex = state.queueIndex;
        final queueEntry = queueIndex >= 0 && queueIndex < state.queue.length
            ? state.queue[queueIndex]
            : null;
        return (
          queueEntry: queueEntry,
          localPath: state.track?.localPath,
          trackId: state.track?.id,
          playing: state.playing,
        );
      }),
    );
    final artworkVersionByPath = <String, String>{
      for (final file in _scannedFiles ?? const <ScannedSongFile>[])
        _pathKey(file.path): file.fingerprint,
    };
    final selectedCount = songs
        .where((entry) => _selectedIds.contains(entry.id))
        .length;
    _visibleSongs = songs;
    // 切换歌单、在线歌单刷新或歌曲数量变化时重新计时，避免在列表刚变化、
    // 还在加载时立刻把视图拉走。
    final focusViewSignature =
        '${currentOnlineMode ? 'online-${onlineSelection.kind.name}-${onlineSelection.source.code}-${onlineSelection.id}' : (selectedPlaylist?.id ?? 'local')}'
        '|${songs.length}'
        '|${songs.isEmpty ? '' : songs.first.id}'
        '|${songs.isEmpty ? '' : songs.last.id}';
    if (focusViewSignature != _lastFocusViewSignature) {
      _lastFocusViewSignature = focusViewSignature;
      _markFocusActivity();
    }
    // 批量模式下顶栏右侧的一排圆形按钮（从左到右）：删除/移出、加入歌单、
    // 播放选中、全选（最右，与详情页同一套方案）。
    final List<Widget> batchActions = !_batchMode
        ? const <Widget>[]
        : <Widget>[
            if (!currentOnlineMode)
              _SongsBatchCircleAction(
                tooltip: playlistMode ? '移出歌单' : '永久删除',
                icon: Icon(
                  playlistMode
                      ? Icons.playlist_remove_rounded
                      : Icons.delete_outline_rounded,
                  size: 24,
                  color: Theme.of(context).colorScheme.error,
                ),
                onPressed: selectedCount == 0
                    ? null
                    : () => unawaited(
                        playlistMode
                            ? _removeSelectedFromPlaylist(
                                selectedPlaylist!,
                                songs,
                              )
                            : _confirmDeleteSelected(songs),
                      ),
              ),
            if (!playlistMode)
              _SongsBatchCircleAction(
                tooltip: '加入歌单',
                icon: const Icon(Icons.playlist_add_rounded, size: 24),
                onPressed: selectedCount == 0
                    ? null
                    : () => unawaited(_addSelectedToPlaylist(songs)),
              ),
            _SongsBatchCircleAction(
              tooltip: '播放选中',
              icon: const Icon(Icons.playlist_play_rounded, size: 24),
              onPressed: selectedCount == 0
                  ? null
                  : () => unawaited(_playSelected(songs)),
            ),
            _SongsBatchCircleAction(
              tooltip: songs.isNotEmpty && selectedCount == songs.length
                  ? '取消全选'
                  : '全选',
              icon: Icon(
                songs.isNotEmpty && selectedCount == songs.length
                    ? Icons.deselect_rounded
                    : Icons.select_all_rounded,
                size: 24,
              ),
              onPressed: songs.isEmpty ? null : _toggleVisibleSelection,
            ),
          ];

    _syncToolbarState(
      libraryTitle: currentOnlineMode
          ? onlineTitle
          : (selectedPlaylist?.name ?? '本地歌单'),
      activePlaylistId: currentOnlineMode ? null : selectedPlaylist?.id,
      songCount: songs.length,
      selectedCount: selectedCount,
      activePlaylist: currentOnlineMode ? null : selectedPlaylist,
      searchAutoFocus: ref.watch(songsSearchAutoFocusProvider),
      onEnterBatch: !_batchMode && songs.isNotEmpty ? _toggleBatchMode : null,
      // 排序入口移到顶栏右侧的圆形按钮（仅本地歌单/本地歌曲视图）。
      onOpenSort: !_batchMode && !playlistMode && allSongs.isNotEmpty
          ? () => unawaited(_openSortSheet())
          : null,
      sortTooltip: '排序：${_sortMode.label}（${_ascending ? '升序' : '降序'}）',
      batchActions: batchActions,
    );

    final songsLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final twoColumnSongs = songsLandscape;
    // 横屏收紧左右留白，文字与右上按钮都往状态栏时间那条线靠。
    final sidePad = songsLandscape ? 40.0 : 12.0;

    Widget songRow(int index, {bool reverseActions = false}) {
      final entry = songs[index];
      final path = entry.savedPath;
      final playing = matchesPlayingEntry(
        entry,
        playbackIdentity.queueEntry,
        playbackIdentity.localPath,
        playbackIdentity.trackId,
      );
      return SongRow(
        key: ValueKey(entry.id),
        playFocusNode: index == 0 ? songsFirstRowPlayFocus : null,
        entry: entry,
        artworkVersion: path == null
            ? null
            : artworkVersionByPath[_pathKey(path)],
        playing: playing,
        playingActive: playing && playbackIdentity.playing,
        batchMode: _batchMode,
        selected: _selectedIds.contains(entry.id),
        onToggleSelected: () => _toggleSelection(entry),
        onAddNext: () => _addNext(entry),
        onAddToPlaylist: () => unawaited(_selectPlaylistForSong(entry)),
        onDownload: entry.musicInfo == null
            ? null
            : () => showQualityPickerSheet(context, entry.musicInfo!),
        onPlay: () => _play(
          entry,
          songs,
          playMode: !_searchMode || _searchQuery.trim().isEmpty
              ? SearchPlayMode.replaceQueue
              : ref.read(settingsProvider).searchPlayMode,
        ),
        onDelete: currentOnlineMode
            ? () {}
            : playlistMode
            ? () {
                final track = _visiblePlaylistTracks[entry.id];
                if (track != null) {
                  unawaited(_removePlaylistTrack(selectedPlaylist!, track));
                }
              }
            : () => _deleteSong(entry),
        playlistMode: playlistMode,
        onlineMode: currentOnlineMode,
        reverseActions: reverseActions,
      );
    }

    final libraryView = AppScrollbar(
      controller: _scrollController,
      child: CustomScrollView(
        controller: _scrollController,
        key: PageStorageKey(
          '${widget.searchMode ? 'songs-search' : 'songs'}-'
          '${currentOnlineMode ? 'online-${onlineSelection.kind.name}-${onlineSelection.source.code}-${onlineSelection.id}' : (selectedPlaylist?.id ?? 'local')}-scroll',
        ),
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          const SliverToBoxAdapter(child: ScrollHeaderSpacer()),
          if (allSongs.isNotEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                contentLeftPadding(context, portrait: 14),
                0,
                songsLandscape ? 40 : 14,
                2,
              ),
              sliver: SliverToBoxAdapter(
                child: SongsListSummary(
                  count: songs.length,
                  totalCount: allSongs.length,
                  searching: _searchMode && _searchQuery.trim().isNotEmpty,
                  sortMode: _sortMode,
                  ascending: _ascending,
                  batchMode: _batchMode,
                  onOpenSort: () => unawaited(_openSortSheet()),
                  // 选择与排序入口都已移到顶栏右侧的圆形按钮：
                  // 汇总行不再显示任何按钮（避免残留禁用的批量按钮残影）。
                  onToggleBatch: null,
                  showSort: false,
                  showBatchButton: false,
                  collectionLabel: playlistMode ? '歌单歌曲' : '本地歌曲',
                ),
              ),
            ),
          if (allSongs.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: scanning || onlineLoading
                  ? const SongsLoading()
                  : EmptySongs(
                      error: currentOnlineMode
                          ? (onlineFailed ? '请返回推荐页重新选择' : null)
                          : (playlistMode ? null : _scanError),
                      playlistMode: playlistMode,
                    ),
            )
          else if (songs.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: EmptySongSearch(),
            )
          else if (twoColumnSongs)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                contentLeftPadding(context),
                0,
                sidePad,
                _batchMode ? 12 : ShellBottomArea.contentPadding(context, 104),
              ),
              sliver: SliverList.builder(
                key: _songsListKey,
                itemCount: (songs.length + 1) ~/ 2,
                itemBuilder: (context, row) {
                  final left = row * 2;
                  final right = left + 1;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(child: songRow(left)),
                          const SizedBox(width: 4),
                          Expanded(
                            child: right < songs.length
                                ? songRow(right, reverseActions: true)
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                      if (right < songs.length) const SongListDivider(),
                    ],
                  );
                },
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                contentLeftPadding(context),
                0,
                sidePad,
                _batchMode ? 12 : ShellBottomArea.contentPadding(context, 104),
              ),
              sliver: SliverList.separated(
                key: _songsListKey,
                itemCount: songs.length,
                separatorBuilder: (_, _) => const SongListDivider(),
                itemBuilder: (context, index) => songRow(index),
              ),
            ),
        ],
      ),
    );

    // 可见性在 build 里读取（TickerMode 变化会触发重建），计时器只读缓存值。
    final route = ModalRoute.of(context);
    final songsVisible =
        TickerMode.valuesOf(context).enabled &&
        (route == null || route.isCurrent);
    if (songsVisible && !_songsVisibleBefore) {
      // 重新回到歌曲页时从当前时刻开始计时。
      _lastFocusActivity = DateTime.now();
    }
    _songsVisibleBefore = songsVisible;
    // 秒数、当前歌曲或所选歌单变化时重新开始计时。
    ref.listen<int>(
      settingsProvider.select((s) => s.focusCurrentSongSeconds),
      (previous, next) => _markFocusActivity(),
    );
    ref.listen<String?>(
      playerControllerProvider.select((s) => s.track?.id),
      (previous, next) => _markFocusActivity(),
    );
    ref.listen<String?>(
      songsLibraryPlaylistIdProvider,
      (previous, next) => _markFocusActivity(),
    );
    ref.listen<bool?>(
      songsLibraryShowsCurrentOnlineProvider,
      (previous, next) => _markFocusActivity(),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,

      body: Stack(
        fit: StackFit.expand,
        children: [
          _batchMode || playlistMode
              ? libraryView
              : AppRefreshIndicator(
                  onRefresh: _scanLocalMusicFolder,
                  child: libraryView,
                ),
        ],
      ),
    );
  }
}

/// 顶栏批量圆形按钮：与返回按钮同款 40dp 圆底，禁用态也保留圆底。
class _SongsBatchCircleAction extends StatelessWidget {
  const _SongsBatchCircleAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final Widget icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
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
}

String _preferTag(String? value, String fallback) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? fallback : trimmed;
}
