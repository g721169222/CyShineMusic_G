import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/settings_store.dart';
import '../player_controller.dart';
import 'karaoke_lyrics_view.dart';
import 'lyric_motion.dart';
import 'player_palette.dart';
import 'track_change_switcher.dart';
import '../../../theme/app_typography.dart';

class LyricsPanel extends ConsumerStatefulWidget {
  const LyricsPanel({
    super.key,
    this.edgeFadeEnabled = true,
    this.horizontalPadding = 0,
  });

  final bool edgeFadeEnabled;
  final double horizontalPadding;

  @override
  ConsumerState<LyricsPanel> createState() => _LyricsPanelState();
}

class _LyricsPanelState extends ConsumerState<LyricsPanel> {
  @override
  Widget build(BuildContext context) {
    // 翻译/罗马音显隐由「播放界面设置」里的开关控制，播放页不再放按钮。
    final showTranslation = ref.watch(
      settingsProvider.select((s) => s.lyricTranslationEnabled),
    );
    // Everything here changes only on track switch / lyric load; the
    // per-tick `position` is consumed inside KaraokeLyricsView.
    final vm = ref.watch(
      playerControllerProvider.select(
        (s) => (
          lyricLoading: s.lyricLoading,
          lyrics: s.lyrics,
          localWithoutLyrics: s.track?.isLocal ?? false,
        ),
      ),
    );
    final localWithoutLyrics = vm.localWithoutLyrics;
    final hasTranslation = vm.lyrics.lines.any((line) {
      final translation = line.translation?.trim();
      return translation != null && translation.isNotEmpty;
    });
    final hasRoman = vm.lyrics.lines.any((line) {
      final roman = line.roman?.trim();
      return roman != null && roman.isNotEmpty;
    });
    final hasExtraLyrics = hasTranslation || hasRoman;
    final Widget child;
    final String transitionKey;
    if (vm.lyricLoading) {
      transitionKey = 'lyric-loading';
      child = const _LyricStatus(
        icon: Icons.graphic_eq_rounded,
        title: '歌词加载中',
      );
    } else if (vm.lyrics.isEmpty) {
      transitionKey = 'lyric-empty';
      child = _LyricStatus(
        icon: localWithoutLyrics
            ? Icons.library_music_rounded
            : Icons.lyrics_outlined,
        title: localWithoutLyrics ? '本地播放' : '暂无歌词',
        subtitle: localWithoutLyrics ? '未找到歌词' : null,
      );
    } else {
      final lyricsKey = identityHashCode(vm.lyrics).toString();
      transitionKey = lyricsKey;
      child = appUnscaledText(
        context,
        child: KaraokeLyricsView(
          key: ValueKey('lyrics-view-$lyricsKey'),
          lyrics: vm.lyrics,
          showTranslation: hasExtraLyrics && showTranslation,
          edgeFadeEnabled: widget.edgeFadeEnabled,
          horizontalPadding: widget.horizontalPadding,
        ),
      );
    }
    final reduceMotion = lyricMotionDisabled(context);
    final contentKey = ValueKey(transitionKey);
    // A document change only fades. Moving/scaling the whole masked viewport
    // made the outgoing and incoming lyric lists expensive to draw.
    return RepaintBoundary(
      child: AnimatedSwitcher(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 500),
        reverseDuration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 200),
        switchInCurve: const Cubic(0.4, 0, 0.2, 1),
        switchOutCurve: const Cubic(0.4, 0, 0.2, 1),
        layoutBuilder: (currentChild, previousChildren) => TrackChangeLayout(
          expand: true,
          currentChild: currentChild,
          previousChildren: previousChildren,
        ),
        transitionBuilder: (transitionChild, animation) {
          final incoming = transitionChild.key == contentKey;
          return FadeTransition(
            opacity: animation,
            child: LyricDocumentScope(
              live: incoming,
              child: RepaintBoundary(child: transitionChild),
            ),
          );
        },
        child: KeyedSubtree(key: contentKey, child: child),
      ),
    );
  }
}

class _LyricStatus extends StatelessWidget {
  const _LyricStatus({required this.icon, required this.title, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: playerMuted(context)),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: playerInk(context),
                fontSize: AppFontSize.title,
                fontWeight: FontWeight.w400,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: playerMuted(context),
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
