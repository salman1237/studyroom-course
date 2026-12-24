import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// The app's theme in the Campus365 web's look (D-045): Plus Jakarta Sans with Hind Siliguri for Bangla, the
/// indigo -> violet -> fuchsia brand, a cool grey ground, white cards with a hairline border, pill buttons.
ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final brand = dark ? BrandColors.dark : BrandColors.light;
  final answers = dark ? AnswerColors.dark : AnswerColors.light;
  final scheme = ColorScheme.fromSeed(seedColor: AppPalette.indigo, brightness: brightness).copyWith(
    primary: dark ? AppPalette.indigoSoft : AppPalette.indigo,
    onPrimary: dark ? AppPalette.groundDark : Colors.white,
    primaryContainer: dark ? const Color(0xFF312E81) : const Color(0xFFEEF2FF),
    onPrimaryContainer: dark ? const Color(0xFFE0E7FF) : const Color(0xFF3730A3),
    secondary: dark ? AppPalette.violetSoft : AppPalette.violet,
    onSecondary: dark ? AppPalette.groundDark : Colors.white,
    secondaryContainer: dark ? const Color(0xFF3B1D7A) : const Color(0xFFF3E8FF),
    onSecondaryContainer: dark ? const Color(0xFFEDE9FE) : const Color(0xFF5B21B6),
    tertiary: dark ? const Color(0xFFF0ABFC) : AppPalette.fuchsiaDeep,
    onTertiary: dark ? AppPalette.groundDark : Colors.white,
    tertiaryContainer: dark ? const Color(0xFF5B1663) : const Color(0xFFFAE8FF),
    onTertiaryContainer: dark ? const Color(0xFFFAE8FF) : const Color(0xFF86198F),
    error: answers.wrong,
    onError: dark ? AppPalette.groundDark : Colors.white,
    surface: brand.card,
    onSurface: brand.ink,
    onSurfaceVariant: brand.muted,
    surfaceContainerLowest: brand.card,
    surfaceContainerLow: dark ? const Color(0xFF101828) : const Color(0xFFF8FAFC),
    surfaceContainer: dark ? const Color(0xFF141E31) : const Color(0xFFF1F5F9),
    surfaceContainerHigh: dark ? const Color(0xFF1A253A) : const Color(0xFFEEF0F6),
    surfaceContainerHighest: dark ? const Color(0xFF1D283A) : const Color(0xFFE7EAF2),
    outline: dark ? AppPalette.outlineDark : AppPalette.outlineLight,
    outlineVariant: brand.border,
    surfaceTint: Colors.transparent,
  );
  final text = _textTheme(Typography.material2021(platform: TargetPlatform.android).englishLike, scheme);
  const pill = StadiumBorder();
  const buttonSize = Size(64, AppSizes.buttonHeight);
  final buttonText = text.labelLarge!.copyWith(fontSize: 15);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
    fontFamily: AppFonts.sans,
    fontFamilyFallback: const [AppFonts.bangla],
    textTheme: text,
    scaffoldBackgroundColor: brand.ground,
    canvasColor: brand.ground,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashFactory: InkSparkle.splashFactory,
    extensions: [answers, brand],
    appBarTheme: AppBarTheme(
      backgroundColor: brand.ground,
      foregroundColor: brand.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge!.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3, color: brand.ink),
    ),
    cardTheme: CardThemeData(
      color: brand.card,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.card)),
        side: BorderSide(color: brand.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: pill,
        minimumSize: buttonSize,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: pill,
        minimumSize: buttonSize,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        textStyle: buttonText,
        foregroundColor: scheme.primary,
        side: BorderSide(color: dark ? AppPalette.borderDark : const Color(0xFFCBD5E1)),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(shape: pill, minimumSize: buttonSize, textStyle: buttonText),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: pill,
        minimumSize: const Size(AppSizes.minTapTarget, AppSizes.minTapTarget),
        textStyle: buttonText,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: pill,
        minimumSize: const Size(AppSizes.minTapTarget, AppSizes.minTapTarget),
        selectedBackgroundColor: scheme.primaryContainer,
        selectedForegroundColor: scheme.onPrimaryContainer,
        side: BorderSide(color: brand.border),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: StadiumBorder(side: BorderSide(color: brand.border)),
      side: BorderSide(color: brand.border),
      backgroundColor: brand.card,
      selectedColor: scheme.primaryContainer,
      labelStyle: text.labelLarge,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: brand.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.lg),
      border: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        borderSide: BorderSide(color: scheme.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        borderSide: BorderSide(color: scheme.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: brand.card,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.lg))),
      titleTextStyle: text.titleLarge!.copyWith(fontWeight: FontWeight.w800, color: brand.ink),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: brand.card,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF1D283A) : AppPalette.inkLight,
      contentTextStyle: text.bodyMedium!.copyWith(color: dark ? AppPalette.inkDark : Colors.white),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.primaryContainer,
      circularTrackColor: scheme.primaryContainer,
    ),
    dividerTheme: DividerThemeData(color: brand.border, space: 1, thickness: 1),
    listTileTheme: ListTileThemeData(
      iconColor: brand.muted,
      titleTextStyle: text.titleMedium!.copyWith(color: brand.ink),
      subtitleTextStyle: text.bodyMedium!.copyWith(color: brand.muted),
    ),
  );
}

/// The web's type scale: 800 headlines with tight letter-spacing, 1.5 line height for reading (Bangla needs it).
TextTheme _textTheme(TextTheme base, ColorScheme scheme) {
  TextStyle s(TextStyle? b, double size, FontWeight weight, {double spacing = 0, double? height}) => b!.copyWith(
    fontFamily: AppFonts.sans,
    fontFamilyFallback: const [AppFonts.bangla],
    fontSize: size,
    fontWeight: weight,
    letterSpacing: spacing,
    height: height,
    color: scheme.onSurface,
  );
  return TextTheme(
    displayLarge: s(base.displayLarge, 44, FontWeight.w800, spacing: -1.1, height: 1.1),
    displayMedium: s(base.displayMedium, 40, FontWeight.w800, spacing: -1, height: 1.1),
    displaySmall: s(base.displaySmall, 36, FontWeight.w800, spacing: -0.9, height: 1.15),
    headlineLarge: s(base.headlineLarge, 32, FontWeight.w800, spacing: -0.8, height: 1.2),
    headlineMedium: s(base.headlineMedium, 28, FontWeight.w800, spacing: -0.6, height: 1.2),
    headlineSmall: s(base.headlineSmall, 24, FontWeight.w800, spacing: -0.4, height: 1.25),
    titleLarge: s(base.titleLarge, 20, FontWeight.w700, spacing: -0.2, height: 1.3),
    titleMedium: s(base.titleMedium, 16, FontWeight.w700, height: 1.4),
    titleSmall: s(base.titleSmall, 14, FontWeight.w700, height: 1.4),
    bodyLarge: s(base.bodyLarge, 16, FontWeight.w400, height: 1.5),
    bodyMedium: s(base.bodyMedium, 14, FontWeight.w400, height: 1.5),
    bodySmall: s(base.bodySmall, 12, FontWeight.w500, height: 1.45).copyWith(color: scheme.onSurfaceVariant),
    labelLarge: s(base.labelLarge, 14, FontWeight.w700, height: 1.3),
    labelMedium: s(base.labelMedium, 12, FontWeight.w700, height: 1.3),
    labelSmall: s(base.labelSmall, 11, FontWeight.w700, spacing: 0.2, height: 1.3),
  );
}

final ThemeData lightTheme = buildTheme(Brightness.light);
final ThemeData darkTheme = buildTheme(Brightness.dark);
