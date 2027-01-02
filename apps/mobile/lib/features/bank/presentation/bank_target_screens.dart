/// The tabs of a target that only the question bank has (F114, D-088): practice from its questions. It has no papers of
/// ours, so no mock, no mark and no readiness, and each tab says so.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/api/course_api.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/nav_row.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/tab_title.dart';
import '../../papers/data/papers_repository.dart';
import '../../practice/data/drill_controller.dart';
import '../../progress/data/performance_data.dart';
import '../../progress/presentation/performance_section.dart';
import '../data/bank_repository.dart';
import 'bank_screen.dart';

/// The name of the bank's [code] in [language], from the file in the app; the code in words when it isn't there.
String bankName(WidgetRef ref, String code, String language) =>
    ref.watch(bankNamesProvider).value?[code]?.of(language) ?? bankCodeWords(code);

/// Closes the drills a closed app left open (of the target before), as Practice does when it reads its papers, so their
/// answers are kept and sent.
final _leftoversProvider = FutureProvider.autoDispose<void>(
  (ref) => ref.read(drillControllerProvider.notifier).closeLeftovers(),
  retry: (_, _) => null,
);

/// Whether the university of a target stored as the bank's has papers by now (F115: RU and GST got theirs later), so its
/// pages don't go on saying it has none. An unknown answer (offline with nothing stored) is no.
final bankHasPapersProvider = FutureProvider.autoDispose.family<bool, String>(
  (ref, code) async => (await ref.watch(papersRepositoryProvider).courses()).value.any(
    (c) => c.universityCode == code && c.setCount > 0,
  ),
  retry: (_, _) => null,
);

/// Practice: the subjects of [code], and the rest of the bank.
class BankPractice extends ConsumerWidget {
  const BankPractice(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final muted = BrandColors.of(context).muted;
    ref.watch(_leftoversProvider);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, AppSpacing.xl),
          children: [
            TabTitle(l10n.practiceTitle),
            const SizedBox(height: AppSpacing.sm),
            Text(bankName(ref, code, Localizations.localeOf(context).languageCode), style: text.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(l10n.bankPracticeOnly, style: text.bodyMedium?.copyWith(color: muted)),
            const SizedBox(height: AppSpacing.md),
            BankSubjectList(university: code),
            const Divider(height: AppSpacing.xl),
            NavRow(
              key: const Key('bank-others'),
              icon: AppIcons.universities,
              title: l10n.bankOthers,
              onTap: () => context.push(Routes.bank),
            ),
          ],
        ),
      ),
    );
  }
}

/// Past papers: none here yet.
class BankPapers extends StatelessWidget {
  const BankPapers(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) =>
      _NoMocks(code: code, title: context.l10n.papersTitle, message: context.l10n.bankNoPapersTitle, papersToo: true);
}

/// Progress: no mocks and no readiness here; what the student has practised stands instead once there is some (F133).
class BankProgress extends ConsumerWidget {
  const BankProgress(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final view = ref.watch(performanceProvider);
    if (view.isLoading && !view.hasValue && !view.hasError) {
      return Scaffold(
        body: TabFrame(
          title: l10n.progressTitle,
          child: Center(
            child: Semantics(label: l10n.progressLoading, child: const CircularProgressIndicator()),
          ),
        ),
      );
    }
    if (view.error case final error?) {
      final offline = error is CourseApiUnavailable || error is Campus365Unavailable;
      return Scaffold(
        body: TabFrame(
          title: l10n.progressTitle,
          child: Center(
            child: SingleChildScrollView(
              child: BubbleMessage(
                picture: offline ? BubblePictures.cloud : BubblePictures.cross,
                announce: true,
                title: offline ? l10n.performanceOffline : l10n.homeLoadFailed,
                action: PillButton(
                  label: l10n.tryAgain,
                  expand: false,
                  onPressed: () => ref.invalidate(performanceProvider),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final performance = view.value;
    if (performance == null || performance.answered == 0) {
      return _NoMocks(
        code: code,
        title: l10n.progressTitle,
        message: l10n.bankNoProgressTitle,
        body: l10n.bankNoProgressBody,
      );
    }
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, AppSpacing.xl),
          children: [
            TabTitle(
              l10n.progressTitle,
              trailing: [
                RoundIconButton(
                  key: const Key('leaderboard-link'),
                  icon: AppIcons.trophy,
                  tooltip: l10n.leaderboardOpen,
                  onPressed: () => context.push(Routes.leaderboard),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            PerformanceView(performance),
          ],
        ),
      ),
    );
  }
}

class _NoMocks extends ConsumerWidget {
  const _NoMocks({required this.code, required this.title, required this.message, this.body, this.papersToo = false});

  final String code;
  final String title;
  final String message;

  /// Under [message]; null: that it has no papers.
  final String? body;

  /// Say here that some units of the university have papers by now.
  final bool papersToo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final papers = papersToo && (ref.watch(bankHasPapersProvider(code)).value ?? false);
    return Scaffold(
      body: TabFrame(
        title: title,
        child: Center(
          child: SingleChildScrollView(
            child: BubbleMessage(
              picture: BubblePictures.university,
              title: papers ? l10n.bankHasMocksTitle : message,
              body: papers ? l10n.bankSomeUnitsBody : body ?? l10n.bankNoPapersBody,
              action: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PillButton(
                    key: const Key('bank-practise'),
                    label: l10n.bankPractiseThese,
                    expand: false,
                    onPressed: () => context.go(Routes.practice),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  TextButton(
                    key: const Key('bank-change-target'),
                    onPressed: () => context.push(Routes.target),
                    child: Text(papers ? l10n.bankChooseUnit : l10n.homeChooseTarget),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
