import 'package:flutter/material.dart';

/// 滚动容器包装位。应用整体不显示滚动条（见 [PrismNoScrollbarBehavior]），
/// 这里保留同名包装便于调用处无需改动，但不再绘制滑块。
class AppScrollbar extends StatelessWidget {
  const AppScrollbar({
    super.key,
    required this.controller,
    required this.child,
  });

  final ScrollController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// 全局滚动行为：所有页面都不绘制滚动条，也不做 `Scrollbar` 的默认装饰。
class PrismNoScrollbarBehavior extends MaterialScrollBehavior {
  const PrismNoScrollbarBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
