import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

/// 「按钮风格」当前是否开启（标准/增强都走液态玻璃）。
bool appLiquidGlassEnabled(BuildContext context) =>
    prism.LiquidGlassScope.of(context);

/// 标准/增强按钮统一使用的玻璃材质：普通按钮为清透玻璃，主操作按钮为主色着色玻璃。
prism.LiquidGlassStyle appLiquidGlassStyle(
  BuildContext context, {
  bool tinted = false,
}) {
  final scheme = prism.Theme.of(context).colorScheme;
  return tinted
      ? prism.LiquidGlassStyle.tinted(scheme, scheme.primary)
      : prism.LiquidGlassStyle.regular(scheme);
}

/// 给「正在播放 / 当前选中 / 失败」这类歌曲行使用的浅色高亮玻璃：
/// 在普通清透玻璃的 tint 上混入与关闭按钮风格时一致的容器色，
/// 避免直接套用主操作按钮的 `tinted` 主色玻璃把整行染成高饱和蓝底。
prism.LiquidGlassStyle appHighlightGlassStyle(
  BuildContext context, {
  required Color highlight,
  required double opacity,
}) {
  final base = prism.LiquidGlassStyle.regular(
    prism.Theme.of(context).colorScheme,
  );
  return base.copyWith(
    tint: Color.alphaBlend(highlight.withValues(alpha: opacity), base.tint),
  );
}

/// 给自定义圆形/胶囊按钮、迷你播放器卡片等实时控件套一层液态玻璃。
/// 「按钮风格」关闭时原样返回，保持最新版白底细描边。
Widget appLiveGlassSurface(
  BuildContext context, {
  required Widget child,
  required BorderRadius borderRadius,
  bool tinted = false,
  prism.LiquidGlassStyle? style,
  List<BoxShadow> shadows = const <BoxShadow>[],
}) {
  if (!appLiquidGlassEnabled(context)) return child;
  return prism.LiquidGlass(
    style: style ?? appLiquidGlassStyle(context, tinted: tinted),
    borderRadius: borderRadius,
    shadows: shadows,
    child: child,
  );
}

/// 格子/卡片共用的静态玻璃表面：打开按钮风格时绘制旧版液态玻璃的色调与高光边，
/// 关闭时沿用传入的白底/深灰底和细描边。静态绘制避免大量网格滚动时逐帧捕获背景。
class AppGlassSurface extends StatelessWidget {
  const AppGlassSurface({
    super.key,
    required this.child,
    required this.borderRadius,
    this.fill,
    this.border,
    this.shadows = const <BoxShadow>[],
    this.padding,
    this.live = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color? fill;
  final BorderSide? border;
  final List<BoxShadow> shadows;
  final EdgeInsetsGeometry? padding;

  /// 为 true 时使用与圆形/胶囊按钮相同的实时液态玻璃；
  /// 网格等大量滚动卡片保持 false，沿用低成本静态玻璃。
  final bool live;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = padding == null
        ? child
        : Padding(padding: padding!, child: child);
    final baseFill = fill ?? scheme.surfaceContainer;
    if (!appLiquidGlassEnabled(context)) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: baseFill,
          borderRadius: borderRadius,
          border: border == null ? null : Border.fromBorderSide(border!),
          boxShadow: shadows,
        ),
        child: content,
      );
    }

    if (live) {
      return appLiveGlassSurface(
        context,
        borderRadius: borderRadius,
        shadows: shadows,
        child: content,
      );
    }
    final glass = prism.LiquidGlassStyle.regular(
      prism.Theme.of(context).colorScheme,
    );
    final dark = scheme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: glass.tint,
        borderRadius: borderRadius,
        boxShadow: shadows,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: baseFill.withValues(alpha: 0.18),
          borderRadius: borderRadius,
          border: Border.all(color: scheme.outline.withValues(alpha: 0.14)),
        ),
        child: CustomPaint(
          foregroundPainter: _GlassRimPainter(
            borderRadius: borderRadius,
            light: Colors.white.withValues(alpha: dark ? 0.16 : 0.62),
          ),
          child: content,
        ),
      ),
    );
  }
}

/// The glass rim, lit from the top left and catching a little light again at
/// the bottom right.
class _GlassRimPainter extends CustomPainter {
  const _GlassRimPainter({required this.borderRadius, required this.light});

  final BorderRadius borderRadius;
  final Color light;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0, 0.38, 0.72, 1],
        colors: [
          light,
          light.withValues(alpha: 0),
          light.withValues(alpha: 0),
          light.withValues(alpha: light.a * 0.45),
        ],
      ).createShader(rect);
    canvas.drawRRect(borderRadius.toRRect(rect.deflate(0.6)), paint);
  }

  @override
  bool shouldRepaint(_GlassRimPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius || oldDelegate.light != light;
}

/// 播放页控制键等指定按钮：不绘制常驻底色/描边/玻璃层，按钮风格开启时也保持无背景。
ButtonStyle appFlatIconButtonStyle([ButtonStyle? base]) {
  return (base ?? const ButtonStyle()).copyWith(
    backgroundColor: const WidgetStatePropertyAll<Color?>(Colors.transparent),
    side: const WidgetStatePropertyAll<BorderSide?>(BorderSide.none),
    backgroundBuilder: (context, states, child) =>
        child ?? const SizedBox.shrink(),
  );
}

/// 开启「按钮风格」时，给全应用 Material 圆形/胶囊按钮统一补上液态玻璃背景：
/// FilledButton（含 tonal/icon）用主色着色玻璃，OutlinedButton/IconButton 用清透玻璃；
/// 同时把 Material 自身底色置透明，避免盖住玻璃层。关闭时完全沿用原主题。
ThemeData withAppLiquidGlassButtons(ThemeData theme) {
  final scheme = theme.colorScheme;
  ButtonLayerBuilder glassBuilder({required bool tinted}) {
    return (context, states, child) {
      if (!prism.LiquidGlassScope.of(context)) return child!;
      final glassScheme = prism.Theme.of(context).colorScheme;
      final disabled = states.contains(WidgetState.disabled);
      return prism.LiquidGlass(
        style: tinted && !disabled
            ? prism.LiquidGlassStyle.tinted(glassScheme, glassScheme.primary)
            : prism.LiquidGlassStyle.regular(glassScheme),
        pressed: states.contains(WidgetState.pressed),
        child: child,
      );
    };
  }

  WidgetStateProperty<Color?> transparent() =>
      WidgetStatePropertyAll<Color?>(Colors.transparent);

  final filled = theme.filledButtonTheme.style ?? const ButtonStyle();
  final outlined = theme.outlinedButtonTheme.style ?? const ButtonStyle();
  final icon = theme.iconButtonTheme.style ?? const ButtonStyle();
  return theme.copyWith(
    filledButtonTheme: FilledButtonThemeData(
      style: filled.copyWith(
        backgroundColor: transparent(),
        side: const WidgetStatePropertyAll<BorderSide?>(BorderSide.none),
        backgroundBuilder: glassBuilder(tinted: true),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: outlined.copyWith(
        backgroundColor: transparent(),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? scheme.onSurface.withValues(alpha: 0.38)
              : scheme.onSurface,
        ),
        side: const WidgetStatePropertyAll<BorderSide?>(BorderSide.none),
        backgroundBuilder: glassBuilder(tinted: false),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: icon.copyWith(
        backgroundColor: transparent(),
        side: const WidgetStatePropertyAll<BorderSide?>(BorderSide.none),
        backgroundBuilder: glassBuilder(tinted: false),
      ),
    ),
  );
}
