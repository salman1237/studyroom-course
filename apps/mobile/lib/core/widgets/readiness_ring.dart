import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/motion.dart';
import '../../app/theme/tokens.dart';
import '../l10n/l10n.dart';

/// The readiness ring (D-045): the estimate out of 100, or "—" (never 0) before the first mock, read out as an
/// estimate. It fills once when shown (none under Reduce Motion). On the brand gradient (Course home) it is white;
/// [onCard] (Progress, F097) it is the accent gradient over the border colour, the number in the card's ink.
class ReadinessRing extends StatelessWidget {
  const ReadinessRing(this.value, {this.onCard = false, super.key});

  final int? value;
  final bool onCard;

  static const double size = 96;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final value = this.value;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final number = value == null ? '—' : NumberFormat.decimalPattern(locale).format(value);
    return Semantics(
      container: true,
      label: value == null ? l10n.homeReadinessSemanticsNone : l10n.homeReadinessSemantics(value),
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: (value ?? 0) / 100),
            duration: AppMotion.of(context, AppDurations.fill),
            curve: AppCurves.enter,
            builder: (context, fraction, child) => CustomPaint(
              key: const Key('readiness-ring'),
              painter: onCard
                  ? ReadinessRingPainter(
                      fraction,
                      track: BrandColors.of(context).border,
                      arc: BrandColors.of(context).accentGradient,
                    )
                  : ReadinessRingPainter(fraction),
              child: child,
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: FittedBox(
                child: Text(
                  number,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An arc over a track, from the top, clockwise; [fraction] is 0..1. By default a white arc over a faint white track
/// (on the brand gradient); else [arc] over [track] (on a card).
class ReadinessRingPainter extends CustomPainter {
  const ReadinessRingPainter(this.fraction, {this.track, this.arc});

  final double fraction;
  final Color? track;
  final Gradient? arc;

  static const double stroke = 10;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track ?? Colors.white.withValues(alpha: 0.25);
    canvas.drawArc(rect, 0, 2 * math.pi, false, trackPaint);
    if (fraction <= 0) return;
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = Colors.white;
    if (arc case final gradient?) arcPaint.shader = gradient.createShader(Offset.zero & size);
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fraction.clamp(0, 1), false, arcPaint);
  }

  @override
  bool shouldRepaint(ReadinessRingPainter old) => old.fraction != fraction || old.track != track || old.arc != arc;
}
