import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rise.dart';
import '../data/onboarding_controller.dart';

/// The three-step introduction (F091, Redesign 2.0): shown once per phone, before the target. Next walks the steps (or
/// swipe); Skip and Get started both mark it seen, and the router moves on (to sign in, or to the target picker). Words
/// only: no sample numbers (D-073).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const _steps = 3;
  final _pages = PageController();
  int _step = 0;
  bool _leaving = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  bool get _last => _step == _steps - 1;

  void _next() {
    if (_last) return _finish();
    final duration = AppMotion.of(context, AppDurations.medium);
    if (duration == Duration.zero) {
      _pages.jumpToPage(_step + 1);
    } else {
      _pages.animateToPage(_step + 1, duration: duration, curve: AppCurves.standard);
    }
  }

  void _finish() {
    if (_leaving) return;
    setState(() => _leaving = true);
    ref.read(onboardingProvider.notifier).markSeen();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final steps = [
      (Icons.menu_book_rounded, l10n.onboardingPapersTitle, l10n.onboardingPapersBody),
      (Icons.timer_rounded, l10n.onboardingMocksTitle, l10n.onboardingMocksBody),
      (Icons.insights_rounded, l10n.onboardingProgressTitle, l10n.onboardingProgressBody),
    ];
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
                // Kept on the last step too (in place, so nothing jumps), where it does what Get started does.
                child: TextButton(onPressed: _leaving ? null : _finish, child: Text(l10n.onboardingSkip)),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (step) => setState(() => _step = step),
                children: [
                  for (final (i, (icon, title, body)) in steps.indexed)
                    _Step(key: ValueKey('onboarding-step-$i'), icon: icon, title: title, body: body),
                ],
              ),
            ),
            _Dots(step: _step, count: _steps),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: PillButton(
                label: _last ? l10n.onboardingStart : l10n.onboardingNext,
                icon: _last ? null : Icons.arrow_forward_rounded,
                onPressed: _leaving ? null : _next,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One step: a picture (decoration), its heading and a sentence, rising in when the step first shows.
class _Step extends StatelessWidget {
  const _Step({required this.icon, required this.title, required this.body, super.key});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Container(
                width: 148,
                height: 148,
                decoration: BoxDecoration(
                  gradient: brand.heroGradient,
                  borderRadius: BorderRadius.circular(AppRadius.lg * 2),
                  boxShadow: brand.glow,
                ),
                child: Icon(icon, size: 72, color: Colors.white),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Rise(
              child: Semantics(
                header: true,
                child: Text(title, style: text.headlineSmall, textAlign: TextAlign.center),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Rise(
              delay: Rise.stagger,
              child: Text(body, style: text.bodyLarge, textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where the student is: the current dot stretches (with the spring); TalkBack reads "Step 2 of 3".
class _Dots extends StatelessWidget {
  const _Dots({required this.step, required this.count});

  final int step;
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final duration = AppMotion.of(context, AppDurations.lift);
    return Semantics(
      container: true,
      liveRegion: true,
      label: context.l10n.onboardingStep(step + 1, count),
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              key: ValueKey('onboarding-dot-$i'),
              duration: duration,
              curve: AppCurves.spring,
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              width: i == step ? 28 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == step ? scheme.primary : scheme.outlineVariant,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
        ],
      ),
    );
  }
}
