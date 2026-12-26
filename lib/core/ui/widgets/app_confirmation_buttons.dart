import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_corner.dart';
import '../focusable_tap.dart';
import 'header_control_style.dart';

class AppConfirmationButtons extends StatelessWidget {
  const AppConfirmationButtons({
    super.key,
    required this.onCancel,
    required this.onConfirm,
    required this.confirmChild,
    this.autofocusCancel = false,
    this.autofocusConfirm = true,
    this.cancelDebugLabel,
    this.confirmDebugLabel,
    this.cancelFocusNode,
    this.confirmFocusNode,
    this.cancelFocusTargets,
    this.confirmFocusTargets,
  });

  final VoidCallback? onCancel;
  final VoidCallback? onConfirm;
  final Widget confirmChild;
  final bool autofocusCancel;
  final bool autofocusConfirm;
  final String? cancelDebugLabel;
  final String? confirmDebugLabel;
  final FocusNode? cancelFocusNode;
  final FocusNode? confirmFocusNode;
  final Map<LogicalKeyboardKey, FocusNode>? cancelFocusTargets;
  final Map<LogicalKeyboardKey, FocusNode>? confirmFocusTargets;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      Expanded(
        // 遥控器：取消/确认都可被方向键选中，确认键触发。
        child: TvButtonFocus(
          onPressed: onCancel,
          autofocus: autofocusCancel,
          debugLabel: cancelDebugLabel,
          focusNode: cancelFocusNode,
          focusTargets: cancelFocusTargets,
          borderRadius: pillBorderRadius,
          child: SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: onCancel,
              style: capsuleSecondaryButtonStyle(context),
              child: const Text('取消'),
            ),
          ),
        ),
      ),
      Expanded(
        flex: 2,
        child: TvButtonFocus(
          onPressed: onConfirm,
          autofocus: autofocusConfirm,
          debugLabel: confirmDebugLabel,
          focusNode: confirmFocusNode,
          focusTargets: confirmFocusTargets,
          borderRadius: pillBorderRadius,
          child: SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: onConfirm,
              style: capsulePrimaryButtonStyle(context),
              child: confirmChild,
            ),
          ),
        ),
      ),
    ],
  );
}
