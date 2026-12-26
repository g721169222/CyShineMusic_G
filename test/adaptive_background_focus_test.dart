import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cy_shine_music/core/device/device_profile.dart';
import 'package:cy_shine_music/core/storage/settings_store.dart';
import 'package:cy_shine_music/core/ui/app_focus_scope.dart';
import 'package:cy_shine_music/core/ui/focusable_tap.dart';
import 'package:cy_shine_music/features/player/player_audio_handler.dart';
import 'package:cy_shine_music/features/settings/widgets/adaptive_background_settings.dart';
import 'package:cy_shine_music/features/shell/adaptive_app_background.dart';
import 'package:cy_shine_music/theme/adaptive_background_mode.dart';
import 'package:cy_shine_music/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('adaptive background setting keeps focus while cycling modes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'adaptive_background_mode': 'off'});
    final prefs = await SharedPreferences.getInstance();
    final audioHandler = PlayerAudioHandler();
    addTearDown(() => audioHandler.disposeHandler());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          playerAudioHandlerProvider.overrideWithValue(audioHandler),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: DeviceKindScope(
            kind: DeviceKind.tv,
            child: AppFocusScope(
              child: AdaptiveAppBackground(
                child: AdaptivePageBackdrop(
                  child: Scaffold(
                    body: Center(
                      child: SizedBox.square(
                        dimension: 220,
                        child: const AdaptiveBackgroundSettings(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final anchor = find.byKey(const ValueKey('adaptive-background-menu-anchor'));
    expect(anchor, findsOneWidget);
    final anchorElement = tester.element(anchor);

    FocusNode? tapNode;
    for (final element in find
        .descendant(
          of: find.byType(FocusableTap),
          matching: find.byType(Focus),
        )
        .evaluate()) {
      final node = (element.widget as Focus).focusNode;
      if (node != null) {
        tapNode = node;
        break;
      }
    }
    expect(tapNode, isNotNull);
    tapNode!.requestFocus();
    await tester.pump();
    final focusedBefore = tester.binding.focusManager.primaryFocus;
    expect(focusedBefore, same(tapNode));

    final container = ProviderScope.containerOf(anchorElement);
    for (final expected in [
      AdaptiveBackgroundMode.standard,
      AdaptiveBackgroundMode.dynamic,
      AdaptiveBackgroundMode.off,
    ]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      expect(
        container.read(settingsProvider).adaptiveBackgroundMode,
        expected,
      );
      expect(
        tester.binding.focusManager.primaryFocus,
        same(focusedBefore),
        reason: '切换到 $expected 后焦点应仍留在自适应背景格子上',
      );
      expect(
        tester.element(anchor),
        same(anchorElement),
        reason: '切换模式不应重建设置项格子',
      );
    }
  });
}
