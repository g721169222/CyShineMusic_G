import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/ui/discovery_focus.dart';
import '../../../core/ui/focusable_tap.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../shell/player_pull_scope.dart';
import '../player_controller.dart';
import '../../../core/ui/car_display_layout.dart';
import 'player_cover_actions_sheet.dart';
import 'player_track_heading.dart';
import 'player_palette.dart';
import '../../../core/ui/app_corner.dart';

class TopChromeRow extends ConsumerWidget {
  const TopChromeRow({super.key, this.wideOverlay = false});

  /// 横屏覆盖层：歌名/歌手已居中放在专辑图上方，这里只保留右上角设置按钮，
  /// 不占用内容区高度，也不拦截整行手势。
  final bool wideOverlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 横屏左右 40，与发现页/歌曲页的横屏边距对齐；竖屏保持原样。
    final wide = CarDisplayLayout.wideOf(context);
    final row = Padding(
      padding: wide
          ? const EdgeInsets.fromLTRB(40, 8, 40, 4)
          : const EdgeInsets.fromLTRB(28, 8, 12, 4),
      child: Row(
        children: [
          if (wideOverlay)
            const Spacer()
          else
            const Expanded(child: PlayerTrackHeading()),
          const SizedBox(width: 12),
          const _CoverActionsButton(),
        ],
      ),
    );
    return wideOverlay ? row : PlayerPullHandle(child: row);
  }
}

/// 屏幕最右上角按钮：打开当前歌曲选项（含播放界面与歌词设置）。
class _CoverActionsButton extends ConsumerWidget {
  const _CoverActionsButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = ref.watch(
      playerControllerProvider.select((state) => state.track),
    );
    if (track == null) return const SizedBox.shrink();
    final wide = CarDisplayLayout.wideOf(context);
    return _ChromeIconButton(
      key: const ValueKey('player-cover-menu-button'),
      icon: const Icon(Icons.settings_outlined),
      tooltip: '歌曲选项',
      onPressed: () => unawaited(
        showPlayerCoverActionsSheet(context, ref, track: track, wide: wide),
      ),
      relayKey: playerCoverActionsFocusKey,
      keyActions: {
        LogicalKeyboardKey.arrowLeft: () {},
        LogicalKeyboardKey.arrowRight: () {},
        LogicalKeyboardKey.arrowUp: () {},
        // 下键到进度条，与 5 个播放按键、进度条构成上下切换链。
        LogicalKeyboardKey.arrowDown: () =>
            PlayerFocusRelay.focus(playerProgressFocusKey),
      },
    );
  }
}

class _ChromeIconButton extends StatelessWidget {
  const _ChromeIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.relayKey,
    this.keyActions,
  });

  final Widget icon;
  final String tooltip;
  final VoidCallback onPressed;
  final String? relayKey;
  final Map<LogicalKeyboardKey, VoidCallback>? keyActions;

  @override
  Widget build(BuildContext context) {
    const size = prism.TonalButtonSize.section;
    final glass = prism.LiquidGlassScope.of(context);
    // 遥控器：顶部按钮整枚可聚焦，确认键触发；触摸仍走内层 IconButton。
    return FocusableTap(
      borderRadius: BorderRadius.circular(appRectRadius),
      onTap: onPressed,
      debugLabel: relayKey,
      relayKey: relayKey,
      keyActions: keyActions,
      child: ExcludeFocus(
        child: prism.TonalButtonTheme(
          size: size,
          glass: glass,
          child: prism.ElasticPress(
            child: prism.IconButton(
              onPressed: onPressed,
              tooltip: tooltip,
              style: prism.ButtonStyle.from(
                foregroundColor: playerInk(context),
                backgroundColor: glass
                    ? null
                    : Colors.white.withValues(alpha: 0.28),
              ),
              icon: icon,
            ),
          ),
        ),
      ),
    );
  }
}
