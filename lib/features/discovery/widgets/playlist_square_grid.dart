import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/playlist_summary.dart';
import '../../../core/models/online_collection_kind.dart';
import '../../../core/ui/container_transform.dart';
import '../../../core/ui/content_padding.dart';
import '../../../core/ui/discovery_focus.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../core/ui/widgets/spring_artwork_hero.dart';
import '../../shell/shell_bottom_area.dart';
import '../discovery_controller.dart';
import 'discovery_helpers.dart';
import 'discovery_playlist_cover.dart';
import 'discovery_prism_surface.dart';
import 'playlist_preview_dialog.dart';
import '../../../core/ui/app_corner.dart';
import '../../../theme/app_typography.dart';

bool _isWide(BuildContext context) =>
    MediaQuery.orientationOf(context) == Orientation.landscape;

/// 精选歌单的固定格数：竖屏 3 列，横屏按 6 列基准网格排布——启用左侧
/// 迷你播放器（占 2 列）的页面用右侧 4 列，整屏页面用满 6 列。
int playlistSquareColumns(BuildContext context) {
  if (!_isWide(context)) return 3;
  return LandscapeRailScope.activeOf(context)
      ? landscapeContentColumns
      : landscapeGridColumns;
}

/// 固定行数：竖屏 4 行，横屏 2 行（首屏即全部，不再上拉加载）。
int playlistSquareRows(BuildContext context) => _isWide(context) ? 2 : 4;

/// 单页条数 = 列数 × 行数（竖屏 12，横屏 12 或 8）。
int playlistSquarePageSize(BuildContext context) =>
    playlistSquareColumns(context) * playlistSquareRows(context);

/// 圆角正方形歌单网格：封面铺满卡片，文字压在封面下半部的白色渐变衬板上。
///
/// 尺寸由列数与 [BorderRadius] 决定，与封面原始比例无关，因此排布稳定，
/// 翻页追加不会让已有卡片挪位。
class SliverPlaylistSquareGrid extends StatelessWidget {
  const SliverPlaylistSquareGrid({
    super.key,
    required this.items,
    this.animateInitialItems = true,
    this.maxWidth = double.infinity,
    this.firstTileFocus,
    this.firstTileRelayKey,
    this.firstRowUpRelayKey,
    this.columns,
  });

  final List<PlaylistSummary> items;
  final bool animateInitialItems;

  /// 网格最大宽度，超出时居中。
  final double maxWidth;

  /// 目录页第一格的默认落点（发现页不传，落点仍是第三格）。
  final FocusNode? firstTileFocus;

  /// 第一格注册到焦点中转站的名称（跨控件按名称寻焦用）。
  final String? firstTileRelayKey;

  /// 非空时：第一排格子上键按名称跳到该焦点位（如平台歌单页的筛选条），
  /// 不再跳到发现页的「查看全部」。
  final String? firstRowUpRelayKey;

  /// 覆盖默认列数（横屏推荐页左侧被播放器占据两列后使用 4 列）。
  final int? columns;

  static const double gap = 10;

  @override
  Widget build(BuildContext context) {
    final columns = this.columns ?? playlistSquareColumns(context);
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.crossAxisExtent;
        final gridWidth = available < maxWidth ? available : maxWidth;
        final inset = (available - gridWidth) / 2;
        return SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: inset),
          sliver: SliverGrid.builder(
            itemCount: items.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: gap,
              crossAxisSpacing: gap,
              childAspectRatio: 1,
            ),
            itemBuilder: (context, index) {
              final item = items[index];
              final upRelayKey = firstRowUpRelayKey;
              return PlaylistSquareTile(
                key: ValueKey('discovery-card-${item.key}'),
                summary: item,
                // 下键落点是第三张歌单；第一排任意格子上键回「查看全部」。
                // 发现页（未传 firstTileFocus）第三格是默认落点；
                // 目录页（传了 firstTileFocus）只把首格固定为落点。
                focusNode: firstTileFocus != null
                    ? (index == 0 ? firstTileFocus : null)
                    : (index == 2 ? discoveryFirstPlaylistFocus : null),
                relayKey: index == 0 ? firstTileRelayKey : null,
                focusTargets: index < columns && upRelayKey == null
                    ? {LogicalKeyboardKey.arrowUp: discoveryPlaylistAllFocus}
                    : null,
                keyActions: index < columns && upRelayKey != null
                    ? {
                        LogicalKeyboardKey.arrowUp: () =>
                            PlayerFocusRelay.focus(upRelayKey),
                      }
                    : null,
                reveal: animateInitialItems,
                // 首屏错峰进场，翻页追加的卡片直接出现。
                delay: Duration(milliseconds: (index % 9) * 26),
              );
            },
          ),
        );
      },
    );
  }
}

