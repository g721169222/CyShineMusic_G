import '../../../core/ui/content_padding.dart';
import 'package:flutter/material.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/discovery_focus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../core/models/search_category.dart';
import '../../../core/storage/settings_store.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import '../../../theme/app_motion.dart';
import '../../discovery/discovery_controller.dart';
import '../search_controller.dart';
import '../search_history_store.dart';
import 'platform_identity.dart';
import '../../../core/ui/app_corner.dart';

class SearchPlatformMenu extends ConsumerWidget {
  const SearchPlatformMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSearchActive = ref.watch(
      searchControllerProvider.select((s) => s.isSearchActive),
    );
    // 搜索源选择已取消：推荐页与搜索页共用同一个平台切换按钮，
    // 搜索结果跟随当前平台。
    final discoverySource = ref.watch(selectedDiscoverySourceProvider);
    final order = ref.watch(
      settingsProvider.select((s) => s.discoverySourceOrder),
    );
    final selected = discoverySource;
    final sources = order;
    final scheme = Theme.of(context).colorScheme;

    // 点击按钮不再弹出下拉窗口：按平台列表自上而下逐个切换，末尾回到第一个。
    void cycle() {
      if (sources.isEmpty) return;
      final index = sources.indexOf(selected);
      final next = sources[(index + 1) % sources.length];
      ref.read(selectedDiscoverySourceProvider.notifier).state = next;
      // 搜索页：切换平台后立刻按新平台重新出结果。
      if (isSearchActive) {
        ref.read(searchControllerProvider.notifier).setSource(next);
      }
    }

    final selectedLabel = selected.fullName;
    return Semantics(
      button: true,
      label: '平台：$selectedLabel',
      child: FocusableTap(
        key: const ValueKey('search-platform-menu-anchor'),
        // 遥控器：平台切换可被选中，确认键切换到下一个平台；下键 → 排行榜「查看全部」。
        focusNode: discoveryPlatformFocus,
        focusTargets: {
          LogicalKeyboardKey.arrowDown: discoveryLeaderboardAllFocus,
          // 导航条最左侧平台按钮：左键回「设置」、右键到「推荐」文字按钮。
          LogicalKeyboardKey.arrowLeft: capsuleSettingsFocus,
          LogicalKeyboardKey.arrowRight: capsuleDiscoverFocus,
        },
        borderRadius: pillBorderRadius,
        onTap: cycle,
        child: DecoratedBox(
          decoration: miniPlayerControlShadowDecoration(
            context,
            radius: kPillCornerRadius,
          ),
          child: ExcludeFocus(
            child: prism.TonalButtonTheme(
              size: prism.TonalButtonSize.bar,
              child: prism.ElasticPress(
                child: prism.IconButton(
                  tooltip: '平台：$selectedLabel',
                  onPressed: cycle,
                  style:
                      const prism.ButtonStyle(
                        fixedSize: Size(double.infinity, 40),
                        minimumSize: Size(80, 40),
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: prism.TapTargetSize.shrinkWrap,
                        pressLook: prism.PressLook.none,
                      ).merge(
                        capsuleControlButtonStyle(
                          context,
                          borderRadius: pillBorderRadius,
                        ),
                      ),
                  icon: ExcludeSemantics(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : AppMotion.short,
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color:
                                selected.brandColor ?? scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                        // 与导航条其他非高亮文字同字号（16）；固定宽度按三个
                        // 16 号汉字预留，QQ/网易/酷我/酷狗/咪咕都能完整显示，
                        // 短名切换时导航条不抖动。
                        SizedBox(
                          width: MediaQuery.textScalerOf(context).scale(48),
                          child: Text(
                            selected.shortName,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.expand_more_rounded,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SearchCategoryTabs extends ConsumerWidget {
  const SearchCategoryTabs({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(
      searchControllerProvider.select((s) => s.category),
    );
    final scheme = Theme.of(context).colorScheme;
    final side = contentSidePadding(context);
    final start = contentLeftPadding(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(start, 2, side, 6),
      child: Row(
        children: [
          const Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 2),
              child: _SearchChip(label: '分类', selected: true),
            ),
          ),
          for (final category in SearchCategory.values)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: TvButtonFocus(
                  // 电视：遥控器方向键选中分类标签、确认键切换分类。
                  onPressed: () => ref
                      .read(searchControllerProvider.notifier)
                      .setCategory(category),
                  borderRadius: BorderRadius.circular(kPillCornerRadius),
                  borderPadding: 2,
                  debugLabel: 'search-category-${category.name}',
                  child: Semantics(
                    selected: category == selected,
                    button: true,
                    child: AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : AppMotion.short,
                      decoration: BoxDecoration(
                        color: category == selected
                            ? scheme.secondaryContainer
                            : scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(kPillCornerRadius),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(kPillCornerRadius),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => ref
                              .read(searchControllerProvider.notifier)
                              .setCategory(category),
                          child: SizedBox(
                            height: 32,
                            child: Center(
                              child: Text(
                                category.label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: category == selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: category == selected
                                      ? scheme.onSecondaryContainer
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 搜索页分类标签上方一行：常驻显示。左侧「搜索记录」用「分类」的选中样式；
/// 右侧按分类标签的未选中样式依次显示最近 4 条搜索记录（无记录时只显示「搜索记录」）。
class SearchHistoryRow extends ConsumerWidget {
  const SearchHistoryRow({super.key, required this.onSelected});

  final ValueChanged<String> onSelected;

  static const int _slotCount = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(searchHistoryProvider);
    final recent = history.take(_slotCount).toList(growable: false);
    final side = contentSidePadding(context);
    final start = contentLeftPadding(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(start, 2, side, 6),
      child: Row(
        children: [
          const Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 2),
              child: _SearchChip(label: '搜索记录', selected: true),
            ),
          ),
          for (var i = 0; i < _slotCount; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: i < recent.length
                    ? _SearchChip(
                        label: recent[i],
                        selected: false,
                        onTap: () => onSelected(recent[i]),
                      )
                    : const SizedBox(height: 32),
              ),
            ),
        ],
      ),
    );
  }
}

/// 与分类标签同一套外观的胶囊：选中态淡紫底 + 深字，未选中灰底 + 次要字色。
class _SearchChip extends StatelessWidget {
  const _SearchChip({required this.label, required this.selected, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final chip = AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.short,
      decoration: BoxDecoration(
        color: selected
            ? scheme.secondaryContainer
            : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(kPillCornerRadius),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(kPillCornerRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 32,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected
                        ? scheme.onSecondaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final tap = onTap;
    if (tap == null) return chip;
    // 电视：遥控器方向键选中搜索记录、确认键直接按该关键词搜索。
    return TvButtonFocus(
      onPressed: tap,
      borderRadius: BorderRadius.circular(kPillCornerRadius),
      borderPadding: 2,
      debugLabel: 'search-history-$label',
      child: chip,
    );
  }
}
