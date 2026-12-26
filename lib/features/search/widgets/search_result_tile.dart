import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/models/music_info.dart';
import '../../../core/services/app_logger.dart';
import '../../../core/ui/cover_image_source.dart';
import '../../../core/ui/cover_placeholder.dart';
import '../../../theme/app_motion.dart';
import '../../../theme/app_theme.dart';
import '../../downloads/download_progress.dart';
import '../../songs/widgets/song_row_actions.dart';
import '../../../core/ui/app_corner.dart';
import '../../songs/widgets/song_row_chrome.dart';

export '../../songs/widgets/song_row_chrome.dart'
    show kSongRowCoverSize, kSongRowMinHeight, SourceBadge, SongQualityBadge;

class SearchResultTile extends StatelessWidget {
  const SearchResultTile({
    super.key,
    required this.music,
    required this.onDownload,
    required this.onPlay,
    required this.onAddToPlaylist,
    this.downloadTask,
    this.coverUrl,
    this.coverLoading = false,
    this.onCoverError,
    this.batchMode = false,
    this.selected = false,
    this.onToggleSelected,
    this.reverseActions = false,
    this.onPlayAction,
  });

  final MusicInfo music;
  final VoidCallback onDownload;
  final VoidCallback onPlay;
  final VoidCallback onAddToPlaylist;
  final DownloadTask? downloadTask;
  final String? coverUrl;
  final bool coverLoading;
  final VoidCallback? onCoverError;
  final bool batchMode;
  final bool selected;
  final VoidCallback? onToggleSelected;

  /// 横屏两列的右列：行尾按钮顺序与单列相反。
  final bool reverseActions;

  /// 行尾「播放」按钮的可用状态；为空时与整行点击一致。
  final VoidCallback? onPlayAction;

  @override
  Widget build(BuildContext context) {
    final task = downloadTask;
    final done = task?.stage == DownloadStage.done;
    final failed = task?.stage == DownloadStage.failed;
    final artist = music.singer.trim().isEmpty ? '未知歌手' : music.singer.trim();
    final metadata = [
      artist,
      if (music.albumName.trim().isNotEmpty) music.albumName.trim(),
    ].join(' · ');

    return SongRowLayout(
      card: SongRowCard(
        cover: _Cover(
          picUrl: coverUrl ?? music.meta.picUrl,
          loading: coverLoading,
          onError: onCoverError,
        ),
        title: music.name,
        subtitle: metadata,
        sourceLabel: music.source.label,
        qualityCode: music.bestQuality.code,
        onTap: batchMode ? onToggleSelected : (onPlayAction ?? onPlay),
        selected: batchMode && selected,
        done: done,
        failed: failed,
        semanticHint: batchMode ? '轻触选择歌曲' : '轻触播放',
      ),
      trailing: batchMode
          ? SongRowSelectionSlot(
              value: selected,
              onChanged: onToggleSelected == null
                  ? null
                  : (_) => onToggleSelected!(),
              reverse: reverseActions,
            )
          : SongRowActionButtons.online(
              key: ValueKey('search-result-actions-${music.id}'),
              onDownload: onDownload,
              onAddToPlaylist: onAddToPlaylist,
              downloadTask: task,
              reverse: reverseActions,
            ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.picUrl, required this.loading, this.onError});
  final String? picUrl;
  final bool loading;
  final VoidCallback? onError;

  // Dedup failures so we don't log the same broken cover URL hundreds of
  // times when the user scrolls / list rebuilds. CachedNetworkImage's
  // errorWidget fires once per rebuild per retry, which floods AppLogger.
  static final Set<String> _loggedFailures = <String>{};

  String? get _normalizedUrl {
    return CoverImageSource.normalizeUrl(picUrl, size: 300);
  }

  Map<String, String>? get _headers =>
      CoverImageSource.headersFor(_normalizedUrl);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: kSongRowCoverSize,
      height: kSongRowCoverSize,
      decoration: BoxDecoration(
        color: scheme.appContainerHighest,
        borderRadius: BorderRadius.circular(kPillCornerRadius),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.24),
        ),
      ),
      child: Icon(
        Icons.music_note_rounded,
        color: scheme.onSurfaceVariant,
        size: 19,
      ),
    );
    final imageUrl = _normalizedUrl;
    if (loading) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(kPillCornerRadius),
        child: const SizedBox.square(
          dimension: kSongRowCoverSize,
          child: CoverLoadingSkeleton(),
        ),
      );
    }
    if (imageUrl == null || imageUrl.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(kPillCornerRadius),
      child: CachedNetworkImage(
        imageUrl: imageUrl,
        httpHeaders: _headers,
        width: kSongRowCoverSize,
        height: kSongRowCoverSize,
        memCacheWidth: 120,
        memCacheHeight: 120,
        fit: BoxFit.cover,
        fadeInDuration: AppMotion.medium,
        fadeOutDuration: AppMotion.short,
        placeholder: (_, _) => const CoverLoadingSkeleton(),
        errorWidget: (_, url, error) {
          if (_loggedFailures.add(url)) {
            AppLogger.write('cover', 'search image FAIL url=$url error=$error');
          }
          if (onError != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) => onError!());
          }
          return placeholder;
        },
      ),
    );
  }
}
