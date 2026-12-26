import 'package:flutter/material.dart';

import '../../../core/ui/app_corner.dart';
import '../../../core/ui/content_padding.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/app_glass_surface.dart';
import '../../../core/ui/widgets/app_navigation_button.dart';
import '../../../core/ui/widgets/batch_selection_button.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import '../../shell/widgets/portrait_top_nav.dart';
import '../../shell/widgets/scrolling_page_header.dart';
import '../../../theme/app_typography.dart';

/// 歌单/榜单/艺人/专辑详情页顶部浮动行（与列表页歌单切换按钮同一位置）：
/// 依次从左到右显示圆形返回按钮、「播放全部」胶囊、「收藏歌单/榜单」胶囊。
/// 胶囊宽度固定为显示 6 个文字的长度，不随文案长短变化。
class PlaylistDetailLandscapeHeader extends StatelessWidget {
  const PlaylistDetailLandscapeHeader({
    super.key,
    required this.onBack,
    this.backRelayKey,
    this.batchMode = false,
    this.selectedCount = 0,
    this.allSelected = false,
    this.onToggleSelectAll,
    this.onSelect,
    this.batchActions = const <Widget>[],
    this.loading = false,
    this.onPlay,
    this.playLabel = '播放全部',
    this.playFocusNode,
    this.showFavorite = false,
    this.favoriteLabel,
    this.onFavorite,
    this.trailing,
  });

  final VoidCallback? onBack;
  final String? backRelayKey;
  final bool batchMode;
  final int selectedCount;
  final bool allSelected;
  final VoidCallback? onToggleSelectAll;

  /// 非批量模式最右侧的「选择」圆形按钮（与返回按钮同款、同一行）。
  final VoidCallback? onSelect;

  /// 批量模式下紧随时间标题右侧的一排圆形按钮（从左到右的顺序）。
  final List<Widget> batchActions;
  final bool loading;
  final VoidCallback? onPlay;
  final String playLabel;
  final FocusNode? playFocusNode;
  final bool showFavorite;
  final String? favoriteLabel;
  final VoidCallback? onFavorite;
  final Widget? trailing;

  static const double capsuleFontSize = AppFontSize.body;
  static const double capsuleHorizontalPadding = 12;
  static const double capsuleHeight = 40;

  /// 胶囊固定宽度 = 6 个文字宽 + 左右内边距。
  static double capsuleWidth(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(capsuleFontSize) * 6 +
      capsuleHorizontalPadding * 2;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    final scheme = Theme.of(context).colorScheme;
    final back = SizedBox.square(
      dimension: 44,
      child: Align(
        alignment: Alignment.centerLeft,
        child: FocusableTap(
          relayKey: backRelayKey,
          borderRadius: pillBorderRadius,
          onTap: onBack,
          child: ExcludeFocus(
            child: AppNavigationButton.back(onPressed: onBack),
          ),
        ),
      ),
    );
    final Widget content;
    if (batchMode) {
      content = Row(
        children: [
          back,
          const SizedBox(width: 8),
          Expanded(
            // 右侧整排圆形按钮占用后标题区变窄：只按需等比缩小，不出现省略号。
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '已选中 $selectedCount 项',
                maxLines: 1,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: AppFontSize.headline,
                  fontWeight: FontWeight.w600,
                  height: 1.05,
                ),
              ),
            ),
          ),
          ...batchActions,
          if (onToggleSelectAll != null)
            BatchSelectionButton(
              allSelected: allSelected,
              onPressed: onToggleSelectAll,
            ),
        ],
      );
    } else {
      final double width = capsuleWidth(context);
      content = Row(
        children: [
          back,
          const SizedBox(width: 8),
          FocusableTap(
            key: const ValueKey('playlist-play-all'),
            focusNode: playFocusNode,
            borderRadius: pillBorderRadius,
            onTap: loading ? null : onPlay,
            child: _DetailCapsule(
              width: width,
              label: playLabel,
              disabled: loading || onPlay == null,
              onTap: loading ? null : onPlay,
            ),
          ),
          if (showFavorite) ...[
            const SizedBox(width: 8),
            FocusableTap(
              key: const ValueKey('playlist-favorite'),
              borderRadius: pillBorderRadius,
              onTap: loading ? null : onFavorite,
              child: _DetailCapsule(
                width: width,
                label: favoriteLabel ?? '收藏歌单',
                disabled: loading || onFavorite == null,
                onTap: loading ? null : onFavorite,
              ),
            ),
          ],
          if (trailing != null || onSelect != null) ...[
            const Spacer(),
            ?trailing,
            if (trailing != null && onSelect != null) const SizedBox(width: 4),
            if (onSelect case final onSelect?)
              SizedBox.square(
                dimension: 44,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FocusableTap(
                    borderRadius: pillBorderRadius,
                    onTap: onSelect,
                    child: ExcludeFocus(
                      child: AppHeaderIconButton(
                        tooltip: '选择',
                        onPressed: onSelect,
                        icon: const Icon(Icons.checklist_rounded, size: 24),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
      );
    }
    return FloatingHeaderScrim(
      height: top + portraitTopNavExtent + 52,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        children: [
          SizedBox(height: top + portraitTopNavExtent),
          Padding(
            // 竖屏沿用列表页歌单切换按钮的位置：导航条下方 8，左 14、右 14、
            // 行高 44 内按钮居中；横屏左右留白 40，与横屏列表页一致。
            padding: EdgeInsets.fromLTRB(
              contentLeftPadding(context, portrait: 14),
              8,
              contentSidePadding(context, portrait: 14),
              4,
            ),
            child: SizedBox(height: 44, child: content),
          ),
        ],
      ),
    );
  }
}

class _DetailCapsule extends StatelessWidget {
  const _DetailCapsule({
    required this.width,
    required this.label,
    this.disabled = false,
    this.onTap,
  });

  final double width;
  final String label;
  final bool disabled;

  /// 触摸/鼠标点击回调；遥控器确认键由外层 FocusableTap 触发。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = appLiquidGlassEnabled(context);
    // 播放全部与收藏胶囊统一跟随「按钮风格」：关闭=白底细描边，标准/增强=液态玻璃。
    final foreground = scheme.onSurface;
    Widget capsule = Material(
      color: glass ? Colors.transparent : capsuleControlFill(context),
      borderRadius: pillBorderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        canRequestFocus: false,
        onTap: disabled ? null : onTap,
        borderRadius: pillBorderRadius,
        child: Container(
          width: width,
          height: PlaylistDetailLandscapeHeader.capsuleHeight,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: pillBorderRadius,
            border: glass
                ? null
                : Border.fromBorderSide(miniPlayerSurfaceBorder(context)),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: disabled ? foreground.withValues(alpha: 0.42) : foreground,
              fontSize: PlaylistDetailLandscapeHeader.capsuleFontSize,
              fontWeight: FontWeight.w600,
              height: 1.1,
            ),
          ),
        ),
      ),
    );
    if (glass) {
      capsule = appLiveGlassSurface(
        context,
        borderRadius: pillBorderRadius,
        child: capsule,
      );
    }
    return Semantics(button: true, enabled: !disabled, child: capsule);
  }
}
