import 'package:flutter/material.dart';
import 'package:prism_ui/icons/icons.dart' as glyph;

import '../../../core/ui/radio_menu.dart';
import 'settings_action.dart';
import '../../../theme/app_typography.dart';

class SettingsMenuOption extends RadioMenuOption {
  const SettingsMenuOption({
    required super.id,
    required super.label,
    required super.selected,
    required super.onSelected,
    super.enabled,
    this.trailing,
    this.tightTrailing = false,
  });

  final Widget? trailing;

  /// 尾随控件紧跟文字，不贴右边缘（如颜色色块）。
  final bool tightTrailing;
}

class SettingsMenuAction extends StatefulWidget {
  const SettingsMenuAction({
    super.key,
    required this.menuId,
    required this.icon,
    required this.title,
    this.subtitle = '',
    required this.options,
    this.multiSelect = false,
    this.showSubtitle = true,
    this.showIcon = true,
    this.applyImmediately = true,
    this.autofocus = false,
    this.debugLabel,
  });

  final String menuId;
  final IconData icon;
  final String title;
  final String subtitle;
  final List<SettingsMenuOption> options;
  final bool multiSelect;
  final bool showSubtitle;
  final bool showIcon;
  final bool applyImmediately;

  /// 电视端进入页面后自动聚焦。
  final bool autofocus;
  final String? debugLabel;

  @override
  State<SettingsMenuAction> createState() => _SettingsMenuActionState();
}

class _SettingsMenuActionState extends State<SettingsMenuAction> {
  late final _options = ValueNotifier(widget.options);

  @override
  void didUpdateWidget(covariant SettingsMenuAction oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _options.value = widget.options;
    });
  }

  @override
  void dispose() {
    _options.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = widget.options.where((option) => option.selected).toList();
    final label = widget.multiSelect
        ? '已启用 ${selected.length} 项'
        : selected.isEmpty
        ? ''
        : selected.first.label;

    // 点击格子不再弹出下拉窗口：按选项顺序循环切换到下一个可用选项。
    void cycle() {
      final options = widget.options;
      if (options.isEmpty) return;
      final anchorIndex = widget.multiSelect
          ? (selected.isEmpty ? -1 : options.indexOf(selected.last))
          : options.indexWhere((option) => option.selected);
      for (var step = 1; step <= options.length; step++) {
        final candidate = options[(anchorIndex + step) % options.length];
        if (!candidate.enabled) continue;
        candidate.onSelected();
        return;
      }
    }

    return SettingsAction(
      interactionKey: ValueKey('${widget.menuId}-anchor'),
      icon: widget.icon,
      showIcon: widget.showIcon,
      title: widget.title,
      autofocus: widget.autofocus,
      debugLabel: widget.debugLabel,
      onTap: cycle,
      trailingWidget: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AppFontSize.body,
                height: 1.1,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 3),
          glyph.GlyphIcon(
            glyph.Glyphs.picker,
            size: 14,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}
