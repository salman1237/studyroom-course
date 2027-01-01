import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/analytics/crash_consent_widgets.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';
import '../../bank/data/bank_repository.dart';
import '../../bank/domain/bank.dart';
import '../../bank/presentation/bank_screen.dart' show bankProblem;
import '../../bank/presentation/bank_target_screens.dart';
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart' show runningExamOf;
import 'course_home_screen.dart';

/// Home of a target that only the question bank has (F114): how many of its questions there are to practise, in
/// bubbles, the way into them, and the next admission dates, its own first. No readiness: that comes from mocks, and it
/// has none. An exam still running (of the target before) comes first, as on every Home.
class BankHome extends ConsumerWidget {
  const BankHome(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final name = bankName(ref, code, language);
    final all = ref.watch(bankUniversitiesProvider);
    final running = ref.watch(examControllerProvider.select(runningExamOf));
    final listed = all.hasError ? null : all.value;
    final questions = listed?.items.where((u) => u.code == code).firstOrNull?.questions;
    final gone = listed != null && questions == null;
    final failed = all.hasError && !all.isLoading;
    final papers = ref.watch(bankHasPapersProvider(code)).value ?? false;
    final line = switch (questions) {
      final n? => l10n.bankHomeCount(n),
      null when gone => l10n.bankHomeGone,
      null when failed => bankProblem(context, all.error!),
      null => l10n.bankLoading,
    };
    final (Key key, String label, VoidCallback go) = switch (running) {
      final exam? => (const Key('bank-home-exam'), l10n.homeOpenExam, () => context.push(Routes.exam(exam.attemptId))),
      null when gone => (const Key('bank-home-target'), l10n.homeChooseTarget, () => context.push(Routes.target)),
      null when failed => (const Key('bank-home-retry'), l10n.tryAgain, () => ref.invalidate(bankUniversitiesProvider)),
      null => (
        const Key('bank-home-start'),
        l10n.bankHomeStart,
        () => context.push(Routes.bankSetup(university: code)),
      ),
    };
    return Scaffold(
      body: SheetPage(
        child: ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xl),
          children: [
            SheetHero(
              padding: EdgeInsets.zero,
              borderRadius: BorderRadius.zero,
              child: Builder(
                builder: (context) {
                  final text = Theme.of(context).textTheme;
                  return SafeArea(
                    bottom: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HomeHeader(target: bankCodeWords(code), targetName: name),
                        if (questions == null)
                          ExcludeSemantics(
                            child: BubbleField(placeBubbles(BubblePictures.university, 20, 15), margin: 1, marks: true),
                          )
                        else
                          BubbleField(
                            writeBubbles(localDigits('$questions', language), width: 26),
                            margin: 1,
                            marks: true,
                            animate: true,
                            semanticLabel: l10n.bankQuestions(questions),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, 22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Semantics(header: true, child: Text(name, style: text.headlineLarge)),
                              const SizedBox(height: 3),
                              Semantics(
                                liveRegion: failed || gone,
                                child: Text(line, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
                              ),
                              if (running != null || !gone) ...[
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  running != null
                                      ? l10n.homeRunning
                                      : (papers ? l10n.bankHasMocks : l10n.bankHomeNoMocks),
                                  style: text.bodyMedium,
                                ),
                              ],
                              const SizedBox(height: 18),
                              PillButton(key: key, tone: PillTone.ink, label: label, onPressed: go),
                              if (papers && running == null)
                                TextButton(
                                  key: const Key('bank-home-mocks'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: DefaultTextStyle.of(context).style.color,
                                  ),
                                  onPressed: () => context.push(Routes.target),
                                  child: Text(l10n.bankChooseUnit),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, AppSpacing.lg, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const HandInNoticeCard(),
                  const CrashConsentCard(),
                  const SizedBox(height: AppSpacing.sm),
                  HomeDates(guideIdOf(code)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
