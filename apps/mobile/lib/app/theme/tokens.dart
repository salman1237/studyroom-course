import 'package:material_ui/material_ui.dart';

/// Design tokens (docs/Mobile_Guidelines.md §5, D-045: the Campus365 web's look). Widgets use these through the
/// theme, never raw values (Rule E7).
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

  /// Cards.
  static const double card = 20;
  static const double lg = 24;

  /// The floating bottom bar.
  static const double bar = 26;
  static const double pill = 999;
}

abstract final class AppDurations {
  /// Taps, hovers and colour changes: 150 ms, as on the web.
  static const Duration tap = Duration(milliseconds: 150);
  static const Duration short = Duration(milliseconds: 200);

  /// A screen or a card coming in.
  static const Duration enter = Duration(milliseconds: 280);
  static const Duration medium = Duration(milliseconds: 300);

  /// The active tab's icon lifting.
  static const Duration lift = Duration(milliseconds: 360);

  /// The bottom bar's bubble springing to the tapped tab.
  static const Duration navSpring = Duration(milliseconds: 420);

  /// A mark counting up, a bar or ring filling in.
  static const Duration fill = Duration(milliseconds: 600);

  /// A score or readiness ring filling from zero when its screen opens (Redesign 2.0).
  static const Duration ring = Duration(milliseconds: 1000);
}

/// Easing curves, from the web's CSS.
abstract final class AppCurves {
  /// cubic-bezier(0.4, 0, 0.2, 1): the web's transitions.
  static const Curve standard = Cubic(0.4, 0, 0.2, 1);

  /// cubic-bezier(0.34, 1.56, 0.64, 1): overshoots a little, then settles.
  static const Curve spring = Cubic(0.34, 1.56, 0.64, 1);

  /// cubic-bezier(0.16, 1, 0.3, 1): fast out, soft landing.
  static const Curve enter = Cubic(0.16, 1, 0.3, 1);
}

abstract final class AppSizes {
  /// Minimum tap target (Rule E4).
  static const double minTapTarget = 48;

  /// Primary and secondary buttons.
  static const double buttonHeight = 52;
}

abstract final class AppFonts {
  /// Latin: Plus Jakarta Sans, as on the Campus365 web.
  static const String sans = 'PlusJakartaSans';

  /// Bangla: Hind Siliguri, the fallback for every glyph Plus Jakarta Sans lacks (D-045).
  static const String bangla = 'HindSiliguri';
}

/// Raw colours. Each text colour meets 4.5:1 on the surface it is used on (NFR-A3); test/app/theme_test.dart checks it.
abstract final class AppPalette {
  // Brand, from the web: indigo -> violet -> fuchsia.
  static const Color indigo = Color(0xFF4F46E5);
  static const Color indigoDeep = Color(0xFF4338CA);
  static const Color indigoSoft = Color(0xFF818CF8);
  static const Color violet = Color(0xFF7C3AED);
  static const Color violetSoft = Color(0xFFA78BFA);
  static const Color fuchsia = Color(0xFFD946EF);

  /// The hero gradient's last stop: white text on #D946EF is only 3.5:1, on #C026D3 it is 4.7:1.
  static const Color fuchsiaDeep = Color(0xFFC026D3);

  // Lighter starts for the Course home tiles' gradients (white icons only, no words on them).
  static const Color indigoBright = Color(0xFF6366F1);
  static const Color violetBright = Color(0xFF8B5CF6);
  static const Color sky = Color(0xFF0EA5E9);

  /// The result's "New personal best" pill (F095): dark brown on yellow, in either theme (it sits on the gradient).
  static const Color bestFill = Color(0xFFFFD60A);
  static const Color bestInk = Color(0xFF422006);

  /// The result's confetti for a new personal best (F095): decoration only, never words.
  static const List<Color> confetti = [
    Color(0xFFFFD60A),
    Color(0xFF00E5A0),
    Color(0xFFFF6B35),
    Color(0xFF00D2FF),
    Color(0xFFEC4899),
  ];

  // Light.
  static const Color groundLight = Color(0xFFF5F7FB);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color inkLight = Color(0xFF0F172A);
  static const Color mutedLight = Color(0xFF475569);
  static const Color borderLight = Color(0xFFE5E7EB);
  static const Color outlineLight = Color(0xFF64748B);

  /// A segmented control's track in light mode (F090).
  static const Color trackLight = Color(0xFFE9EDF5);

  /// A dark shade for chips and buttons on the hero gradient (F098): white words on it keep 4.5:1 on every stop (a
  /// white tint would take the fuchsia end below it).
  static const Color heroShade = Color(0x29000000);

  /// The thin outline of those chips and buttons (decoration: their words carry the meaning).
  static const Color heroOutline = Color(0x8AFFFFFF);

  // Dark, from the web's dark theme.
  static const Color groundDark = Color(0xFF080C16);
  static const Color cardDark = Color(0xFF0C1322);
  static const Color inkDark = Color(0xFFE2E8F0);
  static const Color mutedDark = Color(0xFF94A3B8);
  static const Color borderDark = Color(0xFF1E293B);
  static const Color outlineDark = Color(0xFF64748B);

