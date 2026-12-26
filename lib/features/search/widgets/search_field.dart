import 'package:flutter/material.dart';

import '../../../core/device/device_profile.dart';
import '../../../core/ui/discovery_focus.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../shell/widgets/scrolling_page_header.dart';
import 'package:flutter/material.dart' as material show SearchController;
import 'package:prism_ui/prism_ui.dart' as prism;
import '../../../core/ui/app_corner.dart';

class NativeSearchField extends StatefulWidget {
  const NativeSearchField({
    super.key,
    required this.controller,
    required this.onSubmitted,
    required this.onClear,
    required this.loading,
    this.upFocusNode,
    this.downFocusNode,
  });

  final material.SearchController controller;
  final ValueChanged<String> onSubmitted;

  /// 只清除输入框内的文字，停留搜索页（不跳转发现页）。
  final VoidCallback onClear;
  final bool loading;

  /// 电视：输入框内按上键时把焦点交给的节点（一级搜索页顶行上键 → 导航条搜索按钮）。
  final FocusNode? upFocusNode;

  /// 电视：输入框内按下键时把焦点交给的节点（搜索页虚拟键盘的首键）。
  final FocusNode? downFocusNode;

  @override
  State<NativeSearchField> createState() => _NativeSearchFieldState();
}

/// 直接在页面内输入的搜索框：点击即聚焦弹键盘，没有弹出的第二层输入框，
/// 也没有搜索联想弹层。
class _NativeSearchFieldState extends State<NativeSearchField> {
  // 遥控器/鼠标都可直接落焦到输入框，输入法随焦点弹出。
  final _focusNode = FocusNode(debugLabel: 'search-inline-field');

  @override
  void initState() {
    super.initState();
    // 电视：胶囊「搜索」确认后按名称寻焦落到这里。
    PlayerFocusRelay.bind(searchFieldFocusKey, _focusNode);
  }

  @override
  void dispose() {
    PlayerFocusRelay.unbind(searchFieldFocusKey, _focusNode);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isTv = DeviceKindScope.maybeOf(context) == DeviceKind.tv;
    // 字号与发现页「官方排行榜」一致（titleMedium + w700）。
    final base = Theme.of(context).textTheme.titleMedium;
    final field = TextField(
      textAlignVertical: TextAlignVertical.center,
      controller: widget.controller,
      focusNode: _focusNode,
      autofocus: false,
      textInputAction: TextInputAction.search,
      textCapitalization: TextCapitalization.none,
      keyboardType: TextInputType.text,
      onSubmitted: widget.onSubmitted,
      cursorColor: scheme.primary,
      style: base?.copyWith(
        color: scheme.onSurface,
        fontWeight: FontWeight.w400,
        height: 1.1,
      ),
      decoration: InputDecoration(
        isDense: true,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
        hintText: '搜索歌曲、艺人、歌单、专辑',
        hintStyle: base?.copyWith(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.76),
          fontWeight: FontWeight.w400,
          height: 1.1,
        ),
        prefixIcon: Icon(
          Icons.search_rounded,
          color: scheme.onSurfaceVariant,
          size: 20,
        ),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 40,
          minHeight: 40,
        ),
      ),
    );
    // 与平台切换按钮同款胶囊底色。
    // 清除按钮放在输入框与平台切换按钮之间，因此这里只占输入框本体。
    // 搜索框强制全圆角胶囊（不跟随「设置 → 圆角尺寸」）。
    Widget capsule = CapsuleSurface(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      radius: kPillCornerRadius,
      // 小米系统搜索框：浅色模式浅灰填充，深色模式与卡片同色。
      fillColor: scheme.surfaceContainerHighest,
      glass: true,
      child: SizedBox(height: 40, child: field),
    );
    if (isTv) {
      // 电视：搜索框落焦时画一圈主题色描边，遥控器焦点位置一眼可见。
      capsule = ListenableBuilder(
        listenable: _focusNode,
        builder: (context, child) => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(kPillCornerRadius),
            border: Border.all(
              color: _focusNode.hasFocus ? scheme.primary : Colors.transparent,
              width: 2.5,
            ),
          ),
          child: child,
        ),
        child: capsule,
      );
    }
    final row = Row(
      children: [
        Expanded(child: capsule),
        const SizedBox(width: 6),
        // 清除键常驻显示：样式与歌单详情页左上角返回键一致
        // （TonalButton bar 尺寸 + 弹性按压）。
        // 圆形清除按钮：遥控器可选中，确认键清空搜索内容。
        TvButtonFocus(
          onPressed: widget.onClear,
          borderRadius: pillBorderRadius,
          child: SizedBox.square(
            dimension: 40,
            child: Center(
              child: prism.TonalButtonTheme(
                size: prism.TonalButtonSize.bar,
                glass: prism.LiquidGlassScope.of(context),
                child: prism.ElasticPress(
                  child: prism.IconButton(
                    key: const ValueKey('search-inline-clear'),
                    tooltip: '清除搜索内容',
                    onPressed: widget.onClear,
                    // 图标颜色与胶囊里未选中的图标一致（onSurfaceVariant），
                    // 不再用主题色高亮。
                    style: prism.ButtonStyle.from(
                      foregroundColor: scheme.onSurfaceVariant,
                      tapTargetSize: prism.TapTargetSize.padded,
                    ),
                    icon: const Icon(Icons.cancel_rounded, size: 20),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
    if (!isTv) return row;
    // 电视：输入框里按上/下键不移动光标，下键交给下方虚拟键盘。
    return TvTextFocusEscape(
      upFocusNode: widget.upFocusNode,
      downFocusNode: widget.downFocusNode,
      child: row,
    );
  }
}
