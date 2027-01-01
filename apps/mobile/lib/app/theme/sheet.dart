import 'package:material_ui/material_ui.dart';

/// The colour of the student's OMR sheet, the app's one loud ground (Redesign 3.0, F109). The student chooses it in
/// Settings; [pencil] until then. The name is what is stored on the device: never rename one.
enum SheetColor {
  pencil(Color(0xFFFFCF24)),
  rose(Color(0xFFFFB3CB)),
  mint(Color(0xFF7BE5BD)),
  sky(Color(0xFF8FD4FF)),
  coral(Color(0xFFFF9670));

  const SheetColor(this.color);

  final Color color;

  static SheetColor byName(String? name) => values.firstWhere((s) => s.name == name, orElse: () => pencil);
}

/// The covers of the papers, by the paper's place in the list; always with [SheetPalette.onSheet] on them.
abstract final class SheetPalette {
  static const Color onSheet = Color(0xFF17143A);
  static const List<Color> covers = [
    Color(0xFFFFCF24),
    Color(0xFF8FD4FF),
    Color(0xFFFFB3CB),
    Color(0xFF7BE5BD),
    Color(0xFFC9B8FF),
    Color(0xFFFF9F7D),
  ];

  static Color cover(int index) => covers[index % covers.length];
}

/// The drawn ballpoint pen (decoration): the same in both themes, but for its body, which follows [SheetColors.pen].
abstract final class PenColors {
  static const Color body = Color(0xFF3B2FFF);
  static const Color shade = Color(0xFF2519C9);
  static const Color tip = Color(0xFFC3C6D4);
  static const Color tipShade = Color(0xFF9296AB);
  static const Color barrel = Color(0xFFFFFFFF);
  static const Color barrelShade = Color(0xFFDDDFEB);
}

/// The colours of the sheet, the pen and the paper round them, beside the ColorScheme.
@immutable
class SheetColors extends ThemeExtension<SheetColors> {
  const SheetColors({
    required this.mist,
    required this.mist2,
    required this.ring,
    required this.control,
    required this.pen,
    required this.penDeep,
    required this.penSoft,
    required this.penInk,
    required this.onPen,
    required this.hero,
    required this.onHero,
    required this.heroDot,
    required this.heroRing,
  });

  factory SheetColors.of(Brightness brightness, SheetColor sheet) => brightness == Brightness.light
      ? SheetColors(
          mist: const Color(0xFFF3F2F8),
          mist2: const Color(0xFFE7E5F0),
          ring: const Color(0xFFC4C1D6),
          control: const Color(0xFF8986A3),
          pen: const Color(0xFF3B2FFF),
          penDeep: const Color(0xFF2519C9),
          penSoft: const Color(0xFFE8E6FF),
          penInk: const Color(0xFF2D20E0),
          onPen: const Color(0xFFFFFFFF),
          hero: sheet.color,
          onHero: SheetPalette.onSheet,
          heroDot: SheetPalette.onSheet,
          heroRing: const Color(0x4217143A),
        )
      : SheetColors(
          mist: const Color(0xFF1E1B2F),
          mist2: const Color(0xFF2B2742),
          ring: const Color(0xFF4B476A),
          control: const Color(0xFF7F7A9F),
          pen: const Color(0xFFA29BFF),
          penDeep: const Color(0xFF7A70F5),
          penSoft: const Color(0xFF2B2756),
          penInk: const Color(0xFFBCB6FF),
          onPen: const Color(0xFF151038),
          // At night the sheet is dark and its colour is in the bubbles.
          hero: const Color(0xFF1E1B2F),
          onHero: const Color(0xFFFFFFFF),
          heroDot: sheet.color,
          heroRing: const Color(0x2BFFFFFF),
        );

  /// Quiet grounds: a control's track, a pressed row.
  final Color mist;
  final Color mist2;

  /// A printed ring on paper (decoration), and the outline of something to tap (3:1).
  final Color ring;
  final Color control;

  /// The ballpoint: the one main action and what is chosen.
  final Color pen;
  final Color penDeep;
  final Color penSoft;

  /// Words in the pen's colour, on paper or [penSoft].
  final Color penInk;
  final Color onPen;

  /// The sheet: its ground, words, filled bubbles and printed rings.
  final Color hero;
  final Color onHero;
  final Color heroDot;
  final Color heroRing;

  /// The same colours on a paper's [cover], which is bright in either theme.
  SheetColors onCover(Color cover) => SheetColors(
    mist: mist,
    mist2: mist2,
    ring: ring,
    control: control,
    pen: pen,
    penDeep: penDeep,
    penSoft: penSoft,
    penInk: penInk,
    onPen: onPen,
    hero: cover,
    onHero: SheetPalette.onSheet,
    heroDot: SheetPalette.onSheet,
    heroRing: const Color(0x3317143A),
  );

  static SheetColors read(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<SheetColors>() ?? SheetColors.of(theme.brightness, SheetColor.pencil);
  }

  @override
  SheetColors copyWith() => this;

  @override
  SheetColors lerp(SheetColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return SheetColors(
      mist: mix(mist, other.mist),
      mist2: mix(mist2, other.mist2),
      ring: mix(ring, other.ring),
      control: mix(control, other.control),
      pen: mix(pen, other.pen),
      penDeep: mix(penDeep, other.penDeep),
      penSoft: mix(penSoft, other.penSoft),
      penInk: mix(penInk, other.penInk),
      onPen: mix(onPen, other.onPen),
      hero: mix(hero, other.hero),
      onHero: mix(onHero, other.onHero),
      heroDot: mix(heroDot, other.heroDot),
      heroRing: mix(heroRing, other.heroRing),
    );
  }
}
