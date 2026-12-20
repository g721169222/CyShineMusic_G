import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/settings_store.dart';
import '../player_controller.dart';
import 'player_layout.dart';
import 'player_palette.dart';
import 'track_change_switcher.dart';

/// 播放页「歌曲名 + 歌手名」文字块。
///
/// - 竖屏/紧凑布局：挂在顶部栏（TopChromeRow）左侧，左对齐、原样式。
/// - 横屏宽屏：居中放在专辑图正上方（与专辑图中心点对齐），歌名上边界
///   与右侧歌词上边界齐平。
/// - 横竖屏统一：第一行歌名字号固定 22，第二行歌手名字号固定 16
///   （横屏歌手名粗细仍取横屏歌词粗细设置）。
class PlayerTrackHeading extends ConsumerWidget {
  const PlayerTrackHeading({super.key, this.wide = false});

  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackMetadata = ref.watch(
      playerControllerProvider.select(
        (s) =>
            (id: s.track?.id, title: s.track?.title, artist: s.track?.artist),
      ),
    );
    final lyricFont = wide
        ? ref.watch(
            settingsProvider.select(
              (settings) => (
                size: settings.effectiveLyricFontSizeLandscape,
                weight: settings.effectiveLyricFontWeightLandscape,
              ),
            ),
          )
        : null;
    final title = trackMetadata.title;
    final Widget child;
    if (title != null && title.trim().isNotEmpty) {
      child = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: wide
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Text(
            key: const ValueKey('player-header-title'),
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: wide ? TextAlign.center : TextAlign.start,
            style: TextStyle(
              color: playerInk(context),
              fontSize: 22,
              fontWeight: FontWeight.w500,
              height: 1.05,
            ),
          ),
          SizedBox(height: wide ? 4 : 2),
          Text(
            key: const ValueKey('player-header-artist'),
            trackMetadata.artist?.trim().isNotEmpty == true
                ? trackMetadata.artist!.trim()
                : '未知歌手',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: wide ? TextAlign.center : TextAlign.start,
            style: TextStyle(
              color: playerMuted(context).withValues(alpha: 0.78),
              fontSize: 16,
              fontWeight: wide
                  ? FontWeight((lyricFont?.weight ?? 400).round())
                  : FontWeight.w400,
              fontVariations: wide && lyricFont != null
                  ? [FontVariation.weight(lyricFont.weight)]
                  : null,
              height: wide ? 1.2 : 1.05,
              letterSpacing: 0,
            ),
          ),
        ],
      );
    } else {
      child = const SizedBox(height: 36);
    }
    return KeyedSubtree(
      key: playerHeaderTitleArtistKey,
      child: ClipRect(
        child: TrackChangeSwitcher(
          transitionKey:
              'top-title:${trackMetadata.id ?? 'loading'}:'
              '${trackMetadata.title ?? ''}:'
              '${trackMetadata.artist ?? ''}',
          alignment: wide ? Alignment.center : Alignment.centerLeft,
          incomingOffset: const Offset(1, 0),
          fade: false,
          child: child,
        ),
      ),
    );
  }
}
