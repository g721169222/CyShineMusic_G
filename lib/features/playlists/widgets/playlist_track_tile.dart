import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../theme/app_motion.dart';
import '../../../theme/app_theme.dart';
import '../../downloads/download_progress.dart';
import '../../songs/widgets/song_row_actions.dart';
import '../../songs/widgets/song_row_chrome.dart';
import '../resolved_playlist_track.dart';
import 'playlist_artwork.dart';

// 与歌单详情页歌曲行（SearchResultTile）同一套：封面 44 纯圆形、行高 62。
const double _trackCoverSize = kSongRowCoverSize;
const double _trackCoverRadius = _trackCoverSize / 2;

class PlaylistTrackTile extends ConsumerWidget {
  const PlaylistTrackTile({
    super.key,
    required this.playlistId,
    required this.index,
    required this.item,
    required this.playing,
    required this.batchMode,
    required this.batchSubmitting,
    required this.selected,
    required this.onToggleSelected,
    required this.onPlay,
    required this.onDownload,
    required this.onAddNext,
    required this.onAddToPlaylist,
    this.reverseActions = false,
  });

  final String playlistId;
  final int index;
  final ResolvedPlaylistTrack item;
  final bool playing;
  final bool batchMode;
  final bool batchSubmitting;
  final bool selected;
  final VoidCallback onToggleSelected;
  final VoidCallback onPlay;
  final VoidCallback? onDownload;
  final VoidCallback? onAddNext;
  final VoidCallback? onAddToPlaylist;

  /// 横屏两列的右列：行尾按钮顺序与单列相反。
  final bool reverseActions;

  static String _subtitle(ResolvedPlaylistTrack item) {
    final singer = item.track.singer.trim().isEmpty
        ? '未知歌手'
        : item.track.singer.trim();
    final album = item.track.albumName.trim();
    return album.isEmpty ? singer : '$singer · $album';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final music = item.track.musicInfo;
    final task = music == null
        ? null
        : ref.watch(
            downloadProgressProvider.select(
              (value) => value.latestTaskForMusic(music.id),
            ),
          );
    final isLocal = item.localEntry != null;
    final selectionEnabled = !batchSubmitting && task?.isBusy != true;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final mediumDuration = reduceMotion ? Duration.zero : AppMotion.medium;

    return SongRowLayout(
      card: SongRowCard(
        cover: ResolvingPlaylistTrackArtwork(
          playlistId: playlistId,
          track: item.track,
          size: _trackCoverSize,
          radius: _trackCoverRadius,
          placeholder: Container(
            width: _trackCoverSize,
            height: _trackCoverSize,
            decoration: BoxDecoration(
              color: scheme.appContainerHighest,
              shape: BoxShape.circle,
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.24),
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.music_note_rounded,
              color: scheme.onSurfaceVariant,
              size: 19,
            ),
          ),
        ),
        title: item.track.name.trim().isEmpty ? '未知歌曲' : item.track.name,
        subtitle: _subtitle(item),
        sourceLabel: isLocal ? '本地' : item.track.source.label,
        qualityCode: item.track.qualityCode,
        onTap: batchMode
            ? (selectionEnabled ? onToggleSelected : null)
            : onPlay,
        selected: batchMode && selected,
        playing: playing,
        leading: playing
            ? Icon(Icons.graphic_eq_rounded, size: 16, color: scheme.primary)
            : null,
        semanticHint: batchMode ? '轻触选择歌曲' : '轻触播放',
      ),
      trailing: AnimatedSize(
        duration: mediumDuration,
        curve: AppMotion.emphasized,
        alignment: Alignment.centerRight,
        child: AnimatedSwitcher(
          duration: mediumDuration,
          switchInCurve: AppMotion.emphasizedDecelerate,
          switchOutCurve: AppMotion.emphasizedAccelerate,
          transitionBuilder: (child, animation) {
            final offset = Tween<Offset>(
              begin: const Offset(0.18, 0),
              end: Offset.zero,
            ).animate(animation);
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(position: offset, child: child),
            );
          },
          child: batchMode
              ? SongRowSelectionSlot(
                  key: const ValueKey('playlist-select-action'),
                  value: selected,
                  onChanged: selectionEnabled
                      ? (_) => onToggleSelected()
                      : null,
                  reverse: reverseActions,
                )
              : isLocal
              ? SongRowActionButtons.local(
                  key: ValueKey('playlist-actions-${item.track.id}'),
                  onAddNext: onAddNext,
                  onAddToPlaylist: onAddToPlaylist,
                  reverse: reverseActions,
                )
              : SongRowActionButtons.online(
                  key: ValueKey('playlist-actions-${item.track.id}'),
                  onDownload: onDownload,
                  onAddToPlaylist: onAddToPlaylist,
                  downloadTask: task,
                  reverse: reverseActions,
                ),
        ),
      ),
    );
  }
}
