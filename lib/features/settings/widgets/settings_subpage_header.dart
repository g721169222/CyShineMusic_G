import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../core/ui/widgets/app_navigation_button.dart';
import '../../shell/widgets/scrolling_page_header.dart';

/// 设置子页面顶部固定的返回键 + 标题行。
///
/// 不绘制独立背景，由页面框架固定在顶部导航条下方；横屏时位于左侧迷你
/// 播放器右侧的内容区域，正文在标题行下方单独裁剪滚动。
class SettingsSubpageHeader extends StatelessWidget {
  const SettingsSubpageHeader({
    super.key,
    required this.title,
    required this.parentLocation,
  });

  final String title;
  final String parentLocation;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: kSettingsSubHeaderRowHeight,
      child: Row(
        children: [
          SizedBox.square(
            dimension: kSettingsSubHeaderRowHeight,
            child: Center(
              child: AppNavigationButton.back(
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go(parentLocation);
                  }
                },
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: prism.AppTextStyle.headline
                  .of(context)
                  .copyWith(color: scheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}
