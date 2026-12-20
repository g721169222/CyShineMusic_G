import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../device/device_profile.dart';
import 'discovery_focus.dart';
import './app_corner.dart';

/// 遥控器/键盘可聚焦包装：方向键选中、确认键触发。
/// 选中时只画一圈主题色高亮边框，不加任何遮罩、水波或填充。
class FocusableTap extends StatefulWidget {
  const FocusableTap({
    super.key,
    required this.child,
    required this.onTap,
    this.borderRadius,
    this.borderPadding = 3,
    this.focusNode,
    this.enableActivate = true,
    this.focusTargets,
    this.autofocus = false,
    this.debugLabel,
    this.focusable = false,
    this.keyActions,
    this.relayKey,
  });

  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;

  /// 边框相对控件的外扩距离。
  final double borderPadding;
  final FocusNode? focusNode;

  /// 为 false 时只借焦点画边框、不响应确认键。
  /// 进度条等自身要吃方向键的控件用它，方向键仍归原控件处理。
  final bool enableActivate;

  /// 为 true 时即使 onTap 为 null 也能被方向键选中（只画边框/响应 keyActions）。
  final bool focusable;

  /// 方向键显式落点：命中后直接 requestFocus 到目标节点，
  /// 覆盖几何寻焦。发现页「查看全部 → 第一张卡」这类固定焦点链用它。
  final Map<LogicalKeyboardKey, FocusNode>? focusTargets;

  /// 方向键回调（如播放页按名称跳转焦点、进度条左右调进度）。
  final Map<LogicalKeyboardKey, VoidCallback>? keyActions;

  /// 非空时把自建内部节点注册到 PlayerFocusRelay，供其它控件按名称寻焦。
  final String? relayKey;

  /// 进入页面后自动把焦点抢到本节点（仅一次，电视端生效）。
  final bool autofocus;

  /// 自建节点的调试标签。
  final String? debugLabel;

  @override
  State<FocusableTap> createState() => _FocusableTapState();
}

class _FocusableTapState extends State<FocusableTap> {
  var _focused = false;
  FocusNode? _internalNode;
  var _didAutofocus = false;

