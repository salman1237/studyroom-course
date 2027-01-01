import 'package:material_ui/material_ui.dart';

import '../../../core/bubbles/bubble_field.dart';
import '../../../core/l10n/digits.dart';

/// The year a paper is of, written on its cover: "25" for 2025-26, in the display language's digits; empty when the
/// year can't be read.
String coverYear(String academicYear, String language) {
  final match = RegExp(r'^\d{2}(\d{2})').firstMatch(academicYear.trim());
  return match == null ? '' : localDigits(match.group(1)!, language);
}

/// The cover's year in bubbles. Decoration: the paper's name says the year.
class CoverYear extends StatelessWidget {
  const CoverYear(this.academicYear, {this.height = 13, this.animate = false, super.key});

  final String academicYear;
  final int height;
  final bool animate;

  @override
  Widget build(BuildContext context) => BubbleField(
    writeBubbles(coverYear(academicYear, Localizations.localeOf(context).languageCode), width: 20, height: height),
    margin: 1,
    marks: true,
    animate: animate,
  );
}
