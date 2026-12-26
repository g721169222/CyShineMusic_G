import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/music_api.dart';
import '../../core/models/enums.dart';
import '../../core/models/leaderboard_info.dart';
import '../../core/models/music_info.dart';
import '../../core/models/online_collection_kind.dart';
import '../../core/models/playlist_category.dart';
import '../../core/models/playlist_info.dart';
import '../../core/models/playlist_summary.dart';
import '../../core/storage/settings_store.dart';
import '../../core/ui/cover_image_source.dart';
import 'discovery_browse_cache.dart';

const int discoveryPlaylistArtworkSize = 640;
const int discoveryPlaylistPageSize = 30;
const int onlinePlaylistDetailInitialTrackLimit = 40;
const int onlinePlaylistDetailTrackPageSize = 40;
final discoveryBrowseCacheProvider = Provider<DiscoveryBrowseCache>(
  (ref) => DiscoveryBrowseCache(),
);

final discoverySourcesProvider = Provider<List<MusicSource>>(
  (ref) => ref.watch(settingsProvider.select((s) => s.discoverySourceOrder)),
);

typedef OnlinePlaylistIdentity = ({
  MusicSource source,
  String id,
  OnlineCollectionKind kind,
});

typedef LeaderboardIdentity = ({MusicSource source, String boardId});

/// The online leaderboard / playlist most recently opened from discovery.
/// The Songs page uses it for the "当前歌单" entry in its library switcher.
class CurrentOnlinePlaylistSelection {
  const CurrentOnlinePlaylistSelection({
    required this.source,
    required this.id,
    required this.kind,
    this.name,
  });

  final MusicSource source;
  final String id;
  final OnlineCollectionKind kind;
  final String? name;

  OnlinePlaylistKey key({int? maxTracks}) => OnlinePlaylistKey(
    source: source,
    id: id,
    kind: kind,
    maxTracks: maxTracks,
  );

  @override
  bool operator ==(Object other) =>
      other is CurrentOnlinePlaylistSelection &&
      other.source == source &&
      other.id == id &&
      other.kind == kind &&
      other.name == name;

  @override
  int get hashCode => Object.hash(source, id, kind, name);
}

/// 在线歌单进入播放队列时用的队列 ID：`online:<kind>:<source>:<id>`。
/// 重启后队列还在、内存里的「当前歌单」没了，就从队列 ID 反解回来。
String onlinePlaylistQueueId(
  MusicSource source,
  String id,
  OnlineCollectionKind kind,
) => 'online:${kind.name}:${source.code}:$id';

CurrentOnlinePlaylistSelection? currentOnlinePlaylistFromQueueId(
  String? queueId,
) {
  if (queueId == null) return null;
  final parts = queueId.split(':');
  if (parts.length != 4 || parts.first != 'online') return null;
  final source = MusicSource.tryFromCode(parts[2]);
  if (source == null || parts[3].isEmpty) return null;
  for (final kind in OnlineCollectionKind.values) {
    if (kind.name == parts[1]) {
      return CurrentOnlinePlaylistSelection(
        source: source,
        id: parts[3],
        kind: kind,
      );
    }
  }
  return null;
}

const _currentOnlinePlaylistSourceKey = 'current_online_playlist_source_v1';
const _currentOnlinePlaylistIdKey = 'current_online_playlist_id_v1';
const _currentOnlinePlaylistKindKey = 'current_online_playlist_kind_v1';
const _currentOnlinePlaylistNameKey = 'current_online_playlist_name_v1';

