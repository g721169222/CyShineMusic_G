import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ui/content_padding.dart';
import '../../core/ui/car_display_layout.dart';
import '../../core/ui/discovery_focus.dart';
import '../settings/widgets/settings_action.dart';
import '../shell/shell_bottom_area.dart';
import '../shell/widgets/scrolling_page_header.dart';
import 'equalizer_store.dart';

/// 二级设置页内嵌面板（设置页与独立均衡器页共用）。
class EqualizerPanel extends ConsumerStatefulWidget {
  const EqualizerPanel({
    super.key,
    this.autofocusFirst = false,
    this.claimThirdLevelFocus = true,
  });

  /// 内嵌在设置二级页时，由二级页首焦点标志决定是否聚焦首个开关。
  final bool autofocusFirst;

  /// 独立路由页进入时消费三级页首焦点；内嵌在设置二级页时关闭。
  final bool claimThirdLevelFocus;

  @override
  ConsumerState<EqualizerPanel> createState() => _EqualizerPanelState();
}

class _EqualizerPanelState extends ConsumerState<EqualizerPanel> {
  var _wantsInitialFocus = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 从二级页确认进入三级「均衡器」：首焦点落到「启用均衡器」开关。
    if (widget.claimThirdLevelFocus && settingsThirdPageFocusRequested) {
      settingsThirdPageFocusRequested = false;
      _wantsInitialFocus = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(equalizerProvider);
    final notifier = ref.read(equalizerProvider.notifier);
    final isCustom = !equalizerPresets.any(
      (preset) => preset.id == settings.presetId,
    );
    final activePresetId = settings.enabled ? settings.presetId : null;

    // 「关闭均衡器」打开 = 不启用均衡器；与各预设声音格子互斥，只允许一个打开。
    void toggleDisable(bool disable) {
      if (disable) {
        notifier.setEnabled(false);
        return;
      }
      // 关闭「关闭均衡器」= 重新启用：优先恢复上次的预设，否则用第一个预设。
      final last = equalizerPresets
          .where((preset) => preset.id == settings.presetId)
          .firstOrNull;
      notifier.applyPreset(last ?? equalizerPresets.first);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsCard(
          back: true,
          children: [
            SettingsSwitchAction(
              key: const ValueKey('equalizer-disable-switch'),
              autofocus: widget.autofocusFirst || _wantsInitialFocus,
              debugLabel: 'equalizer-enable-switch',
              icon: Icons.power_settings_new_rounded,
              title: '关闭均衡器',
              value: !settings.enabled,
              onChanged: toggleDisable,
            ),
            if (isCustom && settings.enabled)
              SettingsSwitchAction(
                key: const ValueKey('equalizer-preset-custom'),
                icon: Icons.auto_awesome_outlined,
                title: '自定义',
                value: activePresetId == null || activePresetId == 'custom',
                onChanged: (on) {
                  // 自定义参数由导入产生，关闭它等同关闭均衡器。
                  if (!on) notifier.setEnabled(false);
                },
              ),
            for (final preset in equalizerPresets)
              SettingsSwitchAction(
                key: ValueKey('equalizer-preset-${preset.id}'),
                icon: Icons.auto_awesome_outlined,
                title: preset.label,
                value: settings.enabled && settings.presetId == preset.id,
                onChanged: (on) {
                  if (on) {
                    notifier.applyPreset(preset);
                  } else {
                    // 关闭当前预设开关 = 不再启用均衡器。
                    notifier.setEnabled(false);
                  }
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// 独立均衡器路由页（保留）。
class EqualizerPage extends ConsumerWidget {
  const EqualizerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    body: CustomScrollView(
      key: const PageStorageKey('equalizer-scroll'),
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        const SliverToBoxAdapter(child: ScrollHeaderSpacer()),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            contentLeftPadding(context, portrait: 16),
            0,
            contentSidePadding(context, portrait: 16),
            ShellBottomArea.contentPadding(context, 118),
          ),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: CarDisplayLayout.contentConstraints(
                  context,
                  maxWidth: 640,
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [EqualizerPanel()],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
