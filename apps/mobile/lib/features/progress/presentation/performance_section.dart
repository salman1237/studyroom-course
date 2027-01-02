import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/figure_row.dart';
import '../data/performance_data.dart';
import '../domain/performance.dart';
import 'subject_bars.dart';

/// "All your practice" (F133): what course-service has of the student in every course, question-bank practice too. Nothing
/// before the first answer, in the demo, or while it can't be read: the page's other numbers don't depend on it.
class PerformanceSection extends ConsumerWidget {
  const PerformanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(performanceProvider).value) {
    final performance? when performance.answered > 0 => PerformanceView(performance),
    _ => const SizedBox.shrink(),
  };
}

class PerformanceView extends StatelessWidget {
  const PerformanceView(this.performance, {super.key});

  final Performance performance;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final language = Localizations.localeOf(context).languageCode;
    final number = NumberFormat.decimalPattern(language);
    final accuracy = performance.accuracy;
    return Column(
      key: const Key('performance'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l10n.performanceTitle, style: text.titleLarge)),
        const SizedBox(height: AppSpacing.md),
        FigureRow([
          Figure(value: number.format(performance.answered), label: l10n.performanceAnswered),
          if (accuracy != null)
            Figure(value: l10n.practicePercent(localDigits(accuracy, language)), label: l10n.performanceAccuracy),
          Figure(value: number.format(performance.minutes), label: l10n.performanceMinutes),
          Figure(value: number.format(performance.activeDays), label: l10n.performanceDays),
        ]),
        const SizedBox(height: AppSpacing.xl),
        if (performance.subjects.isNotEmpty)
          SubjectBars(
            performance.subjects,
            title: l10n.performanceSubjects,
            note: l10n.performanceNote,
            practise: false, // some of these subjects are in papers only, others in the bank only
          )
        else
          Text(l10n.performanceNote, style: text.bodySmall?.copyWith(color: BrandColors.of(context).muted)),
      ],
    );
  }
}
