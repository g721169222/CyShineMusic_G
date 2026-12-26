import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/ui/content_padding.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/discovery_focus.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:go_router/go_router.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:prism_ui/icons/icons.dart' as glyph;

import '../../../core/ui/widgets/app_glass_surface.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import '../../shell/widgets/scrolling_page_header.dart';
import '../../../core/ui/app_corner.dart';
import '../../../theme/app_typography.dart';

/// 设置体系的三级路由（音源管理 / 均衡器 / 日志控制台）。
/// 进入这些页时由三级页自己消费 [settingsThirdPageFocusRequested]。
const _thirdLevelDestinations = <String>{
  '/settings/sources',
  '/settings/lan-import',
  '/settings/download-history',
  '/settings/equalizer',
  '/debug',
};

class SettingsCard extends StatelessWidget {
  const SettingsCard({
    super.key,
    this.title,
    required this.children,
    this.insetContent = false,
    this.back = false,
  });

  final String? title;
  final List<Widget> children;
  final bool insetContent;

  /// 二级页首个分组：在格子第一个位置插入「返回上级」格子。
  final bool back;

  @override
  Widget build(BuildContext context) {
    if (insetContent) {
      // 表单型内容（输入框、面板）保持整宽卡片，避免被方形门片裁切。
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null && title!.isNotEmpty)
            prism.ListHeader(title: title!),
          CapsuleSurface(
            padding: EdgeInsets.zero,
            glass: true,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null && title!.isNotEmpty) prism.ListHeader(title: title!),
        SettingsGroup(
          back: back,
          children: children.where((child) => child is! SizedBox).toList(),
        ),
      ],
    );
  }
}

/// 二级设置项沿用一级设置页的独立胶囊样式：每项一枚圆角 20 的胶囊，
/// 项间距 10dp，使用同一胶囊底色与描边。
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({
    super.key,
    required this.children,
    this.back = false,
    this.portraitColumns,
    this.landscapeColumns,
  });

  final List<Widget> children;

  /// 在格子首位插入「返回上级」格子。
  final bool back;

  /// 竖屏/横屏列数覆盖；为空时沿用设置页默认列数。
  final int? portraitColumns;
  final int? landscapeColumns;

  /// 与一级设置页一致的格子间距。
  static const double gap = 10;

  @override
  Widget build(BuildContext context) {
    final items = [
      if (back) const SettingsBackTile(),
      ...children.where((child) => child is! SizedBox),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final columns = landscape
        ? (landscapeColumns ?? landscapeContentColumns)
        : (portraitColumns ?? 3);
    return GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: gap,
        crossAxisSpacing: gap,
        childAspectRatio: 1,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) => items[index],
    );
  }
}

