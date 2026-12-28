import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../domain/exam_paper.dart';

/// The option letters for a paper in [paperLanguage]: the Bangla letters (examLettersBangla) for a Bangla paper, A B C D for an English one (the
/// letters printed on the paper, whatever the app's language). In the order of `choices` (A-E; a four-option question
/// uses the first four, F105).
List<String> optionLetters(BuildContext context, String paperLanguage) {
  final l10n = context.l10n;
  final letters = (paperLanguage == 'bn' ? l10n.examLettersBangla : l10n.examLettersEnglish).split(',');
  // A string edited to anything but 5 letters must not break a running exam: the stored letters A-E are shown.
  return letters.length == choices.length ? letters : choices;
}

/// The time left as `mm:ss`, or `h:mm:ss` from an hour, in the display language's digits.
String timeLeftText(Duration left, String language) {
  final total = left.isNegative ? 0 : left.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return localDigits(h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}', language);
}

/// The note for a question shown but never scored (F106), or null for a scored one.
String? notScoredNote(BuildContext context, ExamQuestion q) {
  final l10n = context.l10n;
  return switch (q.notScored) {
    'figure_missing' => l10n.notScoredFigure,
    'display_broken' => l10n.notScoredBroken,
    'blank_option' => l10n.notScoredBlank,
    _ => null,
  };
}
