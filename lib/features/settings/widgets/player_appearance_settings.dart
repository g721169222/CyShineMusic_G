import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:prism_ui/icons/prism_glyphs.dart';

import '../../../core/storage/settings_store.dart';
import 'lyrics_appearance_settings.dart';
import 'settings_action.dart';

/// Player options and their lyric typography subsection, expanded on Appearance.
class PlayerAppearanceSettings extends ConsumerWidget {
  const PlayerAppearanceSettings({super.key, this.showHeader = true});

  static const title = '播放界面设置';

  final bool showHeader;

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
          children: [
            SettingsSwitchAction(
              key: const ValueKey('flowing-light-setting'),
              icon: Icons.blur_on_rounded,
              title: '动态流光',
              value: options.flowingLight,
              onChanged: notifier.setFlowingLightEnabled,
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
