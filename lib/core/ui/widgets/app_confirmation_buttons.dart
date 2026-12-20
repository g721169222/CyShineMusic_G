import 'package:flutter/material.dart';

import '../app_corner.dart';
import '../focusable_tap.dart';

class AppConfirmationButtons extends StatelessWidget {
  const AppConfirmationButtons({
    super.key,
    required this.onCancel,
    required this.onConfirm,
    required this.confirmChild,
  });

  final VoidCallback? onCancel;
  final VoidCallback? onConfirm;
  final Widget confirmChild;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      Expanded(
        // 遥控器：取消/确认都可被方向键选中，确认键触发。
        child: TvButtonFocus(
          onPressed: onCancel,
          borderRadius: pillBorderRadius,
          child: OutlinedButton(onPressed: onCancel, child: const Text('取消')),
        ),
      ),
      Expanded(
        flex: 2,
        child: TvButtonFocus(
          onPressed: onConfirm,
          autofocus: true,
          borderRadius: pillBorderRadius,
          child: FilledButton(onPressed: onConfirm, child: confirmChild),
        ),
      ),
    ],
  );
}
