import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/motion.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/bubbles/bubble_wall.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';
import '../../exam/presentation/exam_text.dart' show optionLetters;
import '../../papers/presentation/paper_cover.dart';
import '../data/onboarding_controller.dart';

/// The three-step introduction (F091; Redesign 3.0, F109): shown once per phone, before the target. Each step is a
/// full page in its own cover colour: papers fanned out, an answer row being filled, a wall that shows what is weak.
/// Next walks the steps (or swipe); Skip and the last button both mark it seen, and the router moves on (to sign in, or
/// to the target picker). No sample numbers in words (D-073); the pictures are decoration.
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
      (SheetPalette.covers[1], const _Papers(), l10n.onboardingPapersTitle, l10n.onboardingPapersBody),
      (SheetPalette.covers[0], const _Rows(), l10n.onboardingMocksTitle, l10n.onboardingMocksBody),
      (SheetPalette.covers[2], const _Weak(), l10n.onboardingProgressTitle, l10n.onboardingProgressBody),
    ];
    return Scaffold(
      body: SheetPage(
        color: steps[_step].$1,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppDurations.short),
          color: steps[_step].$1,
          child: SafeArea(
            top: false,
            // Dark ink on every cover, in either theme.
            child: Theme(
              data: Theme.of(context).copyWith(
                textTheme: Theme.of(context).textTheme
                    .apply(bodyColor: SheetPalette.onSheet, displayColor: SheetPalette.onSheet),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.xs, AppSpacing.md, 0),
                      // Kept on the last step too (in place, so nothing jumps), where it does what the button does.
                      child: TextButton(
                        style: TextButton.styleFrom(foregroundColor: SheetPalette.onSheet),
                        onPressed: _leaving ? null : _finish,
                        child: Text(l10n.onboardingSkip),
                      ),
                    ),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pages,
                      onPageChanged: (step) => setState(() => _step = step),
                      children: [
                        for (final (i, (_, picture, title, body)) in steps.indexed)
                          _Step(key: ValueKey('onboarding-step-$i'), picture: picture, title: title, body: body),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, 30),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _Dots(step: _step, count: _steps),
                        const SizedBox(width: AppSpacing.md),
                        Flexible(
                          child: FilledButton(
                            key: const ValueKey('onboarding-next'),
                            style: FilledButton.styleFrom(
                              backgroundColor: SheetPalette.onSheet,
                              disabledBackgroundColor: SheetPalette.onSheet,
                              foregroundColor: Colors.white,
                              disabledForegroundColor: Colors.white,
                              minimumSize: const Size(AppSizes.minTapTarget, AppSizes.buttonHeight),
                              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: AppSpacing.md),
                              shape: const StadiumBorder(),
                              textStyle: Theme.of(context).textTheme.titleMedium,
                            ),
                            onPressed: _leaving ? null : _next,
                            child: Text(
                              _last ? l10n.onboardingStart : l10n.onboardingNext,
                              textAlign: TextAlign.center,
                            ),
                          ),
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
    );
  }
}

/// One step: its picture (decoration) in the room there is, its heading and a sentence; it scrolls at large text.
class _Step extends StatelessWidget {
  const _Step({required this.picture, required this.title, required this.body, super.key});

  final Widget picture;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        clipBehavior: Clip.none, // the pen and the papers reach past the picture
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox.shrink(), // the picture stands in the middle of the room above the words
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: ExcludeSemantics(
                  child: Center(
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: picture),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(header: true, child: Text(title, style: text.displaySmall)),
                    const SizedBox(height: AppSpacing.sm),
                    Text(body, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Three papers in a fan, their years in bubbles.
class _Papers extends StatelessWidget {
  const _Papers();

  @override
  Widget build(BuildContext context) {
    Widget paper(String year, Color color, double degrees, double dx, double top) => Positioned(
      top: top,
      left: 0,
      right: 0,
      child: Transform.translate(
        offset: Offset(dx, 0),
        child: Transform.rotate(
          angle: degrees * math.pi / 180,
          child: Center(
            child: SizedBox(
              width: 204,
              child: SheetHero(
                color: color,
                padding: const EdgeInsets.only(top: 14, bottom: AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CoverYear(year),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 10, AppSpacing.lg, 0),
                      child: Builder(
                        builder: (context) => Text(
                          'DU A', // the unit's own code, the same in both languages
                          textScaler: TextScaler.noScaling,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      height: 290,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          paper('2023-24', SheetPalette.covers[2], -13, -76, 56),
          paper('2024-25', SheetPalette.covers[3], 11, 76, 48),
          paper('2025-26', SheetPalette.covers[0], -2, 0, 26),
        ],
      ),
    );
  }
}

/// Four rows of an answer sheet with the pen on the first.
class _Rows extends StatelessWidget {
  const _Rows();

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    final letters = optionLetters(context, language);
    final text = Theme.of(context).textTheme;
    Widget row(int number, int filled) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 34,
          child: Text(
            localDigits('$number', language),
            textAlign: TextAlign.end,
            textScaler: TextScaler.noScaling,
            style: text.headlineSmall,
          ),
        ),
        for (final (i, letter) in letters.take(4).indexed)
          Container(
            width: 58,
            height: 58,
            margin: const EdgeInsets.only(left: 13),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i == filled ? SheetPalette.onSheet : null,
              border: Border.all(color: SheetPalette.onSheet, width: 2.2),
            ),
            child: Text(
              letter,
              textScaler: TextScaler.noScaling,
              style: text.titleLarge?.copyWith(height: 1.2, color: i == filled ? SheetPalette.covers.first : null),
            ),
          ),
      ],
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            spacing: 14,
            children: [
              for (final (i, filled) in const [1, 3, 0, 2].indexed) row(i + 1, filled),
            ],
          ),
          Positioned(
            // The pen's tip on the first row's filled bubble.
            left: 34 + 13 + 58 + 13 + 29 - 16,
            top: 29 - 16,
            child: SizedBox(
              width: 32,
              height: 32,
              child: CustomPaint(
                painter: BubblePainter(
                  const ['.'],
                  on: Colors.transparent,
                  second: Colors.transparent,
                  ring: null,
                  pen: (0, 0),
                  penShade: PenColors.shade,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Six subjects as columns of filled bubbles in their colours: one look shows the weak ones.
class _Weak extends StatelessWidget {
  const _Weak();

  static const _columns = [
    (SubjectLook.physics, 6),
    (SubjectLook.chemistry, 7),
    (SubjectLook.maths, 4),
    (SubjectLook.biology, 9),
    (SubjectLook.bangla, 8),
    (SubjectLook.english, 5),
  ];

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 34),
    child: BubbleWall(
      columns: 17,
      rows: 11,
      ring: SheetPalette.onSheet.withValues(alpha: 0.28),
      fill: (column, row) {
        if (column % 3 == 2) return null;
        final (look, height) = _columns[column ~/ 3];
        return 10 - row < height ? look.day.fill : Colors.transparent;
      },
    ),
  );
}

/// Where the student is: a bubble for each step, filled up to this one; TalkBack reads "Step 2 of 3".
class _Dots extends StatelessWidget {
  const _Dots({required this.step, required this.count});

  final int step;
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    label: context.l10n.onboardingStep(step + 1, count),
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 9,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            key: ValueKey('onboarding-dot-$i'),
            duration: AppMotion.of(context, AppDurations.short),
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i <= step ? SheetPalette.onSheet : SheetPalette.onSheet.withValues(alpha: 0),
              border: Border.all(color: SheetPalette.onSheet, width: 2),
            ),
          ),
      ],
    ),
  );
}
