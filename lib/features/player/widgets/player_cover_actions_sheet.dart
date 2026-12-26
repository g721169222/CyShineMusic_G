import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/device/device_profile.dart';
import '../../../core/ui/app_floating_dialog.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/discovery_focus.dart';
import '../../settings/widgets/player_appearance_settings.dart';
import '../player_controller.dart';

/// 播放器设置窗口：仅保留播放界面设置格子与右上角圆形关闭按钮，
/// 横竖屏共用同一个悬浮窗口。
Future<void> showPlayerCoverActionsSheet(
  BuildContext context,
  WidgetRef ref, {
  required PlayerTrack track,
  required bool wide,
}) async {
  await showAppFloatingDialog<void>(
    context: context,
    maxHeightFactor: 0.82,
    builder: (_) => const _PlayerCoverActionsSheet(),
  );
  // 遥控器：关闭（返回/确认）后焦点回到播放页右上角按钮。
  if (!context.mounted) return;
  if (DeviceKindScope.maybeOf(context) != DeviceKind.tv) return;
  PlayerFocusRelay.focusWhenReady(playerCoverActionsFocusKey);
}

class _PlayerCoverActionsSheet extends StatelessWidget {
  const _PlayerCoverActionsSheet();

  @override
  Widget build(BuildContext context) {
    return AppSheetLayout(
      key: const ValueKey('player-cover-actions-sheet'),
      title: '播放器设置',
      centerTitle: true,
      closeOnRight: true,
      fitsContent: true,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: const PlayerAppearanceSettings(
          showHeader: false,
          windowGrid: true,
          autofocusFirst: true,
        ),
      ),
    );
  }
}
