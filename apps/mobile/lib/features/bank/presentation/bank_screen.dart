import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart' show Campus365Unavailable;
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_badge.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/choice_row.dart';
import '../../../core/widgets/nav_row.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/segmented_choice.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../onboarding/data/target_controller.dart';
import '../data/bank_repository.dart';
import '../domain/bank.dart';

/// The university chosen on the bank's page, kept while the app is open and the target stays.
class BankUniversityChoice extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(sessionProvider.select((s) => s.value is SignedIn)); // another student starts afresh
    return ref.watch(bankTargetProvider); // the student's own, when it is one of the bank's (F114); else all
  }

  void set(String? code) => state = code;
}

/// All questions, the repeated ones or those asked once (F121): kept like the university.
class BankRepeatChoice extends Notifier<BankRepeat> {
  @override
  BankRepeat build() {
    ref.watch(sessionProvider.select((s) => s.value is SignedIn));
    return BankRepeat.all;
  }

  void set(BankRepeat repeat) => state = repeat;
}

final bankRepeatChoiceProvider = NotifierProvider<BankRepeatChoice, BankRepeat>(BankRepeatChoice.new);

final bankUniversityChoiceProvider = NotifierProvider<BankUniversityChoice, String?>(BankUniversityChoice.new);

/// The question bank (F112), from Practice: whose questions, then a subject or all mixed. It needs the internet and a
/// signed-in student (the demo is told so); nothing practised here counts anywhere, and the page says it.
class BankScreen extends ConsumerWidget {
  const BankScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    void back() => context.canPop() ? context.pop() : context.go(Routes.practice);
    Widget plain(Widget child) => PageFrame(title: l10n.bankTitle, onBack: back, child: child);
    if (ref.watch(sessionProvider).value is! SignedIn) {
      return plain(
        Center(
          child: SingleChildScrollView(
            child: BubbleMessage(picture: BubblePictures.cards, title: l10n.bankSignIn),
          ),
        ),
      );
    }
    final university = ref.watch(bankUniversityChoiceProvider);
    final all = ref.watch(bankUniversitiesProvider);
    final scope = (university: university, repeat: ref.watch(bankRepeatChoiceProvider));
    ref.watch(bankSubjectsProvider(scope)); // read beside the universities, not after them
    return switch (all) {
      AsyncValue(:final value?) when !all.hasError => _Bank(universities: value, onBack: back),
      AsyncError(:final error) when !all.isLoading => plain(
        BankProblem(
          error,
          onRetry: () => ref
            ..invalidate(bankUniversitiesProvider)
            ..invalidate(bankSubjectsProvider(scope)), // it failed with it
        ),
      ),
      _ => plain(const BankLoading()),
    };
  }
}

class _Bank extends ConsumerWidget {
  const _Bank({required this.universities, required this.onBack});

  final BankUniversities universities;
  final VoidCallback onBack;

