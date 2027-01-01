import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../course_home/data/course_home_data.dart';
import '../../course_home/domain/home.dart';
import '../domain/progress.dart';

/// Seven weeks of answers as an answer sheet (Redesign 3.0, F109): a column is a week from Saturday, a bubble a day,
/// the fuller the more was answered that day, today with a thick ring. A tap chooses the day under the finger and its
/// count stands below. The bubbles are too small for 48 dp targets each, so the calendar is one target: TalkBack reads
/// the chosen day and moves a day with a swipe up or down.
class AnswerCalendar extends ConsumerStatefulWidget {
  const AnswerCalendar(this.answered, {super.key});

  final List<AnsweredBatch> answered;

  @override
  ConsumerState<AnswerCalendar> createState() => _AnswerCalendarState();
}

class _AnswerCalendarState extends ConsumerState<AnswerCalendar> {
  /// The day chosen, counted back from today.
  var _back = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final muted = BrandColors.of(context).muted;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final days = answeredCalendar(widget.answered, ref.watch(homeClockProvider)());
    final chosen = days.length - 1 - _back.clamp(0, days.length - 1);
    String said(int i) => l10n.progressBarDay(DateFormat.MMMMEEEEd(locale).format(days[i].day), days[i].count);
    void choose(int i) => setState(() => _back = days.length - 1 - i);
    final names = text.bodySmall?.copyWith(color: muted, height: 1.1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          key: const Key('answer-calendar'),
          container: true,
          label: l10n.progressSevenWeeks,
          value: said(chosen),
          increasedValue: chosen + 1 < days.length ? said(chosen + 1) : null,
          decreasedValue: chosen > 0 ? said(chosen - 1) : null,
          onIncrease: chosen + 1 < days.length ? () => choose(chosen + 1) : null,
          onDecrease: chosen > 0 ? () => choose(chosen - 1) : null,
          excludeSemantics: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Room for the longest day name at this text size, at most a quarter of the width.
              final labels = [for (var i = 0; i < 7; i++) DateFormat.E(locale).format(days[i].day)];
              final side = _widest(context, labels, names).clamp(30.0, constraints.maxWidth / 4) + 10;
              final cell = (constraints.maxWidth - side) / calendarWeeks;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: side,
                    child: Column(
                      children: [
                        for (final (i, label) in labels.indexed)
                          SizedBox(
                            height: cell,
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              // Every other day is named, as on a wall calendar.
                              child: i.isOdd
                                  ? null
                                  : FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(label, style: names),
                                    ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (tap) {
                      final column = (tap.localPosition.dx / cell).floor().clamp(0, calendarWeeks - 1);
                      final row = (tap.localPosition.dy / cell).floor().clamp(0, 6);
                      final i = column * 7 + row;
                      if (i < days.length) choose(i);
                    },
                    child: CustomPaint(
                      key: const Key('answer-calendar-bubbles'),
                      size: Size(cell * calendarWeeks, cell * 7),
                      painter: CalendarPainter(
                        [for (final d in days) d.count],
                        chosen: chosen,
                        pen: SheetColors.read(context).pen,
                        ring: SheetColors.read(context).ring,
                        ink: BrandColors.of(context).ink,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ExcludeSemantics(
          child: Text(said(chosen), key: const Key('answer-calendar-day'), style: text.titleMedium),
        ),
        Text(l10n.progressCalendarNote, style: text.bodyMedium?.copyWith(color: muted)),
      ],
    );
  }
}

double _widest(BuildContext context, List<String> words, TextStyle? style) {
  var widest = 0.0;
  for (final word in words) {
    final painter = TextPainter(
      text: TextSpan(text: word, style: style, locale: Localizations.localeOf(context)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    if (painter.width > widest) widest = painter.width;
    painter.dispose();
  }
  return widest;
}

/// A day's bubble is full at this many answers.
const fullDay = 80;

/// How much of a day's bubble is filled (its diameter, 0..1): nothing on a day without answers, else never less than a
/// third, so one answer shows.
double dayFill(int count) => count <= 0 ? 0 : 0.3 + 0.7 * (count > fullDay ? 1 : count / fullDay);

/// The days as bubbles, a column of seven for each week, oldest first.
class CalendarPainter extends CustomPainter {
  const CalendarPainter(this.counts, {required this.chosen, required this.pen, required this.ring, required this.ink});

  final List<int> counts;
  final int chosen;
  final Color pen;
  final Color ring;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.height / 7;
    final radius = cell / 2 - 3;
    for (final (i, count) in counts.indexed) {
      final centre = Offset((i ~/ 7 + 0.5) * cell, (i % 7 + 0.5) * cell);
      final thick = i == chosen;
      canvas.drawCircle(
        centre,
        radius - (thick ? 1.25 : 0.8),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = thick ? 2.5 : 1.6
          ..color = thick ? ink : ring,
      );
      final fill = dayFill(count);
      if (fill > 0) canvas.drawCircle(centre, radius * fill, Paint()..color = pen);
    }
  }

  @override
  bool shouldRepaint(CalendarPainter old) => true;
}

/// The last mocks side by side, each a column of ten pairs of bubbles filled to its percent, the newest in the pen's
/// ink. One picture to TalkBack, which hears the percents.
class MocksChart extends StatelessWidget {
  const MocksChart({required this.percents, required this.semanticLabel, super.key});

  /// 0..100, oldest first; at most [shown].
  final List<double> percents;
  final String semanticLabel;

  static const shown = 10;

  @override
  Widget build(BuildContext context) {
    final sheet = SheetColors.read(context);
    return Semantics(
      container: true, // its own node, not pooled with the heading above it
      image: true,
      label: semanticLabel,
      child: SizedBox(
        height: 112,
        width: double.infinity,
        child: CustomPaint(
          painter: _MocksPainter(percents, on: BrandColors.of(context).ink, last: sheet.pen, ring: sheet.ring),
        ),
      ),
    );
  }
}

class _MocksPainter extends CustomPainter {
  const _MocksPainter(this.percents, {required this.on, required this.last, required this.ring});

  final List<double> percents;
  final Color on;
  final Color last;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.height / 10;
    final step = (size.width - 2 * cell) / (MocksChart.shown - 1);
    final radius = cell / 2 - 1.2;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = ring;
    for (final (i, percent) in percents.indexed) {
      final filled = (percent / 10).round();
      final fill = Paint()..color = i == percents.length - 1 ? last : on;
      for (var row = 0; row < 10; row++) {
        for (var pair = 0; pair < 2; pair++) {
          final centre = Offset(i * step + (pair + 0.5) * cell, size.height - (row + 0.5) * cell);
          row < filled ? canvas.drawCircle(centre, radius + 0.6, fill) : canvas.drawCircle(centre, radius, line);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_MocksPainter old) => true;
}
