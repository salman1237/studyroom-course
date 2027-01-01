import 'package:material_ui/material_ui.dart';

import 'sheet.dart';
import 'tokens.dart';

/// The app's theme (Redesign 3.0, F109): an OMR answer sheet. White paper with quiet violet-grey panels, no borders or
/// shadows; the pen's ink for what is chosen and the one main action; the sheet's colour ([SheetColors]) for the one
/// loud ground. Baloo Da 2 for titles, numbers and buttons, Hind Siliguri for reading.
ThemeData buildTheme(Brightness brightness, [SheetColor sheetColor = SheetColor.pencil]) {
  final dark = brightness == Brightness.dark;
  final brand = dark ? BrandColors.dark : BrandColors.light;
  final answers = dark ? AnswerColors.dark : AnswerColors.light;
  final sheet = SheetColors.of(brightness, sheetColor);
  final scheme = ColorScheme.fromSeed(seedColor: PenColors.body, brightness: brightness).copyWith(
    primary: sheet.pen,
    onPrimary: sheet.onPen,
    primaryContainer: sheet.penSoft,
    onPrimaryContainer: sheet.penInk,
    secondary: sheet.penInk,
    onSecondary: sheet.onPen,
    secondaryContainer: sheet.penSoft,
    onSecondaryContainer: sheet.penInk,
    tertiary: answers.held,
    onTertiary: brand.ground,
    tertiaryContainer: answers.heldSoft,
    onTertiaryContainer: answers.held,
    error: answers.wrong,
    onError: brand.ground,
    errorContainer: answers.wrongSoft,
    onErrorContainer: answers.wrong,
    surface: brand.ground,
    onSurface: brand.ink,
    onSurfaceVariant: brand.muted,
    surfaceContainerLowest: brand.ground,
    surfaceContainerLow: brand.card,
    surfaceContainer: brand.card,
    surfaceContainerHigh: sheet.mist2,
    surfaceContainerHighest: sheet.mist2,
    outline: sheet.control,
    outlineVariant: brand.border,
    surfaceTint: Colors.transparent,
  );
  final text = _textTheme(Typography.material2021(platform: TargetPlatform.android).englishLike, scheme);
  const pill = StadiumBorder();
  const buttonSize = Size(64, AppSizes.buttonHeight);
  final buttonText = text.labelLarge!.copyWith(fontSize: 19, fontWeight: FontWeight.w700, height: 1.2);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
    fontFamily: AppFonts.bangla,
    textTheme: text,
    scaffoldBackgroundColor: brand.ground,
    canvasColor: brand.ground,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashFactory: InkSparkle.splashFactory,
    extensions: [answers, brand, sheet],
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
      shape: RoundedRectangleBorder(borderRadius: const BorderRadius.all(Radius.circular(AppRadius.card))),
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
        foregroundColor: brand.ink,
        side: BorderSide(color: sheet.control, width: 1.7),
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
      shape: const StadiumBorder(),
      side: BorderSide.none,
      backgroundColor: brand.card,
      selectedColor: scheme.primaryContainer,
      labelStyle: text.labelLarge,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: brand.card,
      errorMaxLines: 4, // the whole message, also at a large text size
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.lg),
      border: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.pill)),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.pill)),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(28)),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: brand.ground,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.lg))),
      titleTextStyle: text.titleLarge!.copyWith(fontWeight: FontWeight.w800, color: brand.ink),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: brand.ground,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: sheet.ring,
      dragHandleSize: const Size(44, 5),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: brand.ink,
      contentTextStyle: text.bodyMedium!.copyWith(color: brand.ground),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(28))),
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

/// The type scale: Baloo Da 2 where a thing is named or counted, Hind Siliguri where it is read. Bangla needs the
/// taller lines; no word is under 13.
TextTheme _textTheme(TextTheme base, ColorScheme scheme) {
  TextStyle s(TextStyle? b, String family, double size, FontWeight weight, double height, [double spacing = 0]) =>
      b!.copyWith(
        fontFamily: family,
        fontFamilyFallback: const [AppFonts.bangla],
        fontSize: size,
        fontWeight: weight,
        letterSpacing: spacing,
        height: height,
        color: scheme.onSurface,
      );
  const title = AppFonts.display;
  const read = AppFonts.bangla;
  return TextTheme(
    displayLarge: s(base.displayLarge, title, 46, FontWeight.w700, 1.1, -0.5),
    displayMedium: s(base.displayMedium, title, 42, FontWeight.w700, 1.12, -0.5),
    displaySmall: s(base.displaySmall, title, 38, FontWeight.w700, 1.16),
    headlineLarge: s(base.headlineLarge, title, 34, FontWeight.w700, 1.18),
    headlineMedium: s(base.headlineMedium, title, 30, FontWeight.w700, 1.2),
    headlineSmall: s(base.headlineSmall, title, 25, FontWeight.w700, 1.25),
    titleLarge: s(base.titleLarge, title, 22, FontWeight.w700, 1.3),
    titleMedium: s(base.titleMedium, title, 18.5, FontWeight.w600, 1.3),
    titleSmall: s(base.titleSmall, title, 17, FontWeight.w600, 1.3),
    bodyLarge: s(base.bodyLarge, read, 17, FontWeight.w400, 1.5),
    bodyMedium: s(base.bodyMedium, read, 15.5, FontWeight.w400, 1.5),
    bodySmall: s(base.bodySmall, read, 14.5, FontWeight.w400, 1.45).copyWith(color: scheme.onSurfaceVariant),
    labelLarge: s(base.labelLarge, title, 16.5, FontWeight.w600, 1.3),
    labelMedium: s(base.labelMedium, title, 15, FontWeight.w600, 1.3),
    labelSmall: s(base.labelSmall, title, 13.5, FontWeight.w600, 1.25),
  );
}

final ThemeData lightTheme = themeFor(Brightness.light, SheetColor.pencil);
final ThemeData darkTheme = themeFor(Brightness.dark, SheetColor.pencil);

final _themes = <(Brightness, SheetColor), ThemeData>{};

/// The theme with the student's sheet colour, built once each.
ThemeData themeFor(Brightness brightness, SheetColor sheet) =>
    _themes[(brightness, sheet)] ??= buildTheme(brightness, sheet);
