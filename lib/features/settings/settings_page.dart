import 'widgets/color_style_row.dart';
import 'widgets/settings_sheet.dart';
import 'widgets/theme_color_settings.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/app_info.dart';
import '../../core/device/device_profile.dart';
import '../../core/api/dio_factory.dart';
import '../../core/models/enums.dart';
import '../../core/services/permission_service.dart';
import '../../core/services/storage_browser_service.dart';
import '../../core/storage/settings_store.dart';
import '../../core/storage/settings_backup_service.dart';
import '../../core/ui/app_corner.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/discovery_focus.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/car_display_layout.dart';
import '../../core/ui/focusable_tap.dart';
import '../equalizer/equalizer_page.dart';
import '../music_sources/music_source_page.dart';
import '../shell/shell_bottom_area.dart';
import '../shell/shell_toolbar_visibility.dart';
import '../shell/widgets/scrolling_page_header.dart';
import 'settings_section.dart';
import 'widgets/settings_action.dart';
import 'widgets/settings_menu.dart';
import 'widgets/storage_permission_card.dart';
import 'widgets/storage_folder_picker_sheet.dart';

bool _isLandscape(BuildContext context) =>
    MediaQuery.orientationOf(context) == Orientation.landscape;

/// 一级设置页各分类格子的焦点中继名称；「主题外观」沿用既有首行名称。
String _settingsSectionRelayKey(SettingsSection section) =>
    section == SettingsSection.appearance
    ? settingsFirstRowFocusKey
    : 'settings-section-${section.name}';

