import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../core/services/storage_browser_service.dart';
import '../../../core/ui/app_floating_dialog.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/app_navigation_button.dart';
import '../../../theme/app_motion.dart';
import '../../../core/ui/app_corner.dart';
import '../../../theme/app_typography.dart';

/// 选择文件夹 / 脚本文件：统一用与「选择下载音质」一致的悬浮窗口呈现
/// （原半屏 Sheet 改为居中圆角弹窗，横竖屏、电视与手机一致）。
Future<String?> showStorageFolderPickerSheet(
  BuildContext context, {
  String title = '选择文件夹',
  String? initialPath,
  Set<String>? fileExtensions,
  StorageBrowserService service = const StorageBrowserService(),
}) {
  return showAppFloatingDialog<String>(
    context: context,
    maxHeightFactor: 0.78,
    builder: (_) => StorageFolderPickerSheet(
      title: title,
      initialPath: initialPath,
      fileExtensions: fileExtensions,
      service: service,
    ),
  );
}

class StorageFolderPickerSheet extends StatefulWidget {
  const StorageFolderPickerSheet({
    super.key,
    required this.title,
    required this.service,
    this.initialPath,
    this.fileExtensions,
  });

  final String title;
  final String? initialPath;

  /// Null selects folders; otherwise tapping a matching file returns its path.
  final Set<String>? fileExtensions;
  final StorageBrowserService service;

  @override
  State<StorageFolderPickerSheet> createState() =>
      _StorageFolderPickerSheetState();
}

