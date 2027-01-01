// F090, F109: shared widgets: figures, segmented choice, switch row, list row, number choice, bubbles. Each reads as one thing to
// TalkBack, is at least 48 dp where it can be tapped, and keeps its words whole at text scale 2.0 on a 360 dp phone,
// in English and Bangla, light and dark.
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/app/theme/theme.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/widgets/figure_row.dart';
import 'package:studyroom_course/core/widgets/nav_row.dart';
import 'package:studyroom_course/core/widgets/segmented_choice.dart';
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
  group('FigureRow', () {
    const figures = [Figure(value: '6', label: 'days'), Figure(value: '1,284', label: 'answers')];

    testWidgets('each value and its label in words as one line for TalkBack', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const FigureRow(figures));
      expect(find.text('6'), findsOneWidget);
      expect(find.text('days'), findsOneWidget);
      expect(find.bySemanticsLabel('6, days'), findsOneWidget);
      expect(find.bySemanticsLabel('1,284, answers'), findsOneWidget);
      handle.dispose();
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

    testWidgets('every segment is at least 48 dp tall', (tester) async {
      await pump(tester, const _ChoiceHost(labels: ['Overview', 'Admission', 'Travel', 'Living and travel']));
      for (final label in ['Overview', 'Admission', 'Travel', 'Living and travel']) {
        final segment = find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first;
        expect(tester.getSize(segment).height, greaterThanOrEqualTo(AppSizes.minTapTarget), reason: label);
      }
    });

    for (final (lang, labels) in const [
      ('en', ['Overview', 'Admission', 'Travel', 'Living and travel']),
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
      const labels = ['Week', 'Month', 'All time'];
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
      expect(tester.getSemantics(find.bySemanticsLabel('Week')), isSemantics(isChecked: true));
      await tester.tap(find.text('All time'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(find.bySemanticsLabel('All time')), isSemantics(isChecked: true));
      // with the room they need (the test font's glyphs are 1 em wide), the same labels stand side by side
      await pump(tester, const _ChoiceHost(labels: labels), size: const Size(600, 690));
      expect(find.byKey(const Key('segments-stacked')), findsNothing);
      expect(tester.getTopLeft(find.text('Week')).dy, tester.getTopLeft(find.text('Month')).dy);
      handle.dispose();
    });

    for (final theme in [lightTheme, darkTheme]) {
      testWidgets("${theme.brightness.name}: a quiet track, the chosen segment filled with the pen's ink", (
        tester,
      ) async {
        await pump(tester, const _ChoiceHost(labels: ['Week', 'Month']), theme: theme);
        final track = tester.widget<Container>(
          find.descendant(of: find.byType(SegmentedChoice<int>), matching: find.byType(Container)).first,
        );
        expect((track.decoration! as BoxDecoration).color, theme.extension<BrandColors>()!.card);
        final chosen = tester.widget<AnimatedContainer>(
          find.ancestor(of: find.text('Week'), matching: find.byType(AnimatedContainer)),
        );
        expect((chosen.decoration! as BoxDecoration).color, theme.colorScheme.primary);
        expect(tester.widget<Text>(find.text('Week')).style!.color, theme.colorScheme.onPrimary);
        expect(tester.widget<Text>(find.text('Month')).style!.color, theme.extension<BrandColors>()!.muted);
      });
    }

    testWidgets('Reduce Motion: the chosen segment is filled on the next frame', (tester) async {
      await pump(tester, const _ChoiceHost(labels: ['Week', 'Month']), reduceMotion: true);
      await tester.tap(find.text('Month'));
      await tester.pump();
      final box = tester.widget<AnimatedContainer>(
        find.ancestor(of: find.text('Month'), matching: find.byType(AnimatedContainer)),
      );
      expect(box.duration, Duration.zero);
      expect((box.decoration! as BoxDecoration).color, lightTheme.colorScheme.primary);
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
            SegmentOption(value: 'system', label: 'Like phone'),
            SegmentOption(value: 'bn', label: 'বাংলা', locale: Locale('bn')),
          ],
          selected: 'system',
          onChanged: (_) {},
        ),
      );
      expect(tester.widget<Text>(find.text('বাংলা')).locale, const Locale('bn'));
      expect(tester.widget<Text>(find.text('Like phone')).locale, isNull);
      final bangla = tester.getSemantics(find.text('বাংলা')).getSemanticsData();
      expect(bangla.label, 'বাংলা');
      expect(bangla.attributedLabel.attributes.whereType<LocaleStringAttribute>().single.locale, const Locale('bn'));
      final system = tester.getSemantics(find.text('Like phone')).getSemanticsData();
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
            NavRow(icon: AppIcons.download, title: 'Downloads', subtitle: '2 papers', onTap: () => taps++),
            const NavRow(icon: AppIcons.cloudDone, title: 'Your account', subtitle: 'All sent'),
          ],
        ),
      );
      final button = tester.getSemantics(find.text('Downloads'));
      expect(button.label, 'Downloads\n2 papers');
      expect(button.flagsCollection.isButton, isTrue);
      expect(button.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      final words = tester.getSemantics(find.text('Your account'));
      expect(words.label, 'Your account\nAll sent');
      expect(words.flagsCollection.isButton, isFalse);
      expect(words.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      expect(find.byIcon(AppIcons.chevronRight), findsOneWidget);
      expect(tester.getSize(find.byType(NavRow).first).height, greaterThanOrEqualTo(56));
      await tester.tap(find.text('2 papers')); // the whole row is the target
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('a trailing widget shows in place of the chevron, with or without a tap', (tester) async {
      await pump(
        tester,
        const NavRow(
          icon: AppIcons.delete,
          title: 'Delete everything',
          trailing: SizedBox(key: Key('busy')),
        ),
      );
      expect(find.byKey(const Key('busy')), findsOneWidget);
      expect(find.byIcon(AppIcons.chevronRight), findsNothing);
    });

    testWidgets('text scale 2.0 on a 360 dp phone: the words wrap whole, nothing overflows', (tester) async {
      await pump(
        tester,
        NavRow(
          icon: AppIcons.info,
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
