import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/settings_store.dart';
import '../../../theme/liquid_glass_mode.dart';
import 'settings_menu.dart';

/// 「按钮风格」设置项：关闭 / 标准 / 增强，点击格子按顺序遍历。
/// 关闭沿用最新版胶囊按钮背景；标准、增强恢复液态玻璃按钮方案。
class ButtonStyleSettings extends ConsumerWidget {
  const ButtonStyleSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return SettingsMenuAction(
      key: const ValueKey('button-style-menu'),
      menuId: 'button-style-menu',
      applyImmediately: true,
      icon: Icons.blur_on_rounded,
      title: '按钮风格',
      options: [
        for (final mode in LiquidGlassMode.values)
          SettingsMenuOption(
            id: mode.code,
            label: mode.label,
            selected: settings.liquidGlassMode == mode,
            onSelected: () => notifier.setLiquidGlassMode(mode),
          ),
      ],
    );
  }
}
