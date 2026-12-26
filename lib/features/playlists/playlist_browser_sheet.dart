import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/enums.dart';
import '../../core/ui/app_corner.dart';
import '../../core/ui/app_floating_dialog.dart';
import '../../core/ui/focusable_tap.dart';
import '../../core/ui/widgets/app_navigation_button.dart';
import 'playlist_models.dart';
import 'playlist_store.dart';
import 'widgets/playlist_artwork.dart';
import '../../theme/app_typography.dart';
import '../songs/widgets/song_row_actions.dart';
import '../songs/widgets/song_row_chrome.dart';

enum PlaylistBrowserMode { browse, addSongs }

/// 选择歌单：统一用与「选择下载音质」一致的悬浮窗口呈现（不再半屏弹出）。
Future<String?> showPlaylistBrowserSheet(
  BuildContext context, {
  PlaylistBrowserMode mode = PlaylistBrowserMode.browse,
}) {
  return showAppFloatingDialog<String>(
    context: context,
    maxHeightFactor: 0.72,
    builder: (_) => _PlaylistBrowserDialog(mode: mode),
  );
}

class _PlaylistBrowserDialog extends ConsumerStatefulWidget {
  const _PlaylistBrowserDialog({required this.mode});

  final PlaylistBrowserMode mode;

  @override
  ConsumerState<_PlaylistBrowserDialog> createState() =>
      _PlaylistBrowserDialogState();
}

class _PlaylistBrowserDialogState
    extends ConsumerState<_PlaylistBrowserDialog> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final playlists = ref.watch(localPlaylistsProvider);
    final selecting = widget.mode == PlaylistBrowserMode.addSongs;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 10, 8),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  selecting
                      ? Icons.playlist_add_rounded
                      : Icons.queue_music_rounded,
                  color: scheme.onSecondaryContainer,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selecting ? '添加歌曲到' : '我的歌单',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: AppFontSize.title,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${playlists.length} 个歌单',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: AppFontSize.body,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              TvButtonFocus(
                borderRadius: pillBorderRadius,
                onPressed: () => Navigator.of(context).pop(),
                child: AppNavigationButton.close(
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
        Flexible(
          child: playlists.isEmpty
              ? _EmptyPlaylists(
                  controller: _scrollController,
                  selecting: selecting,
                  shrinkWrap: true,
                )
              : ListView.separated(
                  controller: _scrollController,
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
                  itemCount: playlists.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final playlist = playlists[index];
                    return _PlaylistSheetTile(
                      playlist: playlist,
                      selecting: selecting,
                      autofocus: index == 0,
                      onTap: () => Navigator.of(
                        context,
                      ).pop('/playlists/${playlist.id}'),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _PlaylistSheetTile extends StatelessWidget {
  const _PlaylistSheetTile({
    required this.playlist,
    required this.selecting,
    required this.onTap,
    this.autofocus = false,
  });

  final LocalPlaylist playlist;
  final bool selecting;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final importedSource = MusicSource.fromCode(
      playlist.originSourceCode ?? '',
    );
    final sourceLabel = playlist.isOnlineImport ? importedSource.label : '本地';
    return SongRowLayout(
      card: SongRowCard(
        cover: PlaylistCover(
          playlist: playlist,
          size: kSongRowCoverSize,
          radius: kSongRowCoverSize / 2,
          placeholder: Container(
            width: kSongRowCoverSize,
            height: kSongRowCoverSize,
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.queue_music_rounded,
              color: scheme.onSecondaryContainer,
              size: 19,
            ),
          ),
        ),
        title: playlist.name,
        subtitle: '${playlist.tracks.length} 首歌曲',
        sourceLabel: sourceLabel,
        onTap: onTap,
        autofocus: autofocus,
        semanticHint: selecting ? '轻触添加到歌单' : '轻触打开歌单',
      ),
      trailing: SongRowActionButtons(
        actions: [
          SongRowAction(
            tooltip: selecting ? '添加到歌单' : '打开歌单',
            icon: Icon(
              selecting ? Icons.add_rounded : Icons.chevron_right_rounded,
              size: 18,
            ),
            onPressed: onTap,
          ),
        ],
      ),
    );
  }
}

class _EmptyPlaylists extends StatelessWidget {
  const _EmptyPlaylists({
    required this.controller,
    required this.selecting,
    this.shrinkWrap = false,
  });

  final ScrollController controller;
  final bool selecting;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      shrinkWrap: shrinkWrap,
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 30),
      children: [
        Icon(
          Icons.playlist_add_rounded,
          color: scheme.onSurfaceVariant,
          size: 38,
        ),
        const SizedBox(height: 12),
        Text(
          selecting ? '没有可添加的歌单' : '还没有歌单',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: AppFontSize.title,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          selecting ? '请先在歌单管理中创建或导入歌单' : '进入歌单管理即可新建或导入在线歌单',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: AppFontSize.caption,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}
