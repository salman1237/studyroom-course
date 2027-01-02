import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_badge.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/widgets/fill_bar.dart';
import '../../course_home/domain/home.dart';
import '../../exam/data/exam_screens_data.dart';

/// Every subject's share right; a tap practises it.
class SubjectBars extends ConsumerWidget {
  const SubjectBars(this.subjects, {required this.title, required this.note, this.practise = true, super.key});

  final List<SubjectTally> subjects;
  final String title;
  final String note;

  /// A tap practises the subject in the chosen course; false: the rows are only read.
  final bool practise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final muted = BrandColors.of(context).muted;
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(title, style: text.titleLarge)),
        const SizedBox(height: AppSpacing.xs),
        if (subjects.isEmpty) Text(l10n.progressSubjectsNone, style: text.bodyLarge),
        for (final s in subjects)
          MergeSemantics(
            child: Semantics(
              button: practise,
              child: InkWell(
                onTap: practise ? () => context.go(Routes.practiceIn(s.subject)) : null,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      SubjectBadge(s.subject),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              spacing: AppSpacing.sm,
                              children: [
                                Text(subjectName(names, s.subject, language), style: text.titleMedium),
                                Text(
                                  l10n.practicePercent(localDigits(s.percent!.format(1), language)),
                                  key: Key('progress-percent-${s.subject}'),
                                  style: text.titleMedium,
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            FillBar(
                              key: Key('progress-bar-${s.subject}'),
                              value: s.right / s.answered,
                              color: SubjectLook.of(s.subject).colors(context).fill,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              l10n.progressSubjectCounts(s.right, s.answered),
                              style: text.bodySmall?.copyWith(color: muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.xs),
        Text(note, style: text.bodySmall?.copyWith(color: muted)),
      ],
    );
  }
}
