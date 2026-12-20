import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cy_shine_music/core/models/enums.dart';
import 'package:cy_shine_music/core/storage/settings_store.dart';

ProviderContainer settingsContainerForTest(SharedPreferences prefs) {
  return ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'startup page defaults to discovery and skips the startup screen',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = settingsContainerForTest(prefs);
      addTearDown(container.dispose);

      final settings = container.read(settingsProvider);
      expect(settings.startupPage, AppStartupPage.discovery);
      expect(settings.skipStartupScreen, isTrue);
    },
  );

  test('startup page persists the chosen launch page', () async {
    SharedPreferences.setMockInitialValues({'startup_page': 'songs'});
    final prefs = await SharedPreferences.getInstance();
    final container = settingsContainerForTest(prefs);
    addTearDown(container.dispose);

    expect(container.read(settingsProvider).startupPage, AppStartupPage.songs);

    await container
        .read(settingsProvider.notifier)
        .setStartupPage(AppStartupPage.player);
    expect(prefs.getString('startup_page'), 'player');
    expect(
      container.read(settingsProvider).startupPage,
      AppStartupPage.player,
    );
  });

  test('unknown startup page codes fall back to discovery', () {
    expect(AppStartupPage.fromCode('bogus'), AppStartupPage.discovery);
    expect(AppStartupPage.fromCode(null), AppStartupPage.discovery);
    // 旧版本存过 'settings'，该选项已移除：回落默认的推荐页。
    expect(AppStartupPage.fromCode('settings'), AppStartupPage.discovery);
    expect(AppStartupPage.fromCode('player'), AppStartupPage.player);
  });
}
