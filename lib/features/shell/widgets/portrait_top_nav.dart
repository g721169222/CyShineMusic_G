import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/device/device_profile.dart';
import '../../../core/storage/settings_store.dart';
import '../../../core/ui/content_padding.dart';
import '../../../core/ui/discovery_focus.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../search/search_controller.dart';
import '../../search/widgets/search_filters.dart';
import '../../search/widgets/tv_search_keyboard.dart';
import '../shell_navigation.dart';
import '../shell_route_utils.dart';
import 'scrolling_page_header.dart';
import '../../../core/ui/app_corner.dart';
import '../../../theme/app_typography.dart';

/// 顶部文字导航：平台切换按钮 + 「推荐 / 列表 / 搜索 / 设置」四个文字按钮。
///
/// 所有设备统一使用顶部文字导航（旧底部胶囊导航已移除），
/// 未选中 16 号字、选中 22 号字，用字号区分当前页面。
const double portraitTopNavRowHeight = 42;

/// 竖屏顶部导航条总高度（不含状态栏留白）。
const double portraitTopNavExtent = portraitTopNavRowHeight + 10;

/// 四个主页面首个内容元素的上边界（导航条之下再留 10dp）：
/// 搜索页搜索框、列表页歌单切换按钮、设置页第一个设置项、推荐页新歌榜格子
/// 顶边统一对齐到这一条线（62dp，不含状态栏留白）。
const double portraitContentTopExtent = portraitTopNavExtent + 10;

/// 内容区首个元素在导航条占位之后追加的顶部间距。
const double portraitContentTopGap =
    portraitContentTopExtent - portraitTopNavExtent;

/// 顶部导航从左到右的排列顺序：推荐、列表、搜索、设置
/// （平台切换按钮固定在最左侧，不在此枚举内）。
enum PortraitTab {
  discovery('推荐'),
  songs('列表'),
  search('搜索'),
  settings('设置');

  const PortraitTab(this.label);

  final String label;
}

/// 当前页面属于哪个顶部导航项。搜索是「推荐」页的搜索态，单独占一项。
PortraitTab portraitTabFor({
  required String location,
  required bool searchActive,
}) {
  if (isDiscoveryLocation(location)) {
    return searchActive ? PortraitTab.search : PortraitTab.discovery;
  }
  if (isSongsLibraryLocation(location) ||
      isPlaylistLocation(location) ||
      location == '/downloads') {
    return PortraitTab.songs;
  }
  if (location.startsWith('/settings') || location == '/debug') {
    return PortraitTab.settings;
  }
  return PortraitTab.discovery;
}

/// 切换到指定顶部导航项。搜索/推荐共用发现分支。
void goPortraitTab(
  BuildContext context,
  WidgetRef ref,
  PortraitTab tab, {
  required String location,
  required String routeLocation,
}) {
  switch (tab) {
    case PortraitTab.search:
      ref.read(searchControllerProvider.notifier).openSearchPage();
      navigateToShellTab(context, ref, location, routeLocation, '/');
    case PortraitTab.discovery:
      if (ref.read(searchControllerProvider).isSearchActive) {
        ref.read(searchControllerProvider.notifier).resetToDiscovery();
      }
      navigateToShellTab(context, ref, location, routeLocation, '/');
    case PortraitTab.songs:
      navigateToShellTab(context, ref, location, routeLocation, '/songs');
    case PortraitTab.settings:
      navigateToShellTab(context, ref, location, routeLocation, '/settings');
  }
}

/// 竖屏顶部导航条。自带状态栏留白，可直接作为页面顶部（浮动顶栏）使用。
class PortraitTopNav extends ConsumerWidget {
  const PortraitTopNav({
    super.key,
    required this.location,
    required this.routeLocation,
    this.showPlatform = true,
  });

  final String location;
  final String routeLocation;

