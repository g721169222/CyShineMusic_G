import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/embedded_artwork_cache.dart';
import '../../../core/ui/cover_image_source.dart';
import '../../../theme/app_motion.dart';
import '../../../theme/app_theme.dart';
import '../../downloads/download_history_store.dart';
import '../../downloads/download_progress.dart';
import 'song_row_actions.dart';
import '../../../core/ui/app_corner.dart';
import 'song_row_chrome.dart';

// 与歌单详情页的歌曲行（SearchResultTile：封面 44 / 行高 62）共用同一套尺寸，
// 横竖屏列表的行距、封面和字号才统一。
const double _songRowCoverSize = kSongRowCoverSize;

class SongRow extends ConsumerWidget {
  const SongRow({
    super.key,
    required this.entry,
    required this.artworkVersion,
    required this.playing,
    this.playingActive = false,
    required this.batchMode,
    required this.selected,
    required this.onToggleSelected,
    required this.onAddNext,
    required this.onAddToPlaylist,
    required this.onPlay,
    required this.onDelete,
    this.onDownload,
    this.playlistMode = false,
    this.onlineMode = false,
    this.reverseActions = false,
    this.playFocusNode,
  });

  final DownloadHistoryEntry entry;
  final Object? artworkVersion;
  final bool playing;
  final bool playingActive;
  final bool batchMode;
  final bool selected;
  final VoidCallback onToggleSelected;
  final VoidCallback onAddNext;
  final VoidCallback onAddToPlaylist;
  final VoidCallback onPlay;
  final VoidCallback onDelete;
  final VoidCallback? onDownload;
  final bool playlistMode;
  final bool onlineMode;

  /// 横屏两列的右列：行尾按钮顺序与单列相反。
  final bool reverseActions;

  /// 可选：行尾「播放」圆形按钮的焦点节点。
  final FocusNode? playFocusNode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final music = playlistMode ? entry.musicInfo : null;
    final task = music == null
        ? null
        : ref.watch(
            downloadProgressProvider.select(
              (value) => value.latestTaskForMusic(music.id),
            ),
          );
    final subtitle = _subtitle(entry);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final mediumDuration = reduceMotion ? Duration.zero : AppMotion.medium;
    final sourceLabel = entry.sourceCode == 'all' ? '本地' : entry.source.label;

    return SongRowLayout(
      card: SongRowCard(
        cover: _SongCover(entry: entry, artworkVersion: artworkVersion),
        title: entry.name,
        subtitle: subtitle,
        sourceLabel: sourceLabel,
        qualityCode: entry.qualityCode,
        onTap: batchMode ? onToggleSelected : onPlay,
        selected: batchMode && selected,
        playing: playing,
        leading: playing
            ? _PlayingEqualizer(
                key: ValueKey('song-playing-${entry.id}'),
                active: playingActive,
              )
            : null,
        focusNode: playFocusNode,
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
                  key: const ValueKey('song-select-action'),
                  value: selected,
                  onChanged: (_) => onToggleSelected(),
                  reverse: reverseActions,
                )
              : onlineMode
              ? SongRowActionButtons.online(
                  key: ValueKey('song-actions-${entry.id}'),
                  onDownload: onDownload,
                  onAddToPlaylist: onAddToPlaylist,
                  downloadTask: task,
                  reverse: reverseActions,
                )
              : SongRowActionButtons.local(
                  key: ValueKey('song-actions-${entry.id}'),
                  onAddNext: onAddNext,
                  onAddToPlaylist: onAddToPlaylist,
                  reverse: reverseActions,
                ),
        ),
      ),
    );
  }

  static String _subtitle(DownloadHistoryEntry entry) {
    final singer = entry.singer.trim().isEmpty ? '未知歌手' : entry.singer.trim();
    final album = entry.albumName.trim();
    return album.isEmpty ? singer : '$singer · $album';
  }
}

class _PlayingEqualizer extends StatefulWidget {
  const _PlayingEqualizer({super.key, required this.active});

