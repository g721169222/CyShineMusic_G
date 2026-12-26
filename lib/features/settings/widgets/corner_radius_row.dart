import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/settings_store.dart';
import '../../../core/ui/app_corner.dart';
import 'settings_menu.dart';

/// 「圆角尺寸」设置项：点击格子按 10 / 15 / 20 / 25 循环切换，
/// 与主题模式、字体缩放等设置格子保持同一套交互。
class CornerRadiusSettings extends ConsumerWidget {
  const CornerRadiusSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final current = normalizeAppRectRadius(settings.appCornerRadius);
    final notifier = ref.read(settingsProvider.notifier);
    return SettingsMenuAction(
      key: const ValueKey('corner-radius-menu'),
      menuId: 'corner-radius-menu',
      applyImmediately: true,
      icon: Icons.rounded_corner_rounded,
      title: '圆角尺寸',
      options: [
        for (final radius in kAppRectRadiusOptions)
          SettingsMenuOption(
            id: radius.toString(),
            label: '${radius.round()} dp',
            selected: (current - radius).abs() < 0.001,
            onSelected: () => notifier.setAppCornerRadius(radius),
          ),
      ],
    );
  }
}
