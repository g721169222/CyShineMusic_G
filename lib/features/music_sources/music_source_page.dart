import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_client.dart';
import '../../core/music_sources/music_source_controller.dart';
import '../../core/music_sources/music_source_models.dart';
import '../../core/music_sources/music_source_metadata_parser.dart';
import '../../core/music_sources/music_source_updates.dart';
import '../../core/services/permission_service.dart';
import '../../core/services/storage_browser_service.dart';
import '../../core/storage/settings_store.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/car_display_layout.dart';
import '../../core/ui/discovery_focus.dart';
import '../../core/ui/focusable_tap.dart';
import '../shell/shell_bottom_area.dart';
import '../shell/shell_toolbar_visibility.dart';
import '../shell/widgets/scrolling_page_header.dart';
import '../settings/widgets/settings_action.dart';
import '../settings/widgets/settings_sheet.dart';
import '../settings/widgets/storage_folder_picker_sheet.dart';
import 'music_source_import_dialog.dart';
import 'music_source_update_prompt.dart';
import 'widgets/music_source_card.dart';

/// 二级设置页内嵌面板（设置页与独立音源管理页共用）。
class MusicSourcePanel extends ConsumerStatefulWidget {
  const MusicSourcePanel({
    super.key,
    this.claimThirdLevelFocus = true,
    this.settingsGrid = false,
    this.autofocusFilePicker = false,
  });

  /// 独立路由页进入时消费三级页首焦点；内嵌在设置二级页时关闭。
  final bool claimThirdLevelFocus;

  /// 设置二级页内嵌：把「音源内置文件选择器」开关格与三个导入格子并进同
  /// 一个网格，返回格子排在最前。
  final bool settingsGrid;

  /// 设置二级页进入时首焦点落到「音源内置文件选择器」格子。
  final bool autofocusFilePicker;

  @override
  ConsumerState<MusicSourcePanel> createState() => _MusicSourcePanelState();
}