/// 记住最近打开的在线歌单/榜单：重启后歌曲页的「当前歌单」仍是上次那一份，
/// 「定位当前音乐」才能对上播放列表里保留下来的队列。
final currentOnlinePlaylistSelectionProvider =
    StateProvider<CurrentOnlinePlaylistSelection?>((ref) {
      final prefs = ref.read(sharedPreferencesProvider);
      CurrentOnlinePlaylistSelection? restore() {
        final source = MusicSource.tryFromCode(
          prefs.getString(_currentOnlinePlaylistSourceKey) ?? '',
        );
        final id = prefs.getString(_currentOnlinePlaylistIdKey);
        final kindName = prefs.getString(_currentOnlinePlaylistKindKey);
        if (source == null || id == null || id.isEmpty) return null;
        OnlineCollectionKind? kind;
        for (final candidate in OnlineCollectionKind.values) {
          if (candidate.name == kindName) {
            kind = candidate;
            break;
          }
        }
        if (kind == null) return null;
        return CurrentOnlinePlaylistSelection(
          source: source,
          id: id,
          kind: kind,
          name: prefs.getString(_currentOnlinePlaylistNameKey),
        );
      }

      // ignore: deprecated_member_use
      ref.listenSelf((previous, next) {
        if (previous == next) return;
        if (next == null) {
          unawaited(prefs.remove(_currentOnlinePlaylistSourceKey));
          unawaited(prefs.remove(_currentOnlinePlaylistIdKey));
          unawaited(prefs.remove(_currentOnlinePlaylistKindKey));
          unawaited(prefs.remove(_currentOnlinePlaylistNameKey));
          return;
        }
        unawaited(
          prefs.setString(_currentOnlinePlaylistSourceKey, next.source.code),
        );
        unawaited(prefs.setString(_currentOnlinePlaylistIdKey, next.id));
        unawaited(
          prefs.setString(_currentOnlinePlaylistKindKey, next.kind.name),
        );
        final name = next.name;
        unawaited(
          name == null || name.isEmpty
              ? prefs.remove(_currentOnlinePlaylistNameKey)
              : prefs.setString(_currentOnlinePlaylistNameKey, name),
        );
      });
      return restore();
    });

final onlinePlaylistSummaryCacheProvider =
    Provider<Map<OnlinePlaylistIdentity, PlaylistSummary>>((ref) => {});

// Keep the loaded range alongside the shell's saved scroll position.
final onlinePlaylistTrackLimitCacheProvider =
    Provider<Map<OnlinePlaylistIdentity, int>>((ref) => {});

String onlinePlaylistArtworkHeroTag(
  MusicSource source,
  String playlistId, {
  OnlineCollectionKind kind = OnlineCollectionKind.playlist,
}) {
  return 'online-${kind.name}-artwork:${source.code}:$playlistId';
}

final selectedDiscoverySourceProvider = StateProvider<MusicSource>((ref) {
  const storageKey = 'selected_discovery_source_v1';
  final sources = ref.watch(discoverySourcesProvider);
  final prefs = ref.read(sharedPreferencesProvider);
  final saved = MusicSource.tryFromCode(prefs.getString(storageKey) ?? '');
  // Preserve the existing StateController API while persisting every selection,
  // including programmatic changes, in Riverpod 2.x.
  // ignore: deprecated_member_use
  ref.listenSelf((previous, next) {
    if (sources.contains(next) && prefs.getString(storageKey) != next.code) {
      unawaited(prefs.setString(storageKey, next.code));
    }
  });
  return sources.contains(saved) ? saved! : sources.first;
});

final selectedDiscoveryCategoryProvider =
    NotifierProvider.family<
      SelectedDiscoveryCategoryNotifier,
      String,
      MusicSource
    >(SelectedDiscoveryCategoryNotifier.new);

class SelectedDiscoveryCategoryNotifier
    extends FamilyNotifier<String, MusicSource> {
  late final _prefs = ref.read(sharedPreferencesProvider);

  String get _storageKey => 'discovery_category_${arg.code}_v1';

  @override
  String build(MusicSource source) {
    final savedId = _prefs.getString(_storageKey);
    return playlistCatalogCategoriesFor(
          source,
        ).any((category) => category.id == savedId)
        ? savedId!
        : defaultPlaylistCatalogCategoryFor(source).id;
  }

  Future<void> select(String categoryId) async {
    if (state == categoryId ||
        !playlistCatalogCategoriesFor(
          arg,
        ).any((category) => category.id == categoryId)) {
      return;
    }
    state = categoryId;
    await _prefs.setString(_storageKey, categoryId);
  }
}

typedef FeaturedPlaylistsQuery = ({MusicSource source, int limit});

