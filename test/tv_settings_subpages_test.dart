import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cy_shine_music/core/device/device_profile.dart';
import 'package:cy_shine_music/features/settings/settings_section.dart';
import 'package:cy_shine_music/core/ui/app_focus_scope.dart';
import 'package:cy_shine_music/core/ui/discovery_focus.dart';
import 'package:cy_shine_music/core/storage/settings_store.dart';
import 'package:cy_shine_music/features/player/player_audio_handler.dart';
import 'package:cy_shine_music/features/player/player_controller.dart';
import 'package:cy_shine_music/features/shell/app_shell.dart';
import 'package:cy_shine_music/features/songs/songs_toolbar_state.dart';
import 'package:cy_shine_music/router.dart';
import 'package:cy_shine_music/theme/app_theme.dart';

import 'helpers/prism_test_environment.dart';

/// 电视遥控器：三级设置页（音源管理 / WebDAV / 均衡器 / 日志控制台）
/// 进入后首焦点自动落到第一个可操作控件，方向键可继续移动。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // WebDAV 页配置读取依赖原生安全存储，测试环境不会完成加载，
  // 其首焦点在真机/电视上由加载完成后的补焦点逻辑落位。
  final pages = <String, String>{
    '/settings/sources': 'music-source-import-file',
    '/settings/equalizer': 'equalizer-enable-switch',
    '/debug': 'debug-log-recording-menu',
  };

  for (final entry in pages.entries) {
    testWidgets('TV third-level page ${entry.key} focuses first control', (
      tester,
    ) async {
      // 模拟从二级页确认进入三级页：置三级首焦点标志。
      settingsThirdPageFocusRequested = true;
      addTearDown(() => settingsThirdPageFocusRequested = false);
      await _pumpTvApp(tester, initialLocation: entry.key);
      await _pumpUi(tester);
      expect(tester.takeException(), isNull);
      expect(
        tester.binding.focusManager.primaryFocus?.debugLabel,
        entry.value,
        reason: '${entry.key} 进入后首焦点应为 ${entry.value}',
      );

      // 方向键移动焦点不应抛异常（焦点遍历在三级页内可用）。
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _pumpUi(tester);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await _pumpUi(tester);
      expect(tester.takeException(), isNull);
    });
  }

  for (final entry in <SettingsSection, (String, String)>{
    SettingsSection.appearance: ('设备类型', 'settings-second-first-row'),
    SettingsSection.network: ('音源内置文件选择器', 'settings-second-first-row'),
    SettingsSection.playback: ('平台按钮位置', 'settings-second-first-row'),
    SettingsSection.equalizerSection: ('启用均衡器', 'equalizer-enable-switch'),
    SettingsSection.downloads: ('本地音乐读取权限', 'settings-second-first-row'),
    SettingsSection.debug: ('WebDAV 同步', 'settings-second-first-row'),
  }.entries) {
    testWidgets('TV section ${entry.key.name} focuses its first row', (
      tester,
    ) async {
      settingsSecondPageFocusRequested = true;
      addTearDown(() => settingsSecondPageFocusRequested = false);
      await _pumpTvApp(tester, initialLocation: entry.key.location);
      await _pumpUi(tester);
      expect(tester.takeException(), isNull);
      expect(find.text(entry.value.$1), findsWidgets);
      expect(
        tester.binding.focusManager.primaryFocus?.debugLabel,
        entry.value.$2,
        reason: '${entry.key.location} 进入后首焦点应落在第一行',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _pumpUi(tester);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('TV sources section focuses picker above import toolbar', (
    tester,
  ) async {
    settingsSecondPageFocusRequested = true;
    addTearDown(() => settingsSecondPageFocusRequested = false);
    await _pumpTvApp(tester, initialLocation: SettingsSection.network.location);
    await _pumpUi(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('音源内置文件选择器'), findsOneWidget);
    expect(find.text('本地导入'), findsOneWidget);
    expect(find.text('扫码导入'), findsOneWidget);
    expect(find.text('URL 导入'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('音源管理')).dy,
      lessThan(tester.getTopLeft(find.text('音源内置文件选择器')).dy),
    );
    expect(
      tester.getTopLeft(find.text('音源内置文件选择器')).dy,
      lessThan(tester.getTopLeft(find.text('本地导入')).dy),
    );
    expect(
      tester.binding.focusManager.primaryFocus?.debugLabel,
      'settings-second-first-row',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await _pumpUi(tester);
    expect(tester.takeException(), isNull);
    expect(
      tester.binding.focusManager.primaryFocus?.debugLabel,
      startsWith('music-source-import-'),
    );
  });

  testWidgets(
    'TV settings back from second level restores previously selected row',
    (tester) async {
      settingsFirstRowRequested = true;
      addTearDown(() => settingsFirstRowRequested = false);
      await _pumpTvApp(tester, initialLocation: '/settings');
      await _pumpUi(tester);
      expect(
        tester.binding.focusManager.primaryFocus?.debugLabel,
        'settings-first-row',
      );
      Finder focusedRowText(String text) {
        final context = tester.binding.focusManager.primaryFocus?.context;
        expect(context, isNotNull);
        return find.descendant(
          of: find.byElementPredicate((element) => element == context),
          matching: find.text(text),
        );
      }

      expect(focusedRowText('主题外观'), findsOneWidget);
      // 下移到第二个一级项「音源管理」。
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _pumpUi(tester);
      expect(focusedRowText('音源管理'), findsOneWidget);

      // 确认进入二级页：焦点固定落在第一个设置选项「音源管理」。
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await _pumpUi(tester);
      expect(tester.takeException(), isNull);
      expect(
        tester.binding.focusManager.primaryFocus?.debugLabel,
        'settings-second-first-row',
      );
      expect(find.text('音源内置文件选择器'), findsOneWidget);

      // 返回一级页：焦点回到刚才选中的「音源管理」，而不是第一项。
      expect(await tester.binding.handlePopRoute(), isTrue);
      await _pumpUi(tester);
      expect(tester.takeException(), isNull);
      expect(
        tester.binding.focusManager.primaryFocus?.debugLabel,
        'settings-first-row',
      );
      expect(focusedRowText('音源管理'), findsOneWidget);
      expect(focusedRowText('主题外观'), findsNothing);
    },
  );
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
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AppShell)),
  );
  container.read(playerControllerProvider);
  await _pumpUi(tester);
}

Future<void> _pumpUi(WidgetTester tester) async {
  for (var index = 0; index < 16; index++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
