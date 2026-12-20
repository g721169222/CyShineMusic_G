import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../core/models/music_info.dart';
import '../../../core/device/device_profile.dart';
import '../../../core/ui/app_floating_dialog.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/discovery_focus.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/app_toast.dart';
import '../../playlists/playlist_browser_sheet.dart';
import '../../playlists/playlist_store.dart';
import '../../search/widgets/quality_picker_sheet.dart';
import '../../settings/widgets/player_appearance_settings.dart';
import '../player_controller.dart';
import 'player_quality_sheet.dart';
import '../../../core/ui/app_corner.dart';

Future<void> showPlayerCoverActionsSheet(
  BuildContext context,
  WidgetRef ref, {
  required PlayerTrack track,
  required bool wide,
}) async {
  // 播放器设置从半屏弹层改为与「选择下载音质」一致的悬浮窗口。
  await showAppFloatingDialog<void>(
    context: context,
    maxHeightFactor: 0.82,
    builder: (_) => _PlayerCoverActionsSheet(track: track, wide: wide),
  );
  // 遥控器：关闭（返回/确认）后焦点回到播放页右上角按钮。
  if (!context.mounted) return;
  if (DeviceKindScope.maybeOf(context) != DeviceKind.tv) return;
  PlayerFocusRelay.focusWhenReady(playerCoverActionsFocusKey);
}

Future<void> _addCurrentMusicToPlaylist(
  BuildContext context,
  WidgetRef ref,
  MusicInfo music,
) async {
  final destination = await showPlaylistBrowserSheet(
    context,
    mode: PlaylistBrowserMode.addSongs,
  );
  if (!context.mounted || destination == null) return;

  const prefix = '/playlists/';
  if (!destination.startsWith(prefix)) return;
  final playlistId = destination.substring(prefix.length);
  final store = ref.read(localPlaylistsProvider.notifier);
  final playlist = store.byId(playlistId);
  if (playlist == null) {
    showAppToast(context, '歌单不存在或已被删除', type: AppToastType.warning);
    return;
  }

  try {
    final added = await store.addMusic(playlistId, music);
    if (!context.mounted) return;
    showAppToast(
      context,
      added == 0 ? '歌曲已在「${playlist.name}」中' : '已添加到「${playlist.name}」',
      type: added == 0 ? AppToastType.info : AppToastType.success,
    );
  } catch (error) {
    if (!context.mounted) return;
    showAppToast(context, '添加到歌单失败：$error', type: AppToastType.error);
  }
}

class _PlayerCoverActionsSheet extends ConsumerWidget {
  const _PlayerCoverActionsSheet({required this.track, required this.wide});

  final PlayerTrack track;
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(
      playerControllerProvider.select(
        (state) => (track: state.track, loading: state.loading),
      ),
    );
    final current = player.track ?? track;
    final music = ref.read(playerControllerProvider.notifier).currentMusic;
    final canAddToPlaylist = !current.isLocal && music != null;
    final canDownload = !current.isLocal && music != null;
    final canSwitchQuality =
        !current.isLocal &&
        music != null &&
        !player.loading &&
        availablePlaybackQualityOptions(current).length > 1;
    final colors = prism.Theme.of(context).colorScheme;
    final disabledColor = colors.onSurface.withValues(alpha: 0.38);
    final missingMusicReason = current.isLocal ? '仅在线歌曲' : '暂无歌曲信息';

    Widget action({
      required String id,
      required String title,
      required bool enabled,
      required VoidCallback onPressed,
      required String disabledReason,
      Widget? value,
      bool autofocus = false,
    }) => FocusableTap(
      borderRadius: BorderRadius.circular(appRectRadius),
      borderPadding: 2,
      focusable: true,
      autofocus: autofocus,
      onTap: enabled ? onPressed : null,
      child: ExcludeFocus(
        child: Semantics(
          button: true,
          enabled: enabled,
          hint: enabled ? null : disabledReason,
          child: prism.DecorationListItem(
            key: ValueKey('player-cover-action-$id'),
            title: Text(
              title,
              style: enabled ? null : TextStyle(color: disabledColor),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: enabled
                  ? [?value, const Icon(Icons.chevron_right_rounded, size: 18)]
                  : [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: Text(
                          disabledReason,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: prism.AppTextStyle.footnote
                              .of(context)
                              .copyWith(color: colors.onSurfaceVariant),
                        ),
                      ),
                      Icon(Icons.block_rounded, size: 16, color: disabledColor),
                    ],
            ),
            onPressed: enabled ? onPressed : null,
          ),
        ),
      ),
    );

    final unavailable = current.isLocal
        ? '本地歌曲暂不支持添加到歌单、下载或切换音质。'
        : player.loading
        ? '正在加载歌曲，暂时无法切换音质。'
        : null;
    return AppSheetLayout(
      key: const ValueKey('player-cover-actions-sheet'),
      title: '播放器设置',
      centerTitle: true,
      fitsContent: true,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    current.title.trim().isEmpty ? '未知歌曲' : current.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: prism.AppTextStyle.callout.of(
                      context,
                      emphasized: true,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${current.artist} · ${current.isLocal ? '本地' : current.sourceLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: prism.AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            prism.generateGroup([
              action(
                id: 'playlist',
                title: '添加到歌单',
                autofocus: true,
                enabled: canAddToPlaylist,
                disabledReason: missingMusicReason,
                onPressed: () =>
                    unawaited(_addCurrentMusicToPlaylist(context, ref, music!)),
              ),
              action(
                id: 'download',
                title: '下载歌曲',
                enabled: canDownload,
                disabledReason: missingMusicReason,
                onPressed: () =>
                    unawaited(showQualityPickerSheet(context, music!)),
              ),
              action(
                id: 'quality',
                title: '播放音质',
                value: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(
                    playerQualityLabel(current),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: prism.AppTextStyle.subheadline
                        .of(context)
                        .copyWith(color: colors.onSurfaceVariant),
                  ),
                ),
                enabled: canSwitchQuality,
                disabledReason: current.isLocal || music == null
                    ? missingMusicReason
                    : player.loading
                    ? '加载中'
                    : '暂无其他音质',
                onPressed: () => unawaited(
                  showPlaybackQualitySheet(context, ref, track: current),
                ),
              ),
            ]),
            if (unavailable != null) prism.ListFooter(text: unavailable),
            const SizedBox(height: 8),
            const PlayerAppearanceSettings(showHeader: true),
          ],
        ),
      ),
    );
  }
}
