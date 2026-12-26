import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/ui/car_display_layout.dart';
import '../../../core/ui/content_padding.dart';
import '../../../core/ui/focusable_tap.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/container_transform.dart';
import '../../../core/ui/cover_image_source.dart';
import '../../../core/ui/cover_placeholder.dart';
import '../../../core/ui/widgets/app_navigation_button.dart';
import '../../../core/ui/widgets/spring_artwork_hero.dart';
import '../../../theme/app_motion.dart';
import '../../shell/widgets/scrolling_page_header.dart';
import '../../../core/ui/app_corner.dart';
import '../../../theme/app_typography.dart';

ImageProvider<Object>? networkPlaylistArtworkProvider(
  String? rawUrl, {
  int size = 1200,
}) {
  final url = CoverImageSource.normalizeUrl(rawUrl, size: size);
  if (url == null || url.isEmpty) return null;
  return CachedNetworkImageProvider(
    url,
    headers: CoverImageSource.headersFor(url),
  );
}

/// 歌单详情页的状态栏样式：true = 状态栏图标恒用浅色（压在头图暗色 scrim
/// 上）；false = 跟随主题亮度（宽屏分栏没有头图垫底）。
Widget playlistStatusBarRegion(
  BuildContext context, {
  required Widget child,
  bool immersiveStatusBar = true,
}) {
  final scheme = Theme.of(context).colorScheme;
  final onDarkSurface =
      immersiveStatusBar ||
      ThemeData.estimateBrightnessForColor(scheme.surface) == Brightness.dark;
  return AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: onDarkSurface
          ? Brightness.light
          : Brightness.dark,
      statusBarBrightness: onDarkSurface ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness:
          ThemeData.estimateBrightnessForColor(scheme.surface) ==
              Brightness.dark
          ? Brightness.light
          : Brightness.dark,
    ),
    child: child,
  );
}

class ImmersivePlaylistHeader extends StatelessWidget {
  const ImmersivePlaylistHeader({
    super.key,
    required this.artworkProvider,
    required this.topBar,
    this.artworkLoading = false,
    this.artworkHeroTag,
    this.showTopBar = true,
  });

  final ImageProvider<Object>? artworkProvider;
  final Widget topBar;
  final bool artworkLoading;
  final Object? artworkHeroTag;
  final bool showTopBar;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final height = _immersivePlaylistHeaderHeight(context);
    final springHero = ContainerTransformTransition.usesSpringHeroOf(context);
    final artwork = PlaylistArtworkImage(
      provider: artworkProvider,
      loading: artworkLoading,
    );
    // Hero 位于页面顶栏上方，飞行时也要绘制顶栏，才能在落地前接上。
    // showTopBar 只控制头图原位；外置滚动顶栏的页面应传入相同的静态外观。
    // 同一组 widget 会同时出现在两棵子树里，所以 [topBar] 不能带 GlobalKey。
    final overlays = <Widget>[
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.center,
            colors: [Color(0x4D000000), Color(0x00000000)],
          ),
        ),
      ),
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0.55, 0.78, 1],
            colors: [
              Colors.transparent,
              scheme.surface.withValues(alpha: 0.18),
              scheme.surface,
            ],
          ),
        ),
      ),
    ];
    final topBarOverlay = Positioned(left: 0, right: 0, top: 0, child: topBar);

    return SizedBox(
      key: const ValueKey('immersive-playlist-header'),
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (artworkHeroTag case final tag?)
            if (springHero)
              SpringArtworkHero(
                tag: tag,
                child: Stack(
                  fit: StackFit.expand,
                  children: [artwork, ...overlays],
                ),
              )
            else
              Hero(
                tag: tag,
                transitionOnUserGestures: true,
                createRectTween: containerTransformHeroRectTween,
                // 使用 Hero 默认占位保留布局，避免大头图与移动封面同时绘制。
                flightShuttleBuilder:
                    (flightContext, animation, direction, fromHero, toHero) =>
                        buildArtworkHeroFlightShuttle(
                          flightContext,
                          animation,
                          direction,
                          fromHero,
                          toHero,
                          overlay: Stack(
                            fit: StackFit.expand,
                            children: [...overlays, topBarOverlay],
                          ),
                        ),
                child: artwork,
              )
          else
            artwork,
          if (!springHero || artworkHeroTag == null) ...overlays,
          if (showTopBar) topBarOverlay,
        ],
      ),
    );
  }
}

