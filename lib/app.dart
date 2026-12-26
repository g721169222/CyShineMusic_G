import 'dart:async';
import 'dart:io';

// CorePalette is still the public Android palette returned by dynamic_color
// 1.8.x, even though material_color_utilities marks it deprecated internally.
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

import 'core/services/app_logger.dart';
import 'core/services/permission_service.dart';
import 'core/services/saf_storage.dart';
import 'core/services/storage_location.dart';
import 'core/device/device_profile.dart';
import 'core/storage/settings_store.dart';
import 'core/models/enums.dart' show AppStartupPage;
import 'theme/liquid_glass_mode.dart';
import 'core/ui/discovery_focus.dart'
    show
        discoveryFirstLeaderboardRequested,
        requestDiscoveryFirstLeaderboardFocus,
        songsStartupFocusRequested;
import 'core/ui/app_corner.dart';
import 'core/ui/app_scrollbar.dart';
import 'core/ui/app_toast.dart';
import 'core/ui/widgets/app_glass_surface.dart';
import 'core/ui/widgets/prism_environment.dart';
import 'core/ui/car_display_layout.dart';
import 'features/shell/adaptive_app_background.dart';
import 'features/discovery/current_playlist_completion_loader.dart';
import 'features/downloads/download_history_store.dart';
import 'core/music_sources/music_source_controller.dart';
import 'features/player/player_controller.dart';
import 'features/playlists/playlist_store.dart';
import 'features/player/music_home_widget_service.dart';
import 'features/songs/local_song_scan_cache.dart';
import 'features/shell/shell_route_utils.dart'
    show normalizedPlayerReturnLocation;
import 'features/startup/startup_gate.dart';
import 'core/ui/app_focus_scope.dart';
import 'router.dart';
import 'theme/app_motion.dart';
import 'theme/adaptive_background_mode.dart';
import 'theme/app_theme.dart';
import 'theme/app_typography.dart';
import 'theme/dynamic_color_scheme.dart';
import 'theme/dynamic_color_status.dart';

class CyShineMusicApp extends ConsumerStatefulWidget {
  const CyShineMusicApp({super.key});

  @override
  ConsumerState<CyShineMusicApp> createState() => _CyShineMusicAppState();
}

