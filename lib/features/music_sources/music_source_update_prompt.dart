import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/music_sources/music_source_controller.dart';
import '../../core/music_sources/music_source_models.dart';
import '../../core/music_sources/music_source_runtime.dart';
import '../../core/music_sources/music_source_updates.dart';
import '../../core/ui/app_corner.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/focusable_tap.dart';
import '../../core/ui/widgets/header_control_style.dart';

/// 设置 → 音源管理里点「更新」时弹出的更新窗口。
/// 不再做启动/后台主动检测：只有手动检查发现更新后才显示这个弹窗。
Future<bool?> showMusicSourceUpdateDialog(
  BuildContext context, {
  required MusicSourceRecord record,
  required MusicSourceUpdateNotice notice,
}) {
  return showDialog<bool>(
    context: context,
    // 电视遥控器点不到遮罩，允许点遮罩关闭，避免模态卡死全局。
    barrierDismissible: true,
    builder: (_) => MusicSourceUpdateDialog(record: record, notice: notice),
  );
}

class MusicSourceUpdateDialog extends ConsumerStatefulWidget {
  const MusicSourceUpdateDialog({
    super.key,
    required this.record,
    required this.notice,
  });

  final MusicSourceRecord record;
  final MusicSourceUpdateNotice notice;

  @override
  ConsumerState<MusicSourceUpdateDialog> createState() =>
      MusicSourceUpdateDialogState();
}

class MusicSourceUpdateDialogState
    extends ConsumerState<MusicSourceUpdateDialog> {
  bool _updating = false;
  String? _error;

  Future<void> _copyUrl() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.notice.updateUrl));
      if (mounted) showAppToast(context, '已复制更新 URL');
    } catch (_) {
      if (mounted) {
        showAppToast(context, '复制失败，请稍后重试', type: AppToastType.error);
      }
    }
  }

  Future<void> _update() async {
    if (_updating) return;
    setState(() {
      _updating = true;
      _error = null;
    });
    try {
      final updated = await ref
          .read(musicSourceControllerProvider.notifier)
          .updateScript(widget.notice);
      if (!mounted) return;
      // Allow the programmatic pop after blocking back during the update.
      setState(() => _updating = false);
      Navigator.of(context).pop(updated);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _updating = false;
        _error = switch (error) {
          MusicSourceRuntimeException() => error.message,
          FormatException() => '更新脚本格式无效：${error.message}',
          _ => '更新失败，请稍后重试',
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_updating,
      child: AlertDialog(
        icon: const Icon(Icons.system_update_alt_rounded),
        title: const Text('音源有更新'),
        content: SizedBox(
          width: 420,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.5,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.record.name, style: theme.textTheme.titleMedium),
                  if (widget.record.version.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      '当前版本：${widget.record.version}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SelectableText(
                    widget.notice.log.isEmpty ? '作者未提供更新说明' : widget.notice.log,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        actions: [
          SizedBox(
            width: 420,
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: TvButtonFocus(
                    debugLabel: 'music-source-update-copy-url',
                    onPressed: _updating ? null : _copyUrl,
                    borderRadius: pillBorderRadius,
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        onPressed: _updating ? null : _copyUrl,
                        style: capsuleSecondaryButtonStyle(context),
                        child: const Text('复制 URL', maxLines: 1),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: TvButtonFocus(
                    autofocus: true,
                    debugLabel: 'music-source-update-later',
                    onPressed: _updating
                        ? null
                        : () => Navigator.of(context).pop(),
                    borderRadius: pillBorderRadius,
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        onPressed: _updating
                            ? null
                            : () => Navigator.of(context).pop(),
                        style: capsuleSecondaryButtonStyle(context),
                        child: const Text('稍后更新', maxLines: 1),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: TvButtonFocus(
                    debugLabel: 'music-source-update-confirm',
                    onPressed: _updating ? null : _update,
                    borderRadius: pillBorderRadius,
                    child: SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: _updating ? null : _update,
                        style: capsulePrimaryButtonStyle(context),
                        child: _updating
                            ? FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox.square(
                                      dimension: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: theme.colorScheme.onPrimary,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    const Text('更新中…'),
                                  ],
                                ),
                              )
                            : const Text('立即更新', maxLines: 1),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
