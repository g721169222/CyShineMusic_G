import 'package:flutter/material.dart';

/// 全应用只有三种圆角形态：
/// 1. 纯圆形按键（`CircleBorder` / 宽度等于高度的圆）；
/// 2. 左右两头全圆的胶囊（[kPillCornerRadius]，也用于所有小于 10 的小圆角）；
/// 3. 统一的圆角矩形（[appRectRadius]，默认 10，可在「设置 → 圆角尺寸」里改）。
const double kPillCornerRadius = 999;

/// 圆角矩形的默认圆角。
const double kAppRectRadiusDefault = 10;
const double kAppRectRadiusMin = 0;
const double kAppRectRadiusMax = 40;

double _appRectRadius = kAppRectRadiusDefault;

/// 当前生效的圆角矩形圆角（单位 dp）。
double get appRectRadius => _appRectRadius;

double normalizeAppRectRadius(double value) =>
    value.clamp(kAppRectRadiusMin, kAppRectRadiusMax).toDouble();

/// 由应用根在每帧构建前写入，供不持有 BuildContext 的绘制代码读取。
void applyAppRectRadius(double value) {
  _appRectRadius = normalizeAppRectRadius(value);
}

/// 圆角矩形的标准圆角。
Radius get appRect => Radius.circular(appRectRadius);

/// 圆角矩形的标准圆角（四角相同）。
BorderRadius get appRectBorderRadius => BorderRadius.circular(appRectRadius);

/// 左右两头全圆的胶囊圆角。
Radius get pillRadius => const Radius.circular(kPillCornerRadius);

/// 左右两头全圆的胶囊圆角（四角相同）。
BorderRadius get pillBorderRadius => BorderRadius.circular(kPillCornerRadius);

/// 把主题里的圆角带进控件树：圆角尺寸变化时，依赖 Theme 的控件会重建。
@immutable
class AppCornerTheme extends ThemeExtension<AppCornerTheme> {
  const AppCornerTheme({this.rect = kAppRectRadiusDefault});

  final double rect;

  @override
  AppCornerTheme copyWith({double? rect}) =>
      AppCornerTheme(rect: rect ?? this.rect);

  @override
  AppCornerTheme lerp(AppCornerTheme? other, double t) {
    if (other == null) return this;
    return AppCornerTheme(rect: rect + (other.rect - rect) * t);
  }

  @override
  bool operator ==(Object other) =>
      other is AppCornerTheme && other.rect == rect;

  @override
  int get hashCode => rect.hashCode;
}
