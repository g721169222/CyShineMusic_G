import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/settings_store.dart';
import '../../../theme/color_style.dart';
import 'settings_menu.dart';

/// 「配色风格」设置项：与主题模式/主题色彩一致，点击格子按顺序循环切换，
/// 不弹下拉或独立设置页。
class ColorStyleSettings extends ConsumerWidget {
  const ColorStyleSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final current = settings.colorStyle;
    final styles = <AppColorStyle>[
      ...AppColorStyle.choices,
      if (!AppColorStyle.choices.contains(current)) current,
    ];
    final notifier = ref.read(settingsProvider.notifier);
    return SettingsMenuAction(
      key: const ValueKey('color-style-menu'),
      menuId: 'color-style-menu',
      applyImmediately: true,
      icon: Icons.gradient_outlined,
      title: '配色风格',
      options: [
        for (final style in styles)
          SettingsMenuOption(
            id: style.code,
            label: style.label,
            selected: current == style,
            onSelected: () => notifier.setColorStyle(style),
          ),
      ],
    );
  }
}
