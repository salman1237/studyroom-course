// F109: a paper's year on its cover and in a button's words, in the display language's digits.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';
import 'package:studyroom_course/features/papers/presentation/paper_cover.dart';
import 'package:studyroom_course/features/papers/presentation/paper_text.dart';
import 'package:studyroom_course/l10n/generated/app_localizations.dart';

import '../../../helpers/papers_fakes.dart';

void main() {
  test('the year on a cover: the two digits of its first year; nothing for one that can\'t be read', () {
    expect(coverYear('2025-26', 'en'), '25');
    expect(coverYear('2025-26', 'bn'), '২৫');
    expect(coverYear(' 2009-10', 'en'), '09');
    expect(coverYear('', 'en'), '');
    expect(coverYear('unknown', 'bn'), '');
  });

  for (final (language, plain) in [('en', '2025–26'), ('bn', '২০২৫–২৬')]) {
    testWidgets('the year in words ($language): with its set only where there is one', (tester) async {
      final words = <String>[];
      final sets = [testSet('DU_A_2025-26', '2025-26'), testSet('JU_A_2025-26_S2', '2025-26', setLabel: 'Set 2')];
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) {
              words
                ..clear()
                ..addAll([for (final SetSummary set in sets) paperYear(context, set)]);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(words, [plain, '$plain (Set 2)']);
    });
  }
}
