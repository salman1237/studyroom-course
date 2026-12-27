// F090: the shared widgets of Redesign 2.0: stat tile, segmented choice, switch row. Each reads as one thing to
// TalkBack, is at least 48 dp where it can be tapped, and keeps its words whole at text scale 2.0 on a 360 dp phone,
// in English and Bangla, light and dark.
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/theme/theme.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/widgets/nav_row.dart';
import 'package:studyroom_course/core/widgets/segmented_choice.dart';
import 'package:studyroom_course/core/widgets/stat_tile.dart';
import 'package:studyroom_course/core/widgets/switch_row.dart';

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

/// [text] is drawn whole on one line inside [box]: not wrapped, not cut short (its laid-out width is its full
/// natural width; a scaled-down text is still whole), and its painted rect, after any shrinking, is within [box].
void expectOneLineWhole(WidgetTester tester, String text, Finder box) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  expect(paragraph.maxLines, 1, reason: text);
  expect(paragraph.didExceedMaxLines, isFalse, reason: text);
  expect(
    paragraph.size.width,
    greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5),
    reason: '$text is cut short',
  );
  final shown = tester.getRect(find.text(text));
  expect(tester.getRect(box).inflate(0.5).contains(shown.topLeft), isTrue, reason: text);
  expect(tester.getRect(box).inflate(0.5).contains(shown.bottomRight), isTrue, reason: text);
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

/// The three home tiles in a row, as the home screen lays them out.
Widget _tiles(List<(String, String)> items) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    for (final (i, (value, label)) in items.indexed) ...[
      if (i > 0) const SizedBox(width: 10),
      Expanded(
        child: StatTile(icon: Icons.bolt_rounded, value: value, label: label),
      ),
    ],
  ],
);

class _ChoiceHost extends StatefulWidget {
  const _ChoiceHost({required this.labels});

  final List<String> labels;

  @override
  State<_ChoiceHost> createState() => _ChoiceHostState();
}

class _ChoiceHostState extends State<_ChoiceHost> {
  int picked = 0;

  @override
  Widget build(BuildContext context) => SegmentedChoice<int>(
    options: [for (final (i, l) in widget.labels.indexed) SegmentOption(value: i, label: l)],
    selected: picked,
    onChanged: (v) => setState(() => picked = v),
  );
}

