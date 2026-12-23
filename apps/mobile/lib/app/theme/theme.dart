import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: AppPalette.seed, brightness: brightness);
  return ThemeData(
    colorScheme: scheme,
    brightness: brightness,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    extensions: [brightness == Brightness.dark ? AnswerColors.dark : AnswerColors.light],
    cardTheme: const CardThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.md))),
    ),
  );
}

final ThemeData lightTheme = buildTheme(Brightness.light);
final ThemeData darkTheme = buildTheme(Brightness.dark);
