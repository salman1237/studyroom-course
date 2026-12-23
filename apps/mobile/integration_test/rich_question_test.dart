// F033 on the phone (Testing_Standards §9): every rich field of the demo bundles in the APK renders with the phone's
// own fonts (Bangla shaping, maths glyphs, SVG) without an error, in English and Bangla at text scale 1.0 and 2.0.
// Then a few real questions are held on screen for a few seconds each, so they can be looked at (screencap).
// Run: flutter build apk --debug -t integration_test/rich_question_test.dart, install, launch, read logcat.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/content/rich_field.dart';
import 'package:studyroom_course/core/widgets/rich_question.dart';
import 'package:studyroom_course/l10n/generated/app_localizations.dart';

Future<List<Map<String, Object?>>> demoQuestions() async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  final paths = manifest.listAssets().where((a) => a.startsWith('assets/demo/') && a.endsWith('.json')).toList()
    ..sort();
  expect(paths, hasLength(4));
  return [
    for (final p in paths)
      for (final q in ((jsonDecode(await rootBundle.loadString(p)) as Map)['questions'] as List))
        (q as Map).cast<String, Object?>(),
  ];
}

List<RichField> fieldsOf(Map<String, Object?> q) => [
  RichField.fromJson(q['stem']),
  for (final o in (q['options']! as Map).values) RichField.fromJson(o),
  if (q['explanation'] != null) RichField.fromJson(q['explanation']),
];

Widget app(List<Widget> children, {Locale locale = const Locale('en'), double scale = 1, bool dark = false}) =>
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: scale,
        maxScaleFactor: scale,
        child: Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ),
      ),
    );

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('every rich field of the 4 demo bundles renders on the phone (EN 1.0, BN 2.0)', (tester) async {
    final questions = await demoQuestions();
    expect(questions, hasLength(329));
    for (final (locale, scale) in const [(Locale('en'), 1.0), (Locale('bn'), 2.0)]) {
      // In chunks, so each frame lays out a screenful of work, not the whole paper set.
      for (var i = 0; i < questions.length; i += 20) {
        final chunk = questions.skip(i).take(20);
        await tester.pumpWidget(
          app(
            [
              for (final q in chunk)
                for (final f in fieldsOf(q)) RichQuestion(f),
            ],
            locale: locale,
            scale: scale,
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'questions $i–${i + 19}');
        expect(tester.widgetList<Math>(find.byType(Math)).where((m) => m.parseError != null), isEmpty);
      }
    }
  });

  testWidgets('real questions held on screen to be looked at', (tester) async {
    final questions = {for (final q in await demoQuestions()) q['id'].toString(): q};
    Future<void> show(
      String label,
      List<String> ids, {
      Locale locale = const Locale('en'),
      double scale = 1,
      bool dark = false,
      bool skipStem = false,
    }) async {
      await tester.pumpWidget(
        app(
          [
            Text(label),
            for (final id in ids) ...fieldsOf(questions[id]!).skip(skipStem ? 1 : 0).map((f) => RichQuestion(f)),
          ],
          locale: locale,
          scale: scale,
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      debugPrint('F033-SHOW $label');
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 14)));
    }

    await show('1 fallback reaction 534404', ['534404']);
    await show('2 diagrams 534399', ['534399']);
    await show('3 diagrams dark 534399', ['534399'], dark: true);
    await show('4 maths + sub 534432', ['534432']);
    await show('5 bangla letter in maths 611213 + fallback 611208', ['611213', '611208'], locale: const Locale('bn'));
    await show('6 bn scale 2 534480', ['534480'], locale: const Locale('bn'), scale: 2);
    await show(
      '7 wide formulas bn 2.0 534432 options',
      ['534432'],
      locale: const Locale('bn'),
      scale: 2,
      skipStem: true,
    );
    await show('8 wide formula en 1.0 611226', ['611226']);
    await show(
      '9 wide formula bn 2.0 611226 options',
      ['611226'],
      locale: const Locale('bn'),
      scale: 2,
      skipStem: true,
    );
    debugPrint('F033-SHOW done');
  });
}