class _CyShineMusicAppState extends ConsumerState<CyShineMusicApp>
    with WidgetsBindingObserver {
  Future<CorePalette?>? _corePaletteFuture;
  String? _lastLoggedScheme;
  static const _audioIntentChannel = MethodChannel(
    'cy_shine_music/audio_intent',
  );
  bool _externalAudioReady = false;
  bool _handlingExternalAudio = false;
  bool _externalAudioRequested = false;
  bool _openedExternalAudio = false;
  MusicHomeWidgetService? _homeWidgetService;

  @override
  void initState() {
    // 设备类型识别：电视判定影响遥控器焦点能力，异步返回后触发重建。
    unawaited(_probeDeviceKind());
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _corePaletteFuture = DynamicColorPlugin.getCorePalette();
    if (Platform.isAndroid) {
      final homeWidgetService = ref.read(musicHomeWidgetProvider);
      homeWidgetService.onOpenPlayer = _openWidgetPlayer;
      _homeWidgetService = homeWidgetService;
      _audioIntentChannel.setMethodCallHandler((call) async {
        if (call.method != 'audioAvailable') return;
        _externalAudioRequested = true;
        await _openPendingExternalAudio();
      });
    }
    // Warm persisted library and player state after the first frame, even when
    // the startup screen is skipped.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(downloadHistoryProvider);
      ref.read(musicSourceControllerProvider);
      ref.read(playerControllerProvider.notifier);
      // 当前歌单播完一整首就补齐成全量，挂在应用层保证任何页面都能触发。
      ref.read(currentPlaylistCompletionLoaderProvider);
      if (Platform.isAndroid) ref.read(musicHomeWidgetSyncProvider);
      unawaited(_initializeLocalLibrary());
    });
  }

  @override
  void dispose() {
    _homeWidgetService?.onOpenPlayer = null;
    if (Platform.isAndroid) _audioIntentChannel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _initializeLocalLibrary() async {
    final cache = ref.read(localSongScanCacheProvider);
    final selected = ref.read(settingsProvider).localMusicDirs;
    final directories = <String>[];
    for (final directory in selected) {
      directories.add(
        isContentLocation(directory)
            ? await SafStorage.resolveLocalPath(
                    directory,
                    requireReadable: false,
                  ) ??
                  directory
            : directory,
      );
    }
    if (!mounted) return;
    // Do not overwrite a folder selection changed while migration was pending.
    if (!listEquals(selected, ref.read(settingsProvider).localMusicDirs)) {
      return;
    }
    if (!listEquals(selected, directories)) {
      await ref.read(settingsProvider.notifier).setLocalMusicDirs(directories);
    }
    await cache.ensureScan(directories: directories);
    if (!mounted) return;
    await cache.linkKnownPaths([
      for (final entry in ref.read(downloadHistoryProvider))
        if (entry.savedPath != null) entry.savedPath!,
      for (final playlist in ref.read(localPlaylistsProvider))
        for (final track in playlist.tracks)
          if (track.localPath != null) track.localPath!,
    ]);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.inactive)) {
      unawaited(ref.read(localSongScanCacheProvider).flush());
    }
    if (state != AppLifecycleState.resumed || !mounted) return;
  }

  Future<void> _onStartupReady() async {
    _externalAudioReady = true;
    _applyStartupPageFocus();
    await _openPendingExternalAudio();
    await _openWidgetPlayer();
    if (!mounted || _openedExternalAudio) return;
    if (!await _checkPermission()) return;
  }

  /// 电视启动页选择：按设置的「启动后显示」把路由切到对应页面，
  /// 并把首次焦点落到页面内容上：
  /// - 推荐：展示的榜单格子；
  /// - 列表：列表第一行歌曲（歌单尚未加载完时等第一行挂载后再聚焦）；
  /// - 播放：焦点落到「播放/暂停」按钮（由 AppShell 进入播放页时处理）。
  void _applyStartupPageFocus() {
    final page = ref.read(settingsProvider).startupPage;
    final isTv =
        resolveDeviceKind(context, ref.read(nativeDeviceKindProvider)) ==
        DeviceKind.tv;
    switch (page) {
      case AppStartupPage.discovery:
        songsStartupFocusRequested = false;
        if (isTv) {
          discoveryFirstLeaderboardRequested = true;
          requestDiscoveryFirstLeaderboardFocus();
        }
      case AppStartupPage.songs:
        discoveryFirstLeaderboardRequested = false;
        if (isTv) songsStartupFocusRequested = true;
        if (appRouter.routeInformationProvider.value.uri.path != '/songs') {
          appRouter.go('/songs');
        }
      case AppStartupPage.player:
        discoveryFirstLeaderboardRequested = false;
        songsStartupFocusRequested = false;
        final uri = appRouter.routeInformationProvider.value.uri;
        if (uri.path != '/player') {
          appRouter.go(
            '/player',
            extra: normalizedPlayerReturnLocation(uri.toString(), '/songs'),
          );
        }
    }
  }

  Future<void> _openWidgetPlayer() async {
    if (!mounted || !_externalAudioReady) return;
    if (!(_homeWidgetService?.takeOpenPlayerRequest() ?? false)) return;
    final location = appRouter.routeInformationProvider.value.uri;
    if (location.path != '/player') {
      unawaited(appRouter.push<void>('/player', extra: location.toString()));
    }
  }

  Future<void> _openPendingExternalAudio() async {
    if (!Platform.isAndroid ||
        !mounted ||
        !_externalAudioReady ||
        _handlingExternalAudio) {
      return;
    }
    _handlingExternalAudio = true;
    try {
      do {
        _externalAudioRequested = false;
        try {
          final path = await _audioIntentChannel.invokeMethod<String>(
            'takePendingAudio',
          );
          if (!mounted) return;
          if (path == null) continue;
          _openedExternalAudio = true;
          // Check again after playback setup in case another file arrived while
          // the provider was being read or the player's tags were loading.
          _externalAudioRequested = true;
          final player = ref.read(playerControllerProvider.notifier);
          final playback = player.playFromFile(path);
          final location = appRouter.routeInformationProvider.value.uri;
          if (location.path != '/player') {
            unawaited(
              appRouter.push<void>('/player', extra: location.toString()),
            );
          }
          await playback;
        } on MissingPluginException {
          // Other platforms and test engines do not install the Android entry.
          return;
        } catch (error) {
          await AppLogger.write('external-audio', 'open failed: $error');
          if (!mounted) return;
          final context = rootNavigatorKey.currentContext;
          if (context != null && context.mounted) {
            showAppToast(
              context,
              '无法打开音乐文件，请确认文件可访问后重试',
              type: AppToastType.error,
            );
          }
        }
      } while (mounted && _externalAudioRequested);
    } finally {
      _handlingExternalAudio = false;
    }
  }

  Future<bool> _checkPermission() async {
    final granted = await PermissionService.hasAudioLibraryRead();
    await AppLogger.write('app', 'startup permission status granted=$granted');
    if (granted) {
      await PermissionService.markAudioPermissionRequestAttempted();
      return true;
    }
    if (await PermissionService.hasAudioPermissionRequestAttempted()) {
      return true;
    }
    // Wait one frame so the router has a chance to mount its home screen.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return false;
    // Remember the explanation itself, including "稍后再说" or dismissal.
    if (await PermissionService.hasAudioPermissionRequestAttempted()) {
      return true;
    }
    await PermissionService.markAudioPermissionRequestAttempted();
    if (!ctx.mounted) return false;
    final shouldRequest = await _showPermissionDialog(ctx);
    if (!shouldRequest) return true;

    final ok = await PermissionService.requestAudioLibraryRead();
    if (ok && mounted) {
      unawaited(
        ref
            .read(localSongScanCacheProvider)
            .refresh(directories: ref.read(settingsProvider).localMusicDirs),
      );
    }
    await AppLogger.write(
      'app',
      'startup permission user-triggered granted=$ok',
    );
    final root = rootNavigatorKey.currentContext;
    if (root == null || !root.mounted) return false;
    showAppToast(
      root,
      ok ? '已允许读取本地音乐' : '未授权，可在「设置→权限与下载」的「本地音乐读取权限」中开启',
      type: ok ? AppToastType.success : AppToastType.warning,
    );
    // Let the user return to the library after handling the permission prompt.
    return false;
  }

  Future<bool> _showPermissionDialog(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            icon: const Icon(Icons.library_music_outlined, size: 36),
            title: const Text('读取本地音乐'),
            content: const Text(
              '允许读取设备上的音乐和音频，在选定文件夹中查找歌曲及封面。\n\n'
              '暂不授权也可以继续使用，之后可在「设置→权限与下载」中开启。',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('稍后再说'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('去授权'),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final themeMode = settings.themeMode;

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        return FutureBuilder<CorePalette?>(
          future: _corePaletteFuture,
          builder: (context, snapshot) {
            final corePalette = snapshot.data;
            final lightScheme = corePalette == null
                ? lightDynamic
                : DynamicColorScheme.fromCorePalette(
                    corePalette,
                    brightness: Brightness.light,
                  );
            final darkScheme = corePalette == null
                ? darkDynamic
                : DynamicColorScheme.fromCorePalette(
                    corePalette,
                    brightness: Brightness.dark,
                  );

            final dynamicSeed = lightScheme?.primary ?? darkScheme?.primary;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final next = DynamicColorStatus(
                available: dynamicSeed != null,
                seed: dynamicSeed,
              );
              final current = ref.read(dynamicColorStatusProvider);
              if (current.available != next.available ||
                  current.seed?.toARGB32() != next.seed?.toARGB32()) {
                ref.read(dynamicColorStatusProvider.notifier).state = next;
              }
            });

            // 统一圆角：全局生效，任何页面的圆角矩形都用同一个半径。
            applyAppRectRadius(settings.appCornerRadius);
            final useDynamicScheme =
                settings.useDynamicColor &&
                lightScheme != null &&
                darkScheme != null;
            final rawLightTheme = AppTheme.fromScheme(
              AppTheme.schemeFor(
                useDynamicScheme ? lightScheme.primary : settings.themeSeed,
                Brightness.light,
                settings.colorStyle,
              ),
              style: settings.colorStyle,
              cornerRadius: settings.appCornerRadius,
            );
            final rawDarkTheme = AppTheme.fromScheme(
              AppTheme.schemeFor(
                useDynamicScheme ? darkScheme.primary : settings.themeSeed,
                Brightness.dark,
                settings.colorStyle,
              ),
              style: settings.colorStyle,
              cornerRadius: settings.appCornerRadius,
            );
            // 自适应背景开启时，页面壳层改用透明底，让根部的播放页背景透出；
            // 顶部悬浮标题/导航栏在遮罩组件里补半透明底色保证文字可读。
            final adaptiveBackground =
                settings.adaptiveBackgroundMode != AdaptiveBackgroundMode.off;
            ThemeData withAdaptiveBackground(ThemeData theme) {
              if (!adaptiveBackground) return theme;
              return theme.copyWith(
                scaffoldBackgroundColor: Colors.transparent,
                appBarTheme: theme.appBarTheme.copyWith(
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  scrolledUnderElevation: 0,
                ),
              );
            }

            final glassButtons =
                settings.liquidGlassMode != LiquidGlassMode.none;
            final lightTheme = withAdaptiveBackground(
              glassButtons
                  ? withAppLiquidGlassButtons(rawLightTheme)
                  : rawLightTheme,
            );
            final darkTheme = withAdaptiveBackground(
              glassButtons
                  ? withAppLiquidGlassButtons(rawDarkTheme)
                  : rawDarkTheme,
            );
            final isDark = switch (themeMode) {
              ThemeMode.light => false,
              ThemeMode.dark => true,
              ThemeMode.system =>
                MediaQuery.platformBrightnessOf(context) == Brightness.dark,
            };
            _logColorSchemeOnce(
              useDynamicScheme ? (isDark ? darkScheme : lightScheme) : null,
              fromCorePalette: corePalette != null,
            );
            final overlayIsDark = isDark;
            final overlayStyle = SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarDividerColor: Colors.transparent,
              systemStatusBarContrastEnforced: false,
              systemNavigationBarContrastEnforced: false,
              statusBarIconBrightness: overlayIsDark
                  ? Brightness.light
                  : Brightness.dark,
              statusBarBrightness: overlayIsDark
                  ? Brightness.dark
                  : Brightness.light,
              systemNavigationBarIconBrightness: overlayIsDark
                  ? Brightness.light
                  : Brightness.dark,
            );

            return MaterialApp.router(
              title: '栖弦·G',
              // 全应用统一不显示滚动条。
              scrollBehavior: const PrismNoScrollbarBehavior(),
              localizationsDelegates: const [PrismChineseStrings.delegate],
              debugShowCheckedModeBanner: false,
              themeAnimationDuration: Duration.zero,
              themeAnimationCurve: AppMotion.emphasized,
              themeMode: themeMode,
              theme: lightTheme,
              darkTheme: darkTheme,
              routerConfig: appRouter,
              builder: (context, child) {
                // Route-specific regions (such as artwork headers) override
                // this baseline only while they are visible in the layer tree.
                // 设备类型下发：遥控器焦点能力只在电视情景启用。
                final deviceKind = resolveDeviceKind(
                  context,
                  ref.watch(nativeDeviceKindProvider),
                );
                // 电视系统的「动画缩放」常被设为 0，Flutter 会因此上报
                // disableAnimations=true，导致全应用（歌词、转场、封面、
                // 菜单等）的动画都被跳到终态。电视端统一关闭该标记，保证
                // 软件内所有动画都完整显示；手机/平板仍尊重系统设置。
                //
                // 全局字体缩放：四级界面字号（10/14/18/22）通过 textScaler
                // 按设置比例缩放；歌词与启动页在各自子树里关闭该缩放。
                final inheritedMedia = MediaQuery.maybeOf(context);
                final tvDisableAnimations =
                    deviceKind == DeviceKind.tv &&
                    inheritedMedia != null &&
                    (inheritedMedia.disableAnimations ||
                        inheritedMedia.accessibleNavigation);
                final tvMedia = inheritedMedia?.copyWith(
                  disableAnimations: tvDisableAnimations
                      ? false
                      : inheritedMedia.disableAnimations,
                  accessibleNavigation: tvDisableAnimations
                      ? false
                      : inheritedMedia.accessibleNavigation,
                  textScaler: TextScaler.linear(
                    normalizeAppFontScale(settings.fontScale),
                  ),
                );
                final scoped = DeviceKindScope(
                  kind: deviceKind,
                  child: AppFocusScope(
                    child: AnnotatedRegion<SystemUiOverlayStyle>(
                      value: overlayStyle,
                      child: WideLayoutScope(
                        child: PrismEnvironment(
                          child: _AppLiquidGlassHost(
                            child: AppToastOverlay(
                              child: StartupGate(
                                skipStartupScreen: settings.skipStartupScreen,
                                onReady: _onStartupReady,
                                child: AdaptiveAppBackground(
                                  child: child ?? const SizedBox.shrink(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
                if (tvMedia == null) return scoped;
                return MediaQuery(data: tvMedia, child: scoped);
              },
            );
          },
        );
      },
    );
  }

  Future<void> _probeDeviceKind() async {
    final kind = await probeNativeDeviceKind();
    if (!mounted || kind == null) return;
    ref.read(nativeDeviceKindProvider.notifier).state = kind;
  }

  void _logColorSchemeOnce(
    ColorScheme? scheme, {
    required bool fromCorePalette,
  }) {
    if (scheme == null) return;
    final signature =
        '${scheme.brightness}:${scheme.primary.toARGB32()}:'
        '${scheme.surfaceContainerHigh.toARGB32()}:$fromCorePalette';
    if (_lastLoggedScheme == signature) return;
    _lastLoggedScheme = signature;
    AppLogger.write(
      'theme',
      'dynamic=$fromCorePalette brightness=${scheme.brightness.name} '
          'surface=${_hex(scheme.surface)} '
          'surfaceContainerHigh=${_hex(scheme.surfaceContainerHigh)} '
          'primary=${_hex(scheme.primary)} '
          'primaryContainer=${_hex(scheme.primaryContainer)}',
    );
  }

  String _hex(Color color) {
    return '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
  }
}

class _AppLiquidGlassHost extends ConsumerWidget {
  const _AppLiquidGlassHost({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(settingsProvider.select((s) => s.liquidGlassMode));
    return PrismLiquidGlassLayer(mode: mode, child: child);
  }
}
