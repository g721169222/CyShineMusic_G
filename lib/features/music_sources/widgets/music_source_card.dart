import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../core/music_sources/music_source_models.dart';
import '../../../core/ui/app_corner.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/app_glass_surface.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import '../../../theme/app_typography.dart';
import '../../songs/widgets/song_row_chrome.dart';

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
    this.onMoveUp,
    this.onMoveDown,
  }) : assert(!enabled || priority != null);

  final MusicSourceRecord record;
  final bool enabled;
  final int? priority;
  final bool busy;
  final bool activating;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;
  final VoidCallback? onUpdate;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final platforms = record.capabilities.keys
        .map((source) => source.label)
        .join('、');
    final priorityLabel = enabled
        ? (priority == 1 ? '首选' : '备用 ${priority! - 1}')
        : null;
    final radius = BorderRadius.circular(appRectRadius);
    final tap = busy ? null : () => onToggle(!enabled);

    final glass = appLiquidGlassEnabled(context);
    final cardContent = Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        canRequestFocus: false,
        borderRadius: radius,
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: kSongRowCoverSize,
                height: kSongRowCoverSize,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.24),
                  ),
                ),
                child: Center(
                  child: activating
                      ? SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.3,
                            color: enabled ? scheme.primary : null,
                          ),
                        )
                      : Icon(
                          Icons.music_note_rounded,
                          color: enabled
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          size: 19,
                        ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (priorityLabel != null) ...[
                          Icon(
                            Icons.check_circle_rounded,
                            color: scheme.primary,
                            size: 15,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            priorityLabel,
                            style: TextStyle(
                              color: scheme.primary,
                              fontSize: AppFontSize.caption,
                              fontWeight: FontWeight.w600,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            record.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: scheme.onSurface,
                              fontSize: AppFontSize.body,
                              fontWeight: FontWeight.w600,
                              height: 1.1,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                        if (record.version.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Text(
                            record.version,
                            style: TextStyle(
                              color: scheme.outline,
                              fontSize: AppFontSize.caption,
                              height: 1.1,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      platforms.isEmpty ? '未通过校验' : platforms,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: AppFontSize.caption,
                        fontWeight: FontWeight.w400,
                        height: 1.08,
                      ),
                    ),
                    if (record.lastError != null) ...[
                      const SizedBox(height: 5),
                      Text(
                        record.lastError!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.error,
                          fontSize: AppFontSize.caption,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final card = glass
        ? appLiveGlassSurface(context, borderRadius: radius, child: cardContent)
        : DecoratedBox(
            decoration: BoxDecoration(
              color: miniPlayerSurfaceFill(context),
              borderRadius: radius,
              border: Border.fromBorderSide(miniPlayerSurfaceBorder(context)),
            ),
            child: cardContent,
          );

    final actions = <Widget>[];
    if (enabled) {
      actions
        ..add(
          _SourceIconAction(
            key: ValueKey('music-source-move-up-${record.id}'),
            debugLabel: 'music-source-move-up-${record.id}',
            icon: Icons.arrow_upward_rounded,
            tooltip: '上移',
            onTap: busy ? null : onMoveUp,
          ),
        )
        ..add(const SizedBox(width: kSongRowActionGap))
        ..add(
          _SourceIconAction(
            key: ValueKey('music-source-move-down-${record.id}'),
            debugLabel: 'music-source-move-down-${record.id}',
            icon: Icons.arrow_downward_rounded,
            tooltip: '下移',
            onTap: busy ? null : onMoveDown,
          ),
        )
        ..add(const SizedBox(width: kSongRowActionGap));
    }
    actions.add(
      _SourceIconAction(
        key: ValueKey('music-source-delete-${record.id}'),
        debugLabel: 'music-source-delete-${record.id}',
        icon: Icons.delete_outline_rounded,
        tooltip: '删除',
        color: scheme.error,
        onTap: busy ? null : onDelete,
      ),
    );
    if (onUpdate != null) {
      actions
        ..add(const SizedBox(width: kSongRowActionGap))
        ..add(
          _SourceIconAction(
            key: ValueKey('music-source-update-${record.id}'),
            debugLabel: 'music-source-update-${record.id}',
            icon: Icons.system_update_alt_rounded,
            tooltip: '更新',
            onTap: busy ? null : onUpdate,
          ),
        );
    }

    return SongRowLayout(
      card: Semantics(
        button: true,
        selected: enabled,
        label: enabled
            ? '${record.name}，已启用，优先级 $priority'
            : '${record.name}，未启用',
        hint: busy ? null : (enabled ? '轻触停用' : '轻触启用'),
        child: FocusableTap(
          debugLabel: 'music-source-row-${record.id}',
          onTap: tap,
          borderRadius: radius,
          borderPadding: 2,
          child: card,
        ),
      ),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: actions),
    );
  }
}

/// 音源卡片右侧的圆形图标按钮：32dp 圆底、18 号图标、按钮间距与歌曲行一致。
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
    return SizedBox.square(
      dimension: kSongRowActionButtonExtent,
      child: FocusableTap(
        debugLabel: debugLabel,
        onTap: onTap,
        borderRadius: pillBorderRadius,
        borderPadding: 2,
        child: ExcludeFocus(
          child: prism.TonalButtonTheme(
            size: prism.TonalButtonSize.compact,
            glass: prism.LiquidGlassScope.of(context),
            child: prism.ElasticPress(
              enabled: enabled,
              child: prism.IconButton(
                tooltip: tooltip,
                onPressed: onTap,
                style: prism.ButtonStyle.from(
                  backgroundColor: prism.LiquidGlassScope.of(context)
                      ? null
                      : capsuleControlFill(context),
                  disabledBackgroundColor: prism.LiquidGlassScope.of(context)
                      ? null
                      : capsuleControlFill(context),
                  foregroundColor: tint,
                  disabledForegroundColor: tint.withValues(alpha: 0.35),
                  tapTargetSize: prism.TapTargetSize.shrinkWrap,
                ),
                icon: Icon(icon, size: 18),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
