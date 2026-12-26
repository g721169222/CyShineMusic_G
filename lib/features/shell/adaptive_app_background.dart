import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/settings_store.dart';
import '../../theme/adaptive_background_mode.dart';
import '../../theme/app_theme.dart';
import '../player/flowing_light_background.dart';
import '../player/player_controller.dart';
import '../player/widgets/player_control_color.dart';
import '../player/widgets/player_palette.dart';

/// 播放页完全展开时由 AppShell 置为 true：自适应背景被播放页完全盖住，
/// 暂停自身的补间绘制，避免电视端同时跑两套动态流光。
final adaptiveBackgroundObscuredProvider = StateProvider<bool>((ref) => false);

/// 全应用「自适应背景」宿主：
/// - 关闭：不额外绘制，继续使用软件默认背景；
/// - 标准：复用播放页的封面静态背景；
/// - 动态：复用播放页开启动态流光后的效果（播放中随流光变化）。
class AdaptiveAppBackground extends ConsumerWidget {
  const AdaptiveAppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(
      settingsProvider.select((s) => s.adaptiveBackgroundMode),
    );
    final active = mode != AdaptiveBackgroundMode.off;

    // 始终保留相同的 Stack 子节点结构，只切换背景层的显隐：
    // 若关闭时直接返回 child、开启时再包 Stack，整棵应用子树会被重建，
    // 设置页「自适应背景」格子切换一次后焦点就会丢失。
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: Offstage(
            offstage: !active,
            child: const IgnorePointer(
              child: RepaintBoundary(
                child: _AdaptiveBackgroundLayers(rootKeys: true),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// 详情页、设置二三级页等转场页面的独立自适应背景层。
///
/// 这些页面自身不铺不透明底色，转场和加载时上一页仍会留在路由下方；
/// 由本组件在最上层页面内绘出同一套自适应背景，遮住上一页并避免残影。
class AdaptivePageBackdrop extends ConsumerWidget {
  const AdaptivePageBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(
      settingsProvider.select((s) => s.adaptiveBackgroundMode),
    );
    final active = mode != AdaptiveBackgroundMode.off;

    // 与全应用背景宿主一样保持固定子树结构，避免设置页切换开关时
    // 当前页面被重建，导致正在操作的设置项格子丢失遥控器焦点。
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: Offstage(
            offstage: !active,
            child: const IgnorePointer(
              child: RepaintBoundary(
                child: _AdaptiveBackgroundLayers(
                  useArtworkBaseFallback: true,
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _AdaptiveBackgroundLayers extends ConsumerWidget {
  const _AdaptiveBackgroundLayers({
    this.rootKeys = false,
    this.useArtworkBaseFallback = false,
  });

  final bool rootKeys;

  /// 覆盖上一页的局部背景首帧直接用封面主色，避免图片尚未合成时先闪白。
  final bool useArtworkBaseFallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(
      settingsProvider.select((s) => s.adaptiveBackgroundMode),
    );
    final imageProvider = ref.watch(playerArtworkProvider);
    final artworkColors = ref.watch(playerArtworkColorsProvider);
    final hasTrack = ref.watch(
      playerControllerProvider.select((s) => s.track != null),
    );
    final playing = ref.watch(
      playerControllerProvider.select((s) => s.playing),
    );
    final flowingLightEnabled = ref.watch(
      settingsProvider.select((s) => s.flowingLightEnabled),
    );
    final obscured = ref.watch(adaptiveBackgroundObscuredProvider);
    final scheme = Theme.of(context).colorScheme;
    final surface = hasTrack ? playerSurface(context) : scheme.appSurface;
    final artworkBase = artworkColors.valueOrNull?.baseColor;
    final baseSurface = useArtworkBaseFallback && artworkBase != null
        ? artworkBase
        : surface;
    final running =
        mode == AdaptiveBackgroundMode.dynamic &&
        flowingLightEnabled &&
        playing &&
        !obscured;

    return Stack(
      key: rootKeys ? const ValueKey('adaptive-app-background') : null,
      fit: StackFit.expand,
      children: [
        ColoredBox(color: baseSurface),
        if (imageProvider != null)
          FlowingLightBackground(
            key: rootKeys
                ? const ValueKey('adaptive-app-background-flowing-light')
                : null,
            imageProvider: imageProvider,
            artworkColors: artworkColors.isLoading
                ? null
                : artworkColors.valueOrNull,
            backgroundColor: baseSurface,
            brightness: scheme.brightness,
            running: running,
          ),
      ],
    );
  }
}