class SettingsAction extends StatelessWidget {
  const SettingsAction({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.onTap,
    this.destination,
    this.value,
    this.trailing,
    this.trailingWidget,
    this.interactionKey,
    this.onTapDown,
    this.showIcon = true,
    this.focusNode,
    this.autofocus = false,
    this.debugLabel,
    this.relayKey,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? value;
  final VoidCallback? onTap;
  final String? destination;
  final IconData? trailing;
  final Widget? trailingWidget;
  final Key? interactionKey;
  final GestureTapDownCallback? onTapDown;
  final bool showIcon;

  /// 遥控器焦点节点（设置页第一行的默认落点用）。
  final FocusNode? focusNode;

  /// 进入页面后自动聚焦（destination 行，电视端）。
  final bool autofocus;
  final String? debugLabel;

  /// 电视遥控：把本行内部焦点节点注册到 FocusRelay 的名称（跨页寻焦用）。
  final String? relayKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget? tail =
        trailingWidget ??
        (trailing == null
            ? null
            : trailing == Icons.chevron_right ||
                  trailing == Icons.chevron_right_rounded ||
                  trailing == Symbols.chevron_right
            ? const glyph.GlyphIcon(glyph.Glyphs.chevronForward, size: 18)
            : Icon(trailing, size: 18, color: scheme.onSurfaceVariant));
    if (value case final value? when value.isNotEmpty) {
      // 右下角选项文字最多两行：向上扩展，末尾图标贴底不动。
      tail = Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // 选项文字用满格子剩余宽度、最多两行，避免「插入到当前…」被截断。
          Flexible(
            child: Tooltip(
              message: value,
              child: Text(
                value,
                maxLines: 2,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: AppFontSize.body,
                  height: 1.2,
                ),
              ),
            ),
          ),
          ?tail,
        ],
      );
    }
    Widget tile(VoidCallback? action) => SettingsTile(
      interactionKey: interactionKey,
      icon: icon,
      showIcon: showIcon,
      title: title,
      subtitle: subtitle,
      control: tail,
      focusNode: focusNode,
      autofocus: autofocus,
      debugLabel: debugLabel,
      relayKey: relayKey,
      onTap: action,
    );

    if (destination case final location?) {
      void open() {
        // 进入二级/三级设置页：置标志，由目标页第一个可聚焦控件自动聚焦。
        if (_thirdLevelDestinations.contains(location)) {
          settingsThirdPageFocusRequested = true;
        } else {
          settingsSecondPageFocusRequested = true;
        }
        unawaited(context.push<void>(location));
      }

      return tile(open);
    }
    return tile(onTap);
  }
}

/// 设置项统一门片：与歌单格子同尺寸的正方形卡片，
/// 左上角图标与名称，右下角控件（下拉栏 / 开关 / 箭头）。
/// 二级设置页首格的「返回上级」格子：与设置门片同尺寸同底色。
class SettingsBackTile extends StatelessWidget {
  const SettingsBackTile({
    super.key,
    this.parentLocation,
    this.autofocus = false,
    this.debugLabel,
    this.relayKey,
  });

  /// 返回目标（缺省时直接弹出当前路由）。
  final String? parentLocation;

  /// 电视端进入只有返回按钮的三级页时自动聚焦本格子。
  final bool autofocus;
  final String? debugLabel;
  final String? relayKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final controlColor = dark
        ? scheme.onSurfaceVariant
        : const Color(0xFF8A94A3);
    return SettingsTile(
      icon: Icons.arrow_back_rounded,
      title: '返回上级',
      autofocus: autofocus,
      debugLabel: debugLabel,
      relayKey: relayKey,
      onTap: () {
        final target = parentLocation;
        if (target != null && !GoRouter.of(context).canPop()) {
          context.go(target);
          return;
        }
        if (GoRouter.of(context).canPop()) {
          context.pop();
        } else if (target != null) {
          context.go(target);
        }
      },
      // 右下角图标控件统一成左上角图标的 18 号尺寸。
      control: SizedBox.square(
        dimension: 18,
        child: Center(
          child: glyph.GlyphIcon(
            glyph.Glyphs.chevronBack,
            size: 18,
            color: controlColor,
          ),
        ),
      ),
    );
  }
}

