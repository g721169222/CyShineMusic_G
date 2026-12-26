// SPDX-License-Identifier: GPL-3.0-only
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/settings_store.dart';
import '../../../theme/seed_palette.dart';
import 'settings_menu.dart';

/// 预置主题色的显示名称；旧配置或同步来的其他颜色回退为十六进制。
const Map<int, String> _kThemeColorLabels = {
  0xFF3482FF: '蓝色',
  0xFF007AFF: '蓝色',
  0xFFCB30E0: '紫色',
  0xFFFF2D55: '玫红',
  0xFFFF383C: '红色',
  0xFFFF8D28: '橙色',
  0xFFFFCC00: '黄色',
  0xFF34C759: '绿色',
};

const int _kLegacyGray = 0xFF8E8E93;

String _themeColorLabel(int color) {
  final known = _kThemeColorLabels[color];
  if (known != null) return known;
  final hex = (color & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
  return '#${hex.toUpperCase()}';
}

class ThemeColorSettings extends ConsumerWidget {
  const ThemeColorSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    // 灰色是旧版自定义色彩留下的条目，已从预设中移除。
    final palette =
        (settings.themePalette.isEmpty
                ? SeedPalette.defaultColors
                : settings.themePalette)
            .where((color) => color != _kLegacyGray)
            .toList(growable: false);
    final selected = settings.useDynamicColor
        ? null
        : settings.themeSeed.toARGB32();
    // 兼容旧版本或同步配置里已经不在预设列表中的当前主题色，
    // 保证下拉框仍能显示当前选择。
    final colors =
        selected != null &&
            selected != _kLegacyGray &&
            !palette.contains(selected)
        ? <int>[selected, ...palette]
        : palette;
    final notifier = ref.read(settingsProvider.notifier);
    final outline = Theme.of(context).colorScheme.outlineVariant;
    return SettingsMenuAction(
      key: const ValueKey('theme-color-menu'),
      menuId: 'theme-color-menu',
      applyImmediately: true,
      icon: Icons.palette_outlined,
      title: '主题色彩',
      options: [
        SettingsMenuOption(
          id: 'dynamic',
          label: '动态取色',
          selected: settings.useDynamicColor,
          onSelected: () => notifier.selectThemeColor(null),
        ),
        for (final color in colors)
          SettingsMenuOption(
            id: color.toRadixString(16),
            label: _themeColorLabel(color),
            selected: selected == color,
            trailing: _ColorDot(color: Color(color), borderColor: outline),
            tightTrailing: true,
            onSelected: () => notifier.selectThemeColor(Color(color)),
          ),
      ],
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color, required this.borderColor});

  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('theme-color-dot'),
    width: 18,
    height: 18,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: borderColor, width: 1),
    ),
  );
}