/// 头图高度：竖屏占屏高 24%，横屏占 20%，让标题紧跟返回/搜索按钮下方。
double _immersivePlaylistHeaderHeight(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  final landscape = size.width > size.height;
  return landscape
      ? (size.height * 0.20).clamp(120.0, 240.0)
      : (size.height * 0.21).clamp(160.0, 250.0);
}

TextStyle _playlistDetailTitleStyle(BuildContext context) =>
    DefaultTextStyle.of(context).style.copyWith(
      color: Theme.of(context).colorScheme.onSurface,
      fontSize: AppFontSize.headline,
      height: 1.10,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    );

/// 图片与大标题滚走后，顶部再淡入单行名称。
class ScrollingImmersivePlaylistBody extends StatelessWidget {
  const ScrollingImmersivePlaylistBody({
    super.key,
    required this.child,
    this.scrollStorageId,
    this.persistScrollOrigin = true,
    this.title = '',
    this.onBack,
    this.topBarBuilder,
  });

  final Widget child;
  final Object? scrollStorageId;
  final bool persistScrollOrigin;
  final String title;
  final VoidCallback? onBack;
  final Widget Function(
    BuildContext context,
    bool onImage,
    bool statusBarOnImage,
    double revealProgress,
  )?
  topBarBuilder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final top = MediaQuery.viewPaddingOf(context).top;
        final headerHeight = _immersivePlaylistHeaderHeight(context);
        final painter =
            TextPainter(
              text: TextSpan(
                text: title,
                style: _playlistDetailTitleStyle(context),
              ),
              maxLines: 2,
              ellipsis: '…',
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              textHeightBehavior: DefaultTextStyle.of(
                context,
              ).textHeightBehavior,
              locale: Localizations.maybeLocaleOf(context),
            )..layout(
              maxWidth: math.min(900, math.max(1, constraints.maxWidth - 40)),
            );
        // 原标题底边进入状态栏遮罩后，再用 32dp 的滚动距离淡入。
        final titleRevealStart = headerHeight + 20 + painter.height - top;
        painter.dispose();
        return ScrollingPageHeader(
          topInset: 0,
          headerBuilder: (context, scrollOffset) {
            final imageEnd = headerHeight - top - 64;
            final revealProgress = Curves.easeOut.transform(
              ((scrollOffset - titleRevealStart) / 32).clamp(0.0, 1.0),
            );
            if (topBarBuilder != null) {
              return topBarBuilder!(
                context,
                scrollOffset < imageEnd,
                scrollOffset < headerHeight,
                revealProgress,
              );
            }
            return ImmersivePlaylistTopBar(
              title: title,
              titleOpacity: title.trim().isEmpty ? 0 : revealProgress,
              showGradient: revealProgress > 0,
              backdropOpacity: revealProgress,
              onImage: scrollOffset < imageEnd,
              statusBarOnImage: scrollOffset < headerHeight,
              onBack: onBack,
            );
          },
          child: ContainerTransformScrollRegion(
            key: ValueKey(('compact-scroll-origin', scrollStorageId)),
            storageId: scrollStorageId == null
                ? null
                : ('compact', scrollStorageId),
            persistScrollOrigin: persistScrollOrigin,
            child: child,
          ),
        );
      },
    );
  }
}

class PlaylistDetailInfo extends StatelessWidget {
  const PlaylistDetailInfo({
    super.key,
    required this.title,
    required this.metadata,
    this.description,
    this.descriptionLoading = false,
    this.padding,
  });

  final String title;
  final String metadata;
  final String? description;
  final bool descriptionLoading;

