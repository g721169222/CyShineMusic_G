import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/storage_location.dart';
import '../ui/app_corner.dart';
import '../services/saf_storage.dart';
import '../api/dio_factory.dart';
import '../models/enums.dart';
import '../../theme/app_typography.dart';
import '../../theme/adaptive_background_mode.dart';
import '../../theme/color_style.dart';
import '../../theme/liquid_glass_mode.dart';
import '../../theme/seed_palette.dart';
import 'base_url.dart';

export 'base_url.dart';

const String _kDownloadDirKey = 'download_dir';
const String _kDownloadFileNameFormatKey = 'download_file_name_format';
const String _kLocalMusicDirKey = 'local_music_dir';
const String _kLocalMusicDirsKey = 'local_music_dirs';
const String _kUseBuiltInSourceFilePickerKey =
    'use_built_in_source_file_picker';
const String _kThemeModeKey = 'theme_mode';
const String _kThemeSeedKey = 'theme_seed_argb';
const String _kThemePaletteKey = 'theme_palette';
const String _kColorStyleKey = 'theme_color_style';
const String _kLiquidGlassModeKey = 'liquid_glass_mode';
const String _kAdaptiveBackgroundModeKey = 'adaptive_background_mode';
const String _kXiaomiThemeMigratedKey = 'xiaomi_theme_migrated_v1';
const String _kAppFontScaleKey = 'app_font_scale';
const String _kUseDynamicColorKey = 'use_dynamic_color';
const String _kFlowingLightEnabledKey = 'flowing_light_enabled';
const String _kSquareAlbumCoverEnabledKey = 'square_album_cover_enabled';
const String _kLyricTranslationEnabledKey = 'lyric_translation_enabled';
const String _kImmersivePlayerEnabledKey = 'immersive_player_enabled';
const String _kLyricFontWeightKey = 'lyric_font_weight';
const String _kLyricFontSizeKey = 'lyric_font_size';
const String _kLyricFontWeightLandscapeKey = 'lyric_font_weight_landscape';
const String _kLyricFontSizeLandscapeKey = 'lyric_font_size_landscape';
const String _kDefaultsV2MigratedKey = 'defaults_v2_migrated';
const String _kCarPadModeEnabledKey = 'car_pad_mode_enabled';
const String _kCarDisplayEnabledKey = 'car_display_enabled';
const String _kCarDisplaySizeKey = 'car_display_size';
const String _kAutoPlayOnStartupKey = 'auto_play_on_startup';
const String _kProactiveNextTrackLoadKey = 'proactive_next_track_load';
const String _kSkipStartupScreenKey = 'skip_startup_screen';
const String _kStartupPageKey = 'startup_page';
const String _kNetworkAdapterModeKey = 'network_adapter_mode';
const String _kEnabledSearchSourcesKey = 'enabled_search_source_codes';
const String _kDefaultSearchSourceKey = 'default_search_source';
const String _kReplaceQueueOnSearchPlayKey = 'replace_queue_on_search_play';
const String _kInsertQueueOnSearchPlayKey = 'insert_queue_on_search_play';

/// 无操作多久后自动进入播放页；0 表示关闭。
const String _kAutoOpenPlayerSecondsKey = 'auto_open_player_seconds';
const String _kFocusCurrentSongSecondsKey = 'focus_current_song_seconds';
const String _kDiscoverySourceOrderKey = 'discovery_source_order';
const String _kPlatformButtonOnLeftKey = 'platform_button_on_left';
const String _kOnlinePlaybackQualityKey = 'online_playback_quality';
const String _kBatchDownloadQualityKey = 'batch_download_quality';
const String _kShowMiniLyricsKey = 'show_mini_lyrics';
const String _kMiniLyricFontSizeKey = 'mini_lyric_font_size';
const String _kAppCornerRadiusKey = 'app_corner_radius';
const String _kSearchVirtualKeyboardKey = 'search_virtual_keyboard';
const String _kGrooveShiftEnabledKey = 'groove_shift_enabled';
const String _kAllowMixWithOthersKey = 'allow_mix_with_others';
const String _kBluetoothLyricEnabledKey = 'bluetooth_lyric_enabled';
const String _kBluetoothFullLyricEnabledKey = 'bluetooth_full_lyric_enabled';
const String _kBluetoothLyricNoticeSeenKey = 'bluetooth_lyric_notice_seen';
const String _kLyricLevelsMigratedKey = 'lyric_levels_v1_migrated';
const String _kDebugModeKey = 'debug_mode';
const String _kLegacyBaseUrlKey = 'base_url';

const kLyricFontWeightMin = 100.0;
const kLyricFontWeightMax = 1000.0;
const kLyricFontWeightDefault = 400.0;
const kLyricFontSizeMin = 16.0;
const kLyricFontSizeMax = 56.0;
const kLyricFontSizeDefault = 32.0;

/// 竖屏播放页专辑图下方迷你歌词的字号（独立于歌词正文字号）。
const kMiniLyricFontSizeMin = 14.0;
const kMiniLyricFontSizeMax = 30.0;
const kMiniLyricFontSizeDefault = 20.0;

double normalizeLyricFontWeight(double value) =>
    (value.clamp(kLyricFontWeightMin, kLyricFontWeightMax) / 100)
        .roundToDouble() *
    100;

double normalizeLyricFontSize(double value) =>
    value.clamp(kLyricFontSizeMin, kLyricFontSizeMax).roundToDouble();

double normalizeMiniLyricFontSize(double value) =>
    value.clamp(kMiniLyricFontSizeMin, kMiniLyricFontSizeMax).roundToDouble();

/// 「自动进入播放器」可选秒数：关闭 / 5 / 8 / 10 秒。
const List<int> kAutoOpenPlayerSecondsOptions = <int>[0, 5, 8, 10];

/// 「定位当前音乐」可选秒数：关闭 / 3 / 5 秒。
const List<int> kFocusCurrentSongSecondsOptions = <int>[0, 3, 5];

int _nearestOption(int value, List<int> options) {
  var best = options.first;
  var bestDistance = (value - best).abs();
  for (final option in options.skip(1)) {
    final distance = (value - option).abs();
    if (distance < bestDistance) {
      best = option;
      bestDistance = distance;
    }
  }
  return best;
}

int normalizeAutoOpenPlayerSeconds(int value) =>
    _nearestOption(value, kAutoOpenPlayerSecondsOptions);

int normalizeFocusCurrentSongSeconds(int value) =>
    _nearestOption(value, kFocusCurrentSongSecondsOptions);

/// 点击搜索单曲时的行为。
enum SearchPlayMode {
  /// 只播放这一首，其它歌曲留在队列里。
  playSingle,

  /// 播放并替换整个播放列表。
  replaceQueue,

  /// 插入到当前播放的歌单内（当前歌曲之后），播完继续原顺序。
  insertToQueue,
}

@immutable
class AppSettings {
  const AppSettings({
    required this.downloadDir,
    this.downloadFileNameFormat = DownloadFileNameFormat.artistTitle,
    required this.localMusicDirs,
    this.useBuiltInSourceFilePicker = false,
    required this.themeMode,
    required this.themeSeed,
    this.themePalette = SeedPalette.defaultColors,
    required this.colorStyle,
    this.liquidGlassMode = LiquidGlassMode.none,
    this.adaptiveBackgroundMode = AdaptiveBackgroundMode.off,
    this.fontScale = kAppFontScaleDefault,
    required this.useDynamicColor,
    required this.flowingLightEnabled,
    this.squareAlbumCoverEnabled = true,
    this.lyricTranslationEnabled = true,
    this.immersivePlayerEnabled = false,
    this.lyricFontWeight = kLyricFontWeightDefault,
    this.lyricFontSize = kLyricFontSizeDefault,
    this.lyricFontWeightLandscape,
    this.lyricFontSizeLandscape,
    this.miniLyricFontSize = kMiniLyricFontSizeDefault,
    this.appCornerRadius = kAppRectRadiusDefault,
    required this.carPadModeEnabled,
    this.carDisplayEnabled = false,
    this.carDisplaySize = 1.0,
    this.autoPlayOnStartup = false,
    this.proactiveNextTrackLoad = false,
    this.skipStartupScreen = true,
    this.startupPage = AppStartupPage.discovery,
    required this.networkAdapterMode,
    required this.enabledSearchSources,
    this.defaultSearchSource = MusicSource.all,
    this.replaceQueueOnSearchPlay = false,
    this.insertQueueOnSearchPlay = true,
    this.autoOpenPlayerSeconds = 0,
    this.focusCurrentSongSeconds = 0,
    required this.discoverySourceOrder,
    this.platformButtonOnLeft = false,
    required this.onlinePlaybackQuality,
    required this.batchDownloadQuality,
    required this.showMiniLyrics,
    this.grooveShiftEnabled = false,
    this.searchVirtualKeyboard,
    required this.allowMixWithOthers,
    required this.bluetoothLyricEnabled,
    required this.bluetoothFullLyricEnabled,
    required this.bluetoothLyricNoticeSeen,
    required this.debugMode,
  });

  final String downloadDir;
  final DownloadFileNameFormat downloadFileNameFormat;
  final List<String> localMusicDirs;
  String get localMusicDir => localMusicDirs.first;
  final bool useBuiltInSourceFilePicker;
  final ThemeMode themeMode;
  final Color themeSeed;
  final List<int> themePalette;
  final AppColorStyle colorStyle;

  /// 「按钮风格」：关闭沿用最新版按钮背景，标准和增强使用液态玻璃方案。
  final LiquidGlassMode liquidGlassMode;

  /// 「自适应背景」：关闭 / 标准（播放页静态背景）/ 动态（播放页动态流光背景）。
  final AdaptiveBackgroundMode adaptiveBackgroundMode;

  /// 全应用界面四级字号（10/14/18/22）的缩放比例，默认 1.0（标准）。
  final double fontScale;
  final bool useDynamicColor;

  /// Whether the regular player backdrop animates its extracted colors.
  final bool flowingLightEnabled;
  final bool squareAlbumCoverEnabled;

  /// 播放页歌词是否显示翻译/罗马音（入口在播放界面设置里）。
  final bool lyricTranslationEnabled;
  final bool immersivePlayerEnabled;
  final double lyricFontWeight;
  final double lyricFontSize;

  /// 横屏歌词字号（竖屏用 [lyricFontWeight]/[lyricFontSize]）。
  final double? lyricFontWeightLandscape;
  final double? lyricFontSizeLandscape;

  /// 竖屏播放页迷你歌词字号。
  final double miniLyricFontSize;

  /// 全应用圆角矩形的圆角尺寸（10 / 15 / 20 / 25，默认 15）。
  final double appCornerRadius;

  double get effectiveLyricFontWeightLandscape =>
      lyricFontWeightLandscape ?? lyricFontWeight;

