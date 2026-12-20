import 'package:flutter/widgets.dart';

/// 单胶囊底栏悬浮在内容之上、不占滚动空间；这里只作为页面底部留白的
/// 统一入口保留（所有旧导航模式已移除）。
class ShellBottomArea extends InheritedWidget {
  const ShellBottomArea({super.key, required super.child});

  static ShellBottomArea? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellBottomArea>();

  static double contentPadding(BuildContext context, double legacyPadding) =>
      legacyPadding;

  /// Margins a scrollable keeps clear when it brings an item fully into view
  /// (e.g. the card a detail page collapses back into).
  static EdgeInsets revealPaddingOf(BuildContext context) =>
      const EdgeInsets.only(top: 8, bottom: 8);

  @override
  bool updateShouldNotify(ShellBottomArea oldWidget) => false;
}
