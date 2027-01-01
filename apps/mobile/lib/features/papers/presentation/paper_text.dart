import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../domain/exact.dart';
import '../data/catalog.dart';

/// "2025–26 admission test", with the set label when there is one ("… (Set 2)"), in the display language.
String paperName(BuildContext context, SetSummary set) {
  final l10n = context.l10n;
  final name = l10n.homePaperName(set.yearLabel.of(Localizations.localeOf(context).languageCode));
  final setLabel = set.setLabel;
  return setLabel == null ? name : l10n.homePaperWithSet(name, setLabel);
}

/// A decimal (at most 2 places, as SetSummary allows) as short as it is exact ("0.25", "0.2", "1"), in the display
/// language's digits. Never through a double.
String shortDecimal(Exact value, String language) {
  final places = [0, 1, 2].firstWhere(value.fits);
  return localDigits(value.format(places), language);
}

/// "−0.25 for each wrong answer" or "No negative marking".
String negativeMarkingText(BuildContext context, Exact negative) {
  final l10n = context.l10n;
  return negative == Exact.zero
      ? l10n.papersNoNegative
      : l10n.papersNegative(shortDecimal(negative, Localizations.localeOf(context).languageCode));
}

/// "1.25 marks for each right answer", for a paper that gives other than 1 (F115); null for the others.
String? ownMarkText(BuildContext context, Exact? mark) =>
    mark == null ? null : context.l10n.papersOwnMark(shortDecimal(mark, Localizations.localeOf(context).languageCode));

/// The paper's year, with its set where a year has several: "2024–25", "2022–23 (Set 1)". Short, for a button.
String paperYear(BuildContext context, SetSummary set) {
  final year = set.yearLabel.of(Localizations.localeOf(context).languageCode);
  return switch (set.setLabel) {
    final label? => context.l10n.homePaperWithSet(year, label),
    null => year,
  };
}
