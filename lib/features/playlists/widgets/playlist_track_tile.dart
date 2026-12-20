import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import '../../../theme/app_motion.dart';
import '../../../theme/app_theme.dart';
import '../../downloads/download_progress.dart';
import '../../search/widgets/search_result_tile.dart';
import '../../songs/widgets/song_row_actions.dart';
import '../resolved_playlist_track.dart';
import 'playlist_artwork.dart';

// 与歌单详情页歌曲行（SearchResultTile）同一套：封面 44 纯圆形、行高 62。
const double _trackCoverSize = kSongRowCoverSize;
const double _trackRowMinHeight = kSongRowMinHeight;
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
    final shortDuration = reduceMotion ? Duration.zero : AppMotion.short;
    final mediumDuration = reduceMotion ? Duration.zero : AppMotion.medium;

    final backgroundColor = batchMode && selected
        ? scheme.primaryContainer.withValues(alpha: 0.56)
        : playing
        ? scheme.primaryContainer.withValues(alpha: 0.2)
        : Colors.transparent;
    final titleColor = batchMode && selected
        ? scheme.onPrimaryContainer
        : playing
        ? scheme.primary
        : scheme.onSurface;
    final supportingColor = batchMode && selected
        ? scheme.onPrimaryContainer.withValues(alpha: 0.8)
        : playing
        ? scheme.primary.withValues(alpha: 0.86)
        : scheme.onSurfaceVariant;

    return AnimatedContainer(
      duration: shortDuration,
      curve: AppMotion.emphasized,
      constraints: const BoxConstraints(minHeight: _trackRowMinHeight),
      color: backgroundColor,
      child: Material(
        color: Colors.transparent,
        child: Semantics(
          button: true,
          selected: batchMode && selected,
          hint: batchMode ? '轻触选择歌曲' : '轻触播放',
          child: InkWell(
            // 整行不参与遥控焦点，行内只有圆形操作按钮可聚焦。
            canRequestFocus: false,
            onTap: batchMode
                ? (selectionEnabled ? onToggleSelected : null)
                : onPlay,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 2, 2),
              child: Row(
                children: [
                  ResolvingPlaylistTrackArtwork(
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
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (playing) ...[
                              Icon(
                                Icons.graphic_eq_rounded,
                                size: 16,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                item.track.name.trim().isEmpty
                                    ? '未知歌曲'
                                    : item.track.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: titleColor,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  height: 1.1,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        // 与歌曲行同一套：平台徽标药丸 + 歌手 · 专辑。
                        Row(
                          children: [
                            SourceBadge(
                              label: isLocal ? '本地' : item.track.source.label,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _subtitle(item),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: supportingColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  height: 1.08,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  AnimatedSize(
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
                          child: SlideTransition(
                            position: offset,
                            child: child,
                          ),
                        );
                      },
                      child: batchMode
                          ? SizedBox.square(
                              key: const ValueKey('playlist-select-action'),
                              dimension: 48,
                              child: Center(
                                child: prism.Checkbox(
                                  value: selected,
                                  isCircle: true,
                                  onChanged: selectionEnabled
                                      ? (_) => onToggleSelected()
                                      : null,
                                ),
                              ),
                            )
                          : isLocal
                          ? SongRowActionButtons.local(
                              key: ValueKey(
                                'playlist-actions-${item.track.id}',
                              ),
                              onPlay: onPlay,
                              onAddNext: onAddNext,
                              onAddToPlaylist: onAddToPlaylist,
                              reverse: reverseActions,
                            )
                          : SongRowActionButtons.online(
                              key: ValueKey(
                                'playlist-actions-${item.track.id}',
                              ),
                              onPlay: onPlay,
                              onDownload: onDownload,
                              onAddToPlaylist: onAddToPlaylist,
                              downloadTask: task,
                              reverse: reverseActions,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
