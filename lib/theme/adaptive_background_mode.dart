/// 「自适应背景」三档：关闭使用应用默认背景，标准复用播放页封面背景，
/// 动态复用播放页开启动态流光后的动态效果背景。
enum AdaptiveBackgroundMode {
  off('off', '关闭'),
  standard('standard', '标准'),
  dynamic('dynamic', '动态');

  const AdaptiveBackgroundMode(this.code, this.label);

  final String code;
  final String label;

  static AdaptiveBackgroundMode fromCode(
    String? code, {
    AdaptiveBackgroundMode fallback = AdaptiveBackgroundMode.off,
  }) => values.firstWhere((mode) => mode.code == code, orElse: () => fallback);
}
