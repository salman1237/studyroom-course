// F033: RichQuestion renders the bundle HTML subset, <tex> maths, SVG and the latex_ok=false fallback, on every rich
// field of the real demo bundles (assets/demo, synced from content/bundles) in Bangla and English at text scale 1.0
// and 2.0, plus each element of the subset on its own.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/rendering.dart' show ShaderMaskLayer;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/content/rich_field.dart';
import 'package:studyroom_course/core/widgets/rich_question.dart';
import 'package:studyroom_course/l10n/generated/app_localizations.dart';

/// Every bundle shipped with the app, decoded.
final bundles = {
  for (final f in Directory('assets/demo').listSync().whereType<File>().where((f) => f.path.endsWith('.json')))
    f.uri.pathSegments.last: (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>(),
};

List<Map<String, Object?>> questionsOf(Map<String, Object?> bundle) =>
    (bundle['questions']! as List).map((q) => (q as Map).cast<String, Object?>()).toList();

/// (label, field) for the stem, each option and the explanation.
List<(String, RichField)> fieldsOf(Map<String, Object?> q) => [
  ('${q['id']} stem', RichField.fromJson(q['stem'])),
  for (final MapEntry(:key, :value) in (q['options']! as Map).entries) ('${q['id']} $key', RichField.fromJson(value)),
  if (q['explanation'] != null) ('${q['id']} explanation', RichField.fromJson(q['explanation'])),
];

Map<String, Object?> question(String id) =>
    bundles.values.expand(questionsOf).firstWhere((q) => q['id'].toString() == id, orElse: () => throw StateError(id));

Future<void> pumpRich(
  WidgetTester tester,
  List<Widget> children, {
  Locale locale = const Locale('en'),
  double textScale = 1,
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData(brightness: brightness),
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> pumpField(WidgetTester tester, RichField field, {VoidCallback? onMathFallback, Locale? locale}) =>
    pumpRich(tester, [RichQuestion(field, onMathFallback: onMathFallback)], locale: locale ?? const Locale('en'));

RichField html(String html, {bool latexOk = true}) => RichField(html: html, latexOk: latexOk);

bool _inMath(Element e) {
  var inMath = false;
  e.visitAncestorElements((a) => !(inMath = a.widget is Math));
  return inMath;
}

/// Paragraph texts drawn as text (with their sub/superscripts), not the glyphs the maths renderer draws itself.
List<String> paragraphs(WidgetTester tester) => find
    .byType(RichText)
    .evaluate()
    .where((e) => !_inMath(e))
    .map((e) => (e.widget as RichText).text.toPlainText())
    .toList();

/// All text drawn as text, joined.
String shownText(WidgetTester tester) => paragraphs(tester).join('|');

final fallbackNote = find.text('Formula shown in simplified form');
final figureNotShown = find.text("A figure in this question can't be shown.");

/// Diagrams, not the SVG pieces the maths renderer draws (root signs, arrows) for itself.
Finder diagrams() => find.byElementPredicate((e) => e.widget is SvgPicture && !_inMath(e));

void main() {
  setUpAll(() => expect(bundles, hasLength(4), reason: 'the 4 demo bundles'));

  group('RichField', () {
    test('reads html and latex_ok; any other shape is refused', () {
      final f = RichField.fromJson({'html': '<b>x</b>', 'latex_ok': false});
      expect((f.html, f.latexOk), ('<b>x</b>', false));
      for (final bad in <Object?>[
        null,
        'x',
        {'html': 1, 'latex_ok': true},
        {'html': 'x'},
        {'html': 'x', 'latex_ok': 'true'},
      ]) {
        expect(() => RichField.fromJson(bad), throwsFormatException, reason: '$bad');
      }
    });
  });

  group('every rich field of the demo bundles', () {
    for (final name in bundles.keys) {
      for (final (locale, scale) in const [(Locale('en'), 1.0), (Locale('bn'), 2.0)]) {
        testWidgets('$name: renders at ${locale.languageCode} scale $scale on 360x690, no error, fallback only where '
            'latex_ok is false', (tester) async {
          tester.view.physicalSize = const Size(360, 690);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final questions = questionsOf(bundles[name]!);
          final fields = [for (final q in questions) ...fieldsOf(q)];
          final reported = <String>[];
          await pumpRich(
            tester,
            [for (final (label, f) in fields) RichQuestion(f, onMathFallback: () => reported.add(label))],
            locale: locale,
            textScale: scale,
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          final notConverted = [
            for (final (label, f) in fields)
              if (!f.latexOk) label,
          ];
          expect(reported, unorderedEquals(notConverted));
          expect(
            fallbackNote.evaluate().length + find.text('সূত্রটি সরল আকারে দেখানো হয়েছে').evaluate().length,
            notConverted.length,
          );
          final formulas = '<tex'.allMatches(fields.map((f) => f.$2.html).join()).length;
          final maths = tester.widgetList<Math>(find.byType(Math)).toList();
          expect(maths.where((m) => m.parseError != null), isEmpty);
          expect(maths.length, greaterThanOrEqualTo(formulas)); // a formula may break into several parts
          expect(diagrams().evaluate().length, '<svg'.allMatches(fields.map((f) => f.$2.html).join()).length);
        });
      }
    }
  });

  group('text', () {
    testWidgets('bold, italic, underline, line break and paragraphs keep the words and their style', (tester) async {
      await pumpField(tester, html('<p>one <strong>two</strong> <em>three</em> <u>four</u><br>five</p><p>six</p>'));
      final paragraphs = find
          .byType(RichText)
          .evaluate()
          .where((e) => !_inMath(e))
          .map((e) => (e.widget as RichText).text)
          .toList();
      expect(paragraphs.map((t) => t.toPlainText()), ['one two three four\nfive', 'six']);
      final spans = <TextSpan>[];
      paragraphs.first.visitChildren((s) {
        if (s is TextSpan && s.text != null) spans.add(s);
        return true;
      });
      TextStyle? styleOf(String text) => spans.firstWhere((s) => s.text == text).style;
      expect(styleOf('two')?.fontWeight, FontWeight.bold);
      expect(styleOf('three')?.fontStyle, FontStyle.italic);
      expect(styleOf('four')?.decoration, TextDecoration.underline);
    });

    testWidgets('sub- and superscripts are smaller, below and above the line (real stem 534432)', (tester) async {
      await pumpField(tester, fieldsOf(question('534432')).first.$2);
      final sub = find.text('m', findRichText: true).last;
      final base = tester.getRect(find.byType(RichText).first);
      expect(tester.widget<RichText>(sub).text.style?.fontSize, lessThan(16));
      expect(tester.getCenter(sub).dy, greaterThan(base.top));
      await pumpField(tester, html('x<sup>2</sup>y<sub>3</sub>'));
      final up = tester.getCenter(find.text('2', findRichText: true));
      final down = tester.getCenter(find.text('3', findRichText: true));
      expect(up.dy, lessThan(down.dy));
    });

    testWidgets('Bangla text renders as written', (tester) async {
      final stem = fieldsOf(question('534404')).first.$2;
      await pumpField(tester, stem, locale: const Locale('bn'));
      final words = RegExp(r'<p>([^<(]*)').firstMatch(stem.html)!.group(1)!.trim(); // as written in the bundle
      expect(words, isNotEmpty);
      expect(shownText(tester), contains(words));
    });

    testWidgets('lists and tables (none in the demo sets, part of the subset)', (tester) async {
      await pumpField(tester, html('<ul><li>a</li><li>b</li></ul><ol><li>c</li></ol>'));
      expect(find.text('•'), findsNWidgets(2));
      expect(find.text('1.'), findsOneWidget);
      await pumpField(
        tester,
        html('<table><tr><th>h1</th><th>h2</th></tr><tr><td>1</td><td><tex>x^2</tex></td></tr></table>'),
      );
      expect(find.byType(Table), findsOneWidget);
      expect(find.byType(Math), findsOneWidget);
      await pumpField(tester, html('<table><tr><td colspan="2">wide</td></tr><tr><td>1</td><td>2</td></tr></table>'));
      expect(find.byType(Table), findsNothing); // spans: row by row, nothing lost
      expect(shownText(tester), allOf(contains('wide'), contains('1'), contains('2')));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a data-URI image is shown; any other source is not fetched', (tester) async {
      const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';
      await pumpField(tester, html('<img src="data:image/png;base64,$png" alt="graph">'));
      expect(find.byType(Image), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('graph')), findsOneWidget);
      await pumpField(tester, html('<img src="https://example.com/a.png?x,$png">')); // decodable, still not data:
      expect(find.byType(Image), findsNothing);
      expect(figureNotShown, findsOneWidget); // said, never silently dropped
    });

    testWidgets('base64 with line breaks (the importer allows whitespace) still shows the image', (tester) async {
      const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk\nYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';
      await pumpField(tester, html('<img src="data:image/png;base64,$png">'));
      expect(find.byType(Image), findsOneWidget);
      expect(figureNotShown, findsNothing);
      await pumpField(tester, html('<img src="data:image/png;base64,@@@@">'));
      expect(figureNotShown, findsOneWidget);
    });

    testWidgets('a block inside a sub/superscript keeps the reading order', (tester) async {
      await pumpField(tester, html('A<sub>b<p>c</p>d</sub>E'));
      expect(paragraphs(tester), ['A\uFFFCE', 'bcd']);
    });

    testWidgets('a table shares the line, at least 120 dp a column, wider tables scroll', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpField(tester, html('<table><tr><td>1</td><td>2</td><td>3</td><td>4</td><td>5</td></tr></table>'));
      expect(tester.getSize(find.byType(Table)).width, 600);
      await pumpField(tester, html('<table><tr><td>1</td><td>2</td></tr></table>'));
      expect(tester.getSize(find.byType(Table)).width, 328); // 360 less the page padding, shared by 2
    });
  });

  group('maths', () {
    testWidgets('inline <tex> is drawn by the maths renderer, between the words (real explanation 534426)', (
      tester,
    ) async {
      await pumpField(tester, fieldsOf(question('534426')).last.$2);
      expect(find.byType(Math), findsWidgets);
      expect(shownText(tester), contains('বর্জিত তাপ'));
    });

    testWidgets('inline maths and sub/superscripts grow with the text scale once, like the words around them', (
      tester,
    ) async {
      Future<(Size, Size, Size)> sizes(double scale) async {
        await pumpRich(tester, [RichQuestion(html('word <tex>x^2</tex> H<sub>5</sub>O'))], textScale: scale);
        // As drawn on screen (getRect), which includes the scale Flutter applies to a WidgetSpan's child.
        return (
          tester.getRect(find.byType(Math)).size,
          tester.getRect(find.text('5', findRichText: true)).size,
          tester.getRect(find.byType(RichText).first).size,
        );
      }

      final (math1, sub1, line1) = await sizes(1);
      final (math2, sub2, line2) = await sizes(2);
      expect(line2.height / line1.height, closeTo(2, 0.25));
      expect(math2.height / math1.height, closeTo(2, 0.25));
      expect(sub2.height / sub1.height, closeTo(2, 0.25));
      expect(math2.height, lessThan(line2.height * 1.5)); // never several times the words' size
    });

    testWidgets('a long inline formula breaks at operators like text', (tester) async {
      await pumpField(tester, html('<tex>a+b+c+d+e+f+g+h+i+j+k+l+m+n+o+p+q+r+s+t+u+v+w+x+y+z=0</tex>'));
      expect(find.byType(Math).evaluate().length, greaterThan(10));
      expect(tester.takeException(), isNull);
    });

    const wide = r'\frac{aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa}{b}';

    Future<RenderFitOrScroll> pumpWide(WidgetTester tester, String tex, {double scale = 1}) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpRich(tester, [RichQuestion(html('text <tex>$tex</tex>'))], textScale: scale);
      await tester.pump(); // the overflow is known after the first frame
      expect(tester.takeException(), isNull);
      return tester.renderObject<RenderFitOrScroll>(
        find.ancestor(
          of: find.byType(Math),
          matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_FitOrScroll'),
        ),
      );
    }

    testWidgets('a formula a little too wide at large text is shrunk to fit, never below normal size', (tester) async {
      // 534432 option A: about 127 dp too wide at Bangla 2.0 on a 360 dp phone (code review).
      final option = fieldsOf(question('534432')).firstWhere((f) => f.$1.endsWith(' A')).$2;
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpRich(tester, [RichQuestion(option)], textScale: 2);
      await tester.pump();
      final parts = tester.renderObjectList<RenderFitOrScroll>(
        find.byWidgetPredicate((w) => w.runtimeType.toString() == '_FitOrScroll'),
      );
      final shrunk = parts.where((p) => p.scale < 1).toList();
      expect(shrunk, isNotEmpty);
      for (final p in shrunk) {
        expect(p.scale, greaterThanOrEqualTo(0.5)); // 1 / text scale: at least the size it has at 1.0
        expect(p.maxOffset, 0); // fits now: nothing hidden
      }
      // A shrunk part keeps its place on the text line: its baseline shrinks with it.
      RenderObject.debugCheckingIntrinsics = true; // allows the query outside layout; layout is done
      try {
        for (final p in shrunk) {
          final own = p.child!.getDistanceToBaseline(TextBaseline.alphabetic, onlyReal: true)!;
          expect(p.getDistanceToBaseline(TextBaseline.alphabetic, onlyReal: true), closeTo(own * p.scale, 0.01));
        }
      } finally {
        RenderObject.debugCheckingIntrinsics = false;
      }
    });

    testWidgets('at large text a formula is shrunk only to its normal size, then the rest scrolls', (tester) async {
      final normal = await pumpWide(tester, wide);
      final normalWidth = tester.getRect(find.byType(Math)).width;
      expect(normal.scale, 1);
      final large = await pumpWide(tester, wide, scale: 2);
      expect(large.scale, closeTo(0.5, 0.001)); // 1 / text scale
      expect(large.maxOffset, greaterThan(0));
      expect(tester.getRect(find.byType(Math)).width, closeTo(normalWidth, 0.5)); // the same size on screen as at 1.0
    });

    testWidgets('at normal size nothing is shrunk: what does not fit scrolls, clipped to the line', (tester) async {
      final viewport = await pumpWide(tester, wide);
      expect(viewport.scale, 1);
      expect(viewport.maxOffset, greaterThan(0));
      expect(viewport, paints..clipRect(rect: Offset.zero & viewport.size));
    });

    testWidgets('only the sides that hide content fade out', (tester) async {
      final viewport = await pumpWide(tester, wide);
      List<ShaderMaskLayer> masks() => tester.layers.whereType<ShaderMaskLayer>().toList();
      expect(masks(), hasLength(1));
      expect(masks().single.blendMode, BlendMode.dstIn);
      const keep = Color(0xFF000000);
      const clear = Color(0x00000000);
      expect(viewport.maskColors, [keep, keep, keep, clear]); // at the start: only the end hides content
      final visible = Offset(200, tester.getCenter(find.byType(Math)).dy);
      await tester.dragFrom(visible, const Offset(-200, 0));
      await tester.pump();
      expect(viewport.maskColors, [clear, keep, keep, clear]);
      await tester.dragFrom(visible, const Offset(-5000, 0));
      await tester.pump();
      expect(viewport.maskColors, [clear, keep, keep, keep]);
      await pumpField(tester, html('text <tex>x+1</tex>'));
      expect(masks(), isEmpty); // nothing hidden: no mask
    });

    testWidgets('the hidden side has a chevron; dragging moves what is drawn, within the ends', (tester) async {
      final viewport = await pumpWide(tester, wide);
      final indicator = Theme.of(tester.element(find.byType(RichQuestion))).colorScheme.primary;
      // At the start: content hidden at the end only, one chevron there, at the right edge.
      expect(viewport, paints..path(color: indicator));
      expect(
        viewport,
        isNot(
          paints
            ..path(color: indicator)
            ..path(color: indicator),
        ),
      );
      final math = find.byType(Math);
      final before = tester.getTopLeft(math).dx;
      final visible = Offset(200, tester.getCenter(math).dy); // the formula's centre is off screen
      await tester.dragFrom(visible, const Offset(-200, 0));
      await tester.pump();
      expect(viewport.offset, greaterThan(0));
      expect(tester.getTopLeft(math).dx, closeTo(before - viewport.offset, 0.5));
      // In the middle: hidden on both sides, two chevrons; the content is painted shifted by the offset.
      expect(
        viewport,
        paints
          ..path(color: indicator)
          ..path(color: indicator),
      );
      expect(
        viewport,
        paints
          ..transform(matrix4: orderedEquals(<double>[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -viewport.offset, 0, 0, 1])),
      );
      await tester.dragFrom(visible, const Offset(-5000, 0));
      await tester.pump();
      expect(viewport.offset, viewport.maxOffset); // the very end, never past it
      await tester.dragFrom(visible, const Offset(5000, 0));
      await tester.pump();
      expect(viewport.offset, 0);
      expect(tester.getTopLeft(math).dx, before);
    });

    testWidgets('display maths grows with the text scale (it is outside text, so it scales itself)', (tester) async {
      Future<double> height(double scale) async {
        await pumpRich(tester, [RichQuestion(html(r'<tex display>\frac{a}{b}</tex>'))], textScale: scale);
        return tester.getRect(find.byType(Math)).height;
      }

      expect(await height(2) / await height(1), closeTo(2, 0.2));
    });

    testWidgets('display maths is a block that scrolls sideways', (tester) async {
      await pumpField(tester, html(r'before<tex display>\int_0^1 x\,dx</tex>after'));
      expect(find.byType(Math), findsOneWidget);
      expect(find.ancestor(of: find.byType(Math), matching: find.byType(SingleChildScrollView)), findsNWidgets(2));
      expect(paragraphs(tester), ['before', 'after']);
    });

    testWidgets('a single Bangla letter inside a formula renders (real explanation 611213)', (tester) async {
      final field = fieldsOf(question('611213')).firstWhere((f) => f.$2.html.contains(r'\text{ও}')).$2;
      await pumpField(tester, field);
      expect(tester.widgetList<Math>(find.byType(Math)).where((m) => m.parseError != null), isEmpty);
      expect(tester.takeException(), isNull);
    });

    test('every golden LaTeX output of the importer parses in the renderer', () {
      final files = Directory('../../content/fixtures/mathml')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.tex'));
      expect(files, isNotEmpty);
      for (final f in files) {
        final tex = f.readAsStringSync().trim();
        expect(Math.tex(tex).parseError, isNull, reason: f.path);
      }
    });

    testWidgets('every golden LaTeX output renders without error', (tester) async {
      final files = Directory('../../content/fixtures/mathml')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.tex'));
      await pumpRich(tester, [for (final f in files) RichQuestion(html('<tex>${f.readAsStringSync().trim()}</tex>'))]);
      expect(tester.takeException(), isNull);
      expect(fallbackNote, findsNothing);
    });

    testWidgets('a field marked latex_ok false gets the note even with no <mathml> in it', (tester) async {
      var reports = 0;
      await pumpField(tester, html('plain text', latexOk: false), onMathFallback: () => reports++);
      await tester.pump();
      expect(fallbackNote, findsOneWidget);
      expect(reports, 1);
    });

    testWidgets('a <tex> the renderer refuses shows its source and the note, never nothing', (tester) async {
      var reports = 0;
      await pumpField(tester, html(r'x <tex>\frac{</tex>'), onMathFallback: () => reports++);
      await tester.pump();
      expect(shownText(tester), contains(r'\frac{'));
      expect(fallbackNote, findsOneWidget);
      expect(reports, 1);
    });
  });

  group('formulas the importer could not convert (latex_ok false)', () {
    const ids = ['534426', '534409', '534404', '534480', '611208', '611222'];

    for (final id in ids) {
      testWidgets('$id: every token of every <mathml> formula is shown, with the note, reported once', (tester) async {
        final fields = fieldsOf(question(id)).where((f) => !f.$2.latexOk).toList();
        expect(fields, isNotEmpty);
        for (final (label, field) in fields) {
          var reports = 0;
          await pumpField(tester, field, onMathFallback: () => reports++);
          await tester.pump();
          await pumpField(tester, field, onMathFallback: () => reports++); // rebuilt, same field: not again
          await tester.pump();
          expect(reports, 1, reason: label);
          expect(fallbackNote, findsOneWidget, reason: label);
          final shown = shownText(tester);
          final tokens = RegExp(r'<(mi|mn|mo|mtext)[^>]*>([^<]*)</\1>')
              .allMatches(field.html)
              .map((m) => m.group(2)!.trim())
              .where((t) => t.isNotEmpty);
          for (final token in tokens) {
            expect(shown, contains(token), reason: '$label: "$token" must not be dropped');
          }
          expect(tester.takeException(), isNull);
        }
      });
    }

    testWidgets('534404: the reaction reads in order, the Δ centred above the arrow, real subscripts', (tester) async {
      await pumpField(tester, fieldsOf(question('534404')).first.$2);
      final paragraph = paragraphs(tester).toList();
      expect(paragraph.first, contains('What is the name of the following reaction?'));
      // CH₃CONH₂ + Br₂ + 4KOH (→ with Δ over it) CH₃NH₂ …: base tokens in order, scripts and the arrow stack inline.
      expect(paragraph[1], matches(RegExp(r'^CH\uFFFCCONH\uFFFC\s*\+\s*Br\uFFFC\s*\+\s*4KOH\s*\uFFFCCH\uFFFC')));
      final delta = tester.getRect(find.text('∆', findRichText: true));
      final arrow = tester.getRect(find.text('→', findRichText: true));
      expect(delta.bottom, lessThanOrEqualTo(arrow.top + 1)); // above, not beside
      expect(delta.center.dx, closeTo(arrow.center.dx, 1)); // centred on it
      expect(delta.left, greaterThanOrEqualTo(arrow.left - delta.width)); // and not running into CH₃NH₂
    });

    testWidgets('a stacked script keeps the line: the arrow sits on the text baseline', (tester) async {
      await pumpField(
        tester,
        html('<mathml><math><mi>A</mi><mover><mo>→</mo><mo>∆</mo></mover><mi>B</mi></math></mathml>'),
      );
      // The paragraph "A·B" (one line; the Δ-arrow inline, same font) and the arrow share a baseline.
      double baselineOf(Finder f) {
        final box = tester.renderObject<RenderBox>(f);
        RenderObject.debugCheckingIntrinsics = true; // allows the query outside layout; layout is done
        try {
          return box.localToGlobal(Offset(0, box.getDistanceToBaseline(TextBaseline.alphabetic)!)).dy;
        } finally {
          RenderObject.debugCheckingIntrinsics = false;
        }
      }

      final line = baselineOf(find.byType(RichText).first);
      final arrow = baselineOf(find.text('→', findRichText: true));
      expect(arrow, closeTo(line, 1)); // on the line: neither lifted nor pushed down by the Δ
    });

    testWidgets('single Latin/Greek letters are italic, a Bangla digit stays upright', (tester) async {
      await pumpField(tester, html('<mathml><math><mi>x</mi><mi>০</mi><mi>θ</mi></math></mathml>'));
      final spans = <String, FontStyle?>{};
      for (final rt in tester.widgetList<RichText>(find.byType(RichText))) {
        rt.text.visitChildren((s) {
          if (s is TextSpan && s.text != null) spans[s.text!] = s.style?.fontStyle;
          return true;
        });
      }
      expect(spans['x'], FontStyle.italic);
      expect(spans['θ'], FontStyle.italic);
      expect(spans['০'], isNot(FontStyle.italic));
    });

    testWidgets('mspace is a space, mphantom is invisible', (tester) async {
      await pumpField(
        tester,
        html('<mathml><math><mi>a</mi><mspace/><mi>b</mi><mphantom><mi>z</mi></mphantom></math></mathml>'),
      );
      expect(paragraphs(tester).first, 'a b');
    });

    testWidgets('fractions read (a)/(b) and the angle keeps its degree sign', (tester) async {
      await pumpField(tester, fieldsOf(question('611208')).last.$2);
      expect(shownText(tester), allOf(contains('1/2'), contains('/(2Y)')));
      await pumpField(tester, fieldsOf(question('534480')).first.$2);
      expect(shownText(tester), allOf(contains('120'), contains('০')));
    });

    testWidgets('a <mathml> in a field marked latex_ok true still gets the note', (tester) async {
      await pumpField(tester, html('<mathml><math><mi>x</mi></math></mathml>'));
      expect(shownText(tester), contains('x'));
      expect(fallbackNote, findsOneWidget);
    });

    testWidgets('Bangla: the note is in Bangla', (tester) async {
      await pumpField(tester, fieldsOf(question('534426')).last.$2, locale: const Locale('bn'));
      expect(find.text('সূত্রটি সরল আকারে দেখানো হয়েছে'), findsOneWidget);
    });
  });

  group('diagrams', () {
    Future<void> pumpDiagram(WidgetTester tester, {Brightness brightness = Brightness.light}) async {
      final option = fieldsOf(question('534399')).firstWhere((f) => f.$1.endsWith(' A')).$2;
      await pumpRich(tester, [RichQuestion(option)], brightness: brightness);
    }

    testWidgets('inline <svg> is drawn on a light backing, at most 240 dp high, also in dark mode', (tester) async {
      await pumpDiagram(tester, brightness: Brightness.dark);
      expect(diagrams(), findsOneWidget);
      final backing = tester.widget<Material>(
        find.ancestor(of: find.byType(SvgPicture), matching: find.byType(Material)).first,
      );
      expect(backing.color, Colors.white);
      expect(tester.getSize(find.byType(SvgPicture)).height, lessThanOrEqualTo(240));
      expect(tester.takeException(), isNull);
    });

    testWidgets('tap opens it full screen with zoom; Close returns', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpDiagram(tester);
      expect(find.bySemanticsLabel('Diagram. Tap to enlarge.'), findsOneWidget);
      await tester.tap(find.byType(SvgPicture));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
      semantics.dispose();
    });

    testWidgets('arrowheads are drawn; a marker that can not be placed is said, not hidden', (tester) async {
      await pumpDiagram(tester);
      final drawn = (tester.widget<SvgPicture>(diagrams()).bytesLoader as SvgStringLoader).provideSvg(null);
      // The 5 heads of option A, as plain groups flutter_svg draws, in the marker's colour.
      expect(RegExp(r'<g [^>]*transform="translate\(').allMatches(drawn), hasLength(5));
      expect(RegExp('<g [^>]*><path [^>]*fill="#0066FF"').allMatches(drawn), hasLength(5));
      expect(find.text('Part of this diagram may not be shown.'), findsNothing);
      await pumpField(
        tester,
        html(
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><defs><marker id="m" refX="0" refY="0" '
          'orient="auto"><path d="M0,0 L1,1"/></marker></defs><path d="M0,0 A5,5 0 0 1 10,0" stroke="black" '
          'marker-end="url(#m)"/></svg>',
        ),
      );
      expect(diagrams(), findsOneWidget);
      expect(find.text('Part of this diagram may not be shown.'), findsOneWidget);
    });

    testWidgets('all 14 diagrams of the demo bundles are drawn (decoded, non-zero size, no note)', (tester) async {
      final withSvg = [
        for (final q in bundles.values.expand(questionsOf))
          for (final (label, f) in fieldsOf(q))
            if (f.html.contains('<svg')) (label, f),
      ];
      expect(withSvg, hasLength(14));
      await pumpRich(tester, [for (final (_, f) in withSvg) RichQuestion(f)]);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pumpAndSettle();
      expect(diagrams(), findsNWidgets(14));
      for (final e in diagrams().evaluate()) {
        final size = (e.renderObject! as RenderBox).size;
        expect(size.width * size.height, greaterThan(0));
      }
      expect(figureNotShown, findsNothing);
      expect(find.text('Part of this diagram may not be shown.'), findsNothing);
    });

    testWidgets('a tall diagram is capped at 240 dp high', (tester) async {
      await pumpField(
        tester,
        html(
          '<svg xmlns="http://www.w3.org/2000/svg" width="100" height="1000" viewBox="0 0 100 1000">'
          '<rect width="100" height="1000" fill="black"/></svg>',
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();
      expect(tester.getSize(diagrams()).height, 240);
    });

    testWidgets('an SVG the renderer can not parse is said, not a blank box', (tester) async {
      await pumpField(tester, html('<svg xmlns="http://www.w3.org/2000/svg"><path d="M0,0 L"/><g><unclosed></svg>'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();
      expect(figureNotShown, findsOneWidget);
    });

    testWidgets('a diagram is at least a full tap target', (tester) async {
      await pumpDiagram(tester);
      final box = find.ancestor(of: find.byType(SvgPicture), matching: find.byType(InkWell));
      expect(tester.getSize(box).height, greaterThanOrEqualTo(48));
    });
  });
}
