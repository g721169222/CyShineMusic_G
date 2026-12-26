import 'package:flutter/material.dart';

import '../../../core/ui/app_corner.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/app_navigation_button.dart';
import '../../../theme/app_typography.dart';

/// 横屏发现区子页（全部歌单、全部榜单）内容区顶部的返回 + 标题行。
class LandscapePageTitleRow extends StatelessWidget {
  const LandscapePageTitleRow({
    super.key,
    required this.title,
    required this.onBack,
    this.backRelayKey,
  });

  final String title;
  final VoidCallback onBack;
  final String? backRelayKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          FocusableTap(
            relayKey: backRelayKey,
            borderRadius: pillBorderRadius,
            onTap: onBack,
            child: ExcludeFocus(
              child: AppNavigationButton.back(onPressed: onBack),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: AppFontSize.headline,
                fontWeight: FontWeight.w600,
                height: 1.05,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