  double get effectiveLyricFontSizeLandscape =>
      lyricFontSizeLandscape ?? lyricFontSize;

  /// 按屏幕方向取歌词字体粗细。
  double lyricFontWeightFor(Orientation orientation) =>
      orientation == Orientation.landscape
      ? effectiveLyricFontWeightLandscape
      : lyricFontWeight;

  /// 按屏幕方向取歌词字体大小。
  double lyricFontSizeFor(Orientation orientation) =>
      orientation == Orientation.landscape
      ? effectiveLyricFontSizeLandscape
      : lyricFontSize;

  /// Uses the split album-and-lyrics player layout on car displays and pads.
  /// This is deliberately manual so ordinary large screens retain phone UI.
  final bool carPadModeEnabled;

  /// Device-local car adaptation, independent of the existing Pad preference.
  /// Deliberately excluded from appearance sync to other devices.
  final bool carDisplayEnabled;
  final double carDisplaySize;
  final bool autoPlayOnStartup;

  /// 在线音乐播到一半时主动把下一首准备好，切歌时不用等缓冲。
  final bool proactiveNextTrackLoad;
  final bool skipStartupScreen;

  /// 启动后默认进入并初始化焦点的页面（发现/歌曲/设置）。
  final AppStartupPage startupPage;
  final NetworkAdapterMode networkAdapterMode;
  final Set<MusicSource> enabledSearchSources;
  final MusicSource defaultSearchSource;

  MusicSource effectiveDefaultSearchSource(Set<MusicSource> availableSources) =>
      availableSources.contains(defaultSearchSource)
      ? defaultSearchSource
      : MusicSource.all;

  /// Applies to song search results in discovery, libraries and collections.
  final bool replaceQueueOnSearchPlay;

  /// 点击搜索单曲时插入到当前播放歌单（当前歌曲之后）再播放。
  final bool insertQueueOnSearchPlay;

  /// 点击搜索单曲时的实际行为。
  SearchPlayMode get searchPlayMode {
    if (replaceQueueOnSearchPlay) return SearchPlayMode.replaceQueue;
    if (insertQueueOnSearchPlay) return SearchPlayMode.insertToQueue;
    return SearchPlayMode.playSingle;
  }

  /// 无操作多少秒后自动跳到播放页；0 关闭。
  final int autoOpenPlayerSeconds;

  /// 歌单页无操作多少秒后自动把当前播放歌曲滚到屏幕上下居中；0 关闭。
  final int focusCurrentSongSeconds;
  final List<MusicSource> discoverySourceOrder;
  final bool platformButtonOnLeft;
  final OnlinePlaybackQuality onlinePlaybackQuality;
  final OnlinePlaybackQuality batchDownloadQuality;
  final bool showMiniLyrics;

  /// Whether playback should avoid taking exclusive audio focus so other apps
  /// can continue playing at the same time.
  final bool grooveShiftEnabled;

  /// 搜索页虚拟键盘开关：null = 跟随设备（电视默认开启，手机/平板默认关闭）。
  final bool? searchVirtualKeyboard;
  final bool allowMixWithOthers;
  final bool bluetoothLyricEnabled;
  final bool bluetoothFullLyricEnabled;
  final bool bluetoothLyricNoticeSeen;
  final bool debugMode;

  ({bool flowingLight, bool immersive}) _resolvePlayerEffects({
    bool? flowingLight,
    bool? immersive,
  }) {
    // An explicit choice replaces the current effect. If a legacy backup
    // enables both, keep immersive, which already took precedence on screen.
    final useImmersive =
        immersive ?? (immersivePlayerEnabled && flowingLight != true);
    return (
      flowingLight: !useImmersive && (flowingLight ?? flowingLightEnabled),
      immersive: useImmersive,
    );
  }

  AppSettings copyWith({
    String? downloadDir,
    DownloadFileNameFormat? downloadFileNameFormat,
    String? localMusicDir,
    List<String>? localMusicDirs,
    bool? useBuiltInSourceFilePicker,
    ThemeMode? themeMode,
    Color? themeSeed,
    List<int>? themePalette,
    AppColorStyle? colorStyle,
    LiquidGlassMode? liquidGlassMode,
    AdaptiveBackgroundMode? adaptiveBackgroundMode,
    double? fontScale,
    bool? useDynamicColor,
    bool? flowingLightEnabled,
    bool? squareAlbumCoverEnabled,
    bool? lyricTranslationEnabled,
    bool? immersivePlayerEnabled,
    double? lyricFontWeight,
    double? lyricFontSize,
    double? lyricFontWeightLandscape,
    double? lyricFontSizeLandscape,
    double? miniLyricFontSize,
    double? appCornerRadius,
    bool? carPadModeEnabled,
    bool? carDisplayEnabled,
    double? carDisplaySize,
    bool? autoPlayOnStartup,
    bool? proactiveNextTrackLoad,
    bool? skipStartupScreen,
    AppStartupPage? startupPage,
    NetworkAdapterMode? networkAdapterMode,
    Set<MusicSource>? enabledSearchSources,
    MusicSource? defaultSearchSource,
    bool? replaceQueueOnSearchPlay,
    bool? insertQueueOnSearchPlay,
    int? autoOpenPlayerSeconds,
    int? focusCurrentSongSeconds,
    List<MusicSource>? discoverySourceOrder,
    bool? platformButtonOnLeft,
    OnlinePlaybackQuality? onlinePlaybackQuality,
    OnlinePlaybackQuality? batchDownloadQuality,
    bool? showMiniLyrics,
    bool? grooveShiftEnabled,
    bool? searchVirtualKeyboard,
    bool? allowMixWithOthers,
    bool? bluetoothLyricEnabled,
    bool? bluetoothFullLyricEnabled,
    bool? bluetoothLyricNoticeSeen,
    bool? debugMode,
  }) => AppSettings(
    downloadDir: downloadDir ?? this.downloadDir,
    downloadFileNameFormat:
        downloadFileNameFormat ?? this.downloadFileNameFormat,
    localMusicDirs:
        localMusicDirs ??
        (localMusicDir != null ? [localMusicDir] : this.localMusicDirs),
    useBuiltInSourceFilePicker:
        useBuiltInSourceFilePicker ?? this.useBuiltInSourceFilePicker,
    themeMode: themeMode ?? this.themeMode,
    themeSeed: themeSeed ?? this.themeSeed,
    themePalette: themePalette ?? this.themePalette,
    colorStyle: colorStyle ?? this.colorStyle,
    liquidGlassMode: liquidGlassMode ?? this.liquidGlassMode,
    adaptiveBackgroundMode:
        adaptiveBackgroundMode ?? this.adaptiveBackgroundMode,
    fontScale: fontScale ?? this.fontScale,
    useDynamicColor: useDynamicColor ?? this.useDynamicColor,
    flowingLightEnabled: flowingLightEnabled ?? this.flowingLightEnabled,
    squareAlbumCoverEnabled:
        squareAlbumCoverEnabled ?? this.squareAlbumCoverEnabled,
    lyricTranslationEnabled:
        lyricTranslationEnabled ?? this.lyricTranslationEnabled,
    immersivePlayerEnabled:
        immersivePlayerEnabled ?? this.immersivePlayerEnabled,
    lyricFontWeight: lyricFontWeight ?? this.lyricFontWeight,
    lyricFontSize: lyricFontSize ?? this.lyricFontSize,
    lyricFontWeightLandscape:
        lyricFontWeightLandscape ?? this.lyricFontWeightLandscape,
    lyricFontSizeLandscape:
        lyricFontSizeLandscape ?? this.lyricFontSizeLandscape,
    miniLyricFontSize: miniLyricFontSize ?? this.miniLyricFontSize,
    appCornerRadius: appCornerRadius ?? this.appCornerRadius,
    carPadModeEnabled: carPadModeEnabled ?? this.carPadModeEnabled,
    carDisplayEnabled: carDisplayEnabled ?? this.carDisplayEnabled,
    carDisplaySize: carDisplaySize ?? this.carDisplaySize,
    autoPlayOnStartup: autoPlayOnStartup ?? this.autoPlayOnStartup,
    proactiveNextTrackLoad:
        proactiveNextTrackLoad ?? this.proactiveNextTrackLoad,
    skipStartupScreen: skipStartupScreen ?? this.skipStartupScreen,
    startupPage: startupPage ?? this.startupPage,
    networkAdapterMode: networkAdapterMode ?? this.networkAdapterMode,
    enabledSearchSources: enabledSearchSources ?? this.enabledSearchSources,
    defaultSearchSource: defaultSearchSource ?? this.defaultSearchSource,
    replaceQueueOnSearchPlay:
        replaceQueueOnSearchPlay ?? this.replaceQueueOnSearchPlay,
    insertQueueOnSearchPlay:
        insertQueueOnSearchPlay ?? this.insertQueueOnSearchPlay,
    autoOpenPlayerSeconds: autoOpenPlayerSeconds ?? this.autoOpenPlayerSeconds,
    focusCurrentSongSeconds:
        focusCurrentSongSeconds ?? this.focusCurrentSongSeconds,
    discoverySourceOrder: discoverySourceOrder ?? this.discoverySourceOrder,
    platformButtonOnLeft: platformButtonOnLeft ?? this.platformButtonOnLeft,
    onlinePlaybackQuality: onlinePlaybackQuality ?? this.onlinePlaybackQuality,
    batchDownloadQuality: batchDownloadQuality ?? this.batchDownloadQuality,
    showMiniLyrics: showMiniLyrics ?? this.showMiniLyrics,
    grooveShiftEnabled: grooveShiftEnabled ?? this.grooveShiftEnabled,
    searchVirtualKeyboard: searchVirtualKeyboard ?? this.searchVirtualKeyboard,
    allowMixWithOthers: allowMixWithOthers ?? this.allowMixWithOthers,
    bluetoothLyricEnabled: bluetoothLyricEnabled ?? this.bluetoothLyricEnabled,
    bluetoothFullLyricEnabled:
        bluetoothFullLyricEnabled ?? this.bluetoothFullLyricEnabled,
    bluetoothLyricNoticeSeen:
        bluetoothLyricNoticeSeen ?? this.bluetoothLyricNoticeSeen,
    debugMode: debugMode ?? this.debugMode,
  );

