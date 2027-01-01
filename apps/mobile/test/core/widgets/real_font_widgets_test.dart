// F109: shared widgets at text scale 2.0 on a 360 dp phone in the app's own fonts: no word split, nothing cut short.
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/theme/theme.dart';
import 'package:studyroom_course/core/widgets/figure_row.dart';
import 'package:studyroom_course/core/widgets/switch_row.dart';

import '../../helpers/real_fonts.dart';

Future<void> pump(
  WidgetTester tester,
  Widget child, {
  ThemeData? theme,
  double textScale = 1,
  bool reduceMotion = false,
  Size size = const Size(400, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? lightTheme,
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: reduceMotion),
        child: app!,
      ),
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    ),
  );
}

/// Every word of [text] fits on a line of its paragraph, so wrapping never splits a word.
void expectWordsWhole(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  for (final word in text.split(RegExp(r'\s+'))) {
    final painter = TextPainter(
      text: TextSpan(text: word, style: paragraph.text.style),
      textDirection: TextDirection.ltr,
      textScaler: paragraph.textScaler,
    )..layout();
    expect(painter.width, lessThanOrEqualTo(paragraph.size.width + 0.5), reason: '"$word" in "$text"');
    painter.dispose();
  }
}

void main() {
  setUpAll(loadRealFonts);

  const figures = [Figure(value: '6', label: 'days'), Figure(value: '1,284', label: 'answers')];

  for (final (lang, items) in const [
    ('en', figures),
    ('bn', [Figure(value: '৬', label: 'টানা দিন'), Figure(value: '১,২৮৪', label: 'উত্তর')]),
  ]) {
    testWidgets('text scale 2.0 on 360 dp ($lang): no word of a label split, no value cut short', (tester) async {
      await pump(tester, FigureRow(items), textScale: 2, size: const Size(360, 690));
      expect(tester.takeException(), isNull);
      for (final figure in items) {
        final value = tester.renderObject<RenderParagraph>(find.text(figure.value));
        expect(value.didExceedMaxLines, isFalse);
        expectWordsWhole(tester, figure.label);
      }
    });
  }

  for (final (lang, title, hint) in const [
    ('en', 'Crash reports', 'Only what crashed. Never your answers or name'),
    ('bn', 'ক্র্যাশ রিপোর্ট পাঠাও', 'শুধু কী ক্র্যাশ করেছে। তোমার উত্তর বা নাম কখনো নয়'),
  ]) {
    testWidgets('text scale 2.0 on 360 dp ($lang): the title and hint wrap without splitting a word', (tester) async {
      await pump(
        tester,
        SwitchRow(title: title, hint: hint, value: false, onChanged: (_) {}),
        textScale: 2,
        size: const Size(360, 690),
      );
      expect(tester.takeException(), isNull);
      expectWordsWhole(tester, title);
      expectWordsWhole(tester, hint);
      final row = tester.getRect(find.byType(SwitchRow));
      expect(row.contains(tester.getRect(find.byType(Switch)).center), isTrue);
    });
  }
}
