import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../core/models/enums.dart';
import '../../../core/ui/app_corner.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/app_glass_surface.dart';
import '../../../core/ui/widgets/header_control_style.dart';
import '../../../theme/app_typography.dart';
import '../../search/widgets/platform_identity.dart';

/// 全应用统一的歌曲行尺寸：封面 44dp、行高 62dp。
/// 搜索、列表、歌单/榜单/艺人/专辑详情共用同一套。
const double kSongRowCoverSize = 44;
const double kSongRowMinHeight = 62;

/// 歌曲行右侧圆形操作按钮的单按钮槽位与间距。
const double kSongRowActionButtonExtent = 32;
const double kSongRowActionGap = 2;
const double kSongRowActionsWidth =
    kSongRowActionButtonExtent * 2 + kSongRowActionGap;

/// 批量选择模式下的选择圆圈槽位。
///
/// 槽位总宽与普通模式的「添加到歌单 + 另一个圆形按钮」一致，卡片宽度不跳动；
/// 选择圆圈对齐到「添加到歌单」按钮原来所在的槽位中心（横屏右列反向时为右槽）。
class SongRowSelectionSlot extends StatelessWidget {
  const SongRowSelectionSlot({
    super.key,
    required this.value,
    required this.onChanged,
    this.reverse = false,
  });

  final bool value;
  final ValueChanged<bool?>? onChanged;
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    const checkboxExtent = 48.0;
    final slotCenter = reverse
        ? kSongRowActionsWidth - kSongRowActionButtonExtent / 2
        : kSongRowActionButtonExtent / 2;
    return SizedBox(
      width: kSongRowActionsWidth,
      height: checkboxExtent,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: slotCenter - checkboxExtent / 2,
            top: 0,
            width: checkboxExtent,
            height: checkboxExtent,
            child: prism.Checkbox(
              value: value,
              isCircle: true,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

/// 歌曲行最外层：左侧圆角矩形播放框 + 右侧剩余圆形操作按钮。
class SongRowLayout extends StatelessWidget {
  const SongRowLayout({super.key, required this.card, this.trailing});

  final Widget card;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kSongRowMinHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 3, 2, 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: card),
            if (trailing case final trailing?) ...[
              const SizedBox(width: 6),
              trailing,
            ],
          ],
        ),
      ),
    );
  }
}

/// 歌曲行的圆角矩形播放框。
///
/// 缩略图、歌名、歌手、平台与音质全部收在框内；轻触矩形框或电视遥控焦点
/// 落在矩形框上按确认键都会触发 [onTap]（播放，批量模式下为选择）。
class SongRowCard extends StatelessWidget {
  const SongRowCard({
    super.key,
    required this.cover,
    required this.title,
    required this.subtitle,
    required this.sourceLabel,
    this.qualityCode,
    required this.onTap,
    this.selected = false,
    this.playing = false,
    this.done = false,
    this.failed = false,
    this.leading,
    this.trailing,
    this.focusNode,
    this.autofocus = false,
    this.semanticHint = '轻触播放',
  });

  final Widget cover;
  final String title;
  final String subtitle;
  final String sourceLabel;

  /// 为空时不显示音质药丸（例如艺人行只有平台徽标与数量说明）。
  final String? qualityCode;
  final VoidCallback? onTap;
  final bool selected;
  final bool playing;
  final bool done;
  final bool failed;
  final Widget? leading;
  final Widget? trailing;
  final FocusNode? focusNode;
  final bool autofocus;
  final String semanticHint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final baseFill = miniPlayerSurfaceFill(context);
    final Color? highlightColor = selected
        ? scheme.primaryContainer
        : (playing || done)
        ? scheme.primaryContainer
        : failed
        ? scheme.errorContainer
        : null;
    final double highlightOpacity = selected
        ? 0.56
        : (playing || done)
        ? 0.2
        : failed
        ? 0.18
        : 0;
    final fill = highlightColor == null
        ? baseFill
        : Color.alphaBlend(
            highlightColor.withValues(alpha: highlightOpacity),
            baseFill,
          );
    final titleColor = playing ? scheme.primary : scheme.onSurface;
    final supportingColor = playing
        ? scheme.primary.withValues(alpha: 0.86)
        : scheme.onSurfaceVariant;
    final radius = BorderRadius.circular(appRectRadius);
    final glass = appLiquidGlassEnabled(context);