class _MusicSourcePanelState extends ConsumerState<MusicSourcePanel> {
  bool _importing = false;
  String? _checkingId;
  var _wantsInitialFocus = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 从二级页确认进入三级「音源管理」：首焦点落到第一个导入按钮。
    if (widget.claimThirdLevelFocus && settingsThirdPageFocusRequested) {
      settingsThirdPageFocusRequested = false;
      _wantsInitialFocus = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sourceState = ref.watch(musicSourceControllerProvider);
    final busy =
        _importing ||
        _checkingId != null ||
        sourceState.valueOrNull?.activatingId != null;
    // 本地导入 / 扫码导入 / URL 导入改为与一级设置页同款的格子。
    final importTiles = <Widget>[
      SettingsTile(
        key: const ValueKey('music-source-import-file'),
        debugLabel: 'music-source-import-file',
        autofocus: _wantsInitialFocus,
        icon: Icons.file_open_rounded,
        title: '本地导入',
        onTap: busy ? null : _importFile,
      ),
      SettingsTile(
        key: const ValueKey('music-source-import-scan'),
        debugLabel: 'music-source-import-scan',
        relayKey: 'music-source-import-scan',
        icon: Icons.qr_code_2_rounded,
        title: '扫码导入',
        onTap: busy
            ? null
            : () {
                settingsThirdPageFocusRequested = true;
                unawaited(context.push<void>('/settings/lan-import'));
              },
      ),
      SettingsTile(
        key: const ValueKey('music-source-import-url'),
        debugLabel: 'music-source-import-url',
        icon: Icons.link_rounded,
        title: 'URL 导入',
        onTap: busy ? null : _importUrl,
      ),
    ];
    final settings = ref.watch(settingsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.settingsGrid)
          SettingsCard(
            back: true,
            children: [
              SettingsSwitchAction(
                key: const ValueKey('source-file-picker-setting'),
                autofocus: widget.autofocusFilePicker,
                debugLabel: 'settings-second-first-row',
                icon: Icons.snippet_folder_outlined,
                title: '音源内置文件选择器',
                value: settings.useBuiltInSourceFilePicker,
                onChanged: (value) => ref
                    .read(settingsProvider.notifier)
                    .setUseBuiltInSourceFilePicker(value),
              ),
              ...importTiles,
            ],
          )
        else
          SettingsGroup(back: true, children: importTiles),
        const SizedBox(height: 10),
        sourceState.when(
          // 电视/测试环境：静态占位，避免循环动画让
          // pumpAndSettle（以及电视动画调度）永不结束。
          loading: () => const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: Text('正在读取音源…')),
          ),
          error: (error, _) => _MessagePanel(
            icon: Icons.error_outline_rounded,
            message: '读取音源失败：$error',
          ),
          data: (value) => _buildSources(value),
        ),
      ],
    );
  }

  Widget _buildSources(MusicSourceState value) {
    if (value.records.isEmpty) {
      return const _MessagePanel(
        icon: Icons.audio_file_outlined,
        message: '还没有音源',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < value.records.length; index++) ...[
          MusicSourceCard(
            record: value.records[index],
            enabled: value.isEnabled(value.records[index].id),
            priority: value.priorityOf(value.records[index].id),
            busy:
                _importing || _checkingId != null || value.activatingId != null,
            activating:
                value.activatingId == value.records[index].id ||
                _checkingId == value.records[index].id,
            onToggle: (enabled) => _toggle(value.records[index], enabled),
            onDelete: () => _delete(value.records[index]),
            onUpdate: () => _checkUpdate(value.records[index]),
          ),
          if (index != value.records.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Future<void> _importFile() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final settings = ref.read(settingsProvider);
      final browser = ref.read(storageBrowserServiceProvider);
      if (settings.useBuiltInSourceFilePicker && browser.isSupported) {
        if (!await PermissionService.hasScriptFileRead()) {
          if (!mounted) return;
          showAppToast(
            context,
            '无法打开内置目录，请在「设置→权限与下载」中授予存储权限',
            type: AppToastType.warning,
          );
          return;
        }
        if (!mounted) return;
        final toolbar = ref.read(shellToolbarVisibleProvider.notifier);
        final wasToolbarVisible = ref.read(shellToolbarVisibleProvider);
        toolbar.state = false;
        String? path;
        try {
          path = await showStorageFolderPickerSheet(
            context,
            title: '选择音源脚本（.js）',
            fileExtensions: const {'js'},
            service: browser,
          );
        } finally {
          if (toolbar.mounted) toolbar.state = wasToolbarVisible;
        }
        if (path == null || !mounted) return;
        final script = await _readScriptFile(path);
        if (!mounted) return;
        await _import(script, path, alreadyBusy: true);
      } else {
        final result = await FilePicker.platform.pickFiles(
          dialogTitle: '选择音源脚本',
          type: FileType.custom,
          allowedExtensions: const ['js'],
          withData: true,
        );
        if (result == null || !mounted) return;
        final picked = result.files.single;
        if (picked.size > kMaxMusicSourceScriptBytes) {
          throw const FormatException('音源脚本不能超过 2 MB');
        }
        final bytes = picked.bytes;
        final path = picked.path;
        if (bytes == null && path == null) {
          throw const FileSystemException('无法读取所选脚本，请尝试开启音源内置文件选择器');
        }
        final script = bytes != null
            ? utf8.decode(bytes)
            : await _readScriptFile(path!);
        if (!mounted) return;
        await _import(script, path ?? picked.name, alreadyBusy: true);
      }
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<String> _readScriptFile(String path) async {
    final file = File(path);
    if (await file.length() > kMaxMusicSourceScriptBytes) {
      throw const FormatException('音源脚本不能超过 2 MB');
    }
    return file.readAsString();
  }

  Future<void> _importUrl() async {
    final url = await showMusicSourceUrlDialog(context);
    if (url == null || !mounted) return;
    setState(() => _importing = true);
    try {
      final response = await ref
          .read(apiClientProvider)
          .get<String>(url, options: Options(responseType: ResponseType.plain));
      await _import(response.data ?? '', url, alreadyBusy: true);
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _import(
    String script,
    String origin, {
    bool alreadyBusy = false,
  }) async {
    if (!alreadyBusy) setState(() => _importing = true);
    try {
      final record = await ref
          .read(musicSourceControllerProvider.notifier)
          .importScript(script: script, origin: origin);
      if (!mounted) return;
      final enabled = ref
          .read(musicSourceControllerProvider)
          .valueOrNull
          ?.isEnabled(record.id);
      showAppToast(
        context,
        enabled == true
            ? '已导入并启用 ${record.name}'
            : '已导入 ${record.name}，启用数量已达上限',
        type: AppToastType.success,
      );
    } finally {
      if (!alreadyBusy && mounted) setState(() => _importing = false);
    }
  }

  Future<void> _toggle(MusicSourceRecord record, bool enabled) async {
    try {
      final controller = ref.read(musicSourceControllerProvider.notifier);
      if (enabled) {
        await controller.activate(record.id);
      } else {
        await controller.deactivate(record.id);
      }
      if (!mounted) return;
      showAppToast(
        context,
        enabled ? '已启用 ${record.name}' : '已停用 ${record.name}',
        type: AppToastType.success,
      );
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _checkUpdate(MusicSourceRecord record) async {
    if (_checkingId != null || _importing) return;
    setState(() => _checkingId = record.id);
    final progress = showAppToast(
      context,
      '正在检查音源更新…',
      duration: const Duration(seconds: 20),
    );
    try {
      // 更新只在设置里手动触发：检查到新版本后直接弹出更新窗口。
      final available = await ref
          .read(musicSourceControllerProvider.notifier)
          .checkForUpdate(record.id);
      dismissAppToast(progress, showRemoveAnimation: false);
      if (!mounted) return;
      if (!available) {
        showAppToast(context, '未发现可用更新');
        return;
      }
      final updates = ref.read(musicSourceUpdatesProvider.notifier);
      final notice = updates.latestFor(record);
      if (notice == null) return;
      final updated = await showMusicSourceUpdateDialog(
        context,
        record: record,
        notice: notice,
      );
      updates.dismiss(notice);
      if (mounted && updated != null) {
        showAppToast(
          context,
          updated ? '已更新 ${record.name}' : '脚本内容无变化，已保留当前版本',
          type: AppToastType.success,
        );
      }
    } catch (error) {
      dismissAppToast(progress, showRemoveAnimation: false);
      _showError(error);
    } finally {
      if (mounted) setState(() => _checkingId = null);
    }
  }

  Future<void> _delete(MusicSourceRecord record) async {
    final confirmed = await showSettingsDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除音源'),
        content: Text('确定删除「${record.name}」吗？'),
        actions: [
          TvButtonFocus(
            autofocus: true,
            debugLabel: 'music-source-delete-cancel',
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
          ),
          TvButtonFocus(
            debugLabel: 'music-source-delete-confirm',
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('删除'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(musicSourceControllerProvider.notifier).remove(record.id);
  }

  void _showError(Object error) {
    if (!mounted) return;
    showAppToast(context, '音源操作失败：$error', type: AppToastType.error);
  }
}

class _MessagePanel extends StatelessWidget {
  const _MessagePanel({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 56),
      child: Column(
        children: [
          Icon(icon, size: 38, color: scheme.outline),
          const SizedBox(height: 12),
          Text(message, style: TextStyle(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// 独立音源管理路由页（保留）。
class MusicSourcePage extends ConsumerWidget {
  const MusicSourcePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => CustomScrollView(
    key: const PageStorageKey('music-source-scroll'),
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
          ShellBottomArea.contentPadding(context, 126),
        ),
        sliver: SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: CarDisplayLayout.contentConstraints(
                context,
                maxWidth: 640,
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [MusicSourcePanel()],
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