  static const AppSettings fallback = AppSettings(
    downloadDir: kDefaultDownloadDir,
    localMusicDirs: [kDefaultLocalMusicDir],
    themeMode: ThemeMode.system,
    themeSeed: SeedPalette.defaultSeed,
    colorStyle: AppColorStyle.fallback,
    useDynamicColor: false,
    flowingLightEnabled: true,
    carPadModeEnabled: false,
    autoPlayOnStartup: false,
    proactiveNextTrackLoad: false,
    skipStartupScreen: true,
    startupPage: AppStartupPage.discovery,
    networkAdapterMode: NetworkAdapterMode.system,
    enabledSearchSources: kDefaultEnabledSearchSources,
    replaceQueueOnSearchPlay: false,
    insertQueueOnSearchPlay: true,
    autoOpenPlayerSeconds: 0,
    focusCurrentSongSeconds: 0,
    discoverySourceOrder: kDefaultDiscoverySourceOrder,
    onlinePlaybackQuality: OnlinePlaybackQuality.high,
    batchDownloadQuality: OnlinePlaybackQuality.highest,
    showMiniLyrics: true,
    allowMixWithOthers: false,
    bluetoothLyricEnabled: false,
    bluetoothFullLyricEnabled: false,
    bluetoothLyricNoticeSeen: false,
    debugMode: false,
  );
}

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('Override sharedPreferencesProvider before runApp');
});

class SettingsNotifier extends Notifier<AppSettings> {
  late SharedPreferences _prefs;

  @override
  AppSettings build() {
    _prefs = ref.read(sharedPreferencesProvider);
    hydrateNetworkAdapterPreference(_prefs);
    SafStorage.loadLabels(_prefs);
    if (_prefs.containsKey(_kLegacyBaseUrlKey)) {
      unawaited(_prefs.remove(_kLegacyBaseUrlKey));
    }
    // 一次性迁移：
    // 1. 「方形专辑封面」改为默认开启，清掉旧版本留下的关闭状态；
    // 2. 歌词字体粗细/大小默认值从 200/28 改为 400/32，旧默认值一并升级
    //    （用户自定义过的其它数值保持不变）。
    if (!(_prefs.getBool(_kDefaultsV2MigratedKey) ?? false)) {
      unawaited(_prefs.setBool(_kDefaultsV2MigratedKey, true));
      if (_prefs.containsKey(_kSquareAlbumCoverEnabledKey)) {
        unawaited(_prefs.remove(_kSquareAlbumCoverEnabledKey));
      }
      double? legacyNumber(String key) {
        if (!_prefs.containsKey(key)) return null;
        final value = _prefs.get(key);
        return value is num ? value.toDouble() : null;
      }

      if (legacyNumber(_kLyricFontWeightKey) == 200.0) {
        unawaited(_prefs.remove(_kLyricFontWeightKey));
      }
      if (legacyNumber(_kLyricFontSizeKey) == 28.0) {
        unawaited(_prefs.remove(_kLyricFontSizeKey));
      }
      if (legacyNumber(_kLyricFontWeightLandscapeKey) == 200.0) {
        unawaited(_prefs.remove(_kLyricFontWeightLandscapeKey));
      }
      if (legacyNumber(_kLyricFontSizeLandscapeKey) == 28.0) {
        unawaited(_prefs.remove(_kLyricFontSizeLandscapeKey));
      }
    }
    // 歌词字号/粗细从滑条改成五档选项后，默认档位统一为「标准」：
    // 一次性清掉旧的滑条数值（含横屏），新选项从标准（32 号 / 400 粗）起步。
    final resetLyricLevels =
        !(_prefs.getBool(_kLyricLevelsMigratedKey) ?? false);
    if (resetLyricLevels) {
      unawaited(_prefs.setBool(_kLyricLevelsMigratedKey, true));
      for (final key in const [
        _kLyricFontWeightKey,
        _kLyricFontSizeKey,
        _kLyricFontWeightLandscapeKey,
        _kLyricFontSizeLandscapeKey,
        _kMiniLyricFontSizeKey,
      ]) {
        if (_prefs.containsKey(key)) unawaited(_prefs.remove(key));
      }
    }
    // 下载位置与本地音乐扫描目录已取消自定义入口，固定为默认目录：
    // 下载到 设备存储/Music/CyShineMusic，扫描 设备存储/Music（含下一级文件夹）。
    const downloadDir = kDefaultDownloadDir;
    var enabledSearchSources = decodeEnabledSearchSources(
      _prefs.getStringList(_kEnabledSearchSourcesKey),
    );
    final defaultSearchSource = MusicSource.fromCode(
      _prefs.getString(_kDefaultSearchSourceKey) ?? 'all',
    );
    final storedFlowingLight = _prefs.getBool(_kFlowingLightEnabledKey);
    final playerEffects = AppSettings.fallback._resolvePlayerEffects(
      flowingLight: storedFlowingLight,
      immersive: _prefs.getBool(_kImmersivePlayerEnabledKey),
    );
    if (playerEffects.immersive && storedFlowingLight != false) {
      unawaited(_prefs.setBool(_kFlowingLightEnabledKey, false));
    }
    // 从 1.1.95 起默认采用小米系统配色：老安装首次升级时一次性迁移到
    // 小米风格 + 小米蓝，之后仍可在「配色风格 / 主题色彩」里自由修改。
    final migrateXiaomiTheme =
        !(_prefs.getBool(_kXiaomiThemeMigratedKey) ?? false);
    if (migrateXiaomiTheme) {
      unawaited(_prefs.setBool(_kXiaomiThemeMigratedKey, true));
      unawaited(_prefs.setString(_kColorStyleKey, AppColorStyle.xiaomi.code));
      unawaited(_prefs.setInt(_kThemeSeedKey, kXiaomiBlue.toARGB32()));
      unawaited(_prefs.setBool(_kUseDynamicColorKey, false));
    }
    final storedThemeSeed =
        _prefs.getInt(_kThemeSeedKey) ?? SeedPalette.defaultSeed.toARGB32();
    final resolvedThemeSeed = migrateXiaomiTheme
        ? kXiaomiBlue.toARGB32()
        : storedThemeSeed;
    final resolvedColorStyle = migrateXiaomiTheme
        ? AppColorStyle.xiaomi
        : AppColorStyle.fromCode(_prefs.getString(_kColorStyleKey));
    final resolvedUseDynamicColor = migrateXiaomiTheme
        ? false
        : (_prefs.getBool(_kUseDynamicColorKey) ?? false);
    return AppSettings(
      downloadDir: downloadDir,
      downloadFileNameFormat: DownloadFileNameFormat.fromCode(
        _prefs.getString(_kDownloadFileNameFormatKey),
      ),
      localMusicDirs: const [kDefaultLocalMusicDir],
      useBuiltInSourceFilePicker:
          _prefs.getBool(_kUseBuiltInSourceFilePickerKey) ?? false,
      themeMode: _decodeThemeMode(_prefs.getString(_kThemeModeKey)),
      themeSeed: Color(resolvedThemeSeed),
      themePalette: List<int>.unmodifiable({
        ...(_prefs
                    .getStringList(_kThemePaletteKey)
                    ?.map(int.tryParse)
                    .whereType<int>() ??
                SeedPalette.defaultColors)
            .where((color) => color >= 0 && color <= 0xFFFFFFFF),
        if (!_prefs.containsKey(_kThemePaletteKey) &&
            _prefs.containsKey(_kThemeSeedKey))
          _prefs.getInt(_kThemeSeedKey)!,
      }),
      colorStyle: resolvedColorStyle,
      liquidGlassMode: LiquidGlassMode.fromCode(
        _prefs.getString(_kLiquidGlassModeKey),
      ),
      adaptiveBackgroundMode: AdaptiveBackgroundMode.fromCode(
        _prefs.getString(_kAdaptiveBackgroundModeKey),
      ),
      fontScale: normalizeAppFontScale(
        _prefs.getDouble(_kAppFontScaleKey) ?? kAppFontScaleDefault,
      ),
      useDynamicColor: resolvedUseDynamicColor,
      flowingLightEnabled: playerEffects.flowingLight,
      squareAlbumCoverEnabled:
          _prefs.getBool(_kSquareAlbumCoverEnabledKey) ?? true,
      lyricTranslationEnabled:
          _prefs.getBool(_kLyricTranslationEnabledKey) ?? true,
      immersivePlayerEnabled: playerEffects.immersive,
      lyricFontWeight:
          !resetLyricLevels &&
              _validLyricFontWeight(_prefs.get(_kLyricFontWeightKey))
          ? normalizeLyricFontWeight(
              (_prefs.get(_kLyricFontWeightKey) as num).toDouble(),
            )
          : kLyricFontWeightDefault,
      lyricFontWeightLandscape:
          !resetLyricLevels &&
              _validLyricFontWeight(_prefs.get(_kLyricFontWeightLandscapeKey))
          ? (_prefs.get(_kLyricFontWeightLandscapeKey) as num).toDouble()
          : null,
      lyricFontSizeLandscape:
          !resetLyricLevels &&
              _validLyricFontSize(_prefs.get(_kLyricFontSizeLandscapeKey))
          ? (_prefs.get(_kLyricFontSizeLandscapeKey) as num).toDouble()
          : null,
      lyricFontSize: _validLyricFontSize(_prefs.get(_kLyricFontSizeKey))
          ? normalizeLyricFontSize(
              (_prefs.get(_kLyricFontSizeKey) as num).toDouble(),
            )
          : kLyricFontSizeDefault,
      appCornerRadius: normalizeAppRectRadius(
        (_prefs.get(_kAppCornerRadiusKey) as num?)?.toDouble() ??
            kAppRectRadiusDefault,
      ),
      miniLyricFontSize:
          _validMiniLyricFontSize(_prefs.get(_kMiniLyricFontSizeKey))
          ? normalizeMiniLyricFontSize(
              (_prefs.get(_kMiniLyricFontSizeKey) as num).toDouble(),
            )
          : kMiniLyricFontSizeDefault,
      carPadModeEnabled: _prefs.getBool(_kCarPadModeEnabledKey) ?? false,
      carDisplayEnabled: _prefs.getBool(_kCarDisplayEnabledKey) ?? false,
      carDisplaySize: _decodeCarDisplaySize(
        _prefs.getDouble(_kCarDisplaySizeKey),
      ),
      autoPlayOnStartup: _prefs.getBool(_kAutoPlayOnStartupKey) ?? false,
      proactiveNextTrackLoad:
          _prefs.getBool(_kProactiveNextTrackLoadKey) ?? false,
      skipStartupScreen: _prefs.getBool(_kSkipStartupScreenKey) ?? true,
      startupPage: AppStartupPage.fromCode(_prefs.getString(_kStartupPageKey)),
      networkAdapterMode: NetworkAdapterPreference.current,
      enabledSearchSources: enabledSearchSources,
      defaultSearchSource:
          _canStoreDefaultSearchSource(
            defaultSearchSource,
            enabledSearchSources,
          )
          ? defaultSearchSource
          : MusicSource.all,
      replaceQueueOnSearchPlay:
          _prefs.getBool(_kReplaceQueueOnSearchPlayKey) ?? false,
      insertQueueOnSearchPlay:
          _prefs.getBool(_kInsertQueueOnSearchPlayKey) ?? true,
      autoOpenPlayerSeconds: normalizeAutoOpenPlayerSeconds(
        _prefs.getInt(_kAutoOpenPlayerSecondsKey) ?? 0,
      ),
      focusCurrentSongSeconds: normalizeFocusCurrentSongSeconds(
        _prefs.getInt(_kFocusCurrentSongSecondsKey) ?? 0,
      ),
      discoverySourceOrder: decodeDiscoverySourceOrder(
        _prefs.getStringList(_kDiscoverySourceOrderKey),
      ),
      platformButtonOnLeft: _prefs.getBool(_kPlatformButtonOnLeftKey) ?? false,
      onlinePlaybackQuality: OnlinePlaybackQuality.fromCode(
        _prefs.getString(_kOnlinePlaybackQualityKey),
        fallback: OnlinePlaybackQuality.high,
      ),
      batchDownloadQuality: OnlinePlaybackQuality.fromCode(
        _prefs.getString(_kBatchDownloadQualityKey),
      ),
      showMiniLyrics: _prefs.getBool(_kShowMiniLyricsKey) ?? true,
      grooveShiftEnabled: _prefs.getBool(_kGrooveShiftEnabledKey) ?? false,
      searchVirtualKeyboard: _prefs.getBool(_kSearchVirtualKeyboardKey),
      allowMixWithOthers: readAllowMixWithOthersPreference(_prefs),
      bluetoothLyricEnabled:
          _prefs.getBool(_kBluetoothLyricEnabledKey) ?? false,
      bluetoothFullLyricEnabled:
          _prefs.getBool(_kBluetoothFullLyricEnabledKey) ?? false,
      bluetoothLyricNoticeSeen:
          _prefs.getBool(_kBluetoothLyricNoticeSeenKey) ?? false,
      debugMode: _prefs.getBool(_kDebugModeKey) ?? false,
    );
  }

