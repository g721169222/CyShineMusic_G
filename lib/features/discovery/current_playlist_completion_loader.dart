import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/music_api.dart';
import '../downloads/download_history_store.dart';
import '../player/player_controller.dart';
import '../playlists/playlist_models.dart';
import 'discovery_controller.dart';

/// 歌单补齐一次就 +1，歌曲页据此重建并改用新的加载上限。
final currentPlaylistFullLoadRevisionProvider = StateProvider<int>((ref) => 0);

/// 当前歌单（歌单 / 榜单 / 专辑 / 艺人）里有一首歌完整播完，说明用户想听这个
/// 列表：把整份曲目补齐——队列补全（随队列持久化，重启后仍在）、歌曲页的
/// 加载上限放宽到全量。只在换歌单之后重新走一遍这个逻辑。
final currentPlaylistCompletionLoaderProvider = Provider<void>((ref) {
  final loadedQueueIds = <String>{};
  var inFlight = false;

  Future<void> loadFull(String queueId) async {
    final selection = currentOnlinePlaylistFromQueueId(queueId);
    if (selection == null) return;
    final controller = ref.read(playerControllerProvider.notifier);
    try {
      final full = await ref
          .read(musicApiProvider)
          .getCollection(
            source: selection.source,
            id: selection.id,
            kind: selection.kind,
          );
      final tracks = full.tracks;
      if (tracks.isEmpty) return;
      if (controller.queuePlaylistId != queueId) return;
      ref.read(onlinePlaylistTrackLimitCacheProvider)[(
            source: selection.source,
            id: selection.id,
            kind: selection.kind,
          )] =
          tracks.length;
      final fullQueue = <DownloadHistoryEntry>[];
      for (final music in tracks) {
        final entry = PlaylistTrack.fromMusicInfo(
          music,
        ).toQueueEntry(playlistId: queueId);
        if (entry != null) fullQueue.add(entry);
      }
      if (fullQueue.isEmpty) return;
      controller.expandPlaylistQueue(
        expectedQueue: ref.read(playerControllerProvider).queue,
        expandedQueue: fullQueue,
      );
      loadedQueueIds.add(queueId);
      ref.read(currentPlaylistFullLoadRevisionProvider.notifier).state++;
    } catch (_) {
      // 网络失败就等下一首歌播完再试。
    } finally {
      inFlight = false;
    }
  }

  ref.listen(
    playerControllerProvider.select((state) => state.processingState),
    (previous, next) {
      if (next != PlayerProcessingState.completed) return;
      if (previous == PlayerProcessingState.completed) return;
      if (inFlight) return;
      final queueId = ref
          .read(playerControllerProvider.notifier)
          .queuePlaylistId;
      if (queueId == null || loadedQueueIds.contains(queueId)) return;
      if (currentOnlinePlaylistFromQueueId(queueId) == null) return;
      inFlight = true;
      unawaited(loadFull(queueId));
    },
  );
});