  /// 是否显示左侧平台切换按钮。
  final bool showPlatform;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchActive = ref.watch(
      searchControllerProvider.select((state) => state.isSearchActive),
    );
    final selected = portraitTabFor(
      location: location,
      searchActive: searchActive,
    );
    final side = contentSidePadding(context, portrait: 18);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        side - 4,
        MediaQuery.viewPaddingOf(context).top + 6,
        side,
        4,
      ),
      child: SizedBox(
        height: portraitTopNavRowHeight,
        child: Row(
          children: [
            if (showPlatform) ...[
              const SearchPlatformMenu(),
              const SizedBox(width: 4),
            ],
            for (final tab in PortraitTab.values) ...[
              if (tab != PortraitTab.values.first) const SizedBox(width: 2),
              _PortraitTabButton(
                tab: tab,
                selected: tab == selected,
                focusNode: portraitTabFocusNode(tab),
                // 遥控器：焦点落在「推荐/列表/搜索/设置」任一按钮上时，
                // 左右键直接切换到相邻页面；最左的「推荐」左键、最右的
                // 「设置」右键把焦点交给左侧平台切换按钮（左右首尾相接）。
                onNavigateLeft: tab == PortraitTab.discovery
                    ? _focusPlatformButton
                    : () => _switchTabByArrow(
                        context,
                        ref,
                        _portraitTabNeighbor(tab, -1),
                        location: location,
                        routeLocation: routeLocation,
                      ),
                onNavigateRight: tab == PortraitTab.settings
                    ? _focusPlatformButton
                    : () => _switchTabByArrow(
                        context,
                        ref,
                        _portraitTabNeighbor(tab, 1),
                        location: location,
                        routeLocation: routeLocation,
                      ),
                // 确认/下键：切到目标页并把焦点送进页面首个内容控件。
                onNavigateDown: () => _activateTab(
                  context,
                  ref,
                  tab,
                  location: location,
                  routeLocation: routeLocation,
                ),
                onPressed: () => _activateTab(
                  context,
                  ref,
                  tab,
                  location: location,
                  routeLocation: routeLocation,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 悬浮导航条：带顶部渐变遮罩，固定在四个主页面之上（页面内容从其下方滚过）。
class PortraitTopNavBar extends StatelessWidget {
  const PortraitTopNavBar({
    super.key,
    required this.location,
    required this.routeLocation,
    this.backgroundColor,
  });

  final String location;
  final String routeLocation;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    return FloatingHeaderScrim(
      height: top + portraitTopNavExtent,
      backgroundColor: backgroundColor,
      child: PortraitTopNav(location: location, routeLocation: routeLocation),
    );
  }
}

/// 顶部导航同一行内左右相邻的页面（首尾循环）。
PortraitTab _portraitTabNeighbor(PortraitTab tab, int delta) {
  final values = PortraitTab.values;
  return values[(tab.index + delta + values.length) % values.length];
}

FocusNode portraitTabFocusNode(PortraitTab tab) => switch (tab) {
  PortraitTab.discovery => capsuleDiscoverFocus,
  PortraitTab.songs => capsuleSongsFocus,
  PortraitTab.search => capsuleSearchFocus,
  PortraitTab.settings => capsuleSettingsFocus,
};

/// 焦点是否落在顶部导航条（四个文字按钮或平台切换按钮）上。
bool isPortraitNavFocusNode(FocusNode? node) {
  if (node == null) return false;
  return identical(node, discoveryPlatformFocus) ||
      identical(node, capsuleDiscoverFocus) ||
      identical(node, capsuleSongsFocus) ||
      identical(node, capsuleSearchFocus) ||
      identical(node, capsuleSettingsFocus);
}

/// 左右键从导航条文字按钮跳到最左侧平台切换按钮（只移焦点、不切换页面）。
void _focusPlatformButton() {
  if (discoveryPlatformFocus.context != null) {
    discoveryPlatformFocus.requestFocus();
  }
}

/// 导航条按钮点击确认或按下键：切到对应页面后把焦点送入页面首个内容控件：
/// 推荐 → 第一个榜单卡；列表 → 歌单切换按钮；搜索 → 虚拟键盘 a 键（未开启
/// 虚拟键盘时搜索框）；设置 → 主题外观（第一行格子）。
void _activateTab(
  BuildContext context,
  WidgetRef ref,
  PortraitTab tab, {
  required String location,
  required String routeLocation,
}) {
  goPortraitTab(
    context,
    ref,
    tab,
    location: location,
    routeLocation: routeLocation,
  );
  _focusTabContent(context, ref, tab);
}

void _focusTabContent(BuildContext context, WidgetRef ref, PortraitTab tab) {
  switch (tab) {
    case PortraitTab.discovery:
      requestFocusUntilFocused(
        discoveryFirstLeaderboardFocus,
        maxTries: 60,
        interval: const Duration(milliseconds: 200),
        abortOnUserMove: true,
      );
    case PortraitTab.songs:
      requestFocusUntilFocused(
        songsPlaylistSwitchFocus,
        maxTries: 60,
        interval: const Duration(milliseconds: 150),
        abortOnUserMove: true,
      );
    case PortraitTab.search:
      final isTv = DeviceKindScope.maybeOf(context) == DeviceKind.tv;
      final showKeyboard =
          ref.read(settingsProvider).searchVirtualKeyboard ?? isTv;
      if (showKeyboard) {
        requestFocusUntilFocused(
          tvSearchKeyboardKeyFocus[0],
          maxTries: 60,
          interval: const Duration(milliseconds: 150),
          abortOnUserMove: true,
        );
      } else {
        PlayerFocusRelay.focusWhenReady(searchFieldFocusKey, maxTries: 90);
      }
    case PortraitTab.settings:
      PlayerFocusRelay.focusWhenReady(settingsFirstRowFocusKey, maxTries: 90);
  }
}

/// 遥控器左右键直接切页：切页会清掉当前焦点，切完把焦点交回目标导航项，
/// 这样可以连续按左右键一路切过去。
void _switchTabByArrow(
  BuildContext context,
  WidgetRef ref,
  PortraitTab target, {
  required String location,
  required String routeLocation,
}) {
  goPortraitTab(
    context,
    ref,
    target,
    location: location,
    routeLocation: routeLocation,
  );
  final node = portraitTabFocusNode(target);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    requestFocusWhenAttached(node, maxTries: 30);
  });
}

class _PortraitTabButton extends StatelessWidget {
  const _PortraitTabButton({
    required this.tab,
    required this.selected,
    required this.onPressed,
    this.focusNode,
    this.onNavigateLeft,
    this.onNavigateRight,
    this.onNavigateDown,
  });

  final PortraitTab tab;
  final bool selected;
  final VoidCallback onPressed;
  final FocusNode? focusNode;

  /// 遥控器左右键：直接切换到相邻页面。
  final VoidCallback? onNavigateLeft;
  final VoidCallback? onNavigateRight;

  /// 遥控器下键：与确认键一致，把焦点送入当前页面首个内容控件。
  final VoidCallback? onNavigateDown;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      child: FocusableTap(
        focusNode: focusNode,
        keyActions: {
          LogicalKeyboardKey.arrowLeft: ?onNavigateLeft,
          LogicalKeyboardKey.arrowRight: ?onNavigateRight,
          LogicalKeyboardKey.arrowDown: ?onNavigateDown,
        },
        borderRadius: BorderRadius.circular(appRectRadius),
        onTap: onPressed,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
            child: AnimatedDefaultTextStyle(
              duration: disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              style: TextStyle(
                fontSize: selected ? AppFontSize.headline : AppFontSize.title,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                height: 1.05,
                color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
              ),
              child: Text(tab.label, maxLines: 1),
            ),
          ),
        ),
      ),
    );
  }
}

/// 所有设备统一启用顶部文字导航条（旧底部胶囊导航已移除）。
bool topTextNavEnabled(BuildContext context) => true;
