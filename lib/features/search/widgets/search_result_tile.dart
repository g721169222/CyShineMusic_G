import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../core/models/music_info.dart';
import '../../../core/services/app_logger.dart';
import '../../../core/ui/cover_image_source.dart';
import '../../../core/ui/cover_placeholder.dart';
import '../../../theme/app_motion.dart';
import '../../../theme/app_theme.dart';
import '../../downloads/download_progress.dart';
import '../../songs/widgets/song_row_actions.dart';
import '../../../core/ui/app_corner.dart';

/// 全应用统一的歌曲行尺寸：封面 44dp（纯圆形）、行高 62dp。
/// 搜索、列表、歌单/榜单/艺人/专辑详情共用同一套，禁止各页各写一份。
const double kSongRowCoverSize = 44;
const double kSongRowMinHeight = 62;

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
    final scheme = Theme.of(context).colorScheme;
    final task = downloadTask;
    final done = task?.stage == DownloadStage.done;
    final failed = task?.stage == DownloadStage.failed;
    final artist = music.singer.trim().isEmpty ? '未知歌手' : music.singer.trim();
    final metadata = [
      artist,
      if (music.albumName.trim().isNotEmpty) music.albumName.trim(),
    ].join(' · ');
    final backgroundColor = batchMode && selected
        ? scheme.primaryContainer.withValues(alpha: 0.56)
        : done
        ? scheme.primaryContainer.withValues(alpha: 0.22)
        : failed
        ? scheme.errorContainer.withValues(alpha: 0.18)
        : Colors.transparent;

    return AnimatedContainer(
      duration: AppMotion.short,
      curve: AppMotion.emphasized,
      constraints: const BoxConstraints(minHeight: kSongRowMinHeight),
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
            onTap: batchMode ? onToggleSelected : onPlay,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 2, 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _Cover(
                    picUrl: coverUrl ?? music.meta.picUrl,
                    loading: coverLoading,
                    onError: onCoverError,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          music.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: batchMode && selected
                                ? scheme.onPrimaryContainer
                                : scheme.onSurface,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            height: 1.1,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            SourceBadge(label: music.source.label),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                metadata,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: batchMode && selected
                                      ? scheme.onPrimaryContainer.withValues(
                                          alpha: 0.8,
                                        )
                                      : scheme.onSurfaceVariant,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  height: 1.08,
                                ),
                              ),
                            ),
                            // 暂时隐藏歌曲时长，恢复时取消下方整段注释即可。
                            // if (music.interval?.trim().isNotEmpty ?? false) ...[
                            //   const SizedBox(width: 5),
                            //   Container(
                            //     width: 2,
                            //     height: 2,
                            //     decoration: BoxDecoration(
                            //       color: scheme.onSurfaceVariant.withValues(
                            //         alpha: 0.46,
                            //       ),
                            //       shape: BoxShape.circle,
                            //     ),
                            //   ),
                            //   const SizedBox(width: 5),
                            //   Text(
                            //     music.interval!,
                            //     style: TextStyle(
                            //       color: scheme.onSurfaceVariant.withValues(
                            //         alpha: 0.78,
                            //       ),
                            //       fontSize: 10.5,
                            //       fontWeight: FontWeight.w500,
                            //       fontFeatures: const [
                            //         FontFeature.tabularFigures(),
                            //       ],
                            //     ),
                            //   ),
                            // ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (batchMode)
                    prism.Checkbox(
                      value: selected,
                      isCircle: true,
                      onChanged: onToggleSelected == null
                          ? null
                          : (_) => onToggleSelected!(),
                    )
                  else
                    SongRowActionButtons.online(
                      key: ValueKey('search-result-actions-${music.id}'),
                      onPlay: onPlayAction ?? onPlay,
                      onDownload: onDownload,
                      onAddToPlaylist: onAddToPlaylist,
                      downloadTask: task,
                      reverse: reverseActions,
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

/// 歌曲行 / 艺人行第二行左侧的平台徽标药丸（带底色）。
/// 统一控件：最小 25×16、圆角胶囊、字号 8.75 / 600。
class SourceBadge extends StatelessWidget {
  const SourceBadge({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 25, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(kPillCornerRadius),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: scheme.onSecondaryContainer,
          fontSize: 8.75,
          fontWeight: FontWeight.w600,
          height: 1,
          letterSpacing: 0,
        ),
      ),
    );
  }
}
