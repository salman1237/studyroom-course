import 'package:material_ui/material_ui.dart';

/// Design tokens (docs/Mobile_Guidelines.md §5: Redesign 3.0, the OMR answer sheet). Widgets use these through the
/// theme, never raw values (Rule E7).
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

abstract final class AppRadius {
  static const double sm = 12;

  /// Cards.
  static const double card = 26;
  static const double lg = 34;

  /// The floating bottom bar.
  static const double bar = 32;
  static const double pill = 999;
}

abstract final class AppDurations {
  /// Taps, hovers and colour changes: 120 ms.
  static const Duration tap = Duration(milliseconds: 120);
  static const Duration short = Duration(milliseconds: 200);

  static const Duration medium = Duration(milliseconds: 300);

  /// The bottom bar's bubble filling in at the tapped tab.
  static const Duration navSpring = Duration(milliseconds: 220);

  /// A number in bubbles or a bar filling in.
  static const Duration fill = Duration(milliseconds: 600);
}

/// Easing curves, from the web's CSS.
abstract final class AppCurves {
  /// cubic-bezier(0.4, 0, 0.2, 1): the web's transitions.
  static const Curve standard = Cubic(0.4, 0, 0.2, 1);

  /// cubic-bezier(0.16, 1, 0.3, 1): fast out, soft landing.
  static const Curve enter = Cubic(0.2, 0.9, 0.25, 1);
}

abstract final class AppSizes {
  /// Minimum tap target (Rule E4).
  static const double minTapTarget = 48;

  /// Primary and secondary buttons.
  static const double buttonHeight = 56;
}

abstract final class AppFonts {
  /// Titles, numbers and buttons, Latin and Bangla (Redesign 3.0, F109).
  static const String display = 'BalooDa2';

  /// Reading, Latin and Bangla: Hind Siliguri (D-045, Redesign 3.0).
  static const String bangla = 'HindSiliguri';
}

/// Raw colours. Each text colour meets 4.5:1 on the surface it is used on (NFR-A3); test/app/theme_test.dart checks it.
abstract final class AppPalette {
  // Light.
  static const Color groundLight = Color(0xFFFFFFFF);
  static const Color cardLight = Color(0xFFF3F2F8);
  static const Color inkLight = Color(0xFF17143A);
  static const Color mutedLight = Color(0xFF5C5879);
  static const Color borderLight = Color(0xFFE6E4EF);

  // Dark.
  static const Color groundDark = Color(0xFF13111F);
  static const Color cardDark = Color(0xFF211E33);
  static const Color inkDark = Color(0xFFF3F1FB);
  static const Color mutedDark = Color(0xFFAEAAC8);
  static const Color borderDark = Color(0xFF2C2944);

  // Answer states (Rule E5: always with an icon and words). Light ones keep 4.5:1 on the ground and on a 10% tint
  // of themselves over a card or the ground (the review and drill tags draw words on such a tint).
  static const Color correctLight = Color(0xFF077A45);
  static const Color wrongLight = Color(0xFFC8281C);
  static const Color blankLight = Color(0xFF5C5879);
  static const Color heldLight = Color(0xFF9A5200);

  static const Color correctDark = Color(0xFF5FDC9D);
  static const Color wrongDark = Color(0xFFFF9488);
  static const Color blankDark = Color(0xFFAEAAC8);
  static const Color heldDark = Color(0xFFFFC26B);
}

/// Answer-state colours. Always paired with an icon and words, never colour alone (Rule E5). The plain ones are for
/// words and icons, `Soft` for the ground under them, `Fill` for a filled bubble with [onFill] in it.
@immutable
class AnswerColors extends ThemeExtension<AnswerColors> {
  const AnswerColors({
    required this.correct,
    required this.wrong,
    required this.blank,
    required this.held,
    required this.correctSoft,
    required this.wrongSoft,
    required this.heldSoft,
    required this.correctFill,
    required this.wrongFill,
    required this.heldFill,
    required this.onFill,
  });

  static const light = AnswerColors(
    correct: AppPalette.correctLight,
    wrong: AppPalette.wrongLight,
    blank: AppPalette.blankLight,
    held: AppPalette.heldLight,
    correctSoft: Color(0xFFDCF7E8),
    wrongSoft: Color(0xFFFFE6E2),
    heldSoft: Color(0xFFFFEFD2),
    correctFill: Color(0xFF08834D),
    wrongFill: Color(0xFFD92F23),
    heldFill: Color(0xFFFF9F1A),
    onFill: Color(0xFFFFFFFF),
  );

