/// 「按钮风格」三档：关闭沿用最新版按钮背景，标准和增强使用液态玻璃按钮方案。
enum LiquidGlassMode {
  none('none', '关闭'),
  standard('standard', '标准'),
  ultra('ultra', '增强');

  const LiquidGlassMode(this.code, this.label);

  final String code;
  final String label;

  static LiquidGlassMode fromCode(
    String? code, {
    LiquidGlassMode fallback = LiquidGlassMode.none,
  }) => values.firstWhere((mode) => mode.code == code, orElse: () => fallback);
}