  // Answer states (Rule E5: always with an icon and words). Light ones keep 4.5:1 on the ground and on a 10% tint
  // of themselves over a card or the ground (the review and drill tags draw words on such a tint).
  static const Color correctLight = Color(0xFF136C35);
  static const Color wrongLight = Color(0xFFB91C1C);
  static const Color blankLight = Color(0xFF475569);
  static const Color heldLight = Color(0xFF9A4409);

  static const Color correctDark = Color(0xFF4ADE80);
  static const Color wrongDark = Color(0xFFF87171);
  static const Color blankDark = Color(0xFF94A3B8);
  static const Color heldDark = Color(0xFFFBBF24);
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

/// The brand's surfaces, gradients and shadows, beside the ColorScheme.
@immutable
class BrandColors extends ThemeExtension<BrandColors> {
  const BrandColors({
    required this.ground,
    required this.card,
    required this.ink,
    required this.muted,
    required this.border,
    required this.heroGradient,
    required this.accentGradient,
    required this.glow,
    required this.cardShadow,
    required this.navSurface,
    required this.navInactive,
    required this.navShadow,
  });

  static const _hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppPalette.indigo, AppPalette.violet, AppPalette.fuchsiaDeep],
  );

  static const _accent = LinearGradient(colors: [AppPalette.indigo, AppPalette.violet, AppPalette.fuchsia]);

  /// The bottom bar's selected pill (F090). Indigo to violet only: white 11 sp labels keep 4.5:1 on every stop,
  /// which the fuchsia end of the accent gradient does not.
  static const navPill = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppPalette.indigo, AppPalette.violet],
  );

  static const light = BrandColors(
    ground: AppPalette.groundLight,
    card: AppPalette.cardLight,
    ink: AppPalette.inkLight,
    muted: AppPalette.mutedLight,
    border: AppPalette.borderLight,
    heroGradient: _hero,
    accentGradient: _accent,
    glow: [BoxShadow(color: Color(0x594F46E5), blurRadius: 28, offset: Offset(0, 14), spreadRadius: -10)],
    cardShadow: [BoxShadow(color: Color(0x0F0F172A), blurRadius: 16, offset: Offset(0, 6), spreadRadius: -6)],
    navSurface: Color(0xF2FFFFFF),
    navInactive: AppPalette.outlineLight,
    navShadow: [
      BoxShadow(color: Color(0x804F46E5), blurRadius: 40, offset: Offset(0, 22), spreadRadius: -20),
      BoxShadow(color: Color(0x0F0F172A), blurRadius: 12, offset: Offset(0, 4)),
    ],
  );

  static const dark = BrandColors(
    ground: AppPalette.groundDark,
    card: AppPalette.cardDark,
    ink: AppPalette.inkDark,
    muted: AppPalette.mutedDark,
    border: AppPalette.borderDark,
    heroGradient: _hero,
    accentGradient: _accent,
    glow: [BoxShadow(color: Color(0x667C3AED), blurRadius: 28, offset: Offset(0, 14), spreadRadius: -10)],
    cardShadow: [],
    navSurface: Color(0xF20E1629),
    navInactive: AppPalette.mutedDark,
    navShadow: [BoxShadow(color: Color(0x998B5CF6), blurRadius: 40, offset: Offset(0, 22), spreadRadius: -20)],
  );

  static BrandColors of(BuildContext context) => Theme.of(context).extension<BrandColors>() ?? light;

  final Color ground;
  final Color card;
  final Color ink;
  final Color muted;
  final Color border;

  /// Behind white text (hero cards, the primary button): every stop is at least 4.5:1 against white.
  final Gradient heroGradient;

  /// Behind icons only (the bottom bar's bubble, rings).
  final Gradient accentGradient;
  final List<BoxShadow> glow;
  final List<BoxShadow> cardShadow;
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
    Gradient? heroGradient,
    Gradient? accentGradient,
    List<BoxShadow>? glow,
    List<BoxShadow>? cardShadow,
    Color? navSurface,
    Color? navInactive,
    List<BoxShadow>? navShadow,
  }) => BrandColors(
    ground: ground ?? this.ground,
    card: card ?? this.card,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    border: border ?? this.border,
    heroGradient: heroGradient ?? this.heroGradient,
    accentGradient: accentGradient ?? this.accentGradient,
    glow: glow ?? this.glow,
    cardShadow: cardShadow ?? this.cardShadow,
    navSurface: navSurface ?? this.navSurface,
    navInactive: navInactive ?? this.navInactive,
    navShadow: navShadow ?? this.navShadow,
  );

  @override
  BrandColors lerp(BrandColors? other, double t) {
    if (other == null) return this;
    final near = t < 0.5 ? this : other;
    return BrandColors(
      ground: Color.lerp(ground, other.ground, t)!,
      card: Color.lerp(card, other.card, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      border: Color.lerp(border, other.border, t)!,
      heroGradient: near.heroGradient,
      accentGradient: near.accentGradient,
      glow: BoxShadow.lerpList(glow, other.glow, t)!,
      cardShadow: BoxShadow.lerpList(cardShadow, other.cardShadow, t)!,
      navSurface: Color.lerp(navSurface, other.navSurface, t)!,
      navInactive: Color.lerp(navInactive, other.navInactive, t)!,
      navShadow: BoxShadow.lerpList(navShadow, other.navShadow, t)!,
    );
  }
}
