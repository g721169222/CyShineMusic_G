import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/device/device_profile.dart';
import '../../core/ui/focusable_tap.dart';
import '../../core/ui/widgets/app_confirmation_buttons.dart';

Future<String?> showPlaylistNameDialog(
  BuildContext context, {
  required String title,
  required String actionLabel,
  String initialValue = '',
}) async {
  final result = await showDialog<String>(
    context: context,
    builder: (_) => _PlaylistNameDialog(
      title: title,
      actionLabel: actionLabel,
      initialValue: initialValue,
    ),
  );
  return result == null || result.trim().isEmpty ? null : result.trim();
}

class _PlaylistNameDialog extends StatefulWidget {
  const _PlaylistNameDialog({
    required this.title,
    required this.actionLabel,
    required this.initialValue,
  });

  final String title;
  final String actionLabel;
  final String initialValue;

  @override
  State<_PlaylistNameDialog> createState() => _PlaylistNameDialogState();
}

class _PlaylistNameDialogState extends State<_PlaylistNameDialog> {
  late final TextEditingController _controller;
  final FocusNode _fieldFocus = FocusNode(debugLabel: 'playlist-name-input');
  final FocusNode _cancelFocus = FocusNode(debugLabel: 'playlist-name-cancel');
  final FocusNode _confirmFocus = FocusNode(
    debugLabel: 'playlist-name-confirm',
  );

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue)
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: widget.initialValue.length,
      );
  }

  @override
  void dispose() {
    _controller.dispose();
    _fieldFocus.dispose();
    _cancelFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _submit([String? value]) {
    Navigator.of(context).pop((value ?? _controller.text).trim());
  }

  @override
  Widget build(BuildContext context) {
    // 电视：输入框不自动弹键盘，首焦点落在「取消」；上下键进出输入框，
    // 左右键在取消/保存之间切换。手机/平板仍直接弹出输入法并全选原名。
    final isTv = DeviceKindScope.maybeOf(context) == DeviceKind.tv;
    return AlertDialog(
      icon: const Icon(Icons.queue_music_rounded),
      title: Text(widget.title),
      content: TvTextFocusEscape(
        downFocusNode: _cancelFocus,
        child: TextField(
          controller: _controller,
          focusNode: _fieldFocus,
          autofocus: !isTv,
          maxLength: 40,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
            labelText: '歌单名称',
            hintText: '例如：夜晚循环',
          ),
          onSubmitted: _submit,
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      actions: [
        SizedBox(
          width: double.maxFinite,
          child: AppConfirmationButtons(
            autofocusCancel: isTv,
            autofocusConfirm: false,
            cancelDebugLabel: 'playlist-name-cancel',
            confirmDebugLabel: 'playlist-name-confirm',
            cancelFocusNode: _cancelFocus,
            confirmFocusNode: _confirmFocus,
            cancelFocusTargets: {
              LogicalKeyboardKey.arrowLeft: _cancelFocus,
              LogicalKeyboardKey.arrowRight: _confirmFocus,
              LogicalKeyboardKey.arrowUp: _fieldFocus,
              LogicalKeyboardKey.arrowDown: _cancelFocus,
            },
            confirmFocusTargets: {
              LogicalKeyboardKey.arrowLeft: _cancelFocus,
              LogicalKeyboardKey.arrowRight: _confirmFocus,
              LogicalKeyboardKey.arrowUp: _fieldFocus,
              LogicalKeyboardKey.arrowDown: _confirmFocus,
            },
            onCancel: () => Navigator.of(context).pop(),
            onConfirm: _submit,
            confirmChild: Text(widget.actionLabel),
          ),
        ),
      ],
    );
  }
}
