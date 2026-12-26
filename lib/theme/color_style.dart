import 'package:flutter/material.dart';

/// 小米澎湃 OS / MIUI 强调蓝（取自系统设置界面的前景按钮配色）。
const Color kXiaomiBlue = Color(0xFF3482FF);

/// 配色风格：决定种子色如何展开成完整的 Material 3 配色。
///
/// 同一个种子色在不同风格下差异很大，因为各 variant 对彩度（HCT chroma）
/// 的处理完全不同：`tonalSpot` 会把任意种子色归一化到 chroma≈36，
/// 而 `fidelity` / `vibrant` 会保留种子色本身的鲜艳度。
enum AppColorStyle {
  /// 小米系统风格：浅灰/纯黑背景 + 白色/深灰卡片 + 小米蓝前景按钮。
  xiaomi(
    'xiaomi',
    '小米',
    '小米系统配色：浅灰/纯黑背景，白色/深灰卡片，小米蓝按钮',
    DynamicSchemeVariant.fidelity,
  ),
  soft('soft', '柔和', '低饱和，接近系统默认', DynamicSchemeVariant.tonalSpot),
  vivid('vivid', '鲜明', '保留色相并提高彩度', DynamicSchemeVariant.vibrant),
  tinted('tinted', '染色', '协调的同色系强调色', DynamicSchemeVariant.fidelity),
  monochrome('monochrome', '单色', '中性的黑白灰配色', DynamicSchemeVariant.monochrome),
  faithful('faithful', '忠实', '尽量还原所选颜色', DynamicSchemeVariant.fidelity),
  creative('creative', '创意', '偏移色相，配色更跳', DynamicSchemeVariant.expressive);

  const AppColorStyle(this.code, this.label, this.description, this.variant);

  final String code;
  final String label;
  final String description;
  final DynamicSchemeVariant variant;

  static const AppColorStyle fallback = AppColorStyle.xiaomi;

  static const choices = [xiaomi, vivid, tinted, soft, monochrome];

  static AppColorStyle fromCode(String? code) {
    if (code == null) return fallback;
    for (final style in AppColorStyle.values) {
      if (style.code == code) return style;
    }
    return fallback;
  }

  static bool isKnownCode(String code) {
    for (final style in AppColorStyle.values) {
      if (style.code == code) return true;
    }
    return false;
  }
}
