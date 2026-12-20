import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/settings_store.dart';
import 'settings_menu.dart';

/// 一档歌词字号 / 粗细选项。
class LyricTypographyOption {
  const LyricTypographyOption(this.label, this.value);

  final String label;
  final double value;
}

/// 竖屏五档歌词字号。
const List<LyricTypographyOption> kLyricFontSizeOptions = [
  LyricTypographyOption('最小', 24),
  LyricTypographyOption('较小', 28),
  LyricTypographyOption('标准', 32),
  LyricTypographyOption('较大', 36),
  LyricTypographyOption('最大', 40),
];

/// 横屏五档歌词字号：最小 24 / 较小 28 / 标准 32 / 较大 40 / 最大 48。
const List<LyricTypographyOption> kLyricFontSizeOptionsLandscape = [
  LyricTypographyOption('最小', 24),
  LyricTypographyOption('较小', 28),
  LyricTypographyOption('标准', 32),
  LyricTypographyOption('较大', 40),
  LyricTypographyOption('最大', 48),
];

/// 竖屏 / 横屏共用的五档歌词粗细。
const List<LyricTypographyOption> kLyricFontWeightOptions = [
  LyricTypographyOption('最细', 200),
  LyricTypographyOption('较细', 300),
  LyricTypographyOption('标准', 400),
  LyricTypographyOption('较粗', 500),
  LyricTypographyOption('最粗', 600),
];

/// 竖屏迷你歌词（专辑图下方）的五档字号。
const List<LyricTypographyOption> kMiniLyricFontSizeOptions = [
  LyricTypographyOption('最小', 16),
  LyricTypographyOption('较小', 18),
  LyricTypographyOption('标准', 20),
  LyricTypographyOption('较大', 22),
  LyricTypographyOption('最大', 24),
];

/// 把任意存量的字号 / 粗细归到最近的一档（老版本滑条可能留下 30、220 之类）。
LyricTypographyOption nearestLyricTypographyOption(
  List<LyricTypographyOption> options,
  double value,
) {
  var best = options.first;
  var bestDistance = (value - best.value).abs();
  for (final option in options.skip(1)) {
    final distance = (value - option.value).abs();
    if (distance < bestDistance) {
      best = option;
      bestDistance = distance;
    }
  }
  return best;
}

/// 播放器设置里的歌词字号 / 粗细下拉行（按当前屏幕方向显示竖屏或横屏一组）。
///
/// 返回的是可直接放进 [SettingsGroup] 的行，交给分组统一处理分隔线与圆角。
class LyricsAppearanceSettings {
  const LyricsAppearanceSettings();

  static List<Widget> buildRows(BuildContext context, WidgetRef ref) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final settings = ref.watch(
      settingsProvider.select(
        (settings) => (
          portraitWeight: settings.lyricFontWeight,
          portraitSize: settings.lyricFontSize,
          landscapeWeight: settings.effectiveLyricFontWeightLandscape,
          landscapeSize: settings.effectiveLyricFontSizeLandscape,
          miniSize: settings.miniLyricFontSize,
        ),
      ),
    );
    final weight = landscape
        ? settings.landscapeWeight
        : settings.portraitWeight;
    final size = landscape ? settings.landscapeSize : settings.portraitSize;
    final notifier = ref.read(settingsProvider.notifier);
    final prefix = landscape ? '横屏' : '竖屏';
    final suffix = landscape ? 'landscape' : 'portrait';
    final sizeOptions = landscape
        ? kLyricFontSizeOptionsLandscape
        : kLyricFontSizeOptions;
    final selectedSize = nearestLyricTypographyOption(sizeOptions, size);
    final selectedWeight = nearestLyricTypographyOption(
      kLyricFontWeightOptions,
      weight,
    );
    final selectedMini = nearestLyricTypographyOption(
      kMiniLyricFontSizeOptions,
      settings.miniSize,
    );

    return [
      SettingsMenuAction(
        key: ValueKey('lyric-size-menu-$suffix'),
        menuId: 'lyric-size-menu-$suffix',
        icon: Icons.format_size_rounded,
        title: '$prefix歌词大小',
        options: [
          for (final option in sizeOptions)
            SettingsMenuOption(
              id: '${option.value.round()}',
              label: option.label,
              selected: option.value == selectedSize.value,
              onSelected: () => notifier.setLyricFontStyle(
                weight: weight,
                size: option.value,
                landscape: landscape,
              ),
            ),
        ],
      ),
      if (!landscape)
        SettingsMenuAction(
          key: const ValueKey('mini-lyric-size-menu-portrait'),
          menuId: 'mini-lyric-size-menu-portrait',
          icon: Icons.subject_rounded,
          title: '迷你歌词大小',
          options: [
            for (final option in kMiniLyricFontSizeOptions)
              SettingsMenuOption(
                id: '${option.value.round()}',
                label: option.label,
                selected: option.value == selectedMini.value,
                onSelected: () => notifier.setMiniLyricFontSize(option.value),
              ),
          ],
        ),
      SettingsMenuAction(
        key: ValueKey('lyric-weight-menu-$suffix'),
        menuId: 'lyric-weight-menu-$suffix',
        icon: Icons.format_bold_rounded,
        title: '$prefix歌词粗细',
        options: [
          for (final option in kLyricFontWeightOptions)
            SettingsMenuOption(
              id: '${option.value.round()}',
              label: option.label,
              selected: option.value == selectedWeight.value,
              onSelected: () => notifier.setLyricFontStyle(
                weight: option.value,
                size: size,
                landscape: landscape,
              ),
            ),
        ],
      ),
    ];
  }
}
