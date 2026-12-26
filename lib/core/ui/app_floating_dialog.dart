import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'app_corner.dart';

/// 应用统一的「悬浮窗口」外观（与选择下载音质弹窗一致）：
/// 屏幕居中的圆角卡片、surfaceContainerHigh 底色、最大宽 420。
/// 原来从底部弹出的半屏 Sheet 都改用这个悬浮窗口呈现。
Future<T?> showAppFloatingDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? backgroundColor,
  double maxWidth = 420,
  double maxHeightFactor = 0.78,
}) {
  final maxHeight = MediaQuery.sizeOf(context).height * maxHeightFactor;
  return showDialog<T>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: barrierDismissible,
    barrierColor: Colors.black.withValues(alpha: 0.46),
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        backgroundColor: backgroundColor ?? scheme.appDialogSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(appRectRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
          child: builder(dialogContext),
        ),
      );
    },
  );
}
