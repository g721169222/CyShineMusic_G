import 'package:flutter/material.dart';

import 'content_padding.dart';

/// 横屏（宽屏）布局作用域。
///
/// 旧版本的车机/Pad 模式开关与「车机显示适配」缩放已移除：现在只要设备
/// 处于横屏（手机、平板、车机、电视横屏一律相同），播放页与详情页就统一
/// 使用宽屏（原车机/Pad）样式；竖屏仍走紧凑布局。
class WideLayoutScope extends StatelessWidget {
  const WideLayoutScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.orientationOf(context) == Orientation.landscape;
    return CarDisplayLayout(wide: wide, child: child);
  }
}

class CarDisplayLayout extends InheritedWidget {
  const CarDisplayLayout({super.key, required this.wide, required super.child});

  final bool wide;

  /// 车机显示适配已下线，永远不是「车机缩放视口」。
  static bool enabledOf(BuildContext context) => false;

  static bool wideOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CarDisplayLayout>()?.wide ??
      MediaQuery.orientationOf(context) == Orientation.landscape;

  static BoxConstraints contentConstraints(
    BuildContext context, {
    required double maxWidth,
  }) {
    // 平板横屏：左右边距统一 40dp，内容铺满整行，不再居中限宽成窄栏。
    if (isTabletLandscape(context)) return const BoxConstraints();
    return BoxConstraints(maxWidth: maxWidth);
  }

  @override
  bool updateShouldNotify(CarDisplayLayout oldWidget) => wide != oldWidget.wide;
}
