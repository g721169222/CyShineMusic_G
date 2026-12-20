import 'package:flutter/widgets.dart';

import '../../../core/device/device_profile.dart';

/// 歌词相关动画（整屏上滑、逐行错峰、逐字染色、焦点缩放、翻译显隐）是否
/// 应直接跳到终态。
///
/// 不少电视盒子/电视系统把系统动画缩放设为 0，Flutter 因此报告
/// `MediaQuery.disableAnimations == true`，手机端会正常播放的歌词上滑与
/// 逐字动画在电视上就被全部跳过，看起来与手机不一致、动画显示不完整。
/// 电视端强制完整播放歌词动画；手机/平板仍尊重系统的减弱动态效果设置。
bool lyricMotionDisabled(BuildContext context) {
  if (DeviceKindScope.maybeOf(context) == DeviceKind.tv) return false;
  return MediaQuery.disableAnimationsOf(context);
}