  Future<void> setDownloadDir(String value) async {
    final previousLocalPath = await SafStorage.resolveLocalPath(
      state.downloadDir,
      requireReadable: false,
    );
    final nextLocalPath = await SafStorage.resolveLocalPath(
      value,
      requireReadable: false,
    );
    final localMusicFollowsDownload =
        state.localMusicDirs.length == 1 &&
        (normalizeStorageLocation(state.localMusicDir) ==
                normalizeStorageLocation(state.downloadDir) ||
            (previousLocalPath != null &&
                normalizeStorageLocation(state.localMusicDir) ==
                    normalizeStorageLocation(previousLocalPath)));
    await _prefs.setString(_kDownloadDirKey, value);
    if (localMusicFollowsDownload && nextLocalPath != null) {
      final directories = _normalizeLocalMusicDirs([
        nextLocalPath,
      ], fallback: nextLocalPath);
      await _persistLocalMusicDirs(directories);
      state = state.copyWith(downloadDir: value, localMusicDirs: directories);
    } else {
      state = state.copyWith(downloadDir: value);
    }
  }

  Future<void> setDownloadFileNameFormat(DownloadFileNameFormat format) async {
    await _prefs.setString(_kDownloadFileNameFormatKey, format.code);
    state = state.copyWith(downloadFileNameFormat: format);
  }

  Future<void> setLocalMusicDir(String value) => setLocalMusicDirs([value]);

  Future<void> setLocalMusicDirs(List<String> values) async {
    final directories = _normalizeLocalMusicDirs(
      values,
      fallback: state.downloadDir,
    );
    await _persistLocalMusicDirs(directories);
    state = state.copyWith(localMusicDirs: directories);
  }

  Future<void> _persistLocalMusicDirs(List<String> directories) async {
    await _prefs.setStringList(_kLocalMusicDirsKey, directories);
    await _prefs.setString(_kLocalMusicDirKey, directories.first);
  }

