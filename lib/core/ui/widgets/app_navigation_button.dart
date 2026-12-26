import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:prism_ui/icons/icons.dart' as glyph;

import '../app_corner.dart';
import '../focusable_tap.dart';
import 'header_control_style.dart';

/// Shared page/sheet navigation using Prism's bar sizing and press feedback.
class AppNavigationButton extends StatelessWidget {
  const AppNavigationButton.back({
    super.key,
    required this.onPressed,
    this.tooltip = '返回上一页',
    this.foregroundColor,
    this.size = prism.TonalButtonSize.bar,
  }) : _close = false;

  const AppNavigationButton.close({
    super.key,
    required this.onPressed,
    this.tooltip = '关闭',
    this.foregroundColor,
    this.size = prism.TonalButtonSize.bar,
  }) : _close = true;

  final VoidCallback? onPressed;
  final String tooltip;
  final Color? foregroundColor;
  final prism.TonalButtonSize size;
  final bool _close;

  @override
  Widget build(BuildContext context) {
    final glass = prism.LiquidGlassScope.of(context);
    return TvButtonFocus(
      borderRadius: pillBorderRadius,
      // 圆形返回/关闭按钮：任何页面（含弹窗、播放页）都直接支持遥控器选中与确认。
      onPressed: onPressed,
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: prism.TonalButtonTheme(
          size: size,
          glass: glass,
          child: prism.ElasticPress(
            enabled: onPressed != null,
            child: prism.IconButton(
              tooltip: tooltip,
              onPressed: onPressed,
              style: prism.ButtonStyle.from(
                // 关闭按钮风格时使用最新版胶囊底色；标准/增强交给液态玻璃。
                backgroundColor: glass ? null : capsuleControlFill(context),
                foregroundColor: foregroundColor,
                disabledForegroundColor: foregroundColor?.withValues(
                  alpha: 0.38,
                ),
                tapTargetSize: prism.TapTargetSize.padded,
              ),
              icon: glyph.GlyphIcon(
                _close
                    ? glyph.Glyphs.close
                    : glyph.Glyphs.backFor(prism.Theme.of(context).platform),
                size: size.icon,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 详情页顶部行使用的圆形图标按钮（选择 / 全选 / 加载全部 / 批量操作）：
/// 与返回按钮同一套 40dp 圆形底、描边与按压反馈，只替换图标和提示。
class AppHeaderIconButton extends StatelessWidget {
  const AppHeaderIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final Widget icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final glass = prism.LiquidGlassScope.of(context);
    return TvButtonFocus(
      borderRadius: pillBorderRadius,
      onPressed: onPressed,
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: prism.TonalButtonTheme(
          size: prism.TonalButtonSize.bar,
          glass: glass,
          child: prism.ElasticPress(
            enabled: onPressed != null,
            child: prism.IconButton(
              tooltip: tooltip,
              onPressed: onPressed,
              style: prism.ButtonStyle.from(
                backgroundColor: glass ? null : capsuleControlFill(context),
                // 禁用态也保留圆形底，与返回按钮始终保持同一套背景样式。
                disabledBackgroundColor: glass
                    ? null
                    : capsuleControlFill(context),
                tapTargetSize: prism.TapTargetSize.padded,
              ),
              icon: icon,
            ),
          ),
        ),
      ),
    );
  }
}