class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.control,
    this.onTap,
    this.showIcon = true,
    this.interactionKey,
    this.focusNode,
    this.autofocus = false,
    this.debugLabel,
    this.relayKey,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? control;
  final VoidCallback? onTap;
  final bool showIcon;
  final Key? interactionKey;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? debugLabel;
  final String? relayKey;

  /// 与歌单格子一致的圆角。
  static BorderRadius get radius => appRectBorderRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final titleColor = dark ? scheme.onSurface : const Color(0xFF101317);
    // 小图标跟随主题色彩（强调色）。
    final iconColor = scheme.primary;
    final controlColor = dark
        ? scheme.onSurfaceVariant
        : const Color(0xFF8A94A3);

    return FocusableTap(
      focusNode: focusNode,
      autofocus: autofocus,
      debugLabel: debugLabel,
      relayKey: relayKey,
      borderRadius: radius,
      onTap: onTap,
      child: ExcludeFocus(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AppGlassSurface(
            key: interactionKey,
            borderRadius: radius,
            fill: miniPlayerSurfaceFill(context),
            border: miniPlayerSurfaceBorder(context),
            live: true,
            child: Material(
              color: Colors.transparent,
              clipBehavior: Clip.antiAlias,
              borderRadius: radius,
              child: InkWell(
                canRequestFocus: false,
                onTap: onTap,
                child: Padding(
                  // 与歌单格子文字衬板同一套内边距。
                  padding: const EdgeInsets.fromLTRB(10, 9, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        // 图标与首行文字顶对齐：名称折成两行时图标不下移。
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (showIcon) ...[
                            // 首行行高 13.5×1.15≈15.5，图标 18 高时在首行内
                            // 居中溢出 1.2，既不裁切也不参与行高计算。
                            SizedBox(
                              width: 18,
                              height: 15.5,
                              child: OverflowBox(
                                maxWidth: 18,
                                maxHeight: 18,
                                alignment: Alignment.centerLeft,
                                child: Icon(icon, size: 18, color: iconColor),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: titleColor,
                                fontSize: AppFontSize.title,
                                height: 1.15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: controlColor,
                            fontSize: AppFontSize.caption,
                            height: 1.1,
                          ),
                        ),
                      ],
                      const Spacer(),
                      Align(
                        alignment: Alignment.bottomRight,
                        child:
                            control ??
                            // 右下角图标控件统一成左上角图标的 18 号尺寸。
                            SizedBox.square(
                              dimension: 18,
                              child: Center(
                                child: glyph.GlyphIcon(
                                  glyph.Glyphs.chevronForward,
                                  size: 18,
                                  color: controlColor,
                                ),
                              ),
                            ),
                      ),
                    ],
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

/// 一级设置入口：沿用统一的设置门片（方形歌单格子样式）。
class SettingsGridAction extends StatelessWidget {
  const SettingsGridAction({
    super.key,
    required this.icon,
    required this.title,
    required this.destination,
    this.focusNode,
    this.autofocus = false,
    this.debugLabel,
    this.relayKey,
    this.control,
    this.onReturn,
  });

  final IconData icon;
  final String title;
  final String destination;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? debugLabel;
  final String? relayKey;

  /// 右下角控件（下拉栏 / 开关）；为空时显示进入箭头。
  final Widget? control;

  /// 二级页面返回一级设置页后回调（电视端用于把焦点送回本格子）。
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) => SettingsTile(
    icon: icon,
    title: title,
    control: control,
    focusNode: focusNode,
    autofocus: autofocus,
    debugLabel: debugLabel,
    relayKey: relayKey,
    onTap: () {
      settingsSecondPageFocusRequested = true;
      unawaited(
        context.push<void>(destination).whenComplete(() {
          onReturn?.call();
        }),
      );
    },
  );
}

class SettingsSwitchAction extends StatelessWidget {
  const SettingsSwitchAction({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle = '',
    required this.value,
    required this.onChanged,
    this.autofocus = false,
    this.debugLabel,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// 电视端进入页面后自动聚焦（内部自建焦点节点）。
  final bool autofocus;
  final String? debugLabel;

  @override
  Widget build(BuildContext context) {
    void toggle() => onChanged(!value);
    // 电视遥控：整个门片可聚焦，确认键切换开关；手机端直通。
    return SettingsTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      autofocus: autofocus,
      debugLabel: debugLabel,
      onTap: toggle,
      // 开关滑块与设置格里其他图标同高（18），按比例缩小保留原滑动手感。
      control: SizedBox(
        width: 27,
        height: 18,
        child: FittedBox(
          fit: BoxFit.contain,
          child: prism.Switch(value: value, onChanged: onChanged),
        ),
      ),
    );
  }
}

class DebugModeRow extends StatelessWidget {
  const DebugModeRow({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SettingsSwitchAction(
    icon: Icons.bug_report_outlined,
    title: '调试模式',
    value: value,
    onChanged: onChanged,
  );
}
