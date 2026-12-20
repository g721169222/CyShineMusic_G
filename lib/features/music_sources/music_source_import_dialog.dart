import '../settings/widgets/settings_sheet.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/device/device_profile.dart';
import '../../core/ui/focusable_tap.dart';

Future<String?> showMusicSourceUrlDialog(BuildContext context) async {
  final disposed = Completer<void>();
  final result = await showSettingsDialog<String>(
    context: context,
    builder: (dialogContext) => _MusicSourceUrlDialog(
      onDisposed: () {
        if (!disposed.isCompleted) disposed.complete();
      },
    ),
  );
  await disposed.future;
  return result;
}

class _MusicSourceUrlDialog extends StatefulWidget {
  const _MusicSourceUrlDialog({required this.onDisposed});

  final VoidCallback onDisposed;

  @override
  State<_MusicSourceUrlDialog> createState() => _MusicSourceUrlDialogState();
}

class _MusicSourceUrlDialogState extends State<_MusicSourceUrlDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    widget.onDisposed();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 电视：输入框不自动弹键盘，首焦点先落在「取消」上，
    // 按上键到输入框后再按确认输入地址。
    final isTv = DeviceKindScope.maybeOf(context) == DeviceKind.tv;
    return AlertDialog(
      icon: const Icon(Icons.link_rounded),
      title: const Text('从 URL 导入音源'),
      content: TvTextFocusEscape(
        child: TextField(
          controller: _controller,
          autofocus: !isTv,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: '脚本地址',
            hintText: 'https://example.com/music-source.js',
          ),
          onSubmitted: (value) {
            if (_isHttpUrl(value)) Navigator.of(context).pop(value.trim());
          },
        ),
      ),
      actions: [
        TvButtonFocus(
          autofocus: true,
          debugLabel: 'music-source-url-cancel',
          onPressed: () => Navigator.of(context).pop(),
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) => TvButtonFocus(
            debugLabel: 'music-source-url-confirm',
            onPressed: _isHttpUrl(value.text)
                ? () => Navigator.of(context).pop(value.text.trim())
                : null,
            child: FilledButton(
              onPressed: _isHttpUrl(value.text)
                  ? () => Navigator.of(context).pop(value.text.trim())
                  : null,
              child: const Text('导入'),
            ),
          ),
        ),
      ],
    );
  }
}

bool _isHttpUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  return uri != null && (uri.scheme == 'https' || uri.scheme == 'http');
}
