import 'package:flutter/material.dart';

import '../core/ui/app_corner.dart';

import 'app_motion.dart';
import 'app_typography.dart';
import 'color_style.dart';

class AppTheme {
  const AppTheme._();

  static const Color designSeed = kXiaomiBlue;

  /// Same CJK stack the player lyrics render with, so body text across the
  /// app matches the lyric typography.
  static const List<String> fontFallback = [
    'Noto Sans CJK SC',
    'Source Han Sans SC',
    'HarmonyOS Sans SC',
    'PingFang SC',
    'Microsoft YaHei',
  ];

  static ThemeData light([
    Color seed = designSeed,
    AppColorStyle style = AppColorStyle.fallback,
  ]) => _build(Brightness.light, seed, style);

  static ThemeData dark([
    Color seed = designSeed,
    AppColorStyle style = AppColorStyle.fallback,
  ]) => _build(Brightness.dark, seed, style);

  static ThemeData fromScheme(
    ColorScheme scheme, {
    AppColorStyle style = AppColorStyle.fallback,
    double cornerRadius = kAppRectRadiusDefault,
  }) => _buildFromScheme(scheme, style: style, cornerRadius: cornerRadius);

  /// 用给定风格展开种子色。设置页的风格预览也走这里，保证预览与实际一致。
  /// 「小米」风格使用小米系统设置截图中的浅灰/纯黑背景、纯白/深灰卡片
  /// 与 #3482FF 前景按钮蓝，不受 Material 种子色自动降饱和影响。
  static ColorScheme schemeFor(
    Color seed,
    Brightness brightness,
    AppColorStyle style,
  ) {
    if (style == AppColorStyle.xiaomi) {
      final defaultBlue = seed.toARGB32() == kXiaomiBlue.toARGB32();
      final base = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      );
      final accent = defaultBlue ? kXiaomiBlue : base.primary;
      return _xiaomiScheme(brightness, base, accent);
    }
    return ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: style.variant,
    );
  }

  static ColorScheme _xiaomiScheme(
    Brightness brightness,
    ColorScheme base,
    Color accent,
  ) {
    final dark = brightness == Brightness.dark;
    return base.copyWith(
      primary: accent,
      onPrimary: Colors.white,
      primaryContainer: dark
          ? const Color(0xFF123A73)
          : const Color(0xFFDCEAFF),
      onPrimaryContainer: dark
          ? const Color(0xFFD6E6FF)
          : const Color(0xFF0B3A7A),
      secondary: accent,
      onSecondary: Colors.white,
      secondaryContainer: accent,
      onSecondaryContainer: Colors.white,
      tertiary: const Color(0xFF2395F5),
      onTertiary: Colors.white,
      surface: dark ? const Color(0xFF000000) : const Color(0xFFF3F3F3),
      surfaceDim: dark ? const Color(0xFF000000) : const Color(0xFFE5E5E5),
      surfaceBright: dark ? const Color(0xFF2C2C2C) : const Color(0xFFFFFFFF),
      surfaceContainerLowest: dark
          ? const Color(0xFF000000)
          : const Color(0xFFFFFFFF),
      surfaceContainerLow: dark
          ? const Color(0xFF242424)
          : const Color(0xFFFFFFFF),
      surfaceContainer: dark
          ? const Color(0xFF242424)
          : const Color(0xFFFFFFFF),
      surfaceContainerHigh: dark
          ? const Color(0xFF242424)
          : const Color(0xFFFFFFFF),
      surfaceContainerHighest: dark
          ? const Color(0xFF242424)
          : const Color(0xFFE5E5E5),
      onSurface: dark ? const Color(0xFFF2F2F2) : const Color(0xFF000000),
      onSurfaceVariant: dark
          ? const Color(0xFF929292)
          : const Color(0xFF666666),
      outline: dark ? const Color(0xFF8E8E8E) : const Color(0xFF999999),
      outlineVariant: dark ? const Color(0xFF333333) : const Color(0xFFCFD2D8),
      surfaceTint: Colors.transparent,
    );
  }

  static ThemeData _build(
    Brightness brightness,
    Color seed,
    AppColorStyle style,
  ) {
    return _buildFromScheme(schemeFor(seed, brightness, style), style: style);
  }

  /// Applies the same surface policy used by the live theme to settings
  /// previews. Soft and monochrome keep the deliberately neutral page surface;
  /// vivid and tinted retain the variant's generated surface tones so the
  /// selected color actually reaches the page background and containers.
  static ColorScheme surfaceSchemeFor(ColorScheme base, AppColorStyle style) =>
      switch (style) {
        AppColorStyle.xiaomi => base,
        AppColorStyle.soft || AppColorStyle.monochrome => neutralSurfaces(base),
        _ => base,
      };

  /// 小米风格的中性表面层级（浅灰/纯黑背景 + 纯白/深灰 242424 卡片）。
  static ColorScheme neutralSurfaces(ColorScheme base) {
    final dark = base.brightness == Brightness.dark;
    return base.copyWith(
      surface: dark ? const Color(0xFF000000) : const Color(0xFFF3F3F3),
      surfaceDim: dark ? const Color(0xFF000000) : const Color(0xFFE5E5E5),
      surfaceBright: dark ? const Color(0xFF2C2C2C) : const Color(0xFFFFFFFF),
      surfaceContainerLowest: dark
          ? const Color(0xFF000000)
          : const Color(0xFFFFFFFF),
      surfaceContainerLow: dark
          ? const Color(0xFF242424)
          : const Color(0xFFFFFFFF),
      surfaceContainer: dark
          ? const Color(0xFF242424)
          : const Color(0xFFFFFFFF),
      surfaceContainerHigh: dark
          ? const Color(0xFF242424)
          : const Color(0xFFFFFFFF),
      surfaceContainerHighest: dark
          ? const Color(0xFF242424)
          : const Color(0xFFE5E5E5),
      onSurface: dark ? const Color(0xFFF2F2F2) : const Color(0xFF000000),
      onSurfaceVariant: dark
          ? const Color(0xFF929292)
          : const Color(0xFF666666),
      outline: dark ? const Color(0xFF8E8E8E) : const Color(0xFF999999),
      outlineVariant: dark ? const Color(0xFF333333) : const Color(0xFFCFD2D8),
      surfaceTint: Colors.transparent,
    );
  }

  static ThemeData _buildFromScheme(
    ColorScheme base, {
    AppColorStyle style = AppColorStyle.fallback,
    double cornerRadius = kAppRectRadiusDefault,
  }) {
    final scheme = surfaceSchemeFor(base, style);
    final rect = normalizeAppRectRadius(cornerRadius);
    // 全应用默认文字样式也只保留四级字号（10/14/18/22），避免组件
    // 未显式指定 fontSize 时落到 Material 默认的其它尺寸。
    final baseTheme = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamilyFallback: fontFallback,
    );
    final baseText = baseTheme.textTheme;
    final textTheme = baseText.copyWith(
      displayLarge: baseText.displayLarge?.copyWith(
        fontSize: AppFontSize.headline,
        fontWeight: FontWeight.w400,
      ),
      displayMedium: baseText.displayMedium?.copyWith(
        fontSize: AppFontSize.headline,
        fontWeight: FontWeight.w400,
      ),
      displaySmall: baseText.displaySmall?.copyWith(
        fontSize: AppFontSize.headline,
        fontWeight: FontWeight.w400,
      ),
      headlineLarge: baseText.headlineLarge?.copyWith(
        fontSize: AppFontSize.headline,
        fontWeight: FontWeight.w400,
      ),
      headlineMedium: baseText.headlineMedium?.copyWith(
        fontSize: AppFontSize.headline,
        fontWeight: FontWeight.w400,
      ),
      headlineSmall: baseText.headlineSmall?.copyWith(
        fontSize: AppFontSize.headline,
        fontWeight: FontWeight.w400,
      ),
      titleLarge: baseText.titleLarge?.copyWith(
        fontSize: AppFontSize.headline,
        fontWeight: FontWeight.w400,
      ),
      titleMedium: baseText.titleMedium?.copyWith(
        fontSize: AppFontSize.title,
        fontWeight: FontWeight.w400,
      ),
      titleSmall: baseText.titleSmall?.copyWith(
        fontSize: AppFontSize.title,
        fontWeight: FontWeight.w400,
      ),
      bodyLarge: baseText.bodyLarge?.copyWith(
        fontSize: AppFontSize.body,
        fontWeight: FontWeight.w400,
      ),
      bodyMedium: baseText.bodyMedium?.copyWith(
        fontSize: AppFontSize.body,
        fontWeight: FontWeight.w400,
      ),
      bodySmall: baseText.bodySmall?.copyWith(
        fontSize: AppFontSize.caption,
        fontWeight: FontWeight.w400,
      ),
      labelLarge: baseText.labelLarge?.copyWith(
        fontSize: AppFontSize.body,
        fontWeight: FontWeight.w400,
      ),
      labelMedium: baseText.labelMedium?.copyWith(
        fontSize: AppFontSize.caption,
        fontWeight: FontWeight.w400,
      ),
      labelSmall: baseText.labelSmall?.copyWith(
        fontSize: AppFontSize.caption,
        fontWeight: FontWeight.w400,
      ),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: textTheme,
      extensions: [AppCornerTheme(rect: rect)],

      // NavigationBar 会把 32dp 的指示胶囊和标签在这个高度里垂直居中，
      // 内容本身约 52dp；再往下压会被 loose 约束挤扁并溢出到背景之外。
      navigationBarTheme: const NavigationBarThemeData(height: 64),
      fontFamilyFallback: fontFallback,
      scaffoldBackgroundColor: scheme.surface,
      visualDensity: VisualDensity.standard,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        scrolledUnderElevation: 2,
        surfaceTintColor: scheme.surfaceTint,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: AppFontSize.headline,
          fontWeight: FontWeight.w400,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.appContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(appRectRadius)),
        ),
      ),
      chipTheme: ChipThemeData(
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(appRectRadius),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        hoverColor: scheme.onSurface.withValues(alpha: 0.04),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(appRectRadius),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(appRectRadius),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(appRectRadius),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(appRectRadius),
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(appRectRadius),
          borderSide: BorderSide(color: scheme.error, width: 1.6),
        ),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: scheme.appContainerHigh,
        contentTextStyle: TextStyle(color: scheme.onSurface),
        actionTextColor: scheme.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(appRectRadius),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.appDialogSurface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(appRectRadius),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.appDialogSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(appRectRadius)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(72, 48),
          shape: const StadiumBorder(),
        ).copyWith(animationDuration: AppMotion.medium),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(72, 48),
          shape: const StadiumBorder(),
          side: BorderSide(color: scheme.outline),
        ).copyWith(animationDuration: AppMotion.medium),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: const CircleBorder(),
        ).copyWith(animationDuration: AppMotion.medium),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(appRectRadius),
              side: BorderSide(color: scheme.outline),
            ),
          ),
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(BorderSide(color: scheme.outlineVariant)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(appRectRadius),
          ),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16),
        ),
      ),
      searchViewTheme: SearchViewThemeData(
        backgroundColor: scheme.appContainerHigh,
        surfaceTintColor: Colors.transparent,
        side: BorderSide(color: scheme.outlineVariant),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(appRectRadius),
        ),
      ),
    );
  }
}

extension AppColorScheme on ColorScheme {
  /// Match Prism's page level; its dark card level uses surfaceContainer.
  Color get appSettingsSurface =>
      brightness == Brightness.dark ? surface : surfaceContainer;

  Color get appSurface => surfaceContainerLow.withValues(alpha: 1);

  Color get appContainerLow => surfaceContainerLow;

  /// 弹窗/浮层页面统一底色：浅色风格为半透明白，深色风格为半透明黑，
  /// 让自适应背景只隐约透出，同时保持文字清晰。 */
  Color get appDialogSurface => brightness == Brightness.dark
      ? Colors.black.withValues(alpha: 0.95)
      : Colors.white.withValues(alpha: 0.95);

  Color get appContainerHigh => surfaceContainerHigh;

  Color get appContainerHighest => surfaceContainerHighest;

  Color get appInputFill =>
      _blendPrimary(brightness == Brightness.dark ? 0.14 : 0.07);

  Color _blendPrimary(double alpha) {
    return Color.alphaBlend(
      primary.withValues(alpha: alpha),
      appSurface,
    ).withValues(alpha: 1);
  }
}
