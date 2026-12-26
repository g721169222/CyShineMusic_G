import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/settings_store.dart';
import '../../../theme/app_typography.dart';
import 'settings_menu.dart';

/// 「字体缩放」设置项：点击格子按 标准/110%/120%/130%/140%/150% 六档切换，
/// 作用于全应用四级界面字号；歌词与启动页使用自己的独立字号。
class FontScaleSettings extends ConsumerWidget {
  const FontScaleSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final current = normalizeAppFontScale(settings.fontScale);
    final notifier = ref.read(settingsProvider.notifier);
    return SettingsMenuAction(
      key: const ValueKey('font-scale-menu'),
      menuId: 'font-scale-menu',
      applyImmediately: true,
      icon: Icons.text_fields_rounded,
      title: '字体缩放',
      options: [
        for (final scale in kAppFontScaleOptions)
          SettingsMenuOption(
            id: scale.toString(),
            label: appFontScaleLabel(scale),
            selected: (current - scale).abs() < 0.001,
            onSelected: () => notifier.setFontScale(scale),
          ),
      ],
    );
  }
}
