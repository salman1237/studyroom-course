import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../domain/guide.dart';

/// A university's short name (DU, BUET, or its Bangla form) in a tinted rounded square (F098, Redesign 2.0); a building when the
/// guide has no short name (none is made up). A screen reader hears the short name, never the icon.
class UniversityMonogram extends StatelessWidget {
  const UniversityMonogram(this.university, {this.size = 52, this.onHero = false, super.key});

  final University university;
  final double size;

  /// On the gradient: a white square with the brand's indigo, as the Campus365 logo tile.
  final bool onHero;

  /// The short name's colour on the white square: 6.3:1 on white.
  static const heroInk = AppPalette.indigo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final language = Localizations.localeOf(context).languageCode;
    final short = university.shortOf(language);
    final (fill, ink) = onHero ? (Colors.white, heroInk) : (scheme.primaryContainer, scheme.onPrimaryContainer);
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(AppSpacing.xs + 2),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(onHero ? AppRadius.card : AppRadius.md),
      ),
      alignment: Alignment.center,
      child: short == null
          ? Icon(Icons.account_balance_rounded, color: ink, size: size * 0.46)
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: MediaQuery.withNoTextScaling(
                child: Text(
                  short,
                  maxLines: 1,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w800,
                    fontSize: size * (short.length > 3 ? 0.26 : 0.32),
                  ),
                ),
              ),
            ),
    );
  }
}
