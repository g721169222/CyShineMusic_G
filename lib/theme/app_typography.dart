import 'package:flutter/widgets.dart';

/// 全应用统一的四级界面字号（基准值，实际显示再乘字体缩放比例）。
///
/// 例外：启动页使用独立字号；播放页横/竖屏歌词与竖屏迷你歌词字号由
/// 播放器设置单独控制，不参与这里的四级字号与全局字体缩放。
abstract final class AppFontSize {
  /// L1：辅助信息（时间、角标、说明、状态）。
  static const double caption = 10;

  /// L2：正文、按钮、胶囊与列表主文字。
  static const double body = 14;

  /// L3：小标题、分区标题、弹窗标题。
  static const double title = 18;

  /// L4：页面主标题、播放页歌名、导航选中。
  static const double headline = 22;
}

/// 「字体缩放」可选比例：标准 / 110% / 120% / 130% / 140% / 150%。
const List<double> kAppFontScaleOptions = <double>[
  1.0,
  1.1,
  1.2,
  1.3,
  1.4,
  1.5,
];
const double kAppFontScaleDefault = 1.0;

String appFontScaleLabel(double scale) {
  if ((scale - 1.0).abs() < 0.001) return '标准';
  return '${(scale * 100).round()}%';
}

double normalizeAppFontScale(double value) {
  if (!value.isFinite) return kAppFontScaleDefault;
  var best = kAppFontScaleOptions.first;
  var bestDistance = (value - best).abs();
  for (final option in kAppFontScaleOptions.skip(1)) {
    final distance = (value - option).abs();
    if (distance < bestDistance) {
      best = option;
      bestDistance = distance;
    }
  }
  return best;
}

/// 让子树不受全局「字体缩放」影响（启动页与歌词使用独立字号）。
Widget appUnscaledText(BuildContext context, {required Widget child}) {
  final media = MediaQuery.maybeOf(context);
  if (media == null) return child;
  return MediaQuery(
    data: media.copyWith(textScaler: TextScaler.noScaling),
    child: child,
  );
}
