import 'package:material_ui/material_ui.dart';

/// Design tokens (docs/Mobile_Guidelines.md §5). Widgets use these through the theme, never raw values (Rule E7).
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class AppRadius {
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
}

abstract final class AppDurations {
  static const Duration tap = Duration(milliseconds: 80);
  static const Duration short = Duration(milliseconds: 200);
  static const Duration medium = Duration(milliseconds: 300);
}

abstract final class AppSizes {
  /// Minimum tap target (Rule E4).
  static const double minTapTarget = 48;
}

abstract final class AppPalette {
  static const Color seed = Color(0xFF0F766E);

  static const Color correctLight = Color(0xFF1B7F3B);
  static const Color wrongLight = Color(0xFFC62828);
  static const Color blankLight = Color(0xFF616161);
  static const Color heldLight = Color(0xFFB26A00);

  static const Color correctDark = Color(0xFF7BD88F);
  static const Color wrongDark = Color(0xFFFF8A80);
  static const Color blankDark = Color(0xFFBDBDBD);
  static const Color heldDark = Color(0xFFFFC266);
}

/// Answer-state colours. Always paired with an icon and words, never colour alone (Rule E5).
@immutable
class AnswerColors extends ThemeExtension<AnswerColors> {
  const AnswerColors({required this.correct, required this.wrong, required this.blank, required this.held});

  static const light = AnswerColors(
    correct: AppPalette.correctLight,
    wrong: AppPalette.wrongLight,
    blank: AppPalette.blankLight,
    held: AppPalette.heldLight,
  );

  static const dark = AnswerColors(
    correct: AppPalette.correctDark,
    wrong: AppPalette.wrongDark,
    blank: AppPalette.blankDark,
    held: AppPalette.heldDark,
  );

  final Color correct;
  final Color wrong;
  final Color blank;
  final Color held;

  @override
  AnswerColors copyWith({Color? correct, Color? wrong, Color? blank, Color? held}) => AnswerColors(
    correct: correct ?? this.correct,
    wrong: wrong ?? this.wrong,
    blank: blank ?? this.blank,
    held: held ?? this.held,
  );

  @override
  AnswerColors lerp(AnswerColors? other, double t) {
    if (other == null) return this;
    return AnswerColors(
      correct: Color.lerp(correct, other.correct, t)!,
      wrong: Color.lerp(wrong, other.wrong, t)!,
      blank: Color.lerp(blank, other.blank, t)!,
      held: Color.lerp(held, other.held, t)!,
    );
  }
}
