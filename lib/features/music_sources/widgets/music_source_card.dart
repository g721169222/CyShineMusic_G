import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:flutter/material.dart';

import '../../../core/music_sources/music_source_models.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import '../../../core/ui/app_corner.dart';

class MusicSourceCard extends StatelessWidget {
  const MusicSourceCard({
    super.key,
    required this.record,
    required this.enabled,
    required this.priority,
    required this.busy,
    required this.activating,
    required this.onToggle,
    required this.onDelete,
    this.onUpdate,
  }) : assert(!enabled || priority != null);

  final MusicSourceRecord record;
  final bool enabled;
  final int? priority;
  final bool busy;
  final bool activating;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;
  final VoidCallback? onUpdate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final platforms = record.capabilities.keys
        .map((source) => source.label)
        .join('、');
    Widget tile() => Semantics(
      selected: enabled,
      label: enabled
          ? '${record.name}，已启用，优先级 $priority'
          : '${record.name}，未启用',
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          selected: enabled,
          tileColor: Colors.transparent,
          selectedTileColor: Colors.transparent,
          onTap: busy ? null : () => onToggle(!enabled),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 4,
          ),
          horizontalTitleGap: 12,
          minVerticalPadding: 10,
          leading: Container(
            width: 24,
            height: 24,
            decoration: const BoxDecoration(
              color: Colors.transparent,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: activating
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.3),
                    )
                  : Icon(
                      Icons.music_note_rounded,
                      color: enabled
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                      size: 20,
                    ),
            ),
          ),
          title: Text(
            record.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (enabled) ...[
                      Icon(
                        Icons.check_circle_rounded,
                        color: scheme.primary,
                        size: 15,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        priority == 1 ? '首选' : '备用 ${priority! - 1}',
                        style: TextStyle(
                          color: scheme.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        platforms.isEmpty ? '未通过校验' : platforms,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (record.version.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        record.version,
                        style: TextStyle(color: scheme.outline, fontSize: 11),
                      ),
                    ],
                  ],
                ),
                if (record.lastError != null) ...[
                  const SizedBox(height: 7),
                  Text(
                    record.lastError!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: scheme.error, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    // 已导入音源不再左滑：删除、更新两个图标按钮常驻在启用开关左侧，
    // 从左到右依次是删除、更新、启用；按钮只显示图标，不显示文字。
    return Container(
      decoration: miniPlayerSurfaceDecoration(context),
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: FocusableTap(
              debugLabel: 'music-source-row-${record.id}',
              onTap: busy ? null : () => onToggle(!enabled),
              borderRadius: BorderRadius.circular(appRectRadius),
              child: ExcludeFocus(child: tile()),
            ),
          ),
          _SourceIconAction(
            key: ValueKey('music-source-delete-${record.id}'),
            debugLabel: 'music-source-delete-${record.id}',
            icon: Icons.delete_outline_rounded,
            tooltip: '删除',
            color: scheme.error,
            onTap: busy ? null : onDelete,
          ),
          if (onUpdate != null)
            _SourceIconAction(
              key: ValueKey('music-source-update-${record.id}'),
              debugLabel: 'music-source-update-${record.id}',
              icon: Icons.system_update_alt_rounded,
              tooltip: '更新',
              onTap: busy ? null : onUpdate,
            ),
          prism.Switch(
            key: ValueKey('music-source-enabled-${record.id}'),
            value: enabled,
            onChanged: busy ? null : onToggle,
          ),
        ],
      ),
    );
  }
}

/// 音源卡片上的圆形图标按钮（删除 / 更新）：32dp 圆底，与歌曲行按钮同款。
class _SourceIconAction extends StatelessWidget {
  const _SourceIconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.debugLabel,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final String? debugLabel;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tint = color ?? scheme.onSurfaceVariant;
    final enabled = onTap != null;
    // 与歌曲行右侧的圆形按钮同一套：32dp 圆底 + 18 号图标，
    // 触摸由 IconButton 承担（原实现只有遥控器焦点手势，手机上点不动）。
    return FocusableTap(
      debugLabel: debugLabel,
      onTap: onTap,
      borderRadius: pillBorderRadius,
      borderPadding: 2,
      child: ExcludeFocus(
        child: prism.TonalButtonTheme(
          size: prism.TonalButtonSize.compact,
          child: prism.ElasticPress(
            enabled: enabled,
            child: prism.IconButton(
              tooltip: tooltip,
              onPressed: onTap,
              style: prism.ButtonStyle.from(
                backgroundColor: capsuleControlFill(context),
                disabledBackgroundColor: capsuleControlFill(context),
                foregroundColor: tint,
                disabledForegroundColor: tint.withValues(alpha: 0.35),
                tapTargetSize: prism.TapTargetSize.shrinkWrap,
              ),
              icon: Icon(icon, size: 18),
            ),
          ),
        ),
      ),
    );
  }
}