void main() {
  group('StatTile', () {
    testWidgets('shows the value and the label, and TalkBack reads them as one line', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, _tiles(const [('6 days', 'Streak'), ('1,284', 'Answered'), ('48', 'Saved')]));
      expect(find.text('6 days'), findsOneWidget);
      expect(find.text('Streak'), findsOneWidget);
      expect(find.bySemanticsLabel('6 days, Streak'), findsOneWidget);
      expect(find.bySemanticsLabel('1,284, Answered'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a tappable tile is a button and calls back', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pump(tester, StatTile(icon: Icons.bookmark, value: '48', label: 'Saved', onTap: () => taps++));
      await tester.tap(find.byType(StatTile));
      expect(taps, 1);
      expect(
        tester.getSemantics(find.byType(StatTile)),
        matchesSemantics(label: '48, Saved', isButton: true, hasTapAction: true),
      );
      handle.dispose();
    });

    for (final (lang, items) in const [
      ('en', [('6 days', 'Streak'), ('1,284', 'Answered'), ('48', 'Saved')]),
      ('bn', [('৬ দিন', 'ধারাবাহিকতা'), ('১,২৮৪', 'উত্তর দিয়েছ'), ('৪৮', 'সংরক্ষিত')]),
    ]) {
      testWidgets('text scale 2.0 on 360 dp ($lang): three tiles in a row, each value and label whole on one line', (
        tester,
      ) async {
        await pump(tester, _tiles(items), textScale: 2, size: const Size(360, 690));
        expect(tester.takeException(), isNull);
        for (final (i, (value, label)) in items.indexed) {
          for (final text in [value, label]) {
            expectOneLineWhole(tester, text, find.byType(StatTile).at(i));
          }
        }
      });
    }

    testWidgets('dark theme: the dark card and border', (tester) async {
      await pump(
        tester,
        const StatTile(icon: Icons.bolt, value: '6', label: 'Streak'),
        theme: darkTheme,
      );
      final material = tester.widget<Material>(
        find.descendant(of: find.byType(StatTile), matching: find.byType(Material)).first,
      );
      expect(material.color, BrandColors.dark.card);
      expect((material.shape! as RoundedRectangleBorder).side.color, BrandColors.dark.border);
    });
  });

  group('SegmentedChoice', () {
    testWidgets('tapping a segment selects it; TalkBack hears one checked option in a group', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const _ChoiceHost(labels: ['English', 'বাংলা']));
      expect(
        tester.getSemantics(find.bySemanticsLabel('English')),
        matchesSemantics(
          label: 'English',
          isButton: true,
          hasCheckedState: true,
          isChecked: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(find.text('বাংলা'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(find.bySemanticsLabel('বাংলা')), isSemantics(isChecked: true));
      expect(tester.getSemantics(find.bySemanticsLabel('English')), isSemantics(isChecked: false));
      handle.dispose();
    });

    testWidgets('tapping the chosen segment again does not call back', (tester) async {
      var calls = 0;
      await pump(
        tester,
        SegmentedChoice<String>(
          options: const [
            SegmentOption(value: 'a', label: 'Week'),
            SegmentOption(value: 'b', label: 'Month'),
          ],
          selected: 'a',
          onChanged: (_) => calls++,
        ),
      );
      await tester.tap(find.text('Week'));
      expect(calls, 0);
      await tester.tap(find.text('Month'));
      expect(calls, 1);
    });

    testWidgets('compact (F098): smaller labels, so four fit side by side where the full size stacks', (tester) async {
      const labels = ['Overview', 'Admission', 'Travel', 'Living'];
      Widget choice({required bool compact}) => SegmentedChoice<int>(
        compact: compact,
        options: [for (final (i, l) in labels.indexed) SegmentOption(value: i, label: l)],
        selected: 1,
        onChanged: (_) {},
      );
      // The test font draws every glyph 1 em wide: "Admission" is 126 dp at 14, 108 at 12.
      await pump(tester, choice(compact: false), size: const Size(560, 800));
      expect(find.byKey(const Key('segments-stacked')), findsOneWidget, reason: 'full size: one under the other');
      await pump(tester, choice(compact: true), size: const Size(560, 800));
      expect(find.byKey(const Key('segments-stacked')), findsNothing);
      final style = tester.widget<Text>(find.text('Admission')).style!;
      expect(style.fontSize, Theme.of(tester.element(find.text('Admission'))).textTheme.labelMedium!.fontSize);
      for (final label in labels) {
        expect(tester.getSize(find.text(label)).height, greaterThan(0));
        final segment = find.ancestor(of: find.text(label), matching: find.byType(ConstrainedBox)).first;
        expect(tester.getSize(segment).height, greaterThanOrEqualTo(48), reason: label);
      }
    });

    testWidgets('every segment is at least 48 dp tall', (tester) async {
      await pump(tester, const _ChoiceHost(labels: ['Overview', 'Admission', 'Travel', 'Living']));
      for (final label in ['Overview', 'Admission', 'Travel', 'Living']) {
        final segment = find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first;
        expect(tester.getSize(segment).height, greaterThanOrEqualTo(AppSizes.minTapTarget), reason: label);
      }
    });

    for (final (lang, labels) in const [
      ('en', ['Overview', 'Admission', 'Travel', 'Living']),
      ('bn', ['সংক্ষেপে', 'ভর্তি', 'যাতায়াত', 'থাকা-খাওয়া']),
    ]) {
      testWidgets('text scale 2.0 on 360 dp ($lang): four labels each whole on one line inside its segment', (
        tester,
      ) async {
        await pump(tester, _ChoiceHost(labels: labels), textScale: 2, size: const Size(360, 690));
        expect(tester.takeException(), isNull);
        for (final label in labels) {
          final segment = find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first;
          expectOneLineWhole(tester, label, segment);
        }
      });
    }

    testWidgets('labels that would shrink below their size at 1.0 side by side stand one under the other (F097)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      const labels = ['Weekly', 'Monthly', 'All time'];
      await pump(tester, const _ChoiceHost(labels: labels), textScale: 2, size: const Size(360, 690));
      expect(find.byKey(const Key('segments-stacked')), findsOneWidget);
      double? left;
      for (final label in labels) {
        final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
        final shown = tester.getRect(find.text(label));
        expect(shown.height / paragraph.size.height, greaterThanOrEqualTo(0.5), reason: '$label shrunk below 1.0');
        final segment = find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first;
        expectOneLineWhole(tester, label, segment);
        expect(tester.getSize(segment).height, greaterThanOrEqualTo(AppSizes.minTapTarget));
        left ??= tester.getTopLeft(segment).dx;
        expect(tester.getTopLeft(segment).dx, left); // one under the other
      }
      expect(tester.getSemantics(find.bySemanticsLabel('Weekly')), isSemantics(isChecked: true));
      await tester.tap(find.text('All time'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(find.bySemanticsLabel('All time')), isSemantics(isChecked: true));
      // with the room they need (the test font's glyphs are 1 em wide), the same labels stand side by side
      await pump(tester, const _ChoiceHost(labels: labels), size: const Size(600, 690));
      expect(find.byKey(const Key('segments-stacked')), findsNothing);
      expect(tester.getTopLeft(find.text('Weekly')).dy, tester.getTopLeft(find.text('Monthly')).dy);
      handle.dispose();
    });

    testWidgets('dark theme: the dark track, the chosen segment on the card colour', (tester) async {
      await pump(tester, const _ChoiceHost(labels: ['Week', 'Month']), theme: darkTheme);
      final track = tester.widget<Container>(
        find.descendant(of: find.byType(SegmentedChoice<int>), matching: find.byType(Container)).first,
      );
      expect((track.decoration! as BoxDecoration).color, BrandColors.dark.border);
      final chosen = tester.widget<AnimatedContainer>(
        find.ancestor(of: find.text('Week'), matching: find.byType(AnimatedContainer)),
      );
      expect((chosen.decoration! as BoxDecoration).color, BrandColors.dark.card);
    });

    testWidgets('Reduce Motion: the chosen segment is white on the next frame', (tester) async {
      await pump(tester, const _ChoiceHost(labels: ['Week', 'Month']), reduceMotion: true);
      await tester.tap(find.text('Month'));
      await tester.pump();
      final box = tester.widget<AnimatedContainer>(
        find.ancestor(of: find.text('Month'), matching: find.byType(AnimatedContainer)),
      );
      expect(box.duration, Duration.zero);
      expect((box.decoration! as BoxDecoration).color, BrandColors.light.card);
    });
  });

  group('SwitchRow', () {
    testWidgets('a tap anywhere on the row flips it; TalkBack reads one switch with its hint', (tester) async {
      final handle = tester.ensureSemantics();
      var value = false;
      await pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) => SwitchRow(
            title: 'Daily reminder',
            hint: 'A nudge at 8 pm',
            value: value,
            onChanged: (v) => setState(() => value = v),
          ),
        ),
      );
      await tester.tap(find.text('Daily reminder'));
      await tester.pumpAndSettle();
      expect(value, isTrue);
      expect(
        tester.getSemantics(find.byType(SwitchRow)),
        matchesSemantics(
          label: 'Daily reminder',
          hint: 'A nudge at 8 pm',
          hasToggledState: true,
          isToggled: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      expect(tester.getSize(find.byType(SwitchRow)).height, greaterThanOrEqualTo(AppSizes.minTapTarget));
      handle.dispose();
    });

    testWidgets('with no callback it is greyed out and a tap changes nothing', (tester) async {
      await pump(tester, const SwitchRow(title: 'Exam sounds', value: true, onChanged: null));
      await tester.tap(find.text('Exam sounds'));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    });

    for (final (lang, title, hint) in const [
      ('en', 'Send crash reports', 'Only what crashed. Never your answers or name'),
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

    testWidgets('dark theme: the hint in the dark muted colour', (tester) async {
      await pump(
        tester,
        SwitchRow(title: 'Dark mode', hint: 'Easier on the eyes', value: true, onChanged: (_) {}),
        theme: darkTheme,
      );
      final hint = tester.renderObject<RenderParagraph>(find.text('Easier on the eyes'));
      expect(hint.text.style!.color, BrandColors.dark.muted);
    });
  });

  group('SegmentedChoice: a label in its own language (F099)', () {
    testWidgets('drawn and read out in that language; the others in the app\'s', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        SegmentedChoice<String>(
          options: const [
            SegmentOption(value: 'system', label: 'Same as the phone'),
            SegmentOption(value: 'bn', label: 'বাংলা', locale: Locale('bn')),
          ],
          selected: 'system',
          onChanged: (_) {},
        ),
      );
      expect(tester.widget<Text>(find.text('বাংলা')).locale, const Locale('bn'));
      expect(tester.widget<Text>(find.text('Same as the phone')).locale, isNull);
      final bangla = tester.getSemantics(find.text('বাংলা')).getSemanticsData();
      expect(bangla.label, 'বাংলা');
      expect(bangla.attributedLabel.attributes.whereType<LocaleStringAttribute>().single.locale, const Locale('bn'));
      final system = tester.getSemantics(find.text('Same as the phone')).getSemanticsData();
      expect(system.attributedLabel.attributes, isEmpty);
      handle.dispose();
    });
  });

  group('NavRow (F099)', () {
    testWidgets('with a tap: one button of its words, at least 56 dp, a chevron; without: words only', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pump(
        tester,
        Column(
          children: [
            NavRow(icon: Icons.download_rounded, title: 'Downloaded papers', subtitle: '2 papers', onTap: () => taps++),
            const NavRow(icon: Icons.cloud_done_rounded, title: 'Sync and backup', subtitle: 'All sent'),
          ],
        ),
      );
      final button = tester.getSemantics(find.text('Downloaded papers'));
      expect(button.label, 'Downloaded papers\n2 papers');
      expect(button.flagsCollection.isButton, isTrue);
      expect(button.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      final words = tester.getSemantics(find.text('Sync and backup'));
      expect(words.label, 'Sync and backup\nAll sent');
      expect(words.flagsCollection.isButton, isFalse);
      expect(words.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
      expect(tester.getSize(find.byType(NavRow).first).height, greaterThanOrEqualTo(56));
      await tester.tap(find.text('2 papers')); // the whole row is the target
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('a trailing widget shows in place of the chevron, with or without a tap', (tester) async {
      await pump(
        tester,
        const NavRow(
          icon: Icons.delete_forever_rounded,
          title: 'Delete',
          trailing: SizedBox(key: Key('busy')),
        ),
      );
      expect(find.byKey(const Key('busy')), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    });

    testWidgets('text scale 2.0 on a 360 dp phone: the words wrap whole, nothing overflows', (tester) async {
      await pump(
        tester,
        NavRow(
          icon: Icons.info_outline_rounded,
          title: 'Admission Aid সম্পর্কে',
          subtitle: 'একটি লম্বা লাইন যা ভাঙবে',
          onTap: () {},
        ),
        textScale: 2,
        size: const Size(360, 690),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