  /// [chosen] is the university shown now: null for all of them.
  Future<void> _pick(BuildContext context, WidgetRef ref, String? chosen) async {
    final all = universities;
    final language = Localizations.localeOf(context).languageCode;
    // the counts are of all its questions: beside "Repeated" they would promise too many
    final counts = ref.read(bankRepeatChoiceProvider) == BankRepeat.all;
    final picked = await showModalBottomSheet<(String?,)>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (context) {
        final l10n = context.l10n;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.lg),
              children: [
                Semantics(header: true, child: Text(l10n.bankFrom, style: Theme.of(context).textTheme.headlineMedium)),
                const SizedBox(height: AppSpacing.sm),
                ChoiceRow(
                  key: const ValueKey('bank-university-all'),
                  label: l10n.bankAllUniversities,
                  hint: counts ? l10n.bankQuestions(all.questions) : null,
                  selected: chosen == null,
                  onTap: () => Navigator.of(context).pop((null,)),
                ),
                for (final u in all.items)
                  ChoiceRow(
                    key: ValueKey('bank-university-${u.code}'),
                    label: u.name.of(language),
                    hint: counts ? l10n.bankQuestions(u.questions) : null,
                    selected: chosen == u.code,
                    onTap: () => Navigator.of(context).pop((u.code,)),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (picked != null) ref.read(bankUniversityChoiceProvider.notifier).set(picked.$1);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final muted = BrandColors.of(context).muted;
    final language = Localizations.localeOf(context).languageCode;
    final picked = ref.watch(bankUniversityChoiceProvider);
    // One the bank no longer lists is no choice: all of them again.
    final chosen = universities.items.where((u) => u.code == picked).firstOrNull;
    final university = chosen?.code;
    final repeat = ref.watch(bankRepeatChoiceProvider);
    // The list of universities counts all questions; the chosen kind is counted by subject (null: not read).
    final counted = ref.watch(bankSubjectsProvider((university: university, repeat: repeat)));
    final questions = repeat == BankRepeat.all
        ? chosen?.questions ?? universities.questions
        : counted.value?.fold<int>(0, (sum, s) => sum + s.questions);
    return Scaffold(
      body: SheetPage(
        child: ListView(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xl),
          children: [
            SheetHero(
              borderRadius: BorderRadius.zero,
              padding: EdgeInsets.zero,
              child: Builder(
                builder: (context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageTop(title: l10n.bankTitle, onBack: onBack),
                    BubbleField(
                      writeBubbles(questions == null ? '-' : localDigits('$questions', language), width: 26),
                      margin: 1,
                      marks: true,
                      animate: true,
                      semanticLabel: questions != null
                          ? l10n.bankQuestions(questions)
                          : counted.hasError && !counted.isLoading
                          ? l10n.bankCountUnknown
                          : l10n.bankLoading,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, AppSpacing.xl),
                      child: Text(l10n.bankToPractise, style: Theme.of(context).textTheme.displaySmall),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.bankPracticeOnly, style: text.bodyMedium?.copyWith(color: muted)),
                  const SizedBox(height: AppSpacing.sm),
                  NavRow(
                    key: const Key('bank-from'),
                    icon: AppIcons.universities,
                    title: chosen == null ? l10n.bankAllUniversities : chosen.name.of(language),
                    subtitle: l10n.bankFromChange,
                    onTap: () => _pick(context, ref, university),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Semantics(header: true, child: Text(l10n.bankAskedTitle, style: text.titleLarge)),
                  const SizedBox(height: AppSpacing.md),
                  SegmentedChoice<BankRepeat>(
                    key: const Key('bank-asked-choice'),
                    options: [
                      SegmentOption(value: BankRepeat.all, label: l10n.bankAskedAll),
                      SegmentOption(value: BankRepeat.repeated, label: l10n.bankAskedRepeated),
                      SegmentOption(value: BankRepeat.once, label: l10n.bankAskedOnce),
                    ],
                    selected: repeat,
                    onChanged: ref.read(bankRepeatChoiceProvider.notifier).set,
                  ),
                  if (repeat != BankRepeat.all) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      repeat == BankRepeat.repeated ? l10n.bankAskedRepeatedHint : l10n.bankAskedOnceHint,
                      style: text.bodyMedium?.copyWith(color: muted),
                    ),
                  ],
                  const SizedBox(height: 22),
                  Semantics(header: true, child: Text(l10n.practiceDrillHeading, style: text.titleLarge)),
                  const SizedBox(height: AppSpacing.xs),
                  BankSubjectList(university: university, repeat: repeat),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// All subjects mixed, then every subject with its number of questions; each opens how to practise it. Of one
/// [university] or of all (null).
class BankSubjectList extends ConsumerWidget {
  const BankSubjectList({required this.university, this.repeat = BankRepeat.all, super.key});

  final String? university;
  final BankRepeat repeat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final scope = (university: university, repeat: repeat);
    final subjects = ref.watch(bankSubjectsProvider(scope));
    return switch (subjects) {
      AsyncData(value: []) when repeat == BankRepeat.repeated => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Notice(message: l10n.bankNoneRepeated),
      ),
      AsyncData(:final value) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NavRow(
            key: const Key('bank-mixed'),
            icon: AppIcons.practice,
            title: l10n.bankMixed,
            onTap: () => context.push(Routes.bankSetup(university: university, asked: repeat.code)),
          ),
          for (final s in value) ...[
            const Divider(height: 1),
            _Subject(
              key: ValueKey('bank-subject-${s.id}'),
              subject: s.id,
              name: subjectName(names, s.id, language),
              questions: s.questions,
              onTap: () => context.push(Routes.bankSetup(subject: s.id, university: university, asked: repeat.code)),
            ),
          ],
        ],
      ),
      AsyncError(:final error) when !subjects.isLoading => BankProblem(
        error,
        onRetry: () => ref.invalidate(bankSubjectsProvider(scope)),
      ),
      _ => const Padding(padding: EdgeInsets.all(AppSpacing.xl), child: BankLoading()),
    };
  }
}

class _Subject extends StatelessWidget {
  const _Subject({required this.subject, required this.name, required this.questions, required this.onTap, super.key});

  final String subject;
  final String name;
  final int questions;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final brand = BrandColors.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  SubjectBadge(subject),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: text.titleMedium),
                        Text(
                          context.l10n.bankQuestions(questions),
                          style: text.bodyMedium?.copyWith(color: brand.muted),
                        ),
                      ],
                    ),
                  ),
                  ExcludeSemantics(child: Icon(AppIcons.chevronRight, color: brand.muted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BankLoading extends StatelessWidget {
  const BankLoading({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(label: context.l10n.bankLoading, child: const CircularProgressIndicator()),
  );
}

/// Why the bank can't be read, in words: offline, signed out on the server, or anything else.
String bankProblem(BuildContext context, Object error) => switch (error) {
  CourseApiUnavailable() || Campus365Unavailable() => context.l10n.bankOffline,
  CourseApiUnauthorized() => context.l10n.signInAgain,
  _ => context.l10n.bankFailed,
};

class BankProblem extends StatelessWidget {
  const BankProblem(this.error, {required this.onRetry, super.key});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: BubbleMessage(
        picture: error is CourseApiUnavailable || error is Campus365Unavailable
            ? BubblePictures.cloud
            : BubblePictures.cross,
        announce: true,
        title: bankProblem(context, error),
        action: PillButton(label: context.l10n.tryAgain, expand: false, onPressed: onRetry),
      ),
    ),
  );
}
