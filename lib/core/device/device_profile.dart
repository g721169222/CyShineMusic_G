import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 设备类型：手机 / 平板 / 电视。
///
/// 遥控器相关能力（方向键焦点、主题色高亮边框）只在电视情景生效，
/// 手机和平板上完全不参与焦点遍历，避免"动不动弹出高亮边框"。
enum DeviceKind {
  phone('手机'),
  tablet('平板'),
  tv('电视');

  const DeviceKind(this.label);

  final String label;
}

const _deviceKindChannel = MethodChannel('cy_shine_music/device_kind');

/// 原生侧的自动识别结果。null = 尚未返回，此时用尺寸启发式兜底。
///
/// 原生判定读 `Configuration.uiMode` 的电视标志与 `ro.build.characteristics`，
/// 比屏幕尺寸可靠：电视密度高、短边未必到 840dp。
final nativeDeviceKindProvider = StateProvider<DeviceKind?>((ref) => null);

/// 启动时探测一次；调用方拿到结果后写入 [nativeDeviceKindProvider]。
Future<DeviceKind?> probeNativeDeviceKind() async {
  try {
    final raw = await _deviceKindChannel.invokeMethod<String>('detect');
    return switch (raw) {
      'tv' => DeviceKind.tv,
      'tablet' => DeviceKind.tablet,
      'phone' => DeviceKind.phone,
      _ => null,
    };
  } on PlatformException {
    return null;
  } on MissingPluginException {
    // 单元测试等无原生实现的环境。
    return null;
  }
}

/// 解析当前生效的设备类型：原生识别优先，识别不到时用屏幕尺寸启发式兜底。
DeviceKind resolveDeviceKind(BuildContext context, [DeviceKind? nativeKind]) {
  return nativeKind ?? _sizeFallback(MediaQuery.of(context));
}

DeviceKind _sizeFallback(MediaQueryData mq) {
  // 平板/车机短边普遍 ≥ 768dp，取 840 留余量；手机短边一般 ≤ 480dp。
  return mq.size.shortestSide >= 840 ? DeviceKind.tablet : DeviceKind.phone;
}

/// 把当前生效的设备类型下发给子树。
///
/// FocusableTap 等控件用 [DeviceKindScope.maybeOf] 同步读取；
/// 没有挂 scope 的环境（widget 测试）拿到 null，按非电视处理——
/// 不建焦点、不画边框，与未改造前的行为一致。
class DeviceKindScope extends InheritedWidget {
  const DeviceKindScope({super.key, required this.kind, required super.child});

  final DeviceKind kind;

  static DeviceKind? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<DeviceKindScope>()?.kind;
  }

  @override
  bool updateShouldNotify(DeviceKindScope oldWidget) => oldWidget.kind != kind;
}