  /// 不传时按屏幕方向取边距：横屏 40，竖屏 20（与列表左右边距对齐）。
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final descriptionText = description?.trim() ?? '';
    final side = contentSidePadding(context, portrait: 20);
    final resolvedPadding = padding ?? EdgeInsets.fromLTRB(side, 12, side, 6);
    return ColoredBox(
      key: const ValueKey('playlist-detail-info'),
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Padding(
        padding: resolvedPadding,
        child: Center(
          child: ConstrainedBox(
            constraints: CarDisplayLayout.contentConstraints(
              context,
              maxWidth: 900,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  key: const ValueKey('playlist-detail-title'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _playlistDetailTitleStyle(context),
                ),
                const SizedBox(height: 6),
                Text(
                  metadata,
                  key: const ValueKey('playlist-detail-metadata'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: AppFontSize.caption,
                    height: 1.35,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  key: const ValueKey('playlist-description-slot'),
                  constraints: const BoxConstraints(minHeight: 34),
                  child: descriptionLoading && descriptionText.isEmpty
                      ? const _DescriptionSkeleton()
                      : descriptionText.isEmpty
                      ? null
                      : _DescriptionLongPressTooltip(text: descriptionText),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DescriptionLongPressTooltip extends StatefulWidget {
  const _DescriptionLongPressTooltip({required this.text});

  final String text;

  @override
  State<_DescriptionLongPressTooltip> createState() =>
      _DescriptionLongPressTooltipState();
}

class _DescriptionLongPressTooltipState
    extends State<_DescriptionLongPressTooltip> {
  final GlobalKey<TooltipState> _tooltipKey = GlobalKey<TooltipState>();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.topLeft,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: () => _tooltipKey.currentState?.ensureTooltipVisible(),
        child: Tooltip(
          key: _tooltipKey,
          message: widget.text,
          triggerMode: TooltipTriggerMode.manual,
          showDuration: const Duration(seconds: 6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              widget.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.9),
                fontSize: AppFontSize.caption,
                height: 1.42,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DescriptionSkeleton extends StatelessWidget {
  const _DescriptionSkeleton();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Align(
      alignment: Alignment.topLeft,
      child: FractionallySizedBox(
        widthFactor: 0.72,
        child: Container(
          key: const ValueKey('playlist-description-skeleton'),
          height: 32,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(kPillCornerRadius),
          ),
        ),
      ),
    );
  }
}

class ImmersivePlaylistTopBar extends StatelessWidget {
  const ImmersivePlaylistTopBar({
    super.key,
    required this.title,
    this.leading,
    this.actions = const [],
    this.onImage = true,
    this.showBack = true,
    this.showGradient = true,
    this.onBack,
    this.titleOpacity = 1,
    this.backdropOpacity = 1,
    this.statusBarOnImage,
    this.titleContent,
    this.backRelayKey,
  });

  final String title;
  final Widget? leading;
  final List<Widget> actions;
  final bool showBack;
  final bool showGradient;
  final VoidCallback? onBack;
  final double titleOpacity;
  final double backdropOpacity;
  final bool? statusBarOnImage;
  final Widget? titleContent;

  /// 电视遥控：返回键注册到焦点中转站的名称（跨控件按名称寻焦用）。
  final String? backRelayKey;

  /// true = 压在头图上（白字）；false = 直接放在 surface 上，
  /// 前景跟随主题（宽屏分栏没有头图，白字在浅色主题下不可见）。
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    final scheme = Theme.of(context).colorScheme;
    final foreground = onImage ? Colors.white : scheme.onSurface;
    final lightStatusBar =
        (statusBarOnImage ?? onImage) || scheme.brightness == Brightness.dark;
    final VoidCallback? backTap = showBack
        ? (onBack ??
              () {
                if (context.canPop()) {
                  context.pop();
                  return;
                }
                final uri = GoRouterState.of(context).uri;
                context.go(uri.path.startsWith('/discover/') ? '/' : '/songs');
              })
        : null;
    // 遥控器：返回键可被方向键选中，确认键触发；触摸仍走内层按钮。
    final back =
        leading ??
        (backTap == null
            ? null
            : FocusableTap(
                borderRadius: BorderRadius.circular(appRectRadius),
                relayKey: backRelayKey,
                onTap: backTap,
                child: ExcludeFocus(
                  child: AppNavigationButton.back(onPressed: backTap),
                ),
              ));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: lightStatusBar
            ? Brightness.light
            : Brightness.dark,
        statusBarBrightness: lightStatusBar
            ? Brightness.dark
            : Brightness.light,
      ),
      child: IconTheme(
        data: IconThemeData(color: foreground),
        child: DefaultTextStyle(
          style: TextStyle(
            color: foreground,
            fontSize: AppFontSize.title,
            fontWeight: FontWeight.w600,
            shadows: null,
          ),
          child: Stack(
            children: [
              if (showGradient)
                Positioned.fill(
                  bottom: 14,
                  child: IgnorePointer(
                    child: _PlaylistTopBarBackdrop(
                      onImage: onImage,
                      opacity: backdropOpacity,
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  MediaQuery.orientationOf(context) == Orientation.landscape
                      ? 40
                      : 16,
                  top + 8,
                  MediaQuery.orientationOf(context) == Orientation.landscape
                      ? 40
                      : 16,
                  20,
                ),
                child: SizedBox(
                  height: 44,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 44,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: back,
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (titleContent != null)
                        Expanded(child: titleContent!)
                      else ...[
                        Expanded(
                          child: IgnorePointer(
                            child: Opacity(
                              opacity: titleOpacity,
                              child: Text(
                                title,
                                maxLines: 1,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (actions.isEmpty)
                          const SizedBox(width: 44)
                        else
                          FloatingHeaderSurface(
                            onImage: onImage,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: actions,
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistTopBarBackdrop extends StatelessWidget {
  const _PlaylistTopBarBackdrop({required this.onImage, required this.opacity});

  final bool onImage;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final background = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.58, 1],
          colors: onImage
              ? [
                  Colors.black.withValues(alpha: 0.4 * opacity),
                  Colors.black.withValues(alpha: (0x30 / 255) * opacity),
                  Colors.transparent,
                ]
              : [
                  surface.withValues(alpha: 0.96 * opacity),
                  surface.withValues(alpha: 0.82 * opacity),
                  surface.withValues(alpha: 0),
                ],
        ),
      ),
    );
    return background;
  }
}

class ImmersiveTopIconButton extends StatelessWidget {
  const ImmersiveTopIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.onImage = true,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  /// 与 [ImmersivePlaylistTopBar.onImage] 同义。
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FocusableTap(
      borderRadius: BorderRadius.circular(appRectRadius),
      onTap: onPressed,
      child: ExcludeFocus(
        child: SizedBox.square(
          dimension: 44,
          child: IconButton(
            tooltip: tooltip,
            onPressed: onPressed,
            style: IconButton.styleFrom(
              foregroundColor: onImage ? Colors.white : scheme.onSurfaceVariant,
              disabledForegroundColor: onImage
                  ? Colors.white.withValues(alpha: 0.38)
                  : scheme.onSurface.withValues(alpha: 0.34),
              backgroundColor: Colors.transparent,
            ),
            icon: Icon(icon, size: 20),
          ),
        ),
      ),
    );
  }
}

/// 头图/封面卡片共用的封面渲染：null → 占位，loading → 骨架，
/// 加载中淡入、失败回落占位。
class PlaylistArtworkImage extends StatelessWidget {
  const PlaylistArtworkImage({
    super.key,
    required this.provider,
    required this.loading,
  });

  final ImageProvider<Object>? provider;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final provider = this.provider;
    if (provider == null) {
      return loading
          ? const CoverLoadingSkeleton()
          : const CoverUnavailablePlaceholder(iconSize: 56);
    }
    return Image(
      image: provider,
      fit: BoxFit.cover,
      alignment: Alignment.center,
      filterQuality: FilterQuality.medium,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded) return child;
        return Stack(
          fit: StackFit.expand,
          children: [
            const CoverLoadingSkeleton(),
            AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: AppMotion.medium,
              curve: AppMotion.emphasizedDecelerate,
              child: child,
            ),
          ],
        );
      },
      errorBuilder: (_, _, _) =>
          const CoverUnavailablePlaceholder(iconSize: 56),
    );
  }
}
