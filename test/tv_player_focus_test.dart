import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cy_shine_music/core/device/device_profile.dart';
import 'package:cy_shine_music/core/storage/settings_store.dart';
import 'package:cy_shine_music/core/ui/app_focus_scope.dart';
import 'package:cy_shine_music/core/ui/discovery_focus.dart';
import 'package:cy_shine_music/features/player/player_audio_handler.dart';
import 'package:cy_shine_music/features/player/player_controller.dart';
import 'package:cy_shine_music/features/player/player_page.dart';
import 'package:cy_shine_music/router.dart';
import 'package:cy_shine_music/theme/app_theme.dart';

import 'helpers/prism_test_environment.dart';

class _SeededPlayerController extends PlayerController {
  _SeededPlayerController(super.ref, PlayerState initialState) {
    state = initialState;
  }
}

const _track = PlayerTrack(
  id: 'wy:song-1',
  kind: PlayerTrackKind.remote,
  title: '测试在线歌曲',
  artist: '测试歌手',
  album: '测试专辑',
  sourceLabel: '网易云',
  qualityLabel: '320k',
  remoteUrl: 'https://audio.example/song.mp3',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'TV player opens with track (no focus loop) and defaults to next',
    (tester) async {
      final seeded = await _pumpTvApp(tester);
      // 返回键：焦点回胶囊「发现」；右右切到「播放」；确认打开播放页。
      await tester.binding.handlePopRoute();
      await _pumpUi(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await _pumpUi(tester);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'capsule-player',
        reason: '方向键应把胶囊焦点切到「播放」',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await _pumpUi(tester);
      // 修复前：带歌曲打开播放页会在进度条处形成焦点环，异常/卡死。
      expect(tester.takeException(), isNull);
      expect(find.byType(PlayerPage), findsOneWidget, reason: '播放页应正常展开');
      expect(find.text('没有正在播放的歌曲哦'), findsNothing);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        playerNextFocusKey,
        reason: '播放页打开后默认焦点应在下一曲按钮',
      );
      expect(seeded.state.track?.id, _track.id);

      // 最底下一行：左左右右逐个切换。
      Future<void> arrow(LogicalKeyboardKey key, String expected) async {
        await tester.sendKeyEvent(key);
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          expected,
          reason: '按 $key 后焦点应为 $expected',
        );
      }

      await arrow(LogicalKeyboardKey.arrowLeft, playerPlayFocusKey);
      await arrow(LogicalKeyboardKey.arrowLeft, playerPreviousFocusKey);
      await arrow(LogicalKeyboardKey.arrowLeft, playerPlaybackModeFocusKey);
      await arrow(LogicalKeyboardKey.arrowLeft, playerPlaybackModeFocusKey);
      await arrow(LogicalKeyboardKey.arrowRight, playerPreviousFocusKey);
      await arrow(LogicalKeyboardKey.arrowRight, playerPlayFocusKey);
      await arrow(LogicalKeyboardKey.arrowRight, playerNextFocusKey);
      await arrow(LogicalKeyboardKey.arrowRight, playerQueueFocusKey);
      await arrow(LogicalKeyboardKey.arrowRight, playerQueueFocusKey);

      // 上：队列 → 进度条 → 专辑图 → 右上角两个按钮。
      await arrow(LogicalKeyboardKey.arrowUp, playerProgressFocusKey);
      // 进度条上左右键只调进度，不丢焦点。
      await arrow(LogicalKeyboardKey.arrowLeft, playerProgressFocusKey);
      await arrow(LogicalKeyboardKey.arrowRight, playerProgressFocusKey);
      await arrow(LogicalKeyboardKey.arrowUp, playerAlbumCoverFocusKey);
      await arrow(LogicalKeyboardKey.arrowUp, playerCoverActionsFocusKey);
      // 右上角只剩歌曲选项一枚按钮：左右键原地不动。
      await arrow(LogicalKeyboardKey.arrowRight, playerCoverActionsFocusKey);
      await arrow(LogicalKeyboardKey.arrowLeft, playerCoverActionsFocusKey);

      // 下：右上角 → 专辑图 → 进度条 → 播放键。
      await arrow(LogicalKeyboardKey.arrowDown, playerAlbumCoverFocusKey);
      await arrow(LogicalKeyboardKey.arrowDown, playerProgressFocusKey);
      await arrow(LogicalKeyboardKey.arrowDown, playerPlayFocusKey);
      await arrow(LogicalKeyboardKey.arrowDown, playerPlayFocusKey);
    },
  );

  testWidgets('TV wide (car pad) player defaults to next and navigates', (
    tester,
  ) async {
    await _pumpTvApp(tester, carPadMode: true);
    await tester.binding.handlePopRoute();
    await _pumpUi(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _pumpUi(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await _pumpUi(tester);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('player-wide-layout')), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, playerNextFocusKey);

    Future<void> arrow(LogicalKeyboardKey key, String expected) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(FocusManager.instance.primaryFocus?.debugLabel, expected);
    }

    await arrow(LogicalKeyboardKey.arrowUp, playerProgressFocusKey);
    await arrow(LogicalKeyboardKey.arrowUp, playerAlbumCoverFocusKey);
    await arrow(LogicalKeyboardKey.arrowUp, playerCoverActionsFocusKey);
    await arrow(LogicalKeyboardKey.arrowDown, playerAlbumCoverFocusKey);
    await arrow(LogicalKeyboardKey.arrowDown, playerProgressFocusKey);
    await arrow(LogicalKeyboardKey.arrowDown, playerPlayFocusKey);
    await arrow(LogicalKeyboardKey.arrowLeft, playerPreviousFocusKey);
  });

  testWidgets('TV empty player still opens without exceptions', (tester) async {
    final seeded = await _pumpTvApp(tester, track: null);
    await tester.binding.handlePopRoute();
    await _pumpUi(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _pumpUi(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await _pumpUi(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('没有正在播放的歌曲哦'), findsOneWidget);
    expect(seeded.state.track, isNull);
  });
}

Future<_SeededPlayerController> _pumpTvApp(
  WidgetTester tester, {
  bool hasTrack = true,
  Object? track = _track,
  bool carPadMode = false,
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
    if (carPadMode) 'car_pad_mode_enabled': true,
  });
  final prefs = await SharedPreferences.getInstance();
  final audioHandler = PlayerAudioHandler();
  final router = createAppRouter(initialLocation: '/');
  late _SeededPlayerController seeded;
  addTearDown(() {
    router.dispose();
    unawaited(audioHandler.disposeHandler());
  });
  final initialState = PlayerState(
    track: hasTrack ? track as PlayerTrack? : null,
    duration: const Duration(minutes: 3),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        playerAudioHandlerProvider.overrideWithValue(audioHandler),
        playerControllerProvider.overrideWith(
          (ref) => seeded = _SeededPlayerController(ref, initialState),
        ),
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
  seeded.state = initialState;
  await _pumpUi(tester);
  return seeded;
}

Future<void> _pumpUi(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