  static const dark = AnswerColors(
    correct: AppPalette.correctDark,
    wrong: AppPalette.wrongDark,
    blank: AppPalette.blankDark,
    held: AppPalette.heldDark,
    correctSoft: Color(0xFF113526),
    wrongSoft: Color(0xFF421A1A),
    heldSoft: Color(0xFF3B2A10),
    correctFill: Color(0xFF2FC47D),
    wrongFill: Color(0xFFFF6B5E),
    heldFill: Color(0xFFFF9F1A),
    onFill: Color(0xFF13111F),
  );

  static AnswerColors of(BuildContext context) => Theme.of(context).extension<AnswerColors>() ?? light;

  final Color correct;
  final Color wrong;
  final Color blank;
  final Color held;
  final Color correctSoft;
  final Color wrongSoft;
  final Color heldSoft;
  final Color correctFill;
  final Color wrongFill;
  final Color heldFill;
  final Color onFill;

  @override
  AnswerColors copyWith() => this;

  @override
  AnswerColors lerp(AnswerColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AnswerColors(
      correct: mix(correct, other.correct),
      wrong: mix(wrong, other.wrong),
      blank: mix(blank, other.blank),
      held: mix(held, other.held),
      correctSoft: mix(correctSoft, other.correctSoft),
      wrongSoft: mix(wrongSoft, other.wrongSoft),
      heldSoft: mix(heldSoft, other.heldSoft),
      correctFill: mix(correctFill, other.correctFill),
      wrongFill: mix(wrongFill, other.wrongFill),
      heldFill: mix(heldFill, other.heldFill),
      onFill: mix(onFill, other.onFill),
    );
  }
}

/// The paper's surfaces and inks and the bottom bar's, beside the ColorScheme.
@immutable
class BrandColors extends ThemeExtension<BrandColors> {
  const BrandColors({
    required this.ground,
    required this.card,
    required this.ink,
    required this.muted,
    required this.border,
    required this.navSurface,
    required this.navInactive,
    required this.navShadow,
  });

  static const light = BrandColors(
    ground: AppPalette.groundLight,
    card: AppPalette.cardLight,
    ink: AppPalette.inkLight,
    muted: AppPalette.mutedLight,
    border: AppPalette.borderLight,
    navSurface: AppPalette.groundLight,
    navInactive: AppPalette.mutedLight,
    navShadow: [
      BoxShadow(color: Color(0x4717143A), blurRadius: 34, offset: Offset(0, 14), spreadRadius: -10),
      BoxShadow(color: Color(0x0F17143A), blurRadius: 2, offset: Offset(0, 1)),
    ],
  );

  static const dark = BrandColors(
    ground: AppPalette.groundDark,
    card: AppPalette.cardDark,
    ink: AppPalette.inkDark,
    muted: AppPalette.mutedDark,
    border: AppPalette.borderDark,
    navSurface: AppPalette.cardDark,
    navInactive: AppPalette.mutedDark,
    navShadow: [BoxShadow(color: Color(0xBF000000), blurRadius: 34, offset: Offset(0, 16), spreadRadius: -10)],
  );

  static BrandColors of(BuildContext context) => Theme.of(context).extension<BrandColors>() ?? light;

  final Color ground;
  final Color card;
  final Color ink;
  final Color muted;
  final Color border;

  final Color navSurface;
  final Color navInactive;
  final List<BoxShadow> navShadow;

  @override
  BrandColors copyWith({
    Color? ground,
    Color? card,
    Color? ink,
    Color? muted,
    Color? border,
    Color? navSurface,
    Color? navInactive,
    List<BoxShadow>? navShadow,
  }) => BrandColors(
    ground: ground ?? this.ground,
    card: card ?? this.card,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    border: border ?? this.border,
    navSurface: navSurface ?? this.navSurface,
    navInactive: navInactive ?? this.navInactive,
    navShadow: navShadow ?? this.navShadow,
  );

  @override
  BrandColors lerp(BrandColors? other, double t) {
    if (other == null) return this;
    return BrandColors(
      ground: Color.lerp(ground, other.ground, t)!,
      card: Color.lerp(card, other.card, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      border: Color.lerp(border, other.border, t)!,
      navSurface: Color.lerp(navSurface, other.navSurface, t)!,
      navInactive: Color.lerp(navInactive, other.navInactive, t)!,
      navShadow: BoxShadow.lerpList(navShadow, other.navShadow, t)!,
    );
  }
}
