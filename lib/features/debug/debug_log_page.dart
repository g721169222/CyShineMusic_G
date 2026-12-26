import '../settings/widgets/settings_sheet.dart';
import '../settings/widgets/settings_action.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/device/device_profile.dart';
import '../../core/services/app_logger.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/discovery_focus.dart';
import '../../core/ui/focusable_tap.dart';
import '../../theme/app_motion.dart';
import '../shell/widgets/scrolling_page_header.dart';
import 'widgets/log_recording_menu.dart';
import '../../core/ui/app_corner.dart';
import '../../theme/app_typography.dart';

class DebugLogPage extends StatefulWidget {
  const DebugLogPage({super.key});

  @override
  State<DebugLogPage> createState() => _DebugLogPageState();
}

class _DebugLogPageState extends State<DebugLogPage> {
  var _wantsInitialFocus = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 从二级页确认进入三级「日志控制台」：首焦点落到「记录分类」。
    if (settingsThirdPageFocusRequested) {
      settingsThirdPageFocusRequested = false;
      _wantsInitialFocus = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTv = DeviceKindScope.maybeOf(context) == DeviceKind.tv;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Padding(
        padding: EdgeInsets.fromLTRB(
          contentLeftPadding(context, portrait: 16),
          ScrollHeaderInset.of(context),
          contentSidePadding(context, portrait: 16),
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsGroup(
              back: true,
              children: [
                LogRecordingMenu(
                  menuId: 'debug-log-recording-menu',
                  autofocus: _wantsInitialFocus,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              // 电视端终端文本不参与焦点遍历，避免遥控器方向键掉进日志区。
              child: isTv
                  ? const ExcludeFocus(child: DebugLogPanel())
                  : const DebugLogPanel(),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

/// 日志控制台主体（工具栏 + 终端）。
/// 设置页三级压平时直接内嵌展示；独立页 /debug 也复用同一组件。
class DebugLogPanel extends StatefulWidget {
  const DebugLogPanel({super.key});

  @override
  State<DebugLogPanel> createState() => _DebugLogPanelState();
}

class _DebugLogPanelState extends State<DebugLogPanel> {
  static const _maxLines = 800;

  final _scrollController = ScrollController();
  StreamSubscription<String>? _subscription;
  List<String> _lines = const [];
  var _loading = true;
  var _followTail = true;
  var _exporting = false;

  @override
  void initState() {
    super.initState();
    _loadInitialLines();
    _subscription = AppLogger.liveLines.listen((line) {
      if (!mounted) return;
      setState(() {
        final next = List<String>.of(_lines)..add(line);
        if (next.length > _maxLines) {
          next.removeRange(0, next.length - _maxLines);
        }
        _lines = next;
      });
      _scrollToTail();
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialLines() async {
    final lines = await AppLogger.readRecentLines(limit: 500);
    if (!mounted) return;
    setState(() {
      _lines = lines;
      _loading = false;
    });
    _scrollToTail(immediate: true);
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    await _loadInitialLines();
  }

  Future<void> _copyAll() async {
    await Clipboard.setData(ClipboardData(text: AppLogger.exportText(_lines)));
    if (!mounted) return;
    showAppToast(context, '日志已复制', type: AppToastType.success);
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final path = await AppLogger.exportFile();
      if (!mounted) return;
      await showSettingsDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('日志已导出'),
          content: SelectableText(path),
          actions: [
            TvButtonFocus(
              debugLabel: 'debug-log-export-copy',
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: path));
                if (context.mounted) Navigator.pop(context);
              },
              child: TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: path));
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('复制路径'),
              ),
            ),
            TvButtonFocus(
              autofocus: true,
              debugLabel: 'debug-log-export-done',
              onPressed: () => Navigator.pop(context),
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('完成'),
              ),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) {
        showAppToast(context, '日志导出失败：$error', type: AppToastType.error);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _clear() async {
    await AppLogger.clear();
    if (!mounted) return;
    setState(() => _lines = const []);
    showAppToast(context, '日志已清空', type: AppToastType.success);
  }

  void _scrollToTail({bool immediate = false}) {
    if (!_followTail) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (immediate) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: AppMotion.short,
          curve: AppMotion.emphasizedDecelerate,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _DebugToolbar(
          lineCount: _lines.length,
          followTail: _followTail,
          onToggleFollow: () {
            setState(() => _followTail = !_followTail);
            _scrollToTail(immediate: true);
          },
          onExport: _exporting ? null : _export,
          onRefresh: _refresh,
          onCopy: _lines.isEmpty ? null : _copyAll,
          onClear: _lines.isEmpty ? null : _clear,
        ),
        const SizedBox(height: 12),
        // 内嵌到滚动页时给终端固定高度；独立页由外层 Expanded 撑满。
        SizedBox(
          height: 280,
          child: _TerminalPanel(
            loading: _loading,
            lines: _lines,
            controller: _scrollController,
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _DebugToolbar extends StatelessWidget {
  const _DebugToolbar({
    required this.lineCount,
    required this.followTail,
    required this.onToggleFollow,
    required this.onRefresh,
    required this.onCopy,
    required this.onClear,
    required this.onExport,
  });

  final int lineCount;
  final bool followTail;
  final VoidCallback onToggleFollow;
  final VoidCallback onRefresh;
  final VoidCallback? onCopy;
  final VoidCallback? onClear;
  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(kPillCornerRadius),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.62),
            ),
          ),
          child: Text(
            '$lineCount 行',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: AppFontSize.caption,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        _TvIconFocus(
          debugLabel: 'debug-log-follow-tail',
          onPressed: onToggleFollow,
          child: IconButton(
            tooltip: followTail ? '暂停尾随' : '继续尾随',
            onPressed: onToggleFollow,
            icon: Icon(
              followTail
                  ? Icons.vertical_align_bottom_rounded
                  : Icons.pause_rounded,
            ),
          ),
        ),
        _TvIconFocus(
          debugLabel: 'debug-log-refresh',
          onPressed: onRefresh,
          child: IconButton(
            tooltip: '刷新',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        _TvIconFocus(
          debugLabel: 'debug-log-export',
          onPressed: onExport,
          child: IconButton(
            tooltip: '导出日志文件',
            onPressed: onExport,
            icon: const Icon(Icons.file_download_outlined),
          ),
        ),
        _TvIconFocus(
          debugLabel: 'debug-log-copy',
          onPressed: onCopy,
          child: IconButton(
            tooltip: '复制',
            onPressed: onCopy,
            icon: const Icon(Icons.copy_rounded),
          ),
        ),
        _TvIconFocus(
          debugLabel: 'debug-log-clear',
          onPressed: onClear,
          child: IconButton(
            tooltip: '清空',
            onPressed: onClear,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ),
      ],
    );
  }
}

/// 电视端图标按钮外层焦点：圆形高亮边框，确认键触发。
class _TvIconFocus extends StatelessWidget {
  const _TvIconFocus({
    required this.child,
    required this.onPressed,
    this.debugLabel,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final String? debugLabel;

  @override
  Widget build(BuildContext context) => TvButtonFocus(
    onPressed: onPressed,
    debugLabel: debugLabel,
    borderRadius: BorderRadius.circular(appRectRadius),
    child: child,
  );
}

class _TerminalPanel extends StatelessWidget {
  const _TerminalPanel({
    required this.loading,
    required this.lines,
    required this.controller,
  });

  final bool loading;
  final List<String> lines;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final terminalBackground = scheme.brightness == Brightness.dark
        ? const Color(0xFF0C1116)
        : const Color(0xFF111418);
    final border = scheme.brightness == Brightness.dark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.10);

    return Container(
      decoration: BoxDecoration(
        color: terminalBackground,
        borderRadius: BorderRadius.circular(appRectRadius),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (loading)
            const Center(child: CircularProgressIndicator())
          else if (lines.isEmpty)
            const _EmptyTerminal()
          else
            ListView.builder(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
              itemCount: lines.length,
              itemBuilder: (context, index) {
                return _LogLine(line: lines[index]);
              },
            ),
        ],
      ),
    );
  }
}

class _EmptyTerminal extends StatelessWidget {
  const _EmptyTerminal();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        '等待日志输出...',
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.62),
          fontFamily: 'monospace',
          fontSize: AppFontSize.body,
          fontWeight: FontWeight.w400,
        ),
      ),
    );
  }
}

class _LogLine extends StatelessWidget {
  const _LogLine({required this.line});

  final String line;

  @override
  Widget build(BuildContext context) {
    final color = _colorFor(line);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: SelectableText(
        line,
        style: TextStyle(
          color: color,
          fontFamily: 'monospace',
          fontSize: AppFontSize.caption,
          height: 1.35,
        ),
      ),
    );
  }

  Color _colorFor(String line) {
    final lower = line.toLowerCase();
    if (lower.contains(' fail') ||
        lower.contains('failed') ||
        lower.contains('error') ||
        lower.contains('exception')) {
      return const Color(0xFFFFB4AB);
    }
    if (lower.contains(' ok') ||
        lower.contains('done') ||
        lower.contains('success')) {
      return const Color(0xFF8DE6A2);
    }
    if (line.contains('[search]')) return const Color(0xFFA8C7FA);
    if (line.contains('[download]')) return const Color(0xFFFFD28A);
    return const Color(0xFFE0E3E7);
  }
}
