import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:prism_ui/icons/icons.dart' as glyph;

import 'header_control_style.dart';

/// Matches the Songs header's Prism selection control.
class BatchSelectionButton extends StatelessWidget {
  const BatchSelectionButton({
    super.key,
    required this.onPressed,
    this.allSelected = false,
    this.tooltip,
  });

  final VoidCallback? onPressed;
  final bool allSelected;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final glass = prism.LiquidGlassScope.of(context);
    return prism.TonalButtonTheme(
      size: prism.TonalButtonSize.bar,
      glass: glass,
      child: prism.ElasticPress(
        enabled: onPressed != null,
        child: prism.IconButton(
          tooltip: tooltip ?? (allSelected ? '取消全选' : '全选'),
          onPressed: onPressed,
          style: prism.ButtonStyle.from(
            backgroundColor: glass ? null : capsuleControlFill(context),
            disabledBackgroundColor: glass ? null : capsuleControlFill(context),
            tapTargetSize: prism.TapTargetSize.padded,
          ),
          icon: glyph.GlyphIcon(
            allSelected ? glyph.AppGlyphs.deselect : glyph.AppGlyphs.selectAll,
            size: prism.TonalButtonSize.bar.icon,
          ),
        ),
      ),
    );
  }
}
