import 'package:flutter/material.dart';

import '../../../core/ui/widgets/app_glass_surface.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import '../../../core/ui/app_corner.dart';

/// 分区页统一的顶栏尺寸：标题行（上留白 10 + 标题 23 + 下留白 8）+
/// 控件行（上留白 2 + 控件 40 + 下留白 4）。
const double kSectionHeaderExtent = 87;

/// 设置子页面返回标题行的行高与下方间距（位于顶部导航条与设置内容之间）。
const double kSettingsSubHeaderRowHeight = 48;
const double kSettingsSubHeaderGap = 10;

/// Keeps the list viewport stable while its title scrolls behind floating controls.
class ScrollingPageHeader extends StatefulWidget {
  const ScrollingPageHeader({
    super.key,
    required this.child,
    required this.headerBuilder,
    required this.topInset,
    this.maxScrollDepth = 0,
  });

  final Widget child;
  final Widget Function(BuildContext context, double scrollOffset)
  headerBuilder;
  final double topInset;
  final int maxScrollDepth;

  @override
  State<ScrollingPageHeader> createState() => _ScrollingPageHeaderState();
}

class _ScrollingPageHeaderState extends State<ScrollingPageHeader> {
  final _offset = ValueNotifier<double>(0);

  void _updateOffset(ScrollMetrics metrics, int depth) {
    if (depth > widget.maxScrollDepth || metrics.axis != Axis.vertical) return;
    final next = (metrics.pixels - metrics.minScrollExtent).clamp(
      0.0,
      double.infinity,
    );
    if (_offset.value != next) _offset.value = next;
  }

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        _updateOffset(notification.metrics, notification.depth);
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          _updateOffset(notification.metrics, notification.depth);
          return false;
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            ScrollHeaderInset(extent: widget.topInset, child: widget.child),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ValueListenableBuilder<double>(
                valueListenable: _offset,
                builder: (context, offset, _) =>
                    widget.headerBuilder(context, offset),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ScrollHeaderInset extends InheritedWidget {
  const ScrollHeaderInset({
    super.key,
    required this.extent,
    required super.child,
  });

  final double extent;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ScrollHeaderInset>()?.extent ??
      0;

  @override
  bool updateShouldNotify(ScrollHeaderInset oldWidget) =>
      extent != oldWidget.extent;
}

class ScrollHeaderSpacer extends StatelessWidget {
  const ScrollHeaderSpacer({super.key});

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: ScrollHeaderInset.of(context));
}

class FloatingHeaderSurface extends StatelessWidget {
  const FloatingHeaderSurface({
    super.key,
    required this.child,
    this.onImage = false,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final bool onImage;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = onImage
        ? Colors.black.withValues(alpha: 0.18)
        : scheme.surfaceContainerLow.withValues(alpha: 0.86);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(appRectRadius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(appRectRadius),
        child: Material(
          color: fill,
          shape: StadiumBorder(
            side: BorderSide(
              color: onImage
                  ? Colors.white.withValues(alpha: 0.22)
                  : scheme.outlineVariant.withValues(alpha: 0.28),
            ),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// 顶栏圆角表面。
class CapsuleSurface extends StatelessWidget {
  const CapsuleSurface({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius,
    this.fillColor,
    this.glass = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// 指定圆角；缺省跟随「设置 → 圆角尺寸」，传 [kPillCornerRadius] 为全圆角胶囊。
  final double? radius;

  /// 覆盖胶囊底色（如搜索框使用小米风格的浅灰/深灰填充）。
  final Color? fillColor;

  /// 是否参与「按钮风格」液态玻璃切换（搜索框等胶囊控件）。
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final inner = Padding(padding: padding, child: child);
    final r = radius ?? miniPlayerSurfaceRadius;
    if (glass && appLiquidGlassEnabled(context)) {
      return appLiveGlassSurface(
        context,
        borderRadius: BorderRadius.circular(r),
        child: inner,
      );
    }
    final decoration = miniPlayerSurfaceDecoration(context, radius: radius);
    return DecoratedBox(
      decoration: fillColor == null
          ? decoration
          : decoration.copyWith(color: fillColor),
      child: inner,
    );
  }
}

/// 顶栏半透明渐变：页面底色到全透明，内容从下面划过时自然淡出。
class FloatingHeaderScrim extends StatelessWidget {
  const FloatingHeaderScrim({
    super.key,
    required this.height,
    required this.child,
    this.backgroundColor,
    this.opaqueUntil = 0,
  });

  final double height;
  final Widget child;
  final Color? backgroundColor;

  /// 顶部保持完全不透明的比例（0~1）。用于让标题区域压住文字，
  /// 同时下方仍保留渐变，使滚动内容从标题后面淡入式穿过。
  final double opaqueUntil;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final adaptiveBackground = theme.scaffoldBackgroundColor.a == 0;
    final requested = backgroundColor ?? theme.colorScheme.surface;
    // 自适应背景模式下页面底色是透明的；顶部渐变遮罩改用半透明页面色，
    // 既让背景透出来，又压住从标题下方穿过的滚动内容。
    final surface =
        requested.a == 0 || (adaptiveBackground && backgroundColor == null)
        ? theme.colorScheme.surface.withValues(alpha: 0.86)
        : requested;
    final solid = opaqueUntil.clamp(0.0, 1.0);
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  // 从最顶部到控件下边界：自上而下由不透明均匀渐变到完全透明。
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: solid > 0
                        ? [surface, surface, surface.withValues(alpha: 0)]
                        : [surface, surface.withValues(alpha: 0)],
                    stops: solid > 0 ? [0, solid, 1] : null,
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