  static List<String> _normalizeLocalMusicDirs(
    List<String> values, {
    required String fallback,
  }) {
    final directories = <String>[];
    for (final value in values) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) continue;
      final directory = normalizeStorageLocation(trimmed);
      if (directories.any((existing) => existing == directory)) {
        continue;
      }
      directories.add(directory);
    }
    if (directories.isEmpty) {
      final path = fallback.trim().isEmpty
          ? kDefaultDownloadDir
          : fallback.trim();
      directories.add(normalizeStorageLocation(path));
    }
    return List.unmodifiable(directories);
  }

  Future<void> setUseBuiltInSourceFilePicker(bool value) async {
    await _prefs.setBool(_kUseBuiltInSourceFilePickerKey, value);
    state = state.copyWith(useBuiltInSourceFilePicker: value);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _prefs.setString(_kThemeModeKey, _encodeThemeMode(mode));
  }

  Future<void> setThemeSeed(Color color) async {
    await _prefs.setInt(_kThemeSeedKey, color.toARGB32());
    state = state.copyWith(themeSeed: color);
  }

  Future<void> selectThemeColor(Color? color) async {
    if (color != null) await _prefs.setInt(_kThemeSeedKey, color.toARGB32());
    await _prefs.setBool(_kUseDynamicColorKey, color == null);
    state = state.copyWith(themeSeed: color, useDynamicColor: color == null);
  }

  Future<void> saveThemeColor(Color color, {int? replacing}) async {
    final argb = color.toARGB32();
    final palette = [...state.themePalette];
    final index = replacing == null ? -1 : palette.indexOf(replacing);
    if (index >= 0) palette.removeAt(index);
    if (!palette.contains(argb)) {
      palette.insert(index < 0 ? palette.length : index, argb);
    }
    await _prefs.setStringList(
      _kThemePaletteKey,
      palette.map((value) => value.toString()).toList(),
    );
    state = state.copyWith(themePalette: List<int>.unmodifiable(palette));
    if (replacing == null || replacing == state.themeSeed.toARGB32()) {
      await selectThemeColor(color);
    }
  }

  Future<void> deleteThemeColor(int color) async {
    final palette = state.themePalette
        .where((value) => value != color)
        .toList();
    await _prefs.setStringList(
      _kThemePaletteKey,
      palette.map((value) => value.toString()).toList(),
    );
    state = state.copyWith(themePalette: List<int>.unmodifiable(palette));
    if (state.themeSeed.toARGB32() == color) await selectThemeColor(null);
  }

  Future<void> resetThemeColors() async {
    await _prefs.remove(_kThemePaletteKey);
    state = state.copyWith(themePalette: SeedPalette.defaultColors);
    await selectThemeColor(SeedPalette.defaultSeed);
    await setColorStyle(AppColorStyle.xiaomi);
  }

  Future<void> setColorStyle(AppColorStyle style) async {
    await _prefs.setString(_kColorStyleKey, style.code);
    state = state.copyWith(colorStyle: style);
  }

  Future<void> setLiquidGlassMode(LiquidGlassMode mode) async {
    if (state.liquidGlassMode == mode) return;
    await _prefs.setString(_kLiquidGlassModeKey, mode.code);
    state = state.copyWith(liquidGlassMode: mode);
  }

  Future<void> setAdaptiveBackgroundMode(AdaptiveBackgroundMode mode) async {
    if (state.adaptiveBackgroundMode != mode) {
      await _prefs.setString(_kAdaptiveBackgroundModeKey, mode.code);
      state = state.copyWith(adaptiveBackgroundMode: mode);
    }
    // 动态自适应背景复用播放页的动态流光；选择动态时若动态流光关闭则自动开启。
    if (mode == AdaptiveBackgroundMode.dynamic && !state.flowingLightEnabled) {
      await setFlowingLightEnabled(true);
    }
  }

  Future<void> setFontScale(double scale) async {
    final next = normalizeAppFontScale(scale);
    await _prefs.setDouble(_kAppFontScaleKey, next);
    state = state.copyWith(fontScale: next);
  }

  Future<void> setUseDynamicColor(bool value) async {
    await _prefs.setBool(_kUseDynamicColorKey, value);
    state = state.copyWith(useDynamicColor: value);
  }

  Future<void> setFlowingLightEnabled(bool value) =>
      _setPlayerEffects(flowingLight: value);

  Future<void> setSquareAlbumCoverEnabled(bool value) async {
    await _prefs.setBool(_kSquareAlbumCoverEnabledKey, value);
    state = state.copyWith(squareAlbumCoverEnabled: value);
  }

  Future<void> setLyricTranslationEnabled(bool value) async {
    await _prefs.setBool(_kLyricTranslationEnabledKey, value);
    state = state.copyWith(lyricTranslationEnabled: value);
  }

  Future<void> setImmersivePlayerEnabled(bool value) =>
      _setPlayerEffects(immersive: value);

  Future<void> _setPlayerEffects({bool? flowingLight, bool? immersive}) async {
    final effects = state._resolvePlayerEffects(
      flowingLight: flowingLight,
      immersive: immersive,
    );
    final writes = [
      if (effects.flowingLight != state.flowingLightEnabled)
        _prefs.setBool(_kFlowingLightEnabledKey, effects.flowingLight),
      if (effects.immersive != state.immersivePlayerEnabled)
        _prefs.setBool(_kImmersivePlayerEnabledKey, effects.immersive),
    ];
    if (writes.isEmpty) return;
    state = state.copyWith(
      flowingLightEnabled: effects.flowingLight,
      immersivePlayerEnabled: effects.immersive,
    );
    await Future.wait(writes);
  }

  static bool _validLyricFontWeight(Object? value) =>
      value is num &&
      value.isFinite &&
      value >= kLyricFontWeightMin &&
      value <= kLyricFontWeightMax;

  static bool _validLyricFontSize(Object? value) =>
      value is num &&
      value.isFinite &&
      value >= kLyricFontSizeMin &&
      value <= kLyricFontSizeMax;

  static bool _validMiniLyricFontSize(Object? value) =>
      value is num &&
      value.isFinite &&
      value >= kMiniLyricFontSizeMin &&
      value <= kMiniLyricFontSizeMax;

  Future<void> setMiniLyricFontSize(double value) async {
    if (!_validMiniLyricFontSize(value)) {
      throw ArgumentError('迷你歌词字号超出范围');
    }
    final next = normalizeMiniLyricFontSize(value);
    if (state.miniLyricFontSize == next) return;
    await _prefs.setDouble(_kMiniLyricFontSizeKey, next);
    state = state.copyWith(miniLyricFontSize: next);
  }

  Future<void> setAppCornerRadius(double value) async {
    final next = normalizeAppRectRadius(value);
    if (state.appCornerRadius == next) return;
    await _prefs.setDouble(_kAppCornerRadiusKey, next);
    state = state.copyWith(appCornerRadius: next);
  }

  Future<void> setLyricFontStyle({
    required double weight,
    required double size,
    bool landscape = false,
  }) async {
    if (!_validLyricFontWeight(weight) || !_validLyricFontSize(size)) {
      throw ArgumentError('歌词字体粗细或大小超出范围');
    }
    final nextWeight = normalizeLyricFontWeight(weight);
    final nextSize = normalizeLyricFontSize(size);
    if (!landscape &&
        state.lyricFontWeight == nextWeight &&
        state.lyricFontSize == nextSize) {
      return;
    }
    if (landscape) {
      state = state.copyWith(
        lyricFontWeightLandscape: nextWeight,
        lyricFontSizeLandscape: nextSize,
      );
      await _prefs.setDouble(_kLyricFontWeightLandscapeKey, nextWeight);
      await _prefs.setDouble(_kLyricFontSizeLandscapeKey, nextSize);
      return;
    }
    state = state.copyWith(
      lyricFontWeight: nextWeight,
      lyricFontSize: nextSize,
    );
    await _prefs.setDouble(_kLyricFontWeightKey, nextWeight);
    await _prefs.setDouble(_kLyricFontSizeKey, nextSize);
  }

  Future<void> setCarPadModeEnabled(bool value) async {
    await _prefs.setBool(_kCarPadModeEnabledKey, value);
    state = state.copyWith(carPadModeEnabled: value);
  }

  static double _decodeCarDisplaySize(double? value) =>
      value != null && value.isFinite ? value.clamp(0.85, 1.25) : 1.0;

  Future<void> setCarDisplayEnabled(bool value) async {
    await _prefs.setBool(_kCarDisplayEnabledKey, value);
    state = state.copyWith(carDisplayEnabled: value);
  }

  Future<void> setCarDisplaySize(double value) async {
    final size = _decodeCarDisplaySize(value);
    await _prefs.setDouble(_kCarDisplaySizeKey, size);
    state = state.copyWith(carDisplaySize: size);
  }

  Future<void> setAutoPlayOnStartup(bool value) async {
    await _prefs.setBool(_kAutoPlayOnStartupKey, value);
    state = state.copyWith(autoPlayOnStartup: value);
  }

  Future<void> setProactiveNextTrackLoad(bool value) async {
    await _prefs.setBool(_kProactiveNextTrackLoadKey, value);
    state = state.copyWith(proactiveNextTrackLoad: value);
  }

  Future<void> setSkipStartupScreen(bool value) async {
    await _prefs.setBool(_kSkipStartupScreenKey, value);
    state = state.copyWith(skipStartupScreen: value);
  }

  Future<void> setStartupPage(AppStartupPage page) async {
    await _prefs.setString(_kStartupPageKey, page.code);
    state = state.copyWith(startupPage: page);
  }

  /// Exports user-facing application settings as a versioned, portable map.
  ///
  /// SettingsBackupService combines this section with music source scripts.
  /// Runtime state, logs, playlists and WebDAV secrets stay outside it.
  /// Paths are kept as part of the download and scan configuration.
  Map<String, dynamic> exportForBackup() => {
    'format': 'cyshine_music_settings',
    'version': 1,
    'settings': {
      'downloadDir': state.downloadDir,
      'downloadFileNameFormat': state.downloadFileNameFormat.code,
      'localMusicDirs': state.localMusicDirs,
      'useBuiltInSourceFilePicker': state.useBuiltInSourceFilePicker,
      'themeMode': _encodeThemeMode(state.themeMode),
      'themeSeedArgb': state.themeSeed.toARGB32(),
      'themePalette': state.themePalette,
      'colorStyle': state.colorStyle.code,
      'liquidGlassMode': state.liquidGlassMode.code,
      'adaptiveBackgroundMode': state.adaptiveBackgroundMode.code,
      'fontScale': state.fontScale,
      'useDynamicColor': state.useDynamicColor,
      'flowingLightEnabled': state.flowingLightEnabled,
      'squareAlbumCoverEnabled': state.squareAlbumCoverEnabled,
      'immersivePlayerEnabled': state.immersivePlayerEnabled,
      'lyricFontWeight': state.lyricFontWeight,
      'lyricFontSize': state.lyricFontSize,
      'miniLyricFontSize': state.miniLyricFontSize,
      'appCornerRadius': state.appCornerRadius,
      'carPadModeEnabled': state.carPadModeEnabled,
      'carDisplayEnabled': state.carDisplayEnabled,
      'carDisplaySize': state.carDisplaySize,
      'autoPlayOnStartup': state.autoPlayOnStartup,
      'proactiveNextTrackLoad': state.proactiveNextTrackLoad,
      'skipStartupScreen': state.skipStartupScreen,
      'networkAdapterMode': state.networkAdapterMode.code,
      'enabledSearchSources': [
        for (final source in state.enabledSearchSources) source.code,
      ],
      'defaultSearchSource': state.defaultSearchSource.code,
      'replaceQueueOnSearchPlay': state.replaceQueueOnSearchPlay,
      'insertQueueOnSearchPlay': state.insertQueueOnSearchPlay,
      'discoverySourceOrder': [
        for (final source in state.discoverySourceOrder) source.code,
      ],
      'platformButtonOnLeft': state.platformButtonOnLeft,
      'onlinePlaybackQuality': state.onlinePlaybackQuality.code,
      'batchDownloadQuality': state.batchDownloadQuality.code,
      'showMiniLyrics': state.showMiniLyrics,
      'grooveShiftEnabled': state.grooveShiftEnabled,
      if (state.searchVirtualKeyboard != null)
        'searchVirtualKeyboard': state.searchVirtualKeyboard,
      'allowMixWithOthers': state.allowMixWithOthers,
      'bluetoothLyricEnabled': state.bluetoothLyricEnabled,
      'bluetoothFullLyricEnabled': state.bluetoothFullLyricEnabled,
      'bluetoothLyricNoticeSeen': state.bluetoothLyricNoticeSeen,
      'debugMode': state.debugMode,
    },
  };

  /// Parses a versioned settings backup without modifying persisted state.
  /// Missing fields are retained from the current version, which keeps older
  /// backups usable when new settings are added.
  AppSettings parseBackup(Object? value) {
    if (value is! Map) throw const FormatException('配置文件格式无效');
    final root = Map<String, dynamic>.from(value);
    if (root['format'] != 'cyshine_music_settings' ||
        (root['version'] != 1 && root['version'] != 2)) {
      throw const FormatException('不支持的配置文件版本');
    }
    final rawSettings = root['settings'];
    if (rawSettings is! Map) throw const FormatException('配置内容缺失');

    final current = state;
    final json = Map<String, dynamic>.from(rawSettings);
    final downloadDir = _backupString(json, 'downloadDir', current.downloadDir);
    final localMusicDirs = json.containsKey('localMusicDirs')
        ? _backupDirectories(json['localMusicDirs'], fallback: downloadDir)
        : current.localMusicDirs;
    var enabledSearchSources = json.containsKey('enabledSearchSources')
        ? _backupSearchSources(json['enabledSearchSources'])
        : current.enabledSearchSources;
    final defaultSearchSource = json.containsKey('defaultSearchSource')
        ? _backupMusicSource(json['defaultSearchSource'], 'defaultSearchSource')
        : current.defaultSearchSource;
    if (!_canStoreDefaultSearchSource(
      defaultSearchSource,
      enabledSearchSources,
    )) {
      throw const FormatException('默认搜索平台未启用');
    }
    final discoverySourceOrder = json.containsKey('discoverySourceOrder')
        ? _backupDiscoverySourceOrder(json['discoverySourceOrder'])
        : current.discoverySourceOrder;
    final playerEffects = current._resolvePlayerEffects(
      flowingLight: json.containsKey('flowingLightEnabled')
          ? _backupBool(
              json,
              'flowingLightEnabled',
              current.flowingLightEnabled,
            )
          : null,
      immersive: json.containsKey('immersivePlayerEnabled')
          ? _backupBool(
              json,
              'immersivePlayerEnabled',
              current.immersivePlayerEnabled,
            )
          : null,
    );

    return current.copyWith(
      downloadDir: downloadDir,
      downloadFileNameFormat: json.containsKey('downloadFileNameFormat')
          ? _backupDownloadFileNameFormat(json['downloadFileNameFormat'])
          : current.downloadFileNameFormat,
      localMusicDirs: localMusicDirs,
      useBuiltInSourceFilePicker: _backupBool(
        json,
        'useBuiltInSourceFilePicker',
        current.useBuiltInSourceFilePicker,
      ),
      themeMode: _backupThemeMode(json, current.themeMode),
      themeSeed: Color(
        _backupColor(json, 'themeSeedArgb', current.themeSeed.toARGB32()),
      ),
      themePalette: _backupPalette(json, current.themePalette),
      colorStyle: _backupColorStyle(json, current.colorStyle),
      liquidGlassMode: _backupLiquidGlassMode(json, current.liquidGlassMode),
      adaptiveBackgroundMode: _backupAdaptiveBackgroundMode(
        json,
        current.adaptiveBackgroundMode,
      ),
      fontScale: _backupFontScale(json, current.fontScale),
      useDynamicColor: _backupBool(
        json,
        'useDynamicColor',
        current.useDynamicColor,
      ),
      flowingLightEnabled: playerEffects.flowingLight,
      squareAlbumCoverEnabled: _backupBool(
        json,
        'squareAlbumCoverEnabled',
        current.squareAlbumCoverEnabled,
      ),
      immersivePlayerEnabled: playerEffects.immersive,
      lyricFontWeight: _backupLyricFontWeight(json, current.lyricFontWeight),
      lyricFontSize: _backupLyricFontSize(json, current.lyricFontSize),
      miniLyricFontSize: _backupMiniLyricFontSize(
        json,
        current.miniLyricFontSize,
      ),
      appCornerRadius: _backupAppCornerRadius(json, current.appCornerRadius),
      carPadModeEnabled: _backupBool(
        json,
        'carPadModeEnabled',
        current.carPadModeEnabled,
      ),
      carDisplayEnabled: _backupBool(
        json,
        'carDisplayEnabled',
        current.carDisplayEnabled,
      ),
      carDisplaySize: _backupCarDisplaySize(json, current.carDisplaySize),
      autoPlayOnStartup: _backupBool(
        json,
        'autoPlayOnStartup',
        current.autoPlayOnStartup,
      ),
      proactiveNextTrackLoad: _backupBool(
        json,
        'proactiveNextTrackLoad',
        current.proactiveNextTrackLoad,
      ),
      skipStartupScreen: _backupBool(
        json,
        'skipStartupScreen',
        current.skipStartupScreen,
      ),
      networkAdapterMode: _backupNetworkAdapterMode(
        json,
        current.networkAdapterMode,
      ),
      enabledSearchSources: enabledSearchSources,
      defaultSearchSource: defaultSearchSource,
      replaceQueueOnSearchPlay: _backupBool(
        json,
        'replaceQueueOnSearchPlay',
        current.replaceQueueOnSearchPlay,
      ),
      insertQueueOnSearchPlay: _backupBool(
        json,
        'insertQueueOnSearchPlay',
        current.insertQueueOnSearchPlay,
      ),
      discoverySourceOrder: discoverySourceOrder,
      platformButtonOnLeft: _backupBool(
        json,
        'platformButtonOnLeft',
        current.platformButtonOnLeft,
      ),
      onlinePlaybackQuality: _backupOnlineQuality(
        json,
        'onlinePlaybackQuality',
        current.onlinePlaybackQuality,
      ),
      batchDownloadQuality: _backupOnlineQuality(
        json,
        'batchDownloadQuality',
        current.batchDownloadQuality,
      ),
      showMiniLyrics: _backupBool(
        json,
        'showMiniLyrics',
        current.showMiniLyrics,
      ),
      grooveShiftEnabled: _backupBool(
        json,
        'grooveShiftEnabled',
        current.grooveShiftEnabled,
      ),
      searchVirtualKeyboard: json.containsKey('searchVirtualKeyboard')
          ? _backupBool(
              json,
              'searchVirtualKeyboard',
              current.searchVirtualKeyboard ?? false,
            )
          : current.searchVirtualKeyboard,
      allowMixWithOthers: _backupBool(
        json,
        'allowMixWithOthers',
        current.allowMixWithOthers,
      ),
      bluetoothLyricEnabled: _backupBool(
        json,
        'bluetoothLyricEnabled',
        current.bluetoothLyricEnabled,
      ),
      bluetoothFullLyricEnabled: _backupBool(
        json,
        'bluetoothFullLyricEnabled',
        current.bluetoothFullLyricEnabled,
      ),
      bluetoothLyricNoticeSeen: _backupBool(
        json,
        'bluetoothLyricNoticeSeen',
        current.bluetoothLyricNoticeSeen,
      ),
      debugMode: _backupBool(json, 'debugMode', current.debugMode),
    );
  }

  Future<void> applyFromBackup(Object? value) async {
    final next = parseBackup(value);
    await Future.wait([
      _prefs.setString(_kDownloadDirKey, next.downloadDir),
      _prefs.setString(
        _kDownloadFileNameFormatKey,
        next.downloadFileNameFormat.code,
      ),
      _prefs.setStringList(_kLocalMusicDirsKey, next.localMusicDirs),
      _prefs.setString(_kLocalMusicDirKey, next.localMusicDir),
      _prefs.setBool(
        _kUseBuiltInSourceFilePickerKey,
        next.useBuiltInSourceFilePicker,
      ),
      _prefs.setString(_kThemeModeKey, _encodeThemeMode(next.themeMode)),
      _prefs.setInt(_kThemeSeedKey, next.themeSeed.toARGB32()),
      _prefs.setStringList(
        _kThemePaletteKey,
        next.themePalette.map((value) => value.toString()).toList(),
      ),
      _prefs.setString(_kColorStyleKey, next.colorStyle.code),
      _prefs.setString(_kLiquidGlassModeKey, next.liquidGlassMode.code),
      _prefs.setString(
        _kAdaptiveBackgroundModeKey,
        next.adaptiveBackgroundMode.code,
      ),
      _prefs.setDouble(_kAppFontScaleKey, next.fontScale),
      _prefs.setBool(_kUseDynamicColorKey, next.useDynamicColor),
      _prefs.setBool(_kFlowingLightEnabledKey, next.flowingLightEnabled),
      _prefs.setBool(_kImmersivePlayerEnabledKey, next.immersivePlayerEnabled),
      _prefs.setBool(
        _kSquareAlbumCoverEnabledKey,
        next.squareAlbumCoverEnabled,
      ),
      _prefs.setDouble(_kLyricFontWeightKey, next.lyricFontWeight),
      _prefs.setDouble(_kLyricFontSizeKey, next.lyricFontSize),
      _prefs.setDouble(_kMiniLyricFontSizeKey, next.miniLyricFontSize),
      _prefs.setDouble(_kAppCornerRadiusKey, next.appCornerRadius),
      if (next.lyricFontWeightLandscape != null)
        _prefs.setDouble(
          _kLyricFontWeightLandscapeKey,
          next.lyricFontWeightLandscape!,
        ),
      if (next.lyricFontSizeLandscape != null)
        _prefs.setDouble(
          _kLyricFontSizeLandscapeKey,
          next.lyricFontSizeLandscape!,
        ),
      _prefs.setBool(_kCarPadModeEnabledKey, next.carPadModeEnabled),
      _prefs.setBool(_kCarDisplayEnabledKey, next.carDisplayEnabled),
      _prefs.setDouble(_kCarDisplaySizeKey, next.carDisplaySize),
      _prefs.setBool(_kAutoPlayOnStartupKey, next.autoPlayOnStartup),
      _prefs.setBool(_kProactiveNextTrackLoadKey, next.proactiveNextTrackLoad),
      _prefs.setBool(_kSkipStartupScreenKey, next.skipStartupScreen),
      _prefs.setString(_kNetworkAdapterModeKey, next.networkAdapterMode.code),
      _prefs.setStringList(_kEnabledSearchSourcesKey, [
        for (final source in next.enabledSearchSources) source.code,
      ]),
      _prefs.setString(_kDefaultSearchSourceKey, next.defaultSearchSource.code),
      _prefs.setBool(
        _kReplaceQueueOnSearchPlayKey,
        next.replaceQueueOnSearchPlay,
      ),
      _prefs.setBool(
        _kInsertQueueOnSearchPlayKey,
        next.insertQueueOnSearchPlay,
      ),
      _prefs.setStringList(_kDiscoverySourceOrderKey, [
        for (final source in next.discoverySourceOrder) source.code,
      ]),
      _prefs.setBool(_kPlatformButtonOnLeftKey, next.platformButtonOnLeft),
      _prefs.setString(
        _kOnlinePlaybackQualityKey,
        next.onlinePlaybackQuality.code,
      ),
      _prefs.setString(
        _kBatchDownloadQualityKey,
        next.batchDownloadQuality.code,
      ),
      _prefs.setBool(_kShowMiniLyricsKey, next.showMiniLyrics),
      _prefs.setBool(_kGrooveShiftEnabledKey, next.grooveShiftEnabled),
      if (next.searchVirtualKeyboard case final virtualKeyboard?)
        _prefs.setBool(_kSearchVirtualKeyboardKey, virtualKeyboard),
      _prefs.setBool(_kAllowMixWithOthersKey, next.allowMixWithOthers),
      _prefs.setBool(_kBluetoothLyricEnabledKey, next.bluetoothLyricEnabled),
      _prefs.setBool(
        _kBluetoothFullLyricEnabledKey,
        next.bluetoothFullLyricEnabled,
      ),
      _prefs.setBool(
        _kBluetoothLyricNoticeSeenKey,
        next.bluetoothLyricNoticeSeen,
      ),
      _prefs.setBool(_kDebugModeKey, next.debugMode),
    ]);
    NetworkAdapterPreference.current = next.networkAdapterMode;
    state = next;
  }

  static String _backupString(
    Map<String, dynamic> json,
    String key,
    String current,
  ) {
    if (!json.containsKey(key)) return current;
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('配置字段 $key 无效');
    }
    return value.trim();
  }

  static bool _backupBool(Map<String, dynamic> json, String key, bool current) {
    if (!json.containsKey(key)) return current;
    final value = json[key];
    if (value is! bool) throw FormatException('配置字段 $key 无效');
    return value;
  }

  static int _backupColor(Map<String, dynamic> json, String key, int current) {
    if (!json.containsKey(key)) return current;
    final value = json[key];
    if (value is! int || value < 0 || value > 0xFFFFFFFF) {
      throw FormatException('配置字段 $key 无效');
    }
    return value;
  }

  static List<int> _backupPalette(
    Map<String, dynamic> json,
    List<int> current,
  ) {
    if (!json.containsKey('themePalette')) return current;
    final value = json['themePalette'];
    if (value is! List ||
        value.any(
          (color) => color is! int || color < 0 || color > 0xFFFFFFFF,
        )) {
      throw const FormatException('配置字段 themePalette 无效');
    }
    return List<int>.unmodifiable(value.cast<int>());
  }

  static List<String> _backupDirectories(
    Object? value, {
    required String fallback,
  }) {
    if (value is! List || value.any((path) => path is! String)) {
      throw const FormatException('配置字段 localMusicDirs 无效');
    }
    return _normalizeLocalMusicDirs(value.cast<String>(), fallback: fallback);
  }

  static Set<MusicSource> _backupSearchSources(Object? value) {
    if (value is! List || value.any((code) => code is! String)) {
      throw const FormatException('配置字段 enabledSearchSources 无效');
    }
    final sources = <MusicSource>{};
    for (final code in value.cast<String>()) {
      final source = MusicSource.tryFromCode(code);
      if (source == null || !kManageableSearchSources.contains(source)) {
        throw const FormatException('配置字段 enabledSearchSources 无效');
      }
      sources.add(source);
    }
    if (sources.isEmpty) {
      throw const FormatException('配置至少需要启用一个搜索源');
    }
    return Set<MusicSource>.unmodifiable({
      for (final source in kManageableSearchSources)
        if (sources.contains(source)) source,
    });
  }

  static MusicSource _backupMusicSource(Object? value, String key) {
    if (value is! String) throw FormatException('配置字段 $key 无效');
    final source = MusicSource.tryFromCode(value);
    if (source == null) throw FormatException('配置字段 $key 无效');
    return source;
  }

  static List<MusicSource> _backupDiscoverySourceOrder(Object? value) {
    if (value is! List || value.any((code) => code is! String)) {
      throw const FormatException('配置字段 discoverySourceOrder 无效');
    }
    final sources = <MusicSource>[];
    for (final code in value.cast<String>()) {
      final source = MusicSource.tryFromCode(code);
      if (source == null || !kDefaultDiscoverySourceOrder.contains(source)) {
        throw const FormatException('配置字段 discoverySourceOrder 无效');
      }
      sources.add(source);
    }
    return normalizeDiscoverySourceOrder(sources);
  }

  static DownloadFileNameFormat _backupDownloadFileNameFormat(Object? value) {
    if (value is! String) {
      throw const FormatException('配置字段 downloadFileNameFormat 无效');
    }
    for (final format in DownloadFileNameFormat.values) {
      if (format.code == value) return format;
    }
    throw const FormatException('配置字段 downloadFileNameFormat 无效');
  }

  static ThemeMode _backupThemeMode(
    Map<String, dynamic> json,
    ThemeMode current,
  ) {
    if (!json.containsKey('themeMode')) return current;
    final value = json['themeMode'];
    if (value is! String ||
        !const {'system', 'light', 'dark'}.contains(value)) {
      throw const FormatException('配置字段 themeMode 无效');
    }
    return _decodeThemeMode(value);
  }

  static AppColorStyle _backupColorStyle(
    Map<String, dynamic> json,
    AppColorStyle current,
  ) {
    if (!json.containsKey('colorStyle')) return current;
    final value = json['colorStyle'];
    if (value is! String || !AppColorStyle.isKnownCode(value)) {
      throw const FormatException('配置字段 colorStyle 无效');
    }
    return AppColorStyle.fromCode(value);
  }

  static double _backupNumber(
    Map<String, dynamic> json,
    String key,
    double current,
  ) {
    if (!json.containsKey(key)) return current;
    final value = json[key];
    if (value is! num || !value.isFinite) {
      throw FormatException('配置字段 $key 无效');
    }
    return value.toDouble();
  }

  static double _backupLyricFontWeight(
    Map<String, dynamic> json,
    double current,
  ) {
    final value = _backupNumber(json, 'lyricFontWeight', current);
    if (!_validLyricFontWeight(value)) {
      throw const FormatException('配置字段 lyricFontWeight 无效');
    }
    return normalizeLyricFontWeight(value);
  }

  static double _backupLyricFontSize(
    Map<String, dynamic> json,
    double current,
  ) {
    final value = _backupNumber(json, 'lyricFontSize', current);
    if (!_validLyricFontSize(value)) {
      throw const FormatException('配置字段 lyricFontSize 无效');
    }
    return normalizeLyricFontSize(value);
  }

  static double _backupAppCornerRadius(
    Map<String, dynamic> json,
    double current,
  ) {
    final value = _backupNumber(json, 'appCornerRadius', current);
    return normalizeAppRectRadius(value);
  }

  static double _backupMiniLyricFontSize(
    Map<String, dynamic> json,
    double current,
  ) {
    final value = _backupNumber(json, 'miniLyricFontSize', current);
    if (!_validMiniLyricFontSize(value)) {
      throw const FormatException('配置字段 miniLyricFontSize 无效');
    }
    return normalizeMiniLyricFontSize(value);
  }

  static double _backupCarDisplaySize(
    Map<String, dynamic> json,
    double current,
  ) {
    final value = _backupNumber(json, 'carDisplaySize', current);
    if (value < 0.85 || value > 1.25) {
      throw const FormatException('配置字段 carDisplaySize 无效');
    }
    return value;
  }

  static LiquidGlassMode _backupLiquidGlassMode(
    Map<String, dynamic> json,
    LiquidGlassMode current,
  ) {
    if (!json.containsKey('liquidGlassMode')) return current;
    final value = json['liquidGlassMode'];
    if (value is! String ||
        !LiquidGlassMode.values.any((mode) => mode.code == value)) {
      throw const FormatException('配置字段 liquidGlassMode 无效');
    }
    return LiquidGlassMode.fromCode(value, fallback: current);
  }

  static AdaptiveBackgroundMode _backupAdaptiveBackgroundMode(
    Map<String, dynamic> json,
    AdaptiveBackgroundMode current,
  ) {
    if (!json.containsKey('adaptiveBackgroundMode')) return current;
    final value = json['adaptiveBackgroundMode'];
    if (value is! String ||
        !AdaptiveBackgroundMode.values.any((mode) => mode.code == value)) {
      throw const FormatException('配置字段 adaptiveBackgroundMode 无效');
    }
    return AdaptiveBackgroundMode.fromCode(value, fallback: current);
  }

  static double _backupFontScale(Map<String, dynamic> json, double current) {
    if (!json.containsKey('fontScale')) return current;
    final value = json['fontScale'];
    if (value is! num || !value.isFinite || value <= 0) {
      throw const FormatException('配置字段 fontScale 无效');
    }
    return normalizeAppFontScale(value.toDouble());
  }

  static NetworkAdapterMode _backupNetworkAdapterMode(
    Map<String, dynamic> json,
    NetworkAdapterMode current,
  ) {
    if (!json.containsKey('networkAdapterMode')) return current;
    final value = json['networkAdapterMode'];
    if (value is! String ||
        !NetworkAdapterMode.values.any((mode) => mode.code == value)) {
      throw const FormatException('配置字段 networkAdapterMode 无效');
    }
    return NetworkAdapterMode.fromCode(value);
  }

  static OnlinePlaybackQuality _backupOnlineQuality(
    Map<String, dynamic> json,
    String key,
    OnlinePlaybackQuality current,
  ) {
    if (!json.containsKey(key)) return current;
    final value = json[key];
    if (value is! String ||
        !OnlinePlaybackQuality.values.any((quality) => quality.code == value)) {
      throw FormatException('配置字段 $key 无效');
    }
    return OnlinePlaybackQuality.fromCode(value);
  }

  Map<String, dynamic> exportAppearanceForSync() => {
    'themeMode': _encodeThemeMode(state.themeMode),
    'themeSeedArgb': state.themeSeed.toARGB32(),
    'themePalette': state.themePalette,
    'colorStyle': state.colorStyle.code,
    'liquidGlassMode': state.liquidGlassMode.code,
    'adaptiveBackgroundMode': state.adaptiveBackgroundMode.code,
    'fontScale': state.fontScale,
    'useDynamicColor': state.useDynamicColor,
    'flowingLightEnabled': state.flowingLightEnabled,
    'squareAlbumCoverEnabled': state.squareAlbumCoverEnabled,
    'immersivePlayerEnabled': state.immersivePlayerEnabled,
    'lyricFontWeight': state.lyricFontWeight,
    'lyricFontSize': state.lyricFontSize,
  };

  Future<void> applyAppearanceFromSync(Object value) async {
    if (value is! Map) throw const FormatException('云端外观设置格式无效');
    final json = Map<String, dynamic>.from(value);
    final rawMode = json['themeMode'];
    final rawSeed = json['themeSeedArgb'];
    final rawDynamic = json['useDynamicColor'];
    if (rawMode is! String ||
        rawSeed is! int ||
        rawSeed < 0 ||
        rawSeed > 0xFFFFFFFF ||
        rawDynamic is! bool) {
      throw const FormatException('云端外观设置不完整');
    }
    if (!const {'system', 'light', 'dark'}.contains(rawMode)) {
      throw const FormatException('云端主题模式无效');
    }

    // colorStyle 是后加的字段：旧版本写的备份没有它，此时保留本机当前风格，
    // 而不是把它当成损坏数据。
    final rawStyle = json['colorStyle'];
    final AppColorStyle? syncedStyle;
    if (rawStyle == null) {
      syncedStyle = null;
    } else if (rawStyle is String && AppColorStyle.isKnownCode(rawStyle)) {
      syncedStyle = AppColorStyle.fromCode(rawStyle);
    } else {
      throw const FormatException('云端配色风格无效');
    }

    final rawLiquidGlass = json['liquidGlassMode'];
    final LiquidGlassMode? syncedLiquidGlass;
    if (rawLiquidGlass == null) {
      syncedLiquidGlass = null;
    } else if (rawLiquidGlass is String &&
        LiquidGlassMode.values.any((mode) => mode.code == rawLiquidGlass)) {
      syncedLiquidGlass = LiquidGlassMode.fromCode(
        rawLiquidGlass,
        fallback: state.liquidGlassMode,
      );
    } else {
      throw const FormatException('云端按钮风格设置无效');
    }

    final rawAdaptiveBackground = json['adaptiveBackgroundMode'];
    final AdaptiveBackgroundMode? syncedAdaptiveBackground;
    if (rawAdaptiveBackground == null) {
      syncedAdaptiveBackground = null;
    } else if (rawAdaptiveBackground is String &&
        AdaptiveBackgroundMode.values.any(
          (mode) => mode.code == rawAdaptiveBackground,
        )) {
      syncedAdaptiveBackground = AdaptiveBackgroundMode.fromCode(
        rawAdaptiveBackground,
        fallback: state.adaptiveBackgroundMode,
      );
    } else {
      throw const FormatException('云端自适应背景设置无效');
    }

    // fontScale 是后加字段：旧版本云端数据没有它时保留本机缩放。
    final rawFontScale = json['fontScale'];
    final double? syncedFontScale;
    if (rawFontScale == null) {
      syncedFontScale = null;
    } else if (rawFontScale is num &&
        rawFontScale.isFinite &&
        rawFontScale > 0) {
      syncedFontScale = normalizeAppFontScale(rawFontScale.toDouble());
    } else {
      throw const FormatException('云端字体缩放无效');
    }

    // flowingLightEnabled 同样是后加字段，缺失时保留本机开关。
    final rawFlowingLight = json['flowingLightEnabled'];
    final bool? syncedFlowingLight;
    if (rawFlowingLight == null) {
      syncedFlowingLight = null;
    } else if (rawFlowingLight is bool) {
      syncedFlowingLight = rawFlowingLight;
    } else {
      throw const FormatException('云端流光设置无效');
    }

    final playerEffects = state._resolvePlayerEffects(
      flowingLight: syncedFlowingLight,
      immersive: json.containsKey('immersivePlayerEnabled')
          ? _backupBool(
              json,
              'immersivePlayerEnabled',
              state.immersivePlayerEnabled,
            )
          : null,
    );
    final rawSquareCover = json['squareAlbumCoverEnabled'];
    if (json.containsKey('squareAlbumCoverEnabled') &&
        rawSquareCover is! bool) {
      throw const FormatException('云端专辑封面设置无效');
    }

    final rawPalette = json['themePalette'];
    if (rawPalette != null &&
        (rawPalette is! List ||
            rawPalette.any(
              (color) => color is! int || color < 0 || color > 0xFFFFFFFF,
            ))) {
      throw const FormatException('云端主题颜色列表无效');
    }
    final syncedPalette = List<int>.unmodifiable({
      ...(rawPalette == null
          ? state.themePalette
          : (rawPalette as List).cast<int>()),
      if (!rawDynamic) rawSeed,
    });
    // Old backups may contain customTheme. Ignore the retired editor settings.

    final rawLyricWeight = json['lyricFontWeight'];
    if (json.containsKey('lyricFontWeight') &&
        !_validLyricFontWeight(rawLyricWeight)) {
      throw const FormatException('云端歌词字体粗细无效');
    }
    final syncedLyricWeight = rawLyricWeight == null
        ? null
        : normalizeLyricFontWeight((rawLyricWeight as num).toDouble());
    final rawLyricSize = json['lyricFontSize'];
    if (json.containsKey('lyricFontSize') &&
        !_validLyricFontSize(rawLyricSize)) {
      throw const FormatException('云端歌词字体大小无效');
    }
    final syncedLyricSize = rawLyricSize == null
        ? null
        : normalizeLyricFontSize((rawLyricSize as num).toDouble());
    final next = state.copyWith(
      themeMode: _decodeThemeMode(rawMode),
      themeSeed: Color(rawSeed),
      themePalette: syncedPalette,
      colorStyle: syncedStyle,
      liquidGlassMode: syncedLiquidGlass,
      adaptiveBackgroundMode: syncedAdaptiveBackground,
      fontScale: syncedFontScale,
      useDynamicColor: rawDynamic,
      flowingLightEnabled: playerEffects.flowingLight,
      squareAlbumCoverEnabled: rawSquareCover as bool?,
      immersivePlayerEnabled: playerEffects.immersive,
      lyricFontWeight: syncedLyricWeight,
      lyricFontSize: syncedLyricSize,
    );
    await _prefs.setString(_kThemeModeKey, rawMode);
    await _prefs.setInt(_kThemeSeedKey, rawSeed);
    await _prefs.setStringList(
      _kThemePaletteKey,
      syncedPalette.map((color) => color.toString()).toList(),
    );
    if (syncedStyle != null) {
      await _prefs.setString(_kColorStyleKey, syncedStyle.code);
    }
    if (syncedLiquidGlass != null) {
      await _prefs.setString(_kLiquidGlassModeKey, syncedLiquidGlass.code);
    }
    if (syncedAdaptiveBackground != null) {
      await _prefs.setString(
        _kAdaptiveBackgroundModeKey,
        syncedAdaptiveBackground.code,
      );
    }
    if (syncedFontScale != null) {
      await _prefs.setDouble(_kAppFontScaleKey, syncedFontScale);
    }
    await Future.wait([
      if (syncedFlowingLight != null ||
          next.flowingLightEnabled != state.flowingLightEnabled)
        _prefs.setBool(_kFlowingLightEnabledKey, next.flowingLightEnabled),
      if (json.containsKey('immersivePlayerEnabled') ||
          next.immersivePlayerEnabled != state.immersivePlayerEnabled)
        _prefs.setBool(
          _kImmersivePlayerEnabledKey,
          next.immersivePlayerEnabled,
        ),
    ]);
    if (rawSquareCover != null) {
      await _prefs.setBool(_kSquareAlbumCoverEnabledKey, rawSquareCover);
    }
    if (syncedLyricWeight != null) {
      await _prefs.setDouble(_kLyricFontWeightKey, syncedLyricWeight);
    }
    if (syncedLyricSize != null) {
      await _prefs.setDouble(_kLyricFontSizeKey, syncedLyricSize);
    }
    await _prefs.setBool(_kUseDynamicColorKey, rawDynamic);
    state = next;
  }

  Future<void> setNetworkAdapterMode(NetworkAdapterMode mode) async {
    NetworkAdapterPreference.current = mode;
    await _prefs.setString(_kNetworkAdapterModeKey, mode.code);
    state = state.copyWith(networkAdapterMode: mode);
  }

  Future<bool> setSearchSourceEnabled(MusicSource source, bool enabled) async {
    if (!kManageableSearchSources.contains(source)) return false;
    final next = {...state.enabledSearchSources};
    enabled ? next.add(source) : next.remove(source);
    if (next.isEmpty) return false;

    final ordered = {
      for (final candidate in kManageableSearchSources)
        if (next.contains(candidate)) candidate,
    };
    await _prefs.setStringList(
      _kEnabledSearchSourcesKey,
      ordered.map((candidate) => candidate.code).toList(growable: false),
    );
    final defaultSource =
        _canStoreDefaultSearchSource(state.defaultSearchSource, ordered)
        ? state.defaultSearchSource
        : MusicSource.all;
    if (defaultSource != state.defaultSearchSource) {
      await _prefs.setString(_kDefaultSearchSourceKey, defaultSource.code);
    }
    state = state.copyWith(
      enabledSearchSources: Set<MusicSource>.unmodifiable(ordered),
      defaultSearchSource: defaultSource,
    );
    return true;
  }

  Future<void> setDefaultSearchSource(MusicSource source) async {
    if (!_canStoreDefaultSearchSource(source, state.enabledSearchSources)) {
      return;
    }
    await _prefs.setString(_kDefaultSearchSourceKey, source.code);
    state = state.copyWith(defaultSearchSource: source);
  }

  static bool _canStoreDefaultSearchSource(
    MusicSource source,
    Set<MusicSource> enabledSources,
  ) => source == MusicSource.all || enabledSources.contains(source);

  Future<void> setDiscoverySourceOrder(Iterable<MusicSource> sources) async {
    final order = normalizeDiscoverySourceOrder(sources);
    await _prefs.setStringList(
      _kDiscoverySourceOrderKey,
      order.map((source) => source.code).toList(growable: false),
    );
    state = state.copyWith(discoverySourceOrder: order);
  }

  Future<void> setReplaceQueueOnSearchPlay(bool value) async {
    await _prefs.setBool(_kReplaceQueueOnSearchPlayKey, value);
    if (value) await _prefs.setBool(_kInsertQueueOnSearchPlayKey, false);
    state = state.copyWith(
      replaceQueueOnSearchPlay: value,
      insertQueueOnSearchPlay: value ? false : null,
    );
  }

  Future<void> setInsertQueueOnSearchPlay(bool value) async {
    await _prefs.setBool(_kInsertQueueOnSearchPlayKey, value);
    if (value) await _prefs.setBool(_kReplaceQueueOnSearchPlayKey, false);
    state = state.copyWith(
      insertQueueOnSearchPlay: value,
      replaceQueueOnSearchPlay: value ? false : null,
    );
  }

  Future<void> setAutoOpenPlayerSeconds(int seconds) async {
    final value = normalizeAutoOpenPlayerSeconds(seconds);
    await _prefs.setInt(_kAutoOpenPlayerSecondsKey, value);
    state = state.copyWith(autoOpenPlayerSeconds: value);
  }

  Future<void> setFocusCurrentSongSeconds(int seconds) async {
    final value = normalizeFocusCurrentSongSeconds(seconds);
    await _prefs.setInt(_kFocusCurrentSongSecondsKey, value);
    state = state.copyWith(focusCurrentSongSeconds: value);
  }

  Future<void> setPlatformButtonOnLeft(bool value) async {
    state = state.copyWith(platformButtonOnLeft: value);
    await _prefs.setBool(_kPlatformButtonOnLeftKey, value);
  }

  Future<void> setOnlinePlaybackQuality(OnlinePlaybackQuality quality) async {
    await _prefs.setString(_kOnlinePlaybackQualityKey, quality.code);
    state = state.copyWith(onlinePlaybackQuality: quality);
  }

  Future<void> setBatchDownloadQuality(OnlinePlaybackQuality quality) async {
    await _prefs.setString(_kBatchDownloadQualityKey, quality.code);
    state = state.copyWith(batchDownloadQuality: quality);
  }

  Future<void> setShowMiniLyrics(bool value) async {
    await _prefs.setBool(_kShowMiniLyricsKey, value);
    state = state.copyWith(showMiniLyrics: value);
  }

  Future<void> setSearchVirtualKeyboard(bool value) async {
    await _prefs.setBool(_kSearchVirtualKeyboardKey, value);
    state = state.copyWith(searchVirtualKeyboard: value);
  }

  Future<void> setGrooveShiftEnabled(bool value) async {
    await _prefs.setBool(_kGrooveShiftEnabledKey, value);
    state = state.copyWith(grooveShiftEnabled: value);
  }

  Future<void> setAllowMixWithOthers(bool value) async {
    await _prefs.setBool(_kAllowMixWithOthersKey, value);
    state = state.copyWith(allowMixWithOthers: value);
  }

  Future<void> setBluetoothLyricEnabled(bool value) async {
    await _prefs.setBool(_kBluetoothLyricEnabledKey, value);
    state = state.copyWith(bluetoothLyricEnabled: value);
  }

  Future<void> setBluetoothFullLyricEnabled(bool value) async {
    await _prefs.setBool(_kBluetoothFullLyricEnabledKey, value);
    state = state.copyWith(bluetoothFullLyricEnabled: value);
  }

  Future<void> markBluetoothLyricNoticeSeen() async {
    if (state.bluetoothLyricNoticeSeen) return;
    await _prefs.setBool(_kBluetoothLyricNoticeSeenKey, true);
    state = state.copyWith(bluetoothLyricNoticeSeen: true);
  }

  Future<void> setDebugMode(bool value) async {
    await _prefs.setBool(_kDebugModeKey, value);
    state = state.copyWith(debugMode: value);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

bool readAllowMixWithOthersPreference(SharedPreferences preferences) =>
    preferences.getBool(_kAllowMixWithOthersKey) ?? false;

String _encodeThemeMode(ThemeMode mode) {
  switch (mode) {
    case ThemeMode.system:
      return 'system';
    case ThemeMode.light:
      return 'light';
    case ThemeMode.dark:
      return 'dark';
  }
}

ThemeMode _decodeThemeMode(String? raw) {
  switch (raw) {
    case 'light':
      return ThemeMode.light;
    case 'dark':
      return ThemeMode.dark;
    default:
      return ThemeMode.system;
  }
}

void hydrateNetworkAdapterPreference(SharedPreferences prefs) {
  NetworkAdapterPreference.current = NetworkAdapterMode.fromCode(
    prefs.getString(_kNetworkAdapterModeKey),
  );
}

Set<MusicSource> decodeEnabledSearchSources(List<String>? codes) {
  if (codes == null) return kDefaultEnabledSearchSources;
  final decoded = <MusicSource>{};
  for (final code in codes) {
    final source = MusicSource.tryFromCode(code);
    if (source != null && kManageableSearchSources.contains(source)) {
      decoded.add(source);
    }
  }
  if (decoded.isEmpty) return kDefaultEnabledSearchSources;
  return Set<MusicSource>.unmodifiable({
    for (final source in kManageableSearchSources)
      if (decoded.contains(source)) source,
  });
}

const List<MusicSource> kDefaultDiscoverySourceOrder = <MusicSource>[
  MusicSource.wy,
  MusicSource.tx,
  MusicSource.kw,
  MusicSource.kg,
  MusicSource.mg,
];

List<MusicSource> decodeDiscoverySourceOrder(List<String>? codes) {
  if (codes == null) return kDefaultDiscoverySourceOrder;
  return normalizeDiscoverySourceOrder(
    codes.map(MusicSource.tryFromCode).nonNulls,
  );
}

List<MusicSource> normalizeDiscoverySourceOrder(Iterable<MusicSource> sources) {
  final order = <MusicSource>[];
  for (final source in sources) {
    if (kDefaultDiscoverySourceOrder.contains(source) &&
        !order.contains(source)) {
      order.add(source);
    }
  }
  for (final source in kDefaultDiscoverySourceOrder) {
    if (!order.contains(source)) order.add(source);
  }
  return List<MusicSource>.unmodifiable(order);
}

/// 搜索可用平台：搜索源管理已移除，所有平台都可直接搜索。
final effectiveSearchSourcesProvider = Provider<Set<MusicSource>>((ref) {
  return kManageableSearchSources.toSet();
});
