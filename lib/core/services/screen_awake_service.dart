import 'package:flutter/services.dart';

/// 电视端播放歌曲时保持屏幕常亮（原生 FLAG_KEEP_SCREEN_ON），
/// 避免电视进入屏保/休眠打断播放界面。
class ScreenAwakeService {
  ScreenAwakeService._();

  static const _channel = MethodChannel('cy_shine_music/screen_awake');
  static bool _enabled = false;

  static Future<void> setEnabled(bool enabled) async {
    if (_enabled == enabled) return;
    _enabled = enabled;
    try {
      await _channel.invokeMethod<void>('setEnabled', {'enabled': enabled});
    } catch (_) {
      // 通道不可用（如测试环境）时忽略。
    }
  }
}