class _StorageFolderPickerSheetState extends State<StorageFolderPickerSheet> {
  final List<String?> _history = [];
  String? _currentPath;
  List<StorageBrowserEntry> _entries = const [];
  bool _loading = true;
  String? _error;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _currentPath = widget.initialPath?.trim().isEmpty == true
        ? null
        : widget.initialPath;
    _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final path = _currentPath;
      final entries = path == null
          ? await widget.service.listRoots()
          : await widget.service.listChildren(
              path,
              fileExtensions: widget.fileExtensions,
            );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _entries = entries;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _entries = const [];
        _loading = false;
        _error = '$error';
      });
    }
  }

  void _open(StorageBrowserEntry entry) {
    if (!entry.canRead) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('无法读取此项目')));
      return;
    }
    if (!entry.isDirectory) {
      if (widget.fileExtensions != null) Navigator.of(context).pop(entry.path);
      return;
    }
    _history.add(_currentPath);
    _currentPath = entry.path;
    _load();
  }

  void _back() {
    if (_history.isEmpty) {
      _currentPath = null;
    } else {
      _currentPath = _history.removeLast();
    }
    _load();
  }

  bool get _canGoUp => _currentPath != null || _history.isNotEmpty;

  IconData get _fileTypeIcon {
    final extensions = widget.fileExtensions;
    if (extensions == null) return Icons.folder_rounded;
    return extensions.contains('js')
        ? Icons.javascript_rounded
        : Icons.queue_music_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currentPath = _currentPath;
    return PopScope<String>(
      canPop: currentPath == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _back();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 10, 8),
            child: Row(
              children: [
                if (_canGoUp) ...[
                  TvButtonFocus(
                    borderRadius: pillBorderRadius,
                    onPressed: _back,
                    child: AppNavigationButton.back(
                      tooltip: '返回上一级',
                      onPressed: _back,
                    ),
                  ),
                  const SizedBox(width: 12),
                ] else ...[
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _fileTypeIcon,
                      color: scheme.onSecondaryContainer,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: AppFontSize.title,
                          fontWeight: FontWeight.w600,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        currentPath ?? '存储位置',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: AppFontSize.body,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                TvButtonFocus(
                  borderRadius: pillBorderRadius,
                  onPressed: _loading ? null : _load,
                  child: AppHeaderIconButton(
                    tooltip: '刷新',
                    onPressed: _loading ? null : _load,
                    icon: Icon(
                      Icons.refresh_rounded,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                TvButtonFocus(
                  borderRadius: pillBorderRadius,
                  onPressed: () => Navigator.of(context).pop(),
                  child: AppNavigationButton.close(
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ],
            ),
          ),
          Flexible(child: _buildBody(context)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                TvButtonFocus(
                  borderRadius: pillBorderRadius,
                  onPressed: () => Navigator.of(context).pop(),
                  child: prism.OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                ),
                if (widget.fileExtensions == null)
                  TvButtonFocus(
                    borderRadius: pillBorderRadius,
                    onPressed: currentPath == null || _loading || _error != null
                        ? null
                        : () => Navigator.of(context).pop(currentPath),
                    child: prism.FilledButton.icon(
                      onPressed:
                          currentPath == null || _loading || _error != null
                          ? null
                          : () => Navigator.of(context).pop(currentPath),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('选择此文件夹'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _error;
    if (error != null) {
      return _PickerMessage(
        icon: Icons.folder_off_outlined,
        title: '无法读取文件夹',
        subtitle: error,
        action: prism.TextButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('重试'),
        ),
      );
    }
    if (_entries.isEmpty) {
      return _PickerMessage(
        icon: Icons.folder_open_outlined,
        title: _currentPath == null
            ? '没有可浏览的存储位置'
            : widget.fileExtensions == null
            ? '没有子文件夹'
            : '没有可导入的文件或子文件夹',
        subtitle: _currentPath == null ? '请确认已授予存储访问权限' : _currentPath!,
        action: prism.TextButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('刷新'),
        ),
      );
    }
    return AnimatedSwitcher(
      duration: AppMotion.medium,
      child: ListView.builder(
        key: ValueKey(_currentPath ?? 'roots'),
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        itemCount: _entries.length,
        itemBuilder: (context, index) {
          final entry = _entries[index];
          return _StorageEntryTile(
            entry: entry,
            fileIcon: _fileTypeIcon,
            onTap: () => _open(entry),
            // 电视遥控：打开选择器后首焦点落在第一项，方向键可达列表。
            autofocus: index == 0,
          );
        },
      ),
    );
  }
}

class _StorageEntryTile extends StatelessWidget {
  const _StorageEntryTile({
    required this.entry,
    required this.fileIcon,
    required this.onTap,
    this.autofocus = false,
  });

  final StorageBrowserEntry entry;
  final IconData fileIcon;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = entry.isRoot ? _rootSubtitle(entry) : entry.path;
    final card = prism.Card(
      radius: appRectRadius,
      onPressed: entry.canRead ? onTap : null,
      child: prism.ListRow(
        leading: Icon(
          entry.isRoot
              ? Icons.storage_rounded
              : entry.isDirectory
              ? Icons.folder_rounded
              : fileIcon,
          color: entry.canRead ? scheme.primary : scheme.outline,
        ),
        title: Text(entry.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Icon(
          entry.isDirectory
              ? Icons.chevron_right_rounded
              : Icons.file_open_outlined,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: TvButtonFocus(
        onPressed: entry.canRead ? onTap : null,
        autofocus: autofocus,
        debugLabel: autofocus ? 'storage-picker-first-entry' : null,
        borderRadius: BorderRadius.circular(appRectRadius),
        child: card,
      ),
    );
  }

  String _rootSubtitle(StorageBrowserEntry entry) {
    final parts = <String>[entry.path];
    final capacity = _formatCapacity(entry);
    if (capacity != null) parts.add(capacity);
    if (entry.isReadOnly) parts.add('只读');
    return parts.join(' · ');
  }

  String? _formatCapacity(StorageBrowserEntry entry) {
    if (entry.totalBytes <= 0) return null;
    final used = entry.totalBytes - entry.freeBytes;
    return '${_formatBytes(used)} / ${_formatBytes(entry.totalBytes)}';
  }

  String _formatBytes(int bytes) {
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    if (unit == 0) return '${value.toStringAsFixed(0)} ${units[unit]}';
    return '${value.toStringAsFixed(value >= 10 ? 1 : 2)} ${units[unit]}';
  }
}

class _PickerMessage extends StatelessWidget {
  const _PickerMessage({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.action,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 38, color: scheme.outline),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.outline),
              ),
              const SizedBox(height: 14),
              action,
            ],
          ),
        ),
      ),
    );
  }
}
