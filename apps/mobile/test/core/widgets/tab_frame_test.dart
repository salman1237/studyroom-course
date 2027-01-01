// FR-1.2, F109: a tab keeps its title, and in the demo the badge, while it loads and when it can't be read.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/app/nav_bar.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/widgets/demo_badge.dart';
import 'package:studyroom_course/features/practice/data/practice_data.dart';
import 'package:studyroom_course/features/progress/data/progress_data.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/guide_fakes.dart';

void main() {
  for (final failing in [true, false]) {
    testWidgets('demo, ${failing ? 'failing' : 'loading'}: Practice, Progress and Universities', (tester) async {
      Future<Never> never() async =>
          failing ? throw const CourseApiUnavailable('test') : await Completer<Never>().future;
      await pumpApp(
        tester,
        token: null,
        guide: FakeGuideRepository(never),
        overrides: [
          practiceSetupProvider.overrideWith((ref) => never()),
          progressProvider.overrideWith((ref) => never()),
        ],
      );
      await tester.ensureVisible(find.text('Look around first'));
      await tester.tap(find.text('Look around first'));
      await tester.pumpAndSettle();
      for (final (tab, title) in [('Practice', 'Practice'), ('Progress', 'Progress'), ('Unis', 'Universities')]) {
        await tester.tap(find.descendant(of: find.byType(AppNavBar), matching: find.text(tab)));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(screenTitle(title), findsOneWidget, reason: tab);
        expect(find.byType(DemoBadge), findsOneWidget, reason: tab);
      }
    });
  }
}