/// 单张歌单卡片：圆角正方形，封面作底版。
class PlaylistSquareTile extends ConsumerWidget {
  const PlaylistSquareTile({
    super.key,
    required this.summary,
    this.reveal = true,
    this.delay = Duration.zero,
    this.focusNode,
    this.focusTargets,
    this.keyActions,
    this.relayKey,
    this.detailPath,
    this.heroKind = OnlineCollectionKind.playlist,
    this.enrichCounts = true,
  });

  final PlaylistSummary summary;

  /// 覆盖默认的歌单详情路径（搜索结果里的专辑走 /discover/albums/...）。
  final String? detailPath;

  /// 封面 Hero 使用的合集类型，需与详情页一致。
  final OnlineCollectionKind heroKind;

  /// 是否按需补拉歌单曲目数/播放量（专辑结果不拉歌单统计）。
  final bool enrichCounts;
  final FocusNode? focusNode;

  /// 方向键显式落点（第一排上键回「查看全部」用）。
  final Map<LogicalKeyboardKey, FocusNode>? focusTargets;

  /// 方向键回调（按名称跳到筛选条等）。
  final Map<LogicalKeyboardKey, VoidCallback>? keyActions;

  /// 焦点中转名称。
  final String? relayKey;
  final bool reveal;
  final Duration delay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final scrimBottom = dark
        ? scheme.surfaceContainer
        : const Color(0xFFFFFFFF);
    final scrimTop = dark
        ? scrimBottom.withValues(alpha: 0)
        : const Color(0x00FFFFFF);
    // 列表接口偶尔不给曲目数/播放量（酷狗返回 0、咪咕完全不返回），
    // 这里按需拉一次详情补齐，值随 provider 缓存。
    final needsCounts =
        enrichCounts &&
        ((summary.trackCount ?? 0) <= 0 || (summary.playCount ?? 0) <= 0);
    final counts = needsCounts
        ? ref
              .watch(
                playlistCountsProvider((
                  source: summary.source,
                  id: summary.id,
                )),
              )
              .asData
              ?.value
        : null;
    final enriched = counts == null
        ? summary
        : summary.copyWith(
            trackCount: (summary.trackCount ?? 0) > 0
                ? summary.trackCount
                : counts.trackCount,
            playCount: (summary.playCount ?? 0) > 0
                ? summary.playCount
                : counts.playCount,
          );
    final radius = BorderRadius.all(Radius.circular(appRectRadius));
    final path = detailPath ?? discoveryPlaylistDetailPath(summary);
    // 详情页从这张卡片的矩形展开（容器变换），封面 Hero 沿同一条曲线飞到
    // 头图；起点必须在 push 之前、卡片还在屏幕上时采集。
    ContainerTransformOrigin? captureOrigin() =>
        ContainerTransformOrigin.capture(
          context,
          borderRadius: radius,
          color: scheme.surfaceContainer,
          revealPadding: ShellBottomArea.revealPaddingOf(context),
        );
    return DiscoveryReveal(
      enabled: reveal,
      delay: delay,
      child: DiscoveryPrismSurface(
        borderRadius: radius,
        child: FocusableTap(
          focusNode: focusNode,
          focusTargets: focusTargets,
          keyActions: keyActions,
          relayKey: relayKey,
          borderRadius: radius,
          onTap: () => context.push(
            path,
            extra: ContainerTransformExtra(summary, origin: captureOrigin()),
          ),
          child: Material(
            color: Colors.transparent,
            clipBehavior: Clip.antiAlias,
            borderRadius: radius,
            child: InkWell(
              // 焦点与描边统一由外层 FocusableTap 负责，避免双焦点。
              canRequestFocus: false,
              onTap: () => context.push(
                path,
                extra: ContainerTransformExtra(
                  summary,
                  origin: captureOrigin(),
                ),
              ),
              onLongPress: () {
                final origin = captureOrigin();
                showDialog<void>(
                  context: context,
                  builder: (_) =>
                      PlaylistPreviewDialog(summary: summary, origin: origin),
                );
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SpringArtworkHero(
                    tag: onlinePlaylistArtworkHeroTag(
                      summary.source,
                      summary.id,
                      kind: heroKind,
                    ),
                    child: HeroArtworkShape(
                      borderRadius: radius,
                      child: DiscoveryPlaylistCover(
                        url: summary.coverUrl,
                        size: 32,
                      ),
                    ),
                  ),
                  // 文字衬板渐变：浅色模式由透明渐白，深色模式由透明渐变为
                  // 卡片深色表面，保证封面与文字在深色界面下协调可读。
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [scrimTop, scrimBottom],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 2,
                    right: 2,
                    bottom: 2,
                    child: _PlaylistTextPlate(summary: enriched),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 文字衬板：透明底（渐变由封面层提供），歌单名只留 1 行（与榜单格子一致），
/// 下方一行展示曲目数/播放量。
class _PlaylistTextPlate extends StatelessWidget {
  const _PlaylistTextPlate({required this.summary});

  final PlaylistSummary summary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final titleColor = scheme.brightness == Brightness.dark
        ? scheme.onSurface
        : const Color(0xFF101317);
    final tracks = summary.trackCount;
    final plays = summary.playCount;
    final titleHeight =
        MediaQuery.textScalerOf(context).scale(AppFontSize.body) * 1.26;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 只显示 1 行歌单名称；高度随系统字体缩放，文字贴底对齐。
          SizedBox(
            height: titleHeight,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Text(
                summary.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: titleColor,
                  fontSize: AppFontSize.body,
                  height: 1.26,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Expanded(
                // 左下角曲目数不再带小图标，文字直接从左侧边缘起排。
                child: _PlateMetric(
                  text: tracks == null ? '—' : '${_compactCount(tracks)}首',
                ),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _PlateMetric(
                    icon: Icons.play_arrow_rounded,
                    text: plays == null ? '—' : _compactCount(plays),
                    iconLeading: false,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlateMetric extends StatelessWidget {
  const _PlateMetric({required this.text, this.icon, this.iconLeading = true});

  final IconData? icon;
  final String text;
  final bool iconLeading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final style = TextStyle(
      color: dark
          ? scheme.onSurface.withValues(alpha: 0.76)
          : const Color(0xB3101317),
      fontSize: AppFontSize.caption,
      height: 1.1,
      fontWeight: FontWeight.w400,
    );
    final iconData = icon;
    final glyph = iconData == null
        ? null
        : Icon(
            iconData,
            size: 10,
            color: dark
                ? scheme.onSurface.withValues(alpha: 0.62)
                : const Color(0x99101317),
          );
    final label = Flexible(
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.clip,
        softWrap: false,
        style: style,
      ),
    );
    if (glyph == null) {
      return Row(mainAxisSize: MainAxisSize.min, children: [label]);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: iconLeading
          ? [glyph, const SizedBox(width: 2), label]
          : [label, const SizedBox(width: 2), glyph],
    );
  }
}

String _compactCount(int count) {
  if (count >= 100000000) {
    return '${(count / 100000000).toStringAsFixed(count >= 1000000000 ? 0 : 1)}亿';
  }
  if (count >= 10000) {
    return '${(count / 10000).toStringAsFixed(count >= 100000 ? 0 : 1)}万';
  }
  return '$count';
}
