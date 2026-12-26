import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:prism_ui/icons/prism_glyphs.dart';

import '../../../core/storage/settings_store.dart';
import 'lyrics_appearance_settings.dart';
import 'settings_action.dart';

/// Player options and their lyric typography subsection, expanded on Appearance.
class PlayerAppearanceSettings extends ConsumerWidget {
  const PlayerAppearanceSettings({
    super.key,
    this.showHeader = true,
    this.windowGrid = false,
    this.autofocusFirst = false,
  });

  static const title = '播放界面设置';

  final bool showHeader;

  /// 播放器设置悬浮窗：竖屏两列、横屏三列。
  final bool windowGrid;

  /// 电视遥控：弹窗打开后默认聚焦第一个设置格子。
  final bool autofocusFirst;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(
      settingsProvider.select(
        (settings) => (
          squareCover: settings.squareAlbumCoverEnabled,
          lyricTranslation: settings.lyricTranslationEnabled,
          flowingLight: settings.flowingLightEnabled,
        ),
      ),
    );
    final notifier = ref.read(settingsProvider.notifier);
    final lyricRows = LyricsAppearanceSettings.buildRows(context, ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader)
          const prism.InfoHeader(
            padding: EdgeInsets.only(top: 24, bottom: 8),
            info: prism.Info(label: title, glyph: AppGlyphs.devices),
          ),
        SettingsGroup(
          portraitColumns: windowGrid ? 2 : null,
          landscapeColumns: windowGrid ? 3 : null,
          children: [
            SettingsSwitchAction(
              key: const ValueKey('flowing-light-setting'),
              icon: Icons.blur_on_rounded,
              title: '动态流光',
              value: options.flowingLight,
              onChanged: notifier.setFlowingLightEnabled,
              autofocus: autofocusFirst,
              debugLabel: 'player-settings-first-tile',
            ),
            SettingsSwitchAction(
              key: const ValueKey('square-album-cover-setting'),
              icon: Icons.crop_square_rounded,
              title: '方形专辑封面',
              value: options.squareCover,
              onChanged: notifier.setSquareAlbumCoverEnabled,
            ),
            SettingsSwitchAction(
              key: const ValueKey('lyric-translation-setting'),
              icon: Icons.translate_rounded,
              title: '歌词翻译',
              value: options.lyricTranslation,
              onChanged: notifier.setLyricTranslationEnabled,
            ),
            ...lyricRows,
          ],
        ),
      ],
    );
  }
}