  FocusNode get _node => widget.focusNode ?? _internalNode!;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) {
      _internalNode = FocusNode(debugLabel: widget.debugLabel);
    }
    final relayKey = widget.relayKey;
    if (relayKey != null) PlayerFocusRelay.bind(relayKey, _node);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.autofocus && !_didAutofocus && _nodeOrNull != null) {
      _didAutofocus = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _nodeOrNull?.requestFocus();
      });
    }
  }

  FocusNode? get _nodeOrNull => widget.focusNode ?? _internalNode;

  @override
  void dispose() {
    final relayKey = widget.relayKey;
    if (relayKey != null) {
      PlayerFocusRelay.unbind(relayKey, widget.focusNode ?? _internalNode!);
    }
    _internalNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 设备类型：遥控器能力只在电视情景生效。
    // 手机/平板（以及没挂 DeviceKindScope 的测试环境）原样返回子树——
    // 不建焦点节点、不画边框，也不会被方向键选中。
    if (DeviceKindScope.maybeOf(context) != DeviceKind.tv) {
      return widget.child;
    }
    final scheme = Theme.of(context).colorScheme;
    final shortcuts = <ShortcutActivator, Intent>{
      const SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
      const SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
    };
    final actions = <Type, Action<Intent>>{
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          if (!widget.enableActivate) return null;
          widget.onTap?.call();
          return null;
        },
      ),
    };
    // 显式方向键落点：内层 Shortcuts 优先于全局方向键遍历。
    final targets = widget.focusTargets;
    if (targets != null && targets.isNotEmpty) {
      for (final entry in targets.entries) {
        shortcuts[SingleActivator(entry.key)] = _FocusToNodeIntent(entry.value);
      }
      actions[_FocusToNodeIntent] = CallbackAction<_FocusToNodeIntent>(
        onInvoke: (intent) {
          intent.node.requestFocus();
          return null;
        },
      );
    }
    // 方向键回调：跨控件名称寻焦 / 进度条左右调进度等。
    final keyActions = widget.keyActions;
    if (keyActions != null && keyActions.isNotEmpty) {
      for (final entry in keyActions.entries) {
        shortcuts[SingleActivator(entry.key)] = _RunKeyActionIntent(
          entry.value,
        );
      }
      actions[_RunKeyActionIntent] = CallbackAction<_RunKeyActionIntent>(
        onInvoke: (intent) {
          intent.callback();
          return null;
        },
      );
    }
    final focusEnabled =
        widget.onTap != null ||
        widget.focusable ||
        (keyActions != null && keyActions.isNotEmpty);
    return FocusableActionDetector(
      focusNode: _node,
      autofocus: widget.autofocus,
      enabled: focusEnabled,
      mouseCursor: MouseCursor.defer,
      onShowHoverHighlight: (_) {},
      shortcuts: shortcuts,
      actions: actions,
      onShowFocusHighlight: (value) {
        if (!mounted) return;
        setState(() => _focused = value);
        if (value) {
          // 焦点落在视口外时把它滚进可视区。
          Scrollable.ensureVisible(
            context,
            alignment: 0.5,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
          );
        }
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          widget.child,
          if (_focused)
            Positioned(
              left: -widget.borderPadding,
              top: -widget.borderPadding,
              right: -widget.borderPadding,
              bottom: -widget.borderPadding,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: widget.borderRadius ?? appRectBorderRadius,
                    border: Border.all(color: scheme.primary, width: 4),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 把方向键接到指定焦点节点上的内部 Intent。
class _FocusToNodeIntent extends Intent {
  const _FocusToNodeIntent(this.node);

  final FocusNode node;
}

/// 方向键触发任意回调（电视端播放页跨控件寻焦、进度条调进度）。
class _RunKeyActionIntent extends Intent {
  const _RunKeyActionIntent(this.callback);

  final VoidCallback callback;
}

/// 电视端给普通按钮（Material FilledButton/TextButton 等）套一层遥控焦点：
/// 方向键选中时画主题色边框，确认键触发 [onPressed]。
/// 非电视设备直接返回原按钮，触摸行为完全不变。
class TvButtonFocus extends StatelessWidget {
  const TvButtonFocus({
    super.key,
    required this.onPressed,
    required this.child,
    this.autofocus = false,
    this.debugLabel,
    this.borderRadius,
    this.borderPadding = 3,
    this.focusNode,
    this.focusTargets,
    this.focusable = false,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final bool autofocus;
  final String? debugLabel;
  final BorderRadius? borderRadius;
  final double borderPadding;

  /// 显式焦点节点（如横屏迷你播放器进度/封面/播放键的固定焦点链）。
  final FocusNode? focusNode;

  /// 显式方向键落点，覆盖几何寻焦。
  final Map<LogicalKeyboardKey, FocusNode>? focusTargets;

  /// 为 true 时即使 onPressed 为空也允许方向键选中（只画边框）。
  final bool focusable;

  @override
  Widget build(BuildContext context) {
    if (DeviceKindScope.maybeOf(context) != DeviceKind.tv) return child;
    return FocusableTap(
      onTap: onPressed,
      autofocus: autofocus,
      debugLabel: debugLabel,
      focusNode: focusNode,
      focusTargets: focusTargets,
      focusable: focusable,
      borderRadius: borderRadius ?? appRectBorderRadius,
      borderPadding: borderPadding,
      child: ExcludeFocus(child: child),
    );
  }
}

/// 电视遥控：输入框聚焦时，上下键把焦点交给相邻控件。
/// EditableText 默认会把上下键吃掉用于移动光标，单行输入框上表现就是
/// 遥控器困在输入框里出不去；只在电视情景生效，手机/平板原样返回。
class TvTextFocusEscape extends StatelessWidget {
  const TvTextFocusEscape({
    super.key,
    required this.child,
    this.upFocusNode,
    this.downFocusNode,
  });

  final Widget child;

  /// 上键要落到的焦点节点（为空时按几何方向寻焦）。
  final FocusNode? upFocusNode;

  /// 下键要落到的焦点节点（如搜索页虚拟键盘首键；为空时按几何方向寻焦）。
  final FocusNode? downFocusNode;

  @override
  Widget build(BuildContext context) {
    if (DeviceKindScope.maybeOf(context) != DeviceKind.tv) return child;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        final TraversalDirection direction;
        if (key == LogicalKeyboardKey.arrowUp) {
          direction = TraversalDirection.up;
        } else if (key == LogicalKeyboardKey.arrowDown) {
          direction = TraversalDirection.down;
        } else {
          return KeyEventResult.ignored;
        }
        final explicit = direction == TraversalDirection.down
            ? downFocusNode
            : upFocusNode;
        if (explicit != null && explicit.context != null) {
          explicit.requestFocus();
          return KeyEventResult.handled;
        }
        final focus = FocusManager.instance.primaryFocus;
        if (focus == null) return KeyEventResult.ignored;
        focus.focusInDirection(direction);
        return KeyEventResult.handled;
      },
      child: child,
    );
  }
}