    final cardContent = Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        canRequestFocus: false,
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              cover,
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (leading != null) ...[
                          leading!,
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: titleColor,
                              fontSize: AppFontSize.body,
                              fontWeight: FontWeight.w600,
                              height: 1.1,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        SourceBadge(label: sourceLabel),
                        if (qualityCode != null &&
                            qualityCode!.trim().isNotEmpty) ...[
                          const SizedBox(width: 6),
                          SongQualityBadge(code: qualityCode!),
                        ],
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: supportingColor,
                              fontSize: AppFontSize.caption,
                              fontWeight: FontWeight.w400,
                              height: 1.08,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
        ),
      ),
    );

    final card = glass
        ? appLiveGlassSurface(
            context,
            borderRadius: radius,
            style: highlightColor == null
                ? null
                : appHighlightGlassStyle(
                    context,
                    highlight: highlightColor,
                    opacity: highlightOpacity,
                  ),
            child: cardContent,
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: radius,
              border: Border.fromBorderSide(miniPlayerSurfaceBorder(context)),
            ),
            child: cardContent,
          );

    return Semantics(
      button: onTap != null,
      selected: selected,
      hint: semanticHint,
      child: FocusableTap(
        focusNode: focusNode,
        autofocus: autofocus,
        onTap: onTap,
        borderRadius: radius,
        borderPadding: 2,
        child: card,
      ),
    );
  }
}

/// 歌曲行 / 艺人行第二行左侧的平台徽标药丸（带底色）。
/// 统一控件：最小 25×16、圆角胶囊、字号 10 / 600。
class SourceBadge extends StatelessWidget {
  const SourceBadge({super.key, required this.label});
  final String label;

  static MusicSource? _platformForLabel(String label) => switch (label.trim()) {
    'QQ' || 'QQ音乐' => MusicSource.tx,
    '网易' || '网易云' || '网易云音乐' => MusicSource.wy,
    '酷狗' || '酷狗音乐' => MusicSource.kg,
    '酷我' || '酷我音乐' => MusicSource.kw,
    '咪咕' || '咪咕音乐' => MusicSource.mg,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final platform = _platformForLabel(label);
    final brandColor = platform?.brandColor;
    final isLocal = label.trim() == '本地';
    final backgroundColor =
        brandColor ??
        (isLocal
            ? scheme.surfaceContainerHighest
            : scheme.secondaryContainer.withValues(alpha: 0.72));
    final foregroundColor = brandColor != null
        ? (platform == MusicSource.kw ? Colors.black : Colors.white)
        : (isLocal ? scheme.onSurfaceVariant : scheme.onSecondaryContainer);
    return Container(
      constraints: const BoxConstraints(minWidth: 25, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(kPillCornerRadius),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: foregroundColor,
          fontSize: AppFontSize.caption,
          fontWeight: FontWeight.w600,
          height: 1,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

/// 歌曲行第二行的音质药丸：Hi-Res / 无损 / 标准或原始音质码。
class SongQualityBadge extends StatelessWidget {
  const SongQualityBadge({super.key, required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final raw = code.trim();
    final normalized = raw.toLowerCase();
    final isHiRes =
        normalized.contains('hi') ||
        normalized.contains('hr') ||
        normalized.contains('master');
    final isLossless =
        isHiRes ||
        normalized.contains('flac') ||
        normalized.contains('lossless') ||
        normalized.contains('sq') ||
        normalized.contains('wav') ||
        normalized.contains('ape');

    final (label, backgroundColor, foregroundColor) = isHiRes
        ? ('Hi-Res', scheme.tertiaryContainer, scheme.onTertiaryContainer)
        : isLossless
        ? ('无损', scheme.secondaryContainer, scheme.onSecondaryContainer)
        : (
            raw.isEmpty ? '标准' : raw.toUpperCase(),
            scheme.surfaceContainerHighest,
            scheme.onSurfaceVariant,
          );

    // 与平台徽标（SourceBadge）同一套药丸尺寸：最小 25×16。
    return Container(
      constraints: const BoxConstraints(minWidth: 25, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(kPillCornerRadius),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        maxLines: 1,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: foregroundColor,
          fontSize: AppFontSize.caption,
          fontWeight: FontWeight.w600,
          height: 1,
          letterSpacing: 0,
        ),
      ),
    );
  }
}
