// F042 end to end: the Progress screen from mocks stored on the phone (StoredActivity, no fake activity), graded by
// the paper each ran.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/papers_fakes.dart';

void main() {
  testWidgets('subjects, the weakest and the paper card from stored mocks; held never counted', (tester) async {
    final db = memoryDatabase();
    // A paper of 12 physics questions (p12 held) and 2 chemistry ones.
    final bundle = paperText(
      noteCode: 'DU_A_2025-26',
      questions: [
        for (var i = 1; i <= 12; i++) ('p$i', 'physics', 'A', i == 12, false),
        ('c1', 'chemistry', 'B', false, false),
        ('c2', 'chemistry', 'B', false, false),
      ],
    );
    await tester.runAsync(() async {
      await seedSubmittedExam(
        db,
        attemptId: 'm1',
        startedAt: DateTime.now().toUtc().subtract(const Duration(days: 1)),
        bundle: bundle,
        result: resultText(percent: '30.8'),
        // p1-p3 right, p4-p11 wrong (8), p12 held (not an answer), c1 right, c2 blank
        answers: {for (var i = 1; i <= 12; i++) 'p$i': i <= 3 ? 'A' : 'C', 'c1': 'B'},
      );
    });
    await pumpApp(tester, database: db, papers: FakePapersRepository());
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go(Routes.progress);
    await tester.pumpAndSettle();
    // the chart counts the mock's 12 answers (11 physics, 1 chemistry; the held and the blank are none) on the day
    // it was handed in, inside the last 7 days (F097)
    expect(find.descendant(of: find.byKey(const Key('answered-total')), matching: find.text('12')), findsOneWidget);
    final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    for (var i = 0; i < 20 && find.textContaining('weakest subject so far').evaluate().isEmpty; i++) {
      await tester.drag(down.last, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    expect(find.text('Physics is your weakest subject so far: 27.3% right of 11 answers.'), findsOneWidget);
    for (var i = 0; i < 20 && find.text('1 mock taken').evaluate().isEmpty; i++) {
      await tester.drag(down.last, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    expect(find.text('1 right of 1 answer'), findsOneWidget); // chemistry: the blank c2 is no answer
    expect(find.text('1 mock taken'), findsWidgets);
  });
}
