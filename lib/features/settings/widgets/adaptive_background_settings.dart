import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/settings_store.dart';
import '../../../theme/adaptive_background_mode.dart';
import 'settings_menu.dart';

/// 「自适应背景」设置项：关闭 / 标准 / 动态，点击格子按顺序遍历。
/// 标准复用播放页封面背景；动态复用播放页动态流光背景，并在选择动态时
/// 自动开启播放器里被关闭的「动态流光」。
class AdaptiveBackgroundSettings extends ConsumerWidget {
  const AdaptiveBackgroundSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return SettingsMenuAction(
      key: const ValueKey('adaptive-background-menu'),
      menuId: 'adaptive-background-menu',
      applyImmediately: true,
      icon: Icons.wallpaper_rounded,
      title: '自适应背景',
      options: [
        for (final mode in AdaptiveBackgroundMode.values)
          SettingsMenuOption(
            id: mode.code,
            label: mode.label,
            selected: settings.adaptiveBackgroundMode == mode,
            onSelected: () => notifier.setAdaptiveBackgroundMode(mode),
          ),
      ],
    );
  }
}
