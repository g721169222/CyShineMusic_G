import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cy_shine_music/core/device/device_profile.dart';
import 'package:cy_shine_music/core/storage/settings_store.dart';
import 'package:cy_shine_music/core/ui/app_focus_scope.dart';
import 'package:cy_shine_music/features/player/player_audio_handler.dart';
import 'package:cy_shine_music/features/player/player_controller.dart';
import 'package:cy_shine_music/features/shell/app_shell.dart';
import 'package:cy_shine_music/features/songs/songs_toolbar_state.dart';
import 'package:cy_shine_music/router.dart';
import 'package:cy_shine_music/theme/app_theme.dart';

import 'helpers/prism_test_environment.dart';

/// 电视遥控器：冷启动 → 返回键焦点回胶囊 → 左右切到「设置」→ 确认键。
/// 复现用户报告的「点击设置卡死」——死循环会让 pumpAndSettle 超时。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TV capsule settings confirm opens settings without freezing', (
    tester,
  ) async {
    await _pumpTvApp(tester, initialLocation: '/');

    // 第 1 下返回（模拟 Android 返回键）：焦点回到胶囊当前页对应项（发现）。
    await tester.binding.handlePopRoute();
    await _pumpUi(tester);
    expect(tester.takeException(), isNull);

    // 左右键切到「设置」。
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _pumpUi(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _pumpUi(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _pumpUi(tester);
    expect(tester.takeException(), isNull);

    // 确认键：应切到设置页并把焦点送到第一行「主题外观」。
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('主题外观'), findsWidgets);
    // 焦点必须落在第一行「主题外观」（自建节点 autofocus，避免外部
    // FocusNode 触发框架焦点环断言导致卡死）。
    expect(
      tester.binding.focusManager.primaryFocus?.debugLabel,
      'settings-first-row',
      reason: '确认键后默认焦点应为第一行「主题外观」',
    );

    // 再按确认：进入二级页「主题外观」，焦点必须自动落到第一个选项
    // 「主题模式」，否则遥控器在二级页完全失焦。
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('主题模式'), findsWidgets, reason: '确认后应进入二级页「主题外观」');
    expect(
      tester.binding.focusManager.primaryFocus?.debugLabel,
      'settings-second-first-row',
      reason: '二级页默认焦点应为第一个选项「主题模式」',
    );
    // 返回总览后焦点应恢复，不丢失也不卡死。
    expect(await tester.binding.handlePopRoute(), isTrue);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('主题外观'), findsWidgets);
  });
}

Future<void> _pumpTvApp(
  WidgetTester tester, {
  String initialLocation = '/',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.padding = const FakeViewPadding();
  tester.view.viewPadding = const FakeViewPadding();
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    tester.view.resetPhysicalSize();
    tester.view.resetPadding();
    tester.view.resetViewPadding();
    tester.view.resetViewInsets();
  });
  SharedPreferences.setMockInitialValues({
    'navigation_mode': 'single_capsule',
    'discovery_source_order': ['kw', 'kg', 'tx', 'wy', 'mg'],
  });
  final prefs = await SharedPreferences.getInstance();
  final audioHandler = PlayerAudioHandler();
  final router = createAppRouter(initialLocation: initialLocation);
  addTearDown(() {
    router.dispose();
    unawaited(audioHandler.disposeHandler());
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        playerAudioHandlerProvider.overrideWithValue(audioHandler),
        songsSearchAutoFocusProvider.overrideWith((ref) => false),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light(),
        builder: (context, child) => DeviceKindScope(
          kind: DeviceKind.tv,
          child: AppFocusScope(
            child: buildPrismTestEnvironment(
              context,
              RepaintBoundary(child: child!),
            ),
          ),
        ),
        routerConfig: router,
      ),
    ),
  );
  await _pumpUi(tester);
  // 让 audio-handler 的初始流稳定下来。
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AppShell)),
  );
  container.read(playerControllerProvider);
  await _pumpUi(tester);
}

Future<void> _pumpUi(WidgetTester tester) async {
  for (var index = 0; index < 12; index++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
