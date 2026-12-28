import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/auth/session.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/demo_badge.dart';
import '../../../core/widgets/fill_bar.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rise.dart';
import '../../../domain/exact.dart';
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../exam/presentation/exam_text.dart';
import '../data/result_data.dart';
import '../domain/attempt_result.dart';

/// A submitted attempt's result (FR-5.1, Exam_Engine_Spec §5): mark, percent, right/wrong/blank/held, per subject,
/// time taken and the change since the last attempt of the same paper; the phone's grading at once, then
/// course-service's when it arrives (shown as it is, without alarm). Redesign 2.0 (D-078): the mark in a ring on a
/// full-width gradient, the counts on a card over its foot, confetti only for a new personal best.
class ResultScreen extends ConsumerStatefulWidget {
  const ResultScreen({required this.attemptId, super.key});

  final String attemptId;

  @override
  ConsumerState<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends ConsumerState<ResultScreen> {
  @override
  void initState() {
    super.initState();
    // Course home's "handed in by the timer" notice has done its job once the result is open.
    Future.microtask(() {
      if (mounted) ref.read(handInNoticeProvider.notifier).seen(widget.attemptId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = ref.watch(resultProvider(widget.attemptId));
    // Read again when the server's result arrives: the last one stays on screen meanwhile, so nothing flickers to a
    // spinner and the mark is never counted up a second time.
    final shown = switch (view) {
      AsyncValue(:final value?) when !view.hasError => value,
      _ => null,
    };
    // A marked result draws its own header on the gradient; every other state keeps the plain bar.
    final hero = shown?.result != null;
    return PopScope(
      canPop: false, // back goes home: the exam it came from is over
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(Routes.home);
      },
      child: Scaffold(
        appBar: hero
            ? null
            : AppTopBar(
                title: null, // in the body: "Result" beside the Demo badge was cut at text scale 2.0
                leading: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: l10n.examBackHome,
                  onPressed: () => context.go(Routes.home),
                ),
              ),
        body: switch (view) {
          _ when shown != null =>
            hero ? _Marked(view: shown, result: shown.result!) : SafeArea(child: _NotMarked(view: shown)),
          AsyncError(:final error) => SafeArea(
            child: _Failed(
              message: error is ResultNotFound ? l10n.resultNotFound : l10n.resultLoadFailed,
              onRetry: error is ResultNotFound ? null : () => ref.invalidate(resultProvider(widget.attemptId)),
            ),
          ),
          _ => Center(
            child: Semantics(label: l10n.resultLoading, child: const CircularProgressIndicator()),
          ),
        },
      ),
    );
  }
}

/// How far the counts card reaches up over the foot of the gradient.
const double _overlap = AppSpacing.xxl;

/// The rounding of the gradient's foot.
const _heroFoot = BorderRadius.vertical(bottom: Radius.circular(36));

/// A result with a mark: the gradient hero, then the counts, the subjects and the way on.
class _Marked extends StatefulWidget {
  const _Marked({required this.view, required this.result});

  final ResultView view;
  final AttemptResult result;

  @override
  State<_Marked> createState() => _MarkedState();
}

class _MarkedState extends State<_Marked> {
  final _hero = GlobalKey();

  /// How far the page has scrolled: once it moves, a strip behind the status bar shows what is under it (the hero's
  /// gradient, then the ground), so the page's words never run under the bar's icons (the phone check).
  /// The scroll offset and the hero's height then (read from the laid-out page in the scroll callback, never in build).
  final _scrolled = ValueNotifier((offset: 0.0, hero: 0.0));

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  /// A scroll, and any change of the page's size without one (the hero growing when course-service's result replaces
  /// the phone's, a rotation, a new text size): either moves what is under the status bar.
  bool _onScroll(Notification note) {
    final (depth, metrics) = switch (note) {
      ScrollNotification() => (note.depth, note.metrics),
      ScrollMetricsNotification() => (note.depth, note.metrics),
      _ => (-1, null),
    };
    if (depth == 0 && metrics != null) {
      _scrolled.value = (offset: metrics.pixels, hero: _hero.currentContext?.size?.height ?? 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final result = widget.result;
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    String digits(Object value) => localDigits('$value', language);
    var step = 0;
    Widget rise(Widget child) => Rise(delay: Rise.stagger * step++, child: child);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final navigation = (color: theme.scaffoldBackgroundColor, icons: dark ? Brightness.light : Brightness.dark);
    // The page scrolls under the status bar: its icons follow what is under them, white over the gradient and the
    // theme's over the ground once the hero has scrolled away (the phone check: they were left white on white).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      key: const ValueKey('result-bars-ground'),
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        systemNavigationBarColor: navigation.color,
        systemNavigationBarIconBrightness: navigation.icons,
      ),
      child: Stack(
        children: [
          NotificationListener<Notification>(
            onNotification: _onScroll,
            child: ListView(
              padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.lg),
              children: [
                AnnotatedRegion<SystemUiOverlayStyle>(
                  key: const ValueKey('result-bars-hero'),
                  value: SystemUiOverlayStyle.light.copyWith(
                    systemNavigationBarColor: navigation.color,
                    systemNavigationBarIconBrightness: navigation.icons,
                  ),
                  child: _ScoreHero(key: _hero, view: view, result: result),
                ),
                // Moved up over the hero's foot; the space it leaves at the bottom is part of the list's end padding.
                Transform.translate(
                  offset: const Offset(0, -_overlap),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        rise(_Counts(result: result)),
                        if (view.timeUp) ...[
                          const SizedBox(height: AppSpacing.md),
                          Notice(message: l10n.examTimeUpSubmitted),
                        ],
                        if (result.onTime case final onTime?) ...[
                          const SizedBox(height: AppSpacing.md),
                          Notice(message: onTime ? l10n.resultRankedOnTime : l10n.resultRankedLate),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        rise(_BySubject(result: result, digits: digits)),
                        const SizedBox(height: AppSpacing.xl),
                        rise(_Actions(view: view)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: MediaQuery.paddingOf(context).top,
            child: IgnorePointer(
              child: ValueListenableBuilder(
                valueListenable: _scrolled,
                builder: (context, scrolled, _) => CustomPaint(
                  key: const ValueKey('result-status-strip'),
                  painter: StatusStripPainter(
                    offset: scrolled.offset,
                    heroHeight: scrolled.hero,
                    gradient: BrandColors.of(context).heroGradient,
                    ground: theme.scaffoldBackgroundColor,
                    foot: _heroFoot,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The strip behind the status bar on the result: nothing while the page is at its top (the hero's own gradient shows
/// there); once it scrolls, the hero's gradient laid exactly where the hero is, its rounded foot included (so it meets
/// it without a seam), and the ground around and below it.
class StatusStripPainter extends CustomPainter {
  const StatusStripPainter({
    required this.offset,
    required this.heroHeight,
    required this.gradient,
    required this.ground,
    this.foot = BorderRadius.zero,
  });

  final double offset;
  final double heroHeight;
  final Gradient gradient;
  final Color ground;

  /// The rounding of the hero's foot.
  final BorderRadius foot;

  /// Whether the strip paints at all.
  bool get shows => offset > 0;

  /// How much of the strip's height, from its top, is the hero's (the rest is the ground).
  double heroPart(double height) => (heroHeight - offset).clamp(0.0, height);

  @override
  void paint(Canvas canvas, Size size) {
    if (!shows) return;
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    final part = heroPart(size.height);
    if (part <= 0) return;
    final hero = Rect.fromLTWH(0, -offset, size.width, heroHeight);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawRRect(foot.toRRect(hero), Paint()..shader = gradient.createShader(hero))
      ..restore();
  }

  @override
  bool shouldRepaint(StatusStripPainter old) =>
      old.offset != offset ||
      old.heroHeight != heroHeight ||
      old.gradient != gradient ||
      old.ground != ground ||
      old.foot != foot;
}

/// No mark yet (handed in without the phone's grading, course-service hasn't marked it, or a ranked mock waiting for
/// its key): the plain page, as before.
class _NotMarked extends StatelessWidget {
  const _NotMarked({required this.view});

  final ResultView view;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Semantics(
          header: true,
          child: Text(l10n.resultTitle, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (view.paper case final paper?)
          Text(paper.sourceIn(language), style: theme.textTheme.bodySmall?.copyWith(color: brand.muted)),
        if (view.timeUp) ...[const SizedBox(height: AppSpacing.md), Notice(message: l10n.examTimeUpSubmitted)],
        const SizedBox(height: AppSpacing.lg),
        Notice(
          message: view.status == ResultStatus.demo
              ? l10n.resultNotMarkedDemo
              : view.exam.mode == 'ranked'
              ? l10n.resultRankedWaiting
              : l10n.resultNotMarked,
        ),
        const SizedBox(height: AppSpacing.lg),
        _Status(status: view.status),
        const SizedBox(height: AppSpacing.xl),
        _Actions(view: view),
      ],
    );
  }
}

/// The mark in its ring on the full-width gradient, with the paper, the questions counted, the change since last
/// time and where the result stands. A new personal best gets its pill and the confetti.
class _ScoreHero extends ConsumerWidget {
  const _ScoreHero({required this.view, required this.result, super.key});

  final ResultView view;
  final AttemptResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final guest = ref.watch(sessionProvider).value is GuestSession;
    final insets = MediaQuery.paddingOf(context);
    return GradientHero(
      key: const ValueKey('result-hero'),
      borderRadius: _heroFoot,
      // Under the status bar and clear of a side cut-out, as BrandHeader is.
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg + insets.left,
        insets.top + AppSpacing.sm,
        AppSpacing.lg + insets.right,
        AppSpacing.xl + _overlap,
      ),
      // Built inside the hero, so every style read here is its white one.
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          return Stack(
            children: [
              if (view.personalBest) const Positioned.fill(child: Confetti()),
              Column(
                children: [
                  Row(
                    children: [
                      _HeroSquare(
                        icon: Icons.close,
                        tooltip: l10n.examBackHome,
                        onPressed: () => context.go(Routes.home),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                l10n.resultTitle,
                                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            if (view.personalBest) const _BestPill(),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      // The Demo badge the app bar used to carry (FR-1.2); otherwise a space as wide as the close
                      // button, so the title stays in the middle.
                      if (guest) const DemoBadge() else const SizedBox(width: AppSizes.minTapTarget),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _ScoreRing(result: result),
                  const SizedBox(height: AppSpacing.md),
                  if (view.paper case final paper?)
                    Text(
                      paper.sourceIn(language),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  Text(
                    l10n.resultCounted(result.scoredTotal),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _Comparison(result: result, previous: view.previous, otherRelease: view.previousOtherRelease),
                  const SizedBox(height: AppSpacing.md),
                  _Status(status: view.status, onHero: true),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A square white-tinted button on the gradient (the canvas's close).
class _HeroSquare extends StatelessWidget {
  const _HeroSquare({required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    color: Colors.white,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white.withValues(alpha: 0.16),
      minimumSize: const Size.square(AppSizes.minTapTarget),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm + 2)),
    ),
    icon: Icon(icon),
  );
}

/// "New personal best": dark brown on yellow (the canvas's; checked in theme_test).
class _BestPill extends StatelessWidget {
  const _BestPill();

  static const fill = AppPalette.bestFill;
  static const ink = AppPalette.bestInk;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey('result-best'),
    decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(AppRadius.pill)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.emoji_events_rounded, size: MediaQuery.textScalerOf(context).scale(16), color: ink),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              context.l10n.resultPersonalBest,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: ink, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The mark and percent in a ring that fills to the percent once (at once under Reduce Motion). The ring grows with
/// the student's text size so the mark always fits inside; on a screen too narrow for that, the mark goes under it.
class _ScoreRing extends StatelessWidget {
  const _ScoreRing({required this.result});

  final AttemptResult result;

  /// The ring's stroke, as a share of its size (the canvas's 9 of 100).
  static const stroke = 0.09;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final mark = markText(result.mark, language);
    final percent = l10n.resultPercentValue(localDigits(result.percent, language));
    final markStyle = theme.textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1);
    final percentStyle = theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700);
    // The percent is a reported decimal: read as a double only to draw the ring, never to show or compare.
    final fill = ((double.tryParse(result.percent) ?? 0) / 100).clamp(0.0, 1.0);
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CountingMark(mark: result.mark, style: markStyle),
        Text(percent, style: percentStyle),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        // The widest the mark gets while it counts up, and the words' height.
        final markWidth = _width('${mark}0', markStyle, scaler);
        final height = _height(mark, markStyle, scaler) + _height(percent, percentStyle, scaler);
        final inner = math.max(markWidth, math.max(_width(percent, percentStyle, scaler), height)) + AppSpacing.lg;
        final size = math.max(170.0, inner / (1 - 2 * stroke) + AppSpacing.sm);
        final fits = size <= box.maxWidth * 0.8;
        final ring = SizedBox.square(
          dimension: fits ? size : 120,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: fill),
            duration: AppMotion.of(context, AppDurations.ring),
            curve: AppCurves.enter,
            builder: (context, value, child) => CustomPaint(
              painter: ScoreRingPainter(value: value, stroke: stroke),
              child: child,
            ),
            child: fits ? Center(child: words) : null,
          ),
        );
        return Semantics(
          container: true,
          label: '${l10n.resultMarkValue(mark)}, $percent',
          excludeSemantics: true,
          child: Column(
            key: const ValueKey('result-ring'),
            children: [
              ring,
              if (!fits) ...[const SizedBox(height: AppSpacing.sm), words],
            ],
          ),
        );
      },
    );
  }

  static double _width(String text, TextStyle? style, TextScaler scaler) => _paint(text, style, scaler).$1;

  static double _height(String text, TextStyle? style, TextScaler scaler) => _paint(text, style, scaler).$2;

  static (double, double) _paint(String text, TextStyle? style, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final size = (painter.width, painter.height);
    painter.dispose();
    return size;
  }
}

/// The ring: a faint white track and the white arc of [value] (0 to 1) from the top, clockwise.
class ScoreRingPainter extends CustomPainter {
  const ScoreRingPainter({required this.value, required this.stroke});

  final double value;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.shortestSide * stroke;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: (size.shortestSide - width) / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = Colors.white.withValues(alpha: 0.22));
    if (value > 0) canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * value, false, paint..color = Colors.white);
  }

  @override
  bool shouldRepaint(ScoreRingPainter old) => old.value != value || old.stroke != stroke;
}

/// Confetti that falls into place once over the hero, only for a new personal best (FR-5.1's comparison, D-078). It
/// is decoration: TalkBack never hears it and it takes no taps. Under Reduce Motion it is shown where it lands.
class Confetti extends StatefulWidget {
  const Confetti({super.key});

  /// Where each piece lands (a share of the width, its top), its size, its colour in [AppPalette.confetti], and when
  /// it starts falling (ms).
  static const pieces = [
    (0.08, 70.0, Size(8, 14), 0, 0),
    (0.22, 40.0, Size(10, 10), 1, 80),
    (0.82, 60.0, Size(8, 14), 2, 160),
    (0.90, 150.0, Size(10, 10), 0, 40),
    (0.12, 200.0, Size(10, 10), 3, 200),
    (0.72, 30.0, Size(8, 14), 4, 120),
  ];

  static const fall = 140.0;

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  static const _length = Duration(milliseconds: 1400);
  late final AnimationController _fall = AnimationController(vsync: this, duration: _length, value: 1);
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!AppMotion.reduced(context)) _fall.forward(from: 0);
  }

  @override
  void dispose() {
    _fall.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) => AnimatedBuilder(
          animation: _fall,
          builder: (context, _) => Stack(
            key: const ValueKey('result-confetti'),
            clipBehavior: Clip.none,
            children: [
              for (final (i, (x, top, size, color, delay)) in Confetti.pieces.indexed)
                Builder(
                  builder: (context) {
                    final start = delay / _length.inMilliseconds;
                    final t = AppCurves.enter.transform(((_fall.value - start) / (1 - start)).clamp(0.0, 1.0));
                    return Positioned(
                      key: ValueKey('confetti-$i'),
                      left: x * box.maxWidth,
                      top: top - Confetti.fall * (1 - t),
                      child: Opacity(
                        opacity: t,
                        child: Transform.rotate(
                          angle: size.width == size.height ? 0 : 0.35,
                          child: Container(
                            width: size.width,
                            height: size.height,
                            decoration: BoxDecoration(
                              color: AppPalette.confetti[color],
                              borderRadius: BorderRadius.circular(size.width == size.height ? 99 : 2),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A reported mark that counts up from zero the first time it is shown, in [AppDurations.fill]. Every step is the
/// mark scaled exactly ([countingMark]), and the last is the reported text itself. A mark that changes while shown
/// (the server's arriving) is put in place at once; under Reduce Motion there is no counting at all.
class CountingMark extends StatefulWidget {
  const CountingMark({required this.mark, this.style, super.key});

  final String mark;
  final TextStyle? style;

  @override
  State<CountingMark> createState() => _CountingMarkState();
}

class _CountingMarkState extends State<CountingMark> with SingleTickerProviderStateMixin {
  late final AnimationController _count = AnimationController(vsync: this, duration: AppDurations.fill, value: 1);
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!AppMotion.reduced(context)) _count.forward(from: 0);
  }

  @override
  void didUpdateWidget(CountingMark old) {
    super.didUpdateWidget(old);
    if (old.mark != widget.mark) _count.value = 1;
  }

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    return AnimatedBuilder(
      animation: _count,
      builder: (context, _) => Text(
        markText(countingMark(widget.mark, AppCurves.enter.transform(_count.value)), language),
        maxLines: 1,
        softWrap: false,
        style: widget.style?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    );
  }
}

/// [mark] scaled by [t] (0 to 1) exactly, at the mark's own places, for counting up: no double touches the mark.
/// At 1 it is [mark] as reported. A step that rounds to zero is written without a sign.
String countingMark(String mark, double t) {
  final exact = Exact.tryParse(mark);
  if (t >= 1 || exact == null) return mark;
  final places = mark.contains('.') ? mark.length - mark.indexOf('.') - 1 : 0;
  final part = exact * Exact.fraction(BigInt.from((t.clamp(0, 1) * 1000).round()), BigInt.from(1000));
  final size = (part.isNegative ? -part : part).halfUp(places);
  return part.isNegative && size != Exact.zero ? '-${size.format(places)}' : size.format(places);
}

/// Right, wrong, blank, held (and bonus when there are any) and the time taken, as tiles on one card: each with its
/// colour, icon and word (Rule E5). As many to a row as their longest word allows, the rows kept even.
class _Counts extends StatelessWidget {
  const _Counts({required this.result});

  final AttemptResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.extension<AnswerColors>()!;
    final language = Localizations.localeOf(context).languageCode;
    final c = result.counts;
    String count(int value) => localDigits('$value', language);
    final time = timeLeftText(Duration(seconds: result.timeTakenSeconds), language);
    final tiles = [
      (Icons.check_circle, colors.correct, l10n.resultRight, count(c.right), null),
      (Icons.cancel, colors.wrong, l10n.resultWrong, count(c.wrong), null),
      (Icons.remove_circle_outline, colors.blank, l10n.resultBlank, count(c.blank), null),
      (Icons.hourglass_top, colors.held, l10n.resultNotScoredTile, count(c.held), null), // held or not scored (F106)
      if (c.bonus > 0) (Icons.card_giftcard, colors.correct, l10n.resultBonus, count(c.bonus), null),
      (Icons.timer_outlined, theme.colorScheme.primary, l10n.resultTimeTile, time, l10n.resultTimeTaken(time)),
    ];
    final labelStyle = theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600);
    final valueStyle = theme.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w800,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: LayoutBuilder(
        builder: (context, box) {
          final scaler = MediaQuery.textScalerOf(context);
          final direction = Directionality.of(context);
          double measure(String text, TextStyle? style) {
            final painter = TextPainter(
              text: TextSpan(text: text, style: style),
              textDirection: direction,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            final width = painter.width;
            painter.dispose();
            return width;
          }

          const gap = AppSpacing.xs;
          final least =
              [
                for (final (_, _, label, value, _) in tiles) ...[
                  for (final word in label.split(RegExp(r'\s+'))) measure(word, labelStyle),
                  measure(value, valueStyle),
                ],
              ].fold(0.0, math.max) +
              AppSpacing.sm;
          final fit = ((box.maxWidth + gap) / (least + gap)).floor().clamp(1, 4);
          final rows = (tiles.length / fit).ceil();
          final columns = (tiles.length / rows).ceil(); // 6 tiles at 4 a row: two rows of 3, not 4 and 2
          final width = (box.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            key: const ValueKey('result-counts'),
            spacing: gap,
            runSpacing: AppSpacing.md,
            alignment: WrapAlignment.center,
            children: [
              for (final (icon, color, label, value, spoken) in tiles)
                SizedBox(
                  width: width,
                  child: Semantics(
                    container: true,
                    label: spoken ?? l10n.resultCountLabel(label, value),
                    excludeSemantics: true,
                    child: Column(
                      children: [
                        Container(
                          width: scaler.scale(32),
                          height: scaler.scale(32),
                          decoration: BoxDecoration(
                            color: Color.alphaBlend(color.withValues(alpha: 0.12), BrandColors.of(context).card),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, color: color, size: scaler.scale(18)),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(value, style: valueStyle, textAlign: TextAlign.center, maxLines: 1, softWrap: false),
                        Text(
                          label,
                          style: labelStyle?.copyWith(color: color),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The change since the last attempt of the same paper (Exam_Engine_Spec §5), on the hero: "Updated paper" when its
/// release changed in between.
class _Comparison extends StatelessWidget {
  const _Comparison({required this.result, required this.previous, required this.otherRelease});

  final AttemptResult result;
  final AttemptResult? previous;
  final bool otherRelease;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final last = previous;
    if (last == null) {
      return Text(l10n.resultFirstAttempt, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium);
    }
    return Column(
      children: [
        Text(
          l10n.resultLastTime(markText(last.mark, language), localDigits(last.percent, language)),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            _HeroPill(
              icon: changeIcon(result.mark, last.mark),
              text: l10n.resultChange(localDigits(markChange(result.mark, last.mark), language)),
            ),
            if (otherRelease) _HeroPill(icon: Icons.update, text: l10n.resultUpdatedPaper),
          ],
        ),
      ],
    );
  }
}

/// White words on a faint white pill, for the hero.
class _HeroPill extends StatelessWidget {
  const _HeroPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AppSpacing.xs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: MediaQuery.textScalerOf(context).scale(16), color: Colors.white),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              text,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Marks by subject, each with a bar of its right answers among those counted that fills in once.
class _BySubject extends StatelessWidget {
  const _BySubject({required this.result, required this.digits});

  final AttemptResult result;
  final String Function(Object) digits;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              context.l10n.resultBySubject,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final MapEntry(key: subject, value: line) in result.bySubject.entries)
            _SubjectRow(subject: subject, line: line, digits: digits),
        ],
      ),
    );
  }
}

/// The share of a subject's counted questions answered right, for its bar (0 when none were counted).
double subjectFill(SubjectLine line) {
  final counted = line.right + line.wrong + line.blank;
  return counted == 0 ? 0 : line.right / counted;
}

class _SubjectRow extends ConsumerWidget {
  const _SubjectRow({required this.subject, required this.line, required this.digits});

  final String subject;
  final SubjectLine line;
  final String Function(Object) digits;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final name = subjectName(names, subject, language);
    final mark = markText(line.mark, language);
    return Semantics(
      container: true,
      label: '$name, ${l10n.resultSubjectLine(mark, digits(line.right), digits(line.wrong), digits(line.blank))}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.sm,
              children: [
                Text(name, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text(
                  mark,
                  key: ValueKey('subject-mark-$subject'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            TweenAnimationBuilder<double>(
              key: ValueKey('subject-bar-$subject'),
              tween: Tween(begin: 0, end: subjectFill(line)),
              duration: AppMotion.of(context, AppDurations.fill),
              curve: AppCurves.enter,
              builder: (context, value, _) => FillBarTrack(value: value),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              l10n.resultSubjectCounts(digits(line.right), digits(line.wrong), digits(line.blank)),
              style: theme.textTheme.bodySmall?.copyWith(color: brand.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Review answers (when there is a paper to review) and the way home: side by side when every word of both fits its
/// half on one line, else one above the other.
class _Actions extends StatelessWidget {
  const _Actions({required this.view});

  final ResultView view;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // A ranked mock's paper has no answers until course-service has marked it (F050): nothing to review before.
    // Review needs the paper as it ran (F040); one this build can't read has nothing to show.
    final canReview = view.paper != null && !view.paper!.answersWithheld;
    final home = PillButton(
      label: l10n.examBackHome,
      tone: canReview ? PillTone.secondary : PillTone.primary,
      dense: true,
      onPressed: () => context.go(Routes.home),
    );
    if (!canReview) return home;
    final review = PillButton(
      label: l10n.reviewOpen,
      icon: Icons.fact_check_outlined,
      dense: true,
      onPressed: () => context.push(Routes.review(view.exam.attemptId)),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final style = Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 15);
        final scaler = MediaQuery.textScalerOf(context);
        final direction = Directionality.of(context);
        double longest(String label) => [
          for (final word in label.split(RegExp(r'\s+')))
            () {
              final painter = TextPainter(
                text: TextSpan(text: word, style: style),
                textDirection: direction,
                textScaler: scaler,
                maxLines: 1,
              )..layout();
              final width = painter.width;
              painter.dispose();
              return width;
            }(),
        ].fold(0.0, math.max);
        final half = (box.maxWidth - AppSpacing.md) / 2 - 2 * PillButton.sidePadding(dense: true) - 4;
        // Review answers carries its icon (20) and gap (8).
        final side = longest(l10n.examBackHome) <= half && longest(l10n.reviewOpen) + 28 <= half;
        if (!side) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              review,
              const SizedBox(height: AppSpacing.sm),
              home,
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: home),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: review),
            ],
          ),
        );
      },
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.status, this.onHero = false});

  final ResultStatus status;

  /// On the hero: a white pill, as the canvas has it.
  final bool onHero;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final (icon, text) = switch (status) {
      ResultStatus.confirmed => (Icons.cloud_done_outlined, l10n.resultConfirmed),
      ResultStatus.waiting => (Icons.cloud_upload_outlined, l10n.resultWaiting),
      ResultStatus.waitingSignIn => (Icons.login, l10n.resultWaitingSignIn),
      ResultStatus.refused => (Icons.cloud_off_outlined, l10n.resultRefused),
      ResultStatus.demo => (Icons.phone_android, l10n.resultDemo),
    };
    if (onHero) {
      // Always white, so its words take the light theme's colours in dark mode too.
      final color = status == ResultStatus.confirmed ? AnswerColors.light.correct : AppPalette.mutedLight;
      return DecoratedBox(
        key: const ValueKey('result-status-pill'),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(18)),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  text,
                  style: theme.textTheme.labelLarge?.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Row(
      children: [
        Icon(icon, color: BrandColors.of(context).muted),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
      ],
    );
  }
}

/// A reported mark as the student reads it: a real minus sign (as "−0.25 for each wrong answer" has), the language's
/// digits. The text itself is never parsed, so no double is involved.
String markText(String mark, String languageCode) =>
    localDigits(mark.startsWith('-') ? '\u2212${mark.substring(1)}' : mark, languageCode);

/// The arrow beside the change: up, down or flat as the mark went (the icon must say what the words say, Rule E5).
IconData changeIcon(String now, String before) {
  final change = Exact.tryParse(now)! - Exact.tryParse(before)!;
  if (change == Exact.zero) return Icons.trending_flat;
  return change.isNegative ? Icons.trending_down : Icons.trending_up;
}

/// "+3.75", "−1.25" or "0.00": the difference of two reported marks, at the places [now] is written with.
String markChange(String now, String before) {
  final places = now.contains('.') ? now.length - now.indexOf('.') - 1 : 0;
  final change = Exact.tryParse(now)! - Exact.tryParse(before)!;
  final size = (change.isNegative ? -change : change).halfUp(places).format(places);
  if (change == Exact.zero) return size;
  return change.isNegative ? '\u2212$size' : '+$size';
}

class _Failed extends StatelessWidget {
  const _Failed({required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Notice(message: message, isError: onRetry != null),
          const SizedBox(height: AppSpacing.md),
          if (onRetry case final retry?) PillButton(label: l10n.tryAgain, onPressed: retry),
          TextButton(onPressed: () => context.go(Routes.home), child: Text(l10n.examBackHome)),
        ],
      ),
    );
  }
}