  final bool active;

  @override
  State<_PlayingEqualizer> createState() => _PlayingEqualizerState();
}

class _PlayingEqualizerState extends State<_PlayingEqualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 920),
  );
  bool _motionDisabled = false;

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (_motionDisabled != disabled) {
      _motionDisabled = disabled;
    }
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _PlayingEqualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _syncAnimation();
  }

  void _syncAnimation() {
    if (widget.active && !_motionDisabled) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller
        ..stop()
        ..value = 0.32;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return ExcludeSemantics(
      child: SizedBox(
        width: 14,
        height: 16,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final phase = _controller.value * math.pi * 2;
            final heights = _motionDisabled
                ? const [7.0, 13.0, 9.0]
                : [
                    6 + 5 * (0.5 + 0.5 * math.sin(phase)),
                    7 + 7 * (0.5 + 0.5 * math.sin(phase + 2.1)),
                    5 + 6 * (0.5 + 0.5 * math.sin(phase + 4.2)),
                  ];
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final height in heights)
                  Container(
                    width: 2.6,
                    height: height,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(kPillCornerRadius),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SongCover extends StatefulWidget {
  const _SongCover({required this.entry, required this.artworkVersion});

  final DownloadHistoryEntry entry;
  final Object? artworkVersion;

  @override
  State<_SongCover> createState() => _SongCoverState();
}

class _SongCoverState extends State<_SongCover> {
  Uint8List? _artworkBytes;
  EmbeddedArtworkRequest? _artworkRequest;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _loadEmbeddedArtwork();
  }

  @override
  void didUpdateWidget(covariant _SongCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.entry.savedPath != oldWidget.entry.savedPath ||
        widget.artworkVersion != oldWidget.artworkVersion) {
      _loadEmbeddedArtwork();
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _artworkRequest?.cancel();
    _artworkRequest = null;
    super.dispose();
  }

  void _loadEmbeddedArtwork() {
    final generation = ++_loadGeneration;
    _artworkRequest?.cancel();
    _artworkRequest = null;
    _artworkBytes = null;
    final path = widget.entry.savedPath?.trim();
    if (path == null || path.isEmpty) return;
    final version = widget.artworkVersion;
    _artworkBytes = EmbeddedArtworkCache.peek(path, version: version);
    final request = EmbeddedArtworkCache.subscribe(path, version: version);
    _artworkRequest = request;
    unawaited(
      request.future.then((bytes) {
        if (identical(_artworkRequest, request)) _artworkRequest = null;
        request.cancel();
        if (!mounted ||
            generation != _loadGeneration ||
            path != widget.entry.savedPath?.trim() ||
            version != widget.artworkVersion ||
            bytes == null ||
            bytes.isEmpty) {
          return;
        }
        setState(() => _artworkBytes = bytes);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: _songRowCoverSize,
      height: _songRowCoverSize,
      decoration: BoxDecoration(
        color: scheme.appContainerHighest,
        shape: BoxShape.circle,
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
    final url = CoverImageSource.normalizeUrl(widget.entry.picUrl, size: 300);
    final artworkBytes = _artworkBytes;
    final radius = BorderRadius.circular(_songRowCoverSize / 2);
    if (artworkBytes != null && artworkBytes.isNotEmpty) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.memory(
          artworkBytes,
          width: _songRowCoverSize,
          height: _songRowCoverSize,
          fit: BoxFit.cover,
          cacheWidth: 132,
          cacheHeight: 132,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => placeholder,
        ),
      );
    }
    if (url == null || url.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: radius,
      child: CachedNetworkImage(
        imageUrl: url,
        httpHeaders: CoverImageSource.headersFor(url),
        width: _songRowCoverSize,
        height: _songRowCoverSize,
        fit: BoxFit.cover,
        memCacheWidth: 132,
        memCacheHeight: 132,
        filterQuality: FilterQuality.medium,
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => placeholder,
      ),
    );
  }
}