final featuredPlaylistsProvider =
    FutureProvider.family<List<PlaylistSummary>, FeaturedPlaylistsQuery>((
      ref,
      query,
    ) {
      final categoryId = ref.watch(
        selectedDiscoveryCategoryProvider(query.source),
      );
      return ref
          .watch(musicApiProvider)
          .featuredPlaylists(
            source: query.source,
            page: 1,
            limit: query.limit,
            categoryId: categoryId,
          );
    });

final leaderboardBoardsProvider =
    FutureProvider.family<List<LeaderboardSummary>, MusicSource>((ref, source) {
      return ref.watch(musicApiProvider).getLeaderboards(source);
    });

final leaderboardPreviewProvider =
    FutureProvider.family<LeaderboardSummary, LeaderboardIdentity>((
      ref,
      key,
    ) async {
      final boards = await ref.watch(
        leaderboardBoardsProvider(key.source).future,
      );
      final board = boards.firstWhere(
        (item) => item.boardId == key.boardId,
        orElse: () => throw StateError('排行榜不存在'),
      );
      return ref.watch(musicApiProvider).getLeaderboardPreview(board, limit: 5);
    });

class OnlinePlaylistKey {
  const OnlinePlaylistKey({
    required this.source,
    required this.id,
    this.kind = OnlineCollectionKind.playlist,
    this.maxTracks = onlinePlaylistDetailInitialTrackLimit,
  });

  final MusicSource source;
  final String id;
  final OnlineCollectionKind kind;
  final int? maxTracks;

  @override
  bool operator ==(Object other) =>
      other is OnlinePlaylistKey &&
      other.source == source &&
      other.id == id &&
      other.kind == kind &&
      other.maxTracks == maxTracks;

  @override
  int get hashCode => Object.hash(source, id, kind, maxTracks);
}

final onlinePlaylistDetailProvider =
    FutureProvider.family<PlaylistInfo, OnlinePlaylistKey>((ref, key) {
      final api = ref.watch(musicApiProvider);
      return api.getCollection(
        source: key.source,
        id: key.id,
        kind: key.kind,
        maxTracks: key.maxTracks,
      );
    });

class OnlineTrackCoverKey {
  const OnlineTrackCoverKey(this.music);

  final MusicInfo music;

  @override
  bool operator ==(Object other) =>
      other is OnlineTrackCoverKey &&
      other.music.source == music.source &&
      other.music.id == music.id;

  @override
  int get hashCode => Object.hash(music.source, music.id);
}

final onlineTrackCoverProvider =
    FutureProvider.family<String?, OnlineTrackCoverKey>((ref, key) {
      return ref
          .watch(musicApiProvider)
          .getPicUrl(musicInfo: key.music, preferCached: false);
    });

final leaderboardArtworkProvider =
    Provider.family<String?, LeaderboardIdentity>((ref, key) {
      final board = ref.watch(leaderboardPreviewProvider(key)).asData?.value;
      if (board == null) return null;
      if (CoverImageSource.isUsableUrl(board.coverUrl)) return board.coverUrl;
      final firstTrack = board.previewTracks.firstOrNull;
      if (firstTrack == null) return null;
      if (CoverImageSource.isUsableUrl(firstTrack.meta.picUrl)) {
        return firstTrack.meta.picUrl;
      }
      final cover = ref
          .watch(onlineTrackCoverProvider(OnlineTrackCoverKey(firstTrack)))
          .asData
          ?.value;
      return CoverImageSource.isUsableUrl(cover) ? cover : null;
    });

/// 首页歌单格子缺失的曲目数/播放量：按需向对应平台详情接口补齐并缓存。
/// 酷狗、咪咕的列表接口不返回这两个数字，详情接口才有。
typedef PlaylistCountsKey = ({MusicSource source, String id});

class PlaylistCounts {
  const PlaylistCounts({this.trackCount, this.playCount});

  final int? trackCount;
  final int? playCount;
}

final playlistCountsProvider =
    FutureProvider.family<PlaylistCounts?, PlaylistCountsKey>((ref, key) async {
      final info = await ref
          .watch(musicApiProvider)
          .getCollection(
            source: key.source,
            id: key.id,
            kind: OnlineCollectionKind.playlist,
            maxTracks: 1,
          );
      if (info.trackCount == null && info.playCount == null) return null;
      return PlaylistCounts(
        trackCount: info.trackCount,
        playCount: info.playCount,
      );
    });
