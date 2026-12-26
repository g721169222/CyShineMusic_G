import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../core/ui/app_floating_dialog.dart';
import '../../../core/ui/app_corner.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/app_navigation_button.dart';
import '../songs_toolbar_state.dart';
import '../../../theme/app_typography.dart';

/// 歌曲排序：与「选择下载音质」一致的居中悬浮窗口（不再从底部半屏弹出）。
Future<void> showSongsSortSheet({
  required BuildContext context,
  required SongSortMode initialMode,
  required bool initialAscending,
  required void Function(SongSortMode mode, bool ascending) onChanged,
}) {
  return showAppFloatingDialog<void>(
    context: context,
    maxHeightFactor: 0.72,
    builder: (_) => _SongsSortSheet(
      initialMode: initialMode,
      initialAscending: initialAscending,
      onChanged: onChanged,
    ),
  );
}

class _SongsSortSheet extends StatefulWidget {
  const _SongsSortSheet({
    required this.initialMode,
    required this.initialAscending,
    required this.onChanged,
  });

  final SongSortMode initialMode;
  final bool initialAscending;
  final void Function(SongSortMode mode, bool ascending) onChanged;

  @override
  State<_SongsSortSheet> createState() => _SongsSortSheetState();
}

class _SongsSortSheetState extends State<_SongsSortSheet> {
  late SongSortMode _mode;
  late bool _ascending;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _ascending = widget.initialAscending;
  }

  void _selectMode(SongSortMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _ascending = mode != SongSortMode.added && mode != SongSortMode.modified;
    });
    widget.onChanged(_mode, _ascending);
  }

  void _selectDirection(bool ascending) {
    if (_ascending == ascending) return;
    setState(() => _ascending = ascending);
    widget.onChanged(_mode, _ascending);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 10, 8),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.sort_rounded,
                  color: scheme.onSecondaryContainer,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '歌曲排序',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: AppFontSize.title,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '选择后立即应用',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: AppFontSize.body,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              TvButtonFocus(
                borderRadius: pillBorderRadius,
                onPressed: () => Navigator.of(context).pop(),
                child: AppNavigationButton.close(
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
            children: [
              for (final mode in SongSortMode.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: TvButtonFocus(
                    onPressed: () => _selectMode(mode),
                    autofocus: mode == _mode,
                    borderRadius: BorderRadius.circular(appRectRadius),
                    child: prism.Card(
                      radius: appRectRadius,
                      isSelected: mode == _mode,
                      onPressed: () => _selectMode(mode),
                      child: prism.ListRow(
                        leading: Icon(mode.icon, size: 22),
                        title: Text(mode.label),
                        trailing: mode == _mode
                            ? const prism.SelectionBadge(tonal: true)
                            : const SizedBox.square(dimension: 22),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Text(
                  '排列顺序',
                  style: prism.AppTextStyle.subheadline.of(context),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: TvButtonFocus(
                  onPressed: () => _selectDirection(!_ascending),
                  borderRadius: BorderRadius.circular(appRectRadius),
                  child: prism.SegmentedControl<bool>(
                    segments: const [(true, '升序'), (false, '降序')],
                    value: _ascending,
                    onChanged: _selectDirection,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ],
    );
  }
}
