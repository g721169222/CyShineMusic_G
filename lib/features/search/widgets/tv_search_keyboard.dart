import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/ui/discovery_focus.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/app_corner.dart';
import '../../../theme/app_typography.dart';

/// 电视搜索页虚拟键盘按键总数：26 字母 + 10 数字 + 退格 + 搜索 = 38。
const int tvSearchKeyboardKeyCount = 38;

const int _tvSearchBackspaceIndex = 36;
const int _tvSearchSubmitIndex = 37;

/// 电视搜索页虚拟键盘各按键的焦点节点（固定顺序，见 [TvSearchKeyboard]）：
/// 0–12 第一行 a–m；13–25 第二行 n–z；26–35 第三行数字 0–9；36 退格；37 搜索。
final List<FocusNode> tvSearchKeyboardKeyFocus = List<FocusNode>.generate(
  tvSearchKeyboardKeyCount,
  (index) => FocusNode(debugLabel: 'tv-search-key-$index'),
  growable: false,
);

/// 电视搜索页虚拟键盘：三行 38 键，按键高度与「搜索记录」「艺人」胶囊一致（32）。
/// 第一、二行各 13 个字母键；第三行 10 个数字键与前两行字母键等宽，
/// 右侧剩余宽度放退格与搜索键。
class TvSearchKeyboard extends StatelessWidget {
  const TvSearchKeyboard({
    super.key,
    required this.onCharacter,
    required this.onBackspace,
    required this.onSearch,
  });

  final ValueChanged<String> onCharacter;
  final VoidCallback onBackspace;
  final VoidCallback onSearch;

  static const double _keyHeight = 32;
  static const double _gap = 6;
  static const String _letters = 'abcdefghijklmnopqrstuvwxyz';
  static const String _digits = '0123456789';

  // 第一、二、三行的列网格都是 13 格：字母/数字各占 2 份，退格与搜索各占 3 份
  // （= 1.5 格），整行总份数 26，恰好铺满整行宽度。
  int _leftTarget(int index) {
    if (index <= 12) return index == 0 ? 12 : index - 1;
    if (index <= 25) return index == 13 ? 25 : index - 1;
    return index == 26 ? _tvSearchSubmitIndex : index - 1;
  }

  int _rightTarget(int index) {
    if (index <= 12) return index == 12 ? 0 : index + 1;
    if (index <= 25) return index == 25 ? 13 : index + 1;
    return index == _tvSearchSubmitIndex ? 26 : index + 1;
  }

  FocusNode? _downTarget(int index) {
    if (index <= 12) return tvSearchKeyboardKeyFocus[index + 13];
    if (index <= 25) {
      final col = index - 13;
      if (col <= 9) return tvSearchKeyboardKeyFocus[26 + col];
      if (col <= 11) return tvSearchKeyboardKeyFocus[_tvSearchBackspaceIndex];
      return tvSearchKeyboardKeyFocus[_tvSearchSubmitIndex];
    }
    // 第三行向下不指定落点：交给默认几何寻焦，落到下方搜索记录/分类/结果。
    return null;
  }

  Widget _buildKey(
    BuildContext context, {
    required int index,
    required Widget child,
    required VoidCallback onTap,
    required Color color,
    Map<LogicalKeyboardKey, VoidCallback>? keyActions,
  }) {
    final targets = <LogicalKeyboardKey, FocusNode>{
      LogicalKeyboardKey.arrowLeft:
          tvSearchKeyboardKeyFocus[_leftTarget(index)],
      LogicalKeyboardKey.arrowRight:
          tvSearchKeyboardKeyFocus[_rightTarget(index)],
    };
    final down = _downTarget(index);
    if (down != null) {
      targets[LogicalKeyboardKey.arrowDown] = down;
    }
    return FocusableTap(
      focusNode: tvSearchKeyboardKeyFocus[index],
      focusTargets: targets,
      keyActions: keyActions,
      borderRadius: BorderRadius.circular(kPillCornerRadius),
      borderPadding: 2,
      onTap: onTap,
      debugLabel: 'tv-search-key-$index',
      child: Container(
        height: _keyHeight,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(kPillCornerRadius),
        ),
        child: child,
      ),
    );
  }

  Widget _letterKey(
    BuildContext context, {
    required String label,
    required int index,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    // 第一行字母键上键回到搜索框。
    final keyActions = index <= 12
        ? <LogicalKeyboardKey, VoidCallback>{
            LogicalKeyboardKey.arrowUp: () =>
                PlayerFocusRelay.focus(searchFieldFocusKey),
          }
        : null;
    return Expanded(
      flex: 2,
      child: _buildKey(
        context,
        index: index,
        onTap: onTap,
        color: scheme.surfaceContainerHigh,
        keyActions: keyActions,
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            fontSize: AppFontSize.body,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final digitColor = scheme.surfaceContainerHigh;
    final backspaceColor = scheme.surfaceContainerHigh;
    final searchColor = scheme.secondaryContainer;
    final digitStyle = TextStyle(
      fontSize: AppFontSize.body,
      fontWeight: FontWeight.w600,
      color: scheme.onSurface,
    );
    final actionStyle = TextStyle(
      fontSize: AppFontSize.body,
      fontWeight: FontWeight.w600,
      color: scheme.onSurfaceVariant,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _gap,
      children: [
        Row(
          spacing: _gap,
          children: [
            for (var i = 0; i < 13; i++)
              _letterKey(
                context,
                label: _letters[i],
                index: i,
                onTap: () => onCharacter(_letters[i]),
              ),
          ],
        ),
        Row(
          spacing: _gap,
          children: [
            for (var i = 0; i < 13; i++)
              _letterKey(
                context,
                label: _letters[13 + i],
                index: 13 + i,
                onTap: () => onCharacter(_letters[13 + i]),
              ),
          ],
        ),
        Row(
          spacing: _gap,
          children: [
            for (var i = 0; i < 10; i++)
              Expanded(
                flex: 2,
                child: _buildKey(
                  context,
                  index: 26 + i,
                  onTap: () => onCharacter(_digits[i]),
                  color: digitColor,
                  child: Text(_digits[i], maxLines: 1, style: digitStyle),
                ),
              ),
            Expanded(
              flex: 3,
              child: _buildKey(
                context,
                index: _tvSearchBackspaceIndex,
                onTap: onBackspace,
                color: backspaceColor,
                child: Text('退格', maxLines: 1, style: actionStyle),
              ),
            ),
            Expanded(
              flex: 3,
              child: _buildKey(
                context,
                index: _tvSearchSubmitIndex,
                onTap: onSearch,
                color: searchColor,
                child: Text(
                  '搜索',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: AppFontSize.body,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