/// 设置二级页返回一级页：把焦点送回刚才进入的那个设置项格子。
void _restoreSettingsSectionFocus(
  BuildContext context,
  SettingsSection section,
) {
  if (!context.mounted) return;
  if (DeviceKindScope.maybeOf(context) != DeviceKind.tv) return;
  PlayerFocusRelay.focusWhenReadyUntil(
    _settingsSectionRelayKey(section),
    maxTries: 80,
    isCancelled: () => !context.mounted,
  );
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key, this.section});

  final SettingsSection? section;

  Future<void> _editCornerRadius(
    BuildContext context,
    WidgetRef ref,
    double current,
  ) async {
    final controller = TextEditingController(text: current.round().toString());
    final value = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('圆角尺寸'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: '圆角半径（dp）',
                helperText: '范围 0 ~ 40，默认 10',
              ),
              onSubmitted: (text) {
                final parsed = double.tryParse(text.trim());
                if (parsed != null) Navigator.of(dialogContext).pop(parsed);
              },
            ),
            const SizedBox(height: 12),
            Text(
              '小于 10 的小圆角已统一为全圆胶囊，其余圆角矩形都用这里的半径。',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(
              dialogContext,
            ).pop(double.tryParse(controller.text.trim())),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    await ref
        .read(settingsProvider.notifier)
        .setAppCornerRadius(normalizeAppRectRadius(value));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 消费胶囊「设置」确认的自动聚焦标志（首个 frame 后清零）。
    // 二级/三级页面不消费：标志留给随后出现的一级设置页第一行。
    final wantsFirstFocus = settingsFirstRowRequested && section == null;
    if (wantsFirstFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        settingsFirstRowRequested = false;
      });
    }
    // 一级设置项确认进入二级页：本页第一个可聚焦行自动聚焦。
    final wantsSecondFocus =
        settingsSecondPageFocusRequested && section != null;
    if (wantsSecondFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        settingsSecondPageFocusRequested = false;
      });
    }
    final settings = ref.watch(settingsProvider);
    final baseTheme = Theme.of(context);
    final scheme = baseTheme.colorScheme;

    // 一级与二级设置页统一使用页面底色（scaffoldBackgroundColor）。
    final pageBackground = baseTheme.scaffoldBackgroundColor;
    return Theme(
      data: baseTheme.copyWith(scaffoldBackgroundColor: pageBackground),
      child: Scaffold(
        backgroundColor: pageBackground,
        body: CustomScrollView(
          key: PageStorageKey('settings-${section?.name ?? 'overview'}-scroll'),
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            const SliverToBoxAdapter(child: ScrollHeaderSpacer()),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                contentLeftPadding(context, portrait: 16),
                0,
                contentSidePadding(context, portrait: 16),
                ShellBottomArea.contentPadding(context, 118),
              ),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: CarDisplayLayout.contentConstraints(
                      context,
                      maxWidth: section == null && _isLandscape(context)
                          ? double.infinity
                          : 640,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (section == null)
                          // 一级设置页：歌单格子样式，竖屏 3 列、横屏 4 列，
                          // 格子为正方形，间距与歌单格子一致（10dp）。
                          Builder(
                            builder: (context) {
                              final columns = _isLandscape(context)
                                  ? landscapeContentColumns
                                  : 3;
                              return GridView.builder(
                                shrinkWrap: true,
                                padding: EdgeInsets.zero,
                                physics: const NeverScrollableScrollPhysics(),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      mainAxisSpacing: 10,
                                      crossAxisSpacing: 10,
                                      childAspectRatio: 1,
                                    ),
                                itemCount: SettingsSection.values.length,
                                itemBuilder: (context, index) {
                                  final category =
                                      SettingsSection.values[index];
                                  return SettingsGridAction(
                                    key: ValueKey('settings-${category.name}'),
                                    icon: category.icon,
                                    title: category.title,
                                    destination: category.location,
                                    // 电视：进入设置时第一个格子自动聚焦；
                                    // relayKey 供返回/寻焦时稳定定位到对应格子。
                                    relayKey: _settingsSectionRelayKey(
                                      category,
                                    ),
                                    autofocus:
                                        wantsFirstFocus &&
                                        category ==
                                            SettingsSection.values.first,
                                    debugLabel: 'settings-first-row',
                                    onReturn: () =>
                                        _restoreSettingsSectionFocus(
                                          context,
                                          category,
                                        ),
                                  );
                                },
                              );
                            },
                          ),
                        if (section == null) ...[
                          const SizedBox(height: 10),
                          SettingsCard(
                            children: [
                              SettingsAction(
                                key: const ValueKey('app-corner-radius'),
                                icon: Icons.rounded_corner_rounded,
                                title: '圆角尺寸',
                                subtitle: '全应用圆角矩形统一使用',
                                value: '${settings.appCornerRadius.round()} dp',
                                trailing: Symbols.chevron_right,
                                onTap: () => _editCornerRadius(
                                  context,
                                  ref,
                                  settings.appCornerRadius,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (section == SettingsSection.network)
                          MusicSourcePanel(
                            claimThirdLevelFocus: false,
                            settingsGrid: true,
                            autofocusFilePicker: wantsSecondFocus,
                          ),
                        if (section == SettingsSection.playback)
                          SettingsCard(
                            back: true,
                            title: null,
                            children: [
                              // 搜索页虚拟键盘开关：电视默认开启，手机/平板默认关闭。
                              SettingsSwitchAction(
                                key: const ValueKey('virtual-keyboard-setting'),
                                icon: Icons.keyboard_alt_outlined,
                                title: '开启虚拟键盘',
                                value:
                                    settings.searchVirtualKeyboard ??
                                    (DeviceKindScope.maybeOf(context) ==
                                        DeviceKind.tv),
                                onChanged: (value) => ref
                                    .read(settingsProvider.notifier)
                                    .setSearchVirtualKeyboard(value),
                              ),
                              SettingsMenuAction(
                                key: const ValueKey('search-playback-menu'),
                                autofocus: wantsSecondFocus,
                                debugLabel: 'settings-second-first-row',
                                menuId: 'search-playback-menu',
                                icon: Icons.playlist_play_rounded,
                                title: '点击搜索单曲时',
                                options: [
                                  SettingsMenuOption(
                                    id: 'play-song',
                                    label: '播放歌曲',
                                    selected:
                                        settings.searchPlayMode ==
                                        SearchPlayMode.playSingle,
                                    onSelected: () => _setSearchPlayMode(
                                      ref,
                                      SearchPlayMode.playSingle,
                                    ),
                                  ),
                                  SettingsMenuOption(
                                    id: 'replace-queue',
                                    label: '播放歌曲并替换播放列表',
                                    selected:
                                        settings.searchPlayMode ==
                                        SearchPlayMode.replaceQueue,
                                    onSelected: () => _setSearchPlayMode(
                                      ref,
                                      SearchPlayMode.replaceQueue,
                                    ),
                                  ),
                                  SettingsMenuOption(
                                    id: 'insert-queue',
                                    label: '插入到当前播放的歌单内',
                                    selected:
                                        settings.searchPlayMode ==
                                        SearchPlayMode.insertToQueue,
                                    onSelected: () => _setSearchPlayMode(
                                      ref,
                                      SearchPlayMode.insertToQueue,
                                    ),
                                  ),
                                ],
                              ),
                              SettingsMenuAction(
                                key: const ValueKey('online-quality-menu'),
                                menuId: 'online-quality-menu',
                                icon: Icons.high_quality_rounded,
                                title: '在线播放音质',
                                options: [
                                  for (final quality
                                      in OnlinePlaybackQuality.values)
                                    SettingsMenuOption(
                                      id: quality.code,
                                      label: quality.label,
                                      selected:
                                          quality ==
                                          settings.onlinePlaybackQuality,
                                      onSelected: () =>
                                          _setOnlinePlaybackQuality(
                                            context,
                                            ref,
                                            quality,
                                          ),
                                    ),
                                ],
                              ),
                              SettingsMenuAction(
                                key: const ValueKey('auto-player-idle-menu'),
                                menuId: 'auto-player-idle-menu',
                                icon: Icons.timer_outlined,
                                title: '自动进入播放器',
                                options: [
                                  for (final seconds in const [0, 5, 8, 10, 15])
                                    SettingsMenuOption(
                                      id: '$seconds',
                                      label: seconds == 0 ? '关闭' : '$seconds 秒',
                                      selected:
                                          settings.autoOpenPlayerSeconds ==
                                          seconds,
                                      onSelected: () => ref
                                          .read(settingsProvider.notifier)
                                          .setAutoOpenPlayerSeconds(seconds),
                                    ),
                                ],
                              ),
                              SettingsMenuAction(
                                key: const ValueKey('focus-current-song-menu'),
                                menuId: 'focus-current-song-menu',
                                icon: Icons.my_location_rounded,
                                title: '定位当前音乐',
                                options: [
                                  for (final seconds in const [0, 5, 8, 10, 15])
                                    SettingsMenuOption(
                                      id: '$seconds',
                                      label: seconds == 0 ? '关闭' : '$seconds 秒',
                                      selected:
                                          settings.focusCurrentSongSeconds ==
                                          seconds,
                                      onSelected: () => ref
                                          .read(settingsProvider.notifier)
                                          .setFocusCurrentSongSeconds(seconds),
                                    ),
                                ],
                              ),
                              SettingsMenuAction(
                                key: const ValueKey('startup-page-menu'),
                                menuId: 'startup-page-menu',
                                icon: Icons.rocket_launch_rounded,
                                title: '启动后显示页',
                                subtitle: '软件打开后默认进入的页面',
                                options: [
                                  for (final page in AppStartupPage.values)
                                    SettingsMenuOption(
                                      id: page.code,
                                      label: page.label,
                                      selected: page == settings.startupPage,
                                      onSelected: () => ref
                                          .read(settingsProvider.notifier)
                                          .setStartupPage(page),
                                    ),
                                ],
                                debugLabel: 'startup-page-menu',
                              ),
                              SettingsSwitchAction(
                                key: const ValueKey(
                                  'auto-play-on-startup-setting',
                                ),
                                icon: Icons.play_circle_outline_rounded,
                                title: '启动后自动播放',
                                value: settings.autoPlayOnStartup,
                                onChanged: (value) => ref
                                    .read(settingsProvider.notifier)
                                    .setAutoPlayOnStartup(value),
                              ),
                              SettingsSwitchAction(
                                key: const ValueKey(
                                  'proactive-next-track-load-setting',
                                ),
                                icon: Icons.download_for_offline_outlined,
                                title: '主动加载下一首',
                                value: settings.proactiveNextTrackLoad,
                                onChanged: (value) => ref
                                    .read(settingsProvider.notifier)
                                    .setProactiveNextTrackLoad(value),
                              ),
                              SettingsSwitchAction(
                                key: const ValueKey('groove-shift-setting'),
                                icon: Icons.auto_awesome_rounded,
                                title: '本地音乐智能过度',
                                value: settings.grooveShiftEnabled,
                                onChanged: (value) => ref
                                    .read(settingsProvider.notifier)
                                    .setGrooveShiftEnabled(value),
                              ),
                              SettingsSwitchAction(
                                key: const ValueKey(
                                  'allow-mix-with-others-setting',
                                ),
                                icon: Icons.multitrack_audio_rounded,
                                title: '与其他APP共同播放',
                                value: settings.allowMixWithOthers,
                                onChanged: (value) => ref
                                    .read(settingsProvider.notifier)
                                    .setAllowMixWithOthers(value),
                              ),
                              SettingsSwitchAction(
                                key: const ValueKey('bluetooth-lyric-setting'),
                                icon: Icons.bluetooth_audio_rounded,
                                title: '显示蓝牙歌词',
                                value: settings.bluetoothLyricEnabled,
                                onChanged: (value) => _setBluetoothLyricEnabled(
                                  context,
                                  ref,
                                  value,
                                ),
                              ),
                              SettingsSwitchAction(
                                key: const ValueKey(
                                  'bluetooth-full-lyric-setting',
                                ),
                                icon: Icons.lyrics_rounded,
                                title: '显示完整蓝牙歌词',
                                value: settings.bluetoothFullLyricEnabled,
                                onChanged: (value) =>
                                    _setBluetoothFullLyricEnabled(
                                      context,
                                      ref,
                                      value,
                                    ),
                              ),
                            ],
                          ),
                        if (section == SettingsSection.equalizerSection) ...[
                          const SizedBox(height: 10),
                          EqualizerPanel(
                            autofocusFirst: wantsSecondFocus,
                            claimThirdLevelFocus: false,
                          ),
                        ],
                        if (section == SettingsSection.downloads)
                          // 权限、批量下载音质、文件命名方式与下载历史同在一个网格，
                          // 下载历史排在文件命名方式之后，避免中间出现空格子。
                          StoragePermissionCard(
                            back: true,
                            autofocus: wantsSecondFocus,
                            debugLabel: 'settings-second-first-row',
                            extraChildren: [
                              SettingsMenuAction(
                                key: const ValueKey(
                                  'batch-download-quality-menu',
                                ),
                                menuId: 'batch-download-quality-menu',
                                icon: Icons.download_for_offline_rounded,
                                title: '批量下载音质',
                                options: [
                                  for (final quality
                                      in OnlinePlaybackQuality.values)
                                    SettingsMenuOption(
                                      id: quality.code,
                                      label: quality.label,
                                      selected:
                                          quality ==
                                          settings.batchDownloadQuality,
                                      onSelected: () =>
                                          _setBatchDownloadQuality(
                                            context,
                                            ref,
                                            quality,
                                          ),
                                    ),
                                ],
                              ),
                              SettingsMenuAction(
                                key: const ValueKey('download-file-name-menu'),
                                menuId: 'download-file-name-menu',
                                icon: Icons.drive_file_rename_outline_rounded,
                                title: '文件命名方式',
                                options: [
                                  for (final format
                                      in DownloadFileNameFormat.values)
                                    SettingsMenuOption(
                                      id: format.code,
                                      label: format.label,
                                      selected:
                                          format ==
                                          settings.downloadFileNameFormat,
                                      onSelected: () => ref
                                          .read(settingsProvider.notifier)
                                          .setDownloadFileNameFormat(format),
                                    ),
                                ],
                              ),
                              SettingsAction(
                                key: const ValueKey('download-history-setting'),
                                icon: Icons.history_rounded,
                                title: '下载历史',
                                trailing: Symbols.chevron_right,
                                relayKey: 'settings-download-history-entry',
                                destination: '/settings/download-history',
                              ),
                            ],
                          ),
                        if (section == SettingsSection.appearance)
                          SettingsCard(
                            back: true,
                            title: null,
                            children: [
                              SettingsMenuAction(
                                key: const ValueKey('theme-mode-menu'),
                                menuId: 'theme-mode-menu',
                                autofocus: wantsSecondFocus,
                                debugLabel: 'settings-second-first-row',
                                applyImmediately: true,
                                showSubtitle: false,
                                icon: Icons.dark_mode_outlined,
                                title: '主题模式',
                                options: [
                                  for (final item in const {
                                    ThemeMode.system: '跟随系统',
                                    ThemeMode.light: '浅色',
                                    ThemeMode.dark: '深色',
                                  }.entries)
                                    SettingsMenuOption(
                                      id: item.key.name,
                                      label: item.value,
                                      selected: settings.themeMode == item.key,
                                      onSelected: () => ref
                                          .read(settingsProvider.notifier)
                                          .setThemeMode(item.key),
                                    ),
                                ],
                              ),
                              const ThemeColorSettings(),
                              const ColorStyleSettings(),
                            ],
                          ),
                        if (section == SettingsSection.debug)
                          SettingsCard(
                            back: true,
                            title: null,
                            children: [
                              SettingsMenuAction(
                                key: const ValueKey('network-adapter-menu'),
                                menuId: 'network-adapter-menu',
                                // 数据管理页默认焦点落在第一格「网络适配器」。
                                autofocus: wantsSecondFocus,
                                debugLabel: 'settings-second-first-row',
                                icon: Icons.cable_rounded,
                                title: '网络适配器',
                                options: [
                                  for (final mode in NetworkAdapterMode.values)
                                    SettingsMenuOption(
                                      id: mode.code,
                                      label: mode.label,
                                      selected:
                                          mode == settings.networkAdapterMode,
                                      onSelected: () => _setNetworkAdapter(
                                        context,
                                        ref,
                                        mode,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        if (section == SettingsSection.debug)
                          const SizedBox(height: 10),
                        if (section == SettingsSection.debug)
                          SettingsCard(
                            children: [
                              SettingsAction(
                                key: const ValueKey('export-settings'),
                                icon: Icons.file_upload_outlined,
                                title: '导出配置',
                                value: '包含设置和音源',
                                trailing: Symbols.chevron_right,
                                onTap: () =>
                                    unawaited(_exportSettings(context, ref)),
                              ),
                              SettingsAction(
                                key: const ValueKey('import-settings'),
                                icon: Icons.file_download_outlined,
                                title: '导入配置',
                                value: '从 JSON 文件恢复',
                                trailing: Symbols.chevron_right,
                                onTap: () =>
                                    unawaited(_importSettings(context, ref)),
                              ),
                            ],
                          ),
                        if (section == null) ...[
                          const SizedBox(height: 28),
                          Column(
                            key: const ValueKey('app-version-footer'),
                            children: [
                              Text(
                                appDisplayName,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 2,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                'v${ref.watch(appVersionNumberProvider)}',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: scheme.outline,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 2,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _setBluetoothLyricEnabled(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    if (value) await _ensureBluetoothLyricNotice(context, ref);
    if (!context.mounted) return;
    await ref.read(settingsProvider.notifier).setBluetoothLyricEnabled(value);
  }

  /// 内置文件选择器（Android）：选目录或指定后缀文件，返回所选路径。
  Future<String?> _pickWithBuiltInPicker(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    Set<String>? fileExtensions,
  }) async {
    final browser = ref.read(storageBrowserServiceProvider);
    final toolbar = ref.read(shellToolbarVisibleProvider.notifier);
    final wasToolbarVisible = ref.read(shellToolbarVisibleProvider);
    toolbar.state = false;
    try {
      final downloadDir = ref.read(settingsProvider).downloadDir;
      return await showStorageFolderPickerSheet(
        context,
        title: title,
        initialPath: Directory(downloadDir).existsSync() ? downloadDir : null,
        fileExtensions: fileExtensions,
        service: browser,
      );
    } finally {
      if (toolbar.mounted) toolbar.state = wasToolbarVisible;
    }
  }

  Future<void> _exportSettings(BuildContext context, WidgetRef ref) async {
    try {
      final browser = ref.read(storageBrowserServiceProvider);
      final useBuiltIn = browser.isSupported;
      if (useBuiltIn && !await PermissionService.hasExternalStorageWrite()) {
        if (!context.mounted) return;
        showAppToast(
          context,
          '无法导出配置，请在「权限与下载」中授予存储权限',
          type: AppToastType.warning,
        );
        return;
      }
      final backup = await ref
          .read(settingsBackupServiceProvider)
          .exportBackup();
      if (!context.mounted) return;
      final content = const JsonEncoder.withIndent('  ').convert(backup);
      final bytes = Uint8List.fromList(utf8.encode('$content\n'));
      final now = DateTime.now();
      String two(int value) => value.toString().padLeft(2, '0');
      final timestamp =
          '${two(now.year % 100)}${two(now.month)}${two(now.day)}_'
          '${two(now.hour)}${two(now.minute)}';
      final fileName = 'CyShineMusic-settings_$timestamp.json';
      if (useBuiltIn) {
        final directory = await _pickWithBuiltInPicker(
          context,
          ref,
          title: '选择导出位置',
        );
        if (directory == null || directory.isEmpty || !context.mounted) return;
        await File('$directory/$fileName').writeAsBytes(bytes, flush: true);
        if (!context.mounted) return;
        showAppToast(context, '配置和音源已导出', type: AppToastType.success);
        return;
      }
      var path = await FilePicker.platform.saveFile(
        dialogTitle: '导出应用配置',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['json'],
        bytes: Platform.isAndroid || Platform.isIOS ? bytes : null,
      );
      if (path == null || path.isEmpty || !context.mounted) return;
      // Mobile pickers have already saved the bytes through the provider.
      if (!Platform.isAndroid && !Platform.isIOS) {
        if (!path.toLowerCase().endsWith('.json')) path = '$path.json';
        await File(path).writeAsBytes(bytes, flush: true);
      }
      if (!context.mounted) return;
      showAppToast(context, '配置和音源已导出', type: AppToastType.success);
    } catch (error) {
      if (!context.mounted) return;
      showAppToast(context, '无法导出配置：$error', type: AppToastType.error);
    }
  }

  Future<void> _importSettings(BuildContext context, WidgetRef ref) async {
    try {
      final browser = ref.read(storageBrowserServiceProvider);
      final useBuiltIn = browser.isSupported;
      String content;
      if (useBuiltIn) {
        if (!await PermissionService.hasExternalStorageWrite()) {
          if (!context.mounted) return;
          showAppToast(
            context,
            '无法打开内置目录，请在「权限与下载」中授予存储权限',
            type: AppToastType.warning,
          );
          return;
        }
        if (!context.mounted) return;
        final path = await _pickWithBuiltInPicker(
          context,
          ref,
          title: '选择配置文件（.json）',
          fileExtensions: const {'json'},
        );
        if (path == null || !context.mounted) return;
        content = await File(path).readAsString();
      } else {
        final result = await FilePicker.platform.pickFiles(
          dialogTitle: '导入应用配置',
          type: FileType.custom,
          allowedExtensions: const ['json'],
          withData: true,
        );
        if (result == null || !context.mounted) return;
        final picked = result.files.single;
        content = picked.bytes != null
            ? utf8.decode(picked.bytes!)
            : await File(picked.path!).readAsString();
      }
      if (!context.mounted) return;
      final decoded = jsonDecode(content);
      if (!context.mounted) return;
      final service = ref.read(settingsBackupServiceProvider);
      final backup = service.validateBackup(decoded);
      final sources = backup['musicSources'] as Map?;
      final sourceCount = (sources?['records'] as List?)?.length;
      final confirmed = await showSettingsDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.file_download_outlined),
          title: const Text('导入应用配置？'),
          content: Text(
            sourceCount == null
                ? '将恢复应用设置。这份旧版备份不含音源，保留本机现有音源。'
                : '将恢复应用设置，并用备份中的 $sourceCount 个音源替换本机音源，'
                      '同时恢复启用状态和首选顺序。\n\n请仅导入可信备份，音源脚本可以访问网络。',
          ),
          actions: [
            TvButtonFocus(
              autofocus: true,
              debugLabel: 'settings-import-backup-cancel',
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
            ),
            TvButtonFocus(
              debugLabel: 'settings-import-backup-confirm',
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('导入'),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
      await service.importBackup(backup);
      if (!context.mounted) return;
      showAppToast(
        context,
        sourceCount == null ? '应用配置已导入' : '配置和 $sourceCount 个音源已恢复',
        type: AppToastType.success,
      );
    } catch (error) {
      if (!context.mounted) return;
      showAppToast(context, '无法导入配置：$error', type: AppToastType.error);
    }
  }

  Future<void> _setBluetoothFullLyricEnabled(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    if (value) await _ensureBluetoothLyricNotice(context, ref);
    if (!context.mounted) return;
    await ref
        .read(settingsProvider.notifier)
        .setBluetoothFullLyricEnabled(value);
  }

  Future<void> _ensureBluetoothLyricNotice(
    BuildContext context,
    WidgetRef ref,
  ) async {
    if (ref.read(settingsProvider).bluetoothLyricNoticeSeen) return;
    await showSettingsDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.directions_car_filled_rounded),
        title: const Text('蓝牙歌词提示'),
        content: const Text(
          '蓝牙歌词通过媒体信息兼容发送，不同车机或蓝牙设备的支持情况可能不同。'
          '\n\n驾车时请勿操作手机，注意道路安全。',
        ),
        actions: [
          TvButtonFocus(
            autofocus: true,
            debugLabel: 'settings-bluetooth-notice-ok',
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('我知道了'),
            ),
          ),
        ],
      ),
    );
    await ref.read(settingsProvider.notifier).markBluetoothLyricNoticeSeen();
  }

  Future<void> _setNetworkAdapter(
    BuildContext context,
    WidgetRef ref,
    NetworkAdapterMode selected,
  ) async {
    final current = ref.read(settingsProvider).networkAdapterMode;
    if (selected == current) return;
    await ref.read(settingsProvider.notifier).setNetworkAdapterMode(selected);
    if (!context.mounted) return;
    final type = selected == NetworkAdapterMode.native
        ? AppToastType.warning
        : AppToastType.success;
    showAppToast(context, '网络适配器已切换为 ${selected.label}', type: type);
  }

  Future<void> _setSearchPlayMode(WidgetRef ref, SearchPlayMode mode) async {
    final notifier = ref.read(settingsProvider.notifier);
    switch (mode) {
      case SearchPlayMode.playSingle:
        await notifier.setReplaceQueueOnSearchPlay(false);
        await notifier.setInsertQueueOnSearchPlay(false);
      case SearchPlayMode.replaceQueue:
        await notifier.setReplaceQueueOnSearchPlay(true);
      case SearchPlayMode.insertToQueue:
        await notifier.setInsertQueueOnSearchPlay(true);
    }
  }

  Future<void> _setOnlinePlaybackQuality(
    BuildContext context,
    WidgetRef ref,
    OnlinePlaybackQuality quality,
  ) async {
    if (quality == ref.read(settingsProvider).onlinePlaybackQuality) return;
    await ref.read(settingsProvider.notifier).setOnlinePlaybackQuality(quality);
    if (!context.mounted) return;
    showAppToast(
      context,
      '在线播放音质已设为 ${quality.label}',
      type: AppToastType.success,
    );
  }

  Future<void> _setBatchDownloadQuality(
    BuildContext context,
    WidgetRef ref,
    OnlinePlaybackQuality quality,
  ) async {
    if (quality == ref.read(settingsProvider).batchDownloadQuality) return;
    await ref.read(settingsProvider.notifier).setBatchDownloadQuality(quality);
    if (!context.mounted) return;
    showAppToast(
      context,
      '批量下载音质已设为 ${quality.label}',
      type: AppToastType.success,
    );
  }
}
