import 'package:material_ui/material_ui.dart';

import '../../../app/theme/icons.dart';
import '../../../app/theme/sheet.dart';
import '../domain/guide.dart';

/// The university's own colour, always the same one: a cover colour picked by its id. It says nothing by itself.
Color universityColor(University university) =>
    SheetPalette.cover(university.id.codeUnits.fold(0, (sum, c) => sum * 31 + c & 0xFFFF));

/// A university's short name (DU, BUET, or its Bangla form) in a round seal of its colour (Redesign 3.0); a building
/// when the guide has no short name (none is made up). A screen reader hears the short name, never the icon.
class UniversityMonogram extends StatelessWidget {
  const UniversityMonogram(this.university, {this.size = 50, super.key});

  final University university;
  final double size;

  @override
  Widget build(BuildContext context) {
    final short = university.shortOf(Localizations.localeOf(context).languageCode);
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.11),
      decoration: BoxDecoration(color: universityColor(university), shape: BoxShape.circle),
      alignment: Alignment.center,
      child: short == null
          ? Icon(AppIcons.universities, color: SheetPalette.onSheet, size: size * 0.46)
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: MediaQuery.withNoTextScaling(
                child: Text(
                  short,
                  maxLines: 1,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: SheetPalette.onSheet,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    fontSize: size * (short.length > 3 ? 0.28 : 0.36),
                  ),
                ),
              ),
            ),
    );
  }
}
