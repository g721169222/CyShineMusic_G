import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/settings_store.dart';

const String songsLibraryPlaylistIdStorageKey = 'songs_library_playlist_id_v1';

enum SongSortMode {
  title('title', '标题', Icons.sort_by_alpha_rounded),
  artist('artist', '歌手', Icons.person_outline_rounded),
  added('added', '添加时间', Icons.schedule_rounded),
  modified('modified', '修改时间', Icons.update_rounded);

  const SongSortMode(this.code, this.label, this.icon);

  final String code;
  final String label;
  final IconData icon;

  static SongSortMode fromCode(String? code) {
    return switch (code) {
      'artist' => SongSortMode.artist,
      'added' => SongSortMode.added,
      'modified' => SongSortMode.modified,
      _ => SongSortMode.title,
    };
  }
}

@immutable
class SongsToolbarState {
  const SongsToolbarState({
    this.owner,
    this.libraryTitle = '本地歌单',
    this.activePlaylistId,
    this.songCount = 0,
    this.selectedCount = 0,
    this.allSelected = false,
    this.batchMode = false,
    this.searchMode = false,
    this.searchAutoFocus = true,
    this.searchController,
    this.searchFocusNode,
    this.onCloseSearch,
    this.onSearchChanged,
    this.onSelectLibraryPlaylist,
    this.onSelectCurrentOnline,
    this.onOpenPlaylists,
    this.onSearch,
    this.onShuffle,
    this.onOpenHistory,
    this.onUpdatePlaylist,
    this.updatingPlaylist = false,
    this.showPlaylistManagement = false,
    this.onToggleBatch,
    this.onEnterBatch,
    this.onOpenSort,
    this.sortTooltip,
    this.onToggleSelectAll,
    this.batchActions = const <Widget>[],
  });

  final Object? owner;
  final String libraryTitle;
  final String? activePlaylistId;
  final int songCount;
  final int selectedCount;
  final bool allSelected;
  final bool batchMode;
  final bool searchMode;
  final bool searchAutoFocus;
  final TextEditingController? searchController;
  final FocusNode? searchFocusNode;
  final VoidCallback? onCloseSearch;
  final ValueChanged<String>? onSearchChanged;
  final ValueChanged<String?>? onSelectLibraryPlaylist;
  final VoidCallback? onSelectCurrentOnline;
  final VoidCallback? onOpenPlaylists;
  final VoidCallback? onSearch;
  final VoidCallback? onShuffle;
  final VoidCallback? onOpenHistory;
  final VoidCallback? onUpdatePlaylist;
  final bool updatingPlaylist;

  /// 仅在「收藏的歌单」视图下显示右上角的歌单管理入口。
  final bool showPlaylistManagement;
  final VoidCallback? onToggleBatch;

  /// 进入批量选择的「选择」圆形按钮回调（与返回按钮同款，位于顶栏最右）。
  final VoidCallback? onEnterBatch;

  /// 列表页顶栏的排序圆形按钮（仅本地歌单/本地歌曲视图提供）。
  final VoidCallback? onOpenSort;
  final String? sortTooltip;
  final VoidCallback? onToggleSelectAll;

  /// 批量模式下顶栏右侧的一排圆形按钮（从左到右的顺序）。
  final List<Widget> batchActions;

  bool get attached => owner != null;
  bool get hasSongs => songCount > 0;
  bool get isPlaylistView => activePlaylistId != null;
  String get searchLabel => isPlaylistView ? '搜索歌单歌曲' : '搜索本地歌曲';

  bool matchesView({
    required Object owner,
    required String libraryTitle,
    required String? activePlaylistId,
    required int songCount,
    required int selectedCount,
    required bool allSelected,
    required bool batchMode,
    required bool searchMode,
    required bool searchAutoFocus,
    required bool canUpdatePlaylist,
    required bool updatingPlaylist,
    required bool showPlaylistManagement,
    required bool canSort,
  }) {
    return identical(this.owner, owner) &&
        this.libraryTitle == libraryTitle &&
        this.activePlaylistId == activePlaylistId &&
        this.songCount == songCount &&
        this.selectedCount == selectedCount &&
        this.allSelected == allSelected &&
        this.batchMode == batchMode &&
        this.searchMode == searchMode &&
        this.searchAutoFocus == searchAutoFocus &&
        (onUpdatePlaylist != null) == canUpdatePlaylist &&
        this.updatingPlaylist == updatingPlaylist &&
        this.showPlaylistManagement == showPlaylistManagement &&
        (onOpenSort != null) == canSort;
  }
}

/// The library selected from the Songs header. Search stays within this
/// collection, and an App restart restores the last selected library.
class SongsLibraryPlaylistIdNotifier extends Notifier<String?> {
  late final _prefs = ref.read(sharedPreferencesProvider);

  @override
  String? build() =>
      _normalize(_prefs.getString(songsLibraryPlaylistIdStorageKey));

  void select(String? playlistId) {
    final nextId = _normalize(playlistId);
    if (state == nextId) return;
    state = nextId;
    if (nextId == null) {
      unawaited(_prefs.remove(songsLibraryPlaylistIdStorageKey));
    } else {
      unawaited(_prefs.setString(songsLibraryPlaylistIdStorageKey, nextId));
    }
  }

  static String? _normalize(String? playlistId) {
    final normalized = playlistId?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }
}

final songsLibraryPlaylistIdProvider =
    NotifierProvider<SongsLibraryPlaylistIdNotifier, String?>(
      SongsLibraryPlaylistIdNotifier.new,
    );

/// Whether the Songs header is showing the online playlist currently chosen
/// from discovery instead of the local library / a saved playlist.
/// null 表示跟随默认：有当前在线歌单时默认就选中「当前歌单」。
final songsLibraryShowsCurrentOnlineProvider = StateProvider<bool?>(
  (ref) => null,
);

final songsToolbarStateProvider = StateProvider<SongsToolbarState>(
  (ref) => const SongsToolbarState(),
);

/// Opening search focuses the header after its animation. Playing a result
/// releases focus; restored search routes must not focus again when the player
/// returns, so the persistent bottom toolbar remains visible.
final songsSearchAutoFocusProvider = StateProvider<bool>((ref) => true);
