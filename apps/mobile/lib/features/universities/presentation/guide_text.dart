import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/links.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../domain/guide.dart';

/// Today's date for the routine and the application windows; replaced in tests.
final guideClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// "12 December 2026", in Bangla with Bangla month names and digits.
String guideDate(GuideDate date, String language) => DateFormat('d MMMM y', language).format(date.asDateTime);

/// The day of the month in the language's digits, for the routine's date badge with [guideMonth].
String guideDay(GuideDate date, String language) => localDigits('${date.day}', language);

String guideMonth(GuideDate date, String language) => DateFormat('MMM', language).format(date.asDateTime);

/// "December 2026", the routine's month headings.
String guideMonthYear(GuideDate date, String language) => DateFormat('MMMM y', language).format(date.asDateTime);

extension GuideLabels on AppLocalizations {
  String ownership(Ownership o) => switch (o) {
    Ownership.public => uniPublic,
    Ownership.private => uniPrivate,
  };

  String category(UniversityCategory c) => switch (c) {
    UniversityCategory.general => uniCatGeneral,
    UniversityCategory.scienceTechnology => uniCatScienceTechnology,
    UniversityCategory.engineering => uniCatEngineering,
    UniversityCategory.agricultural => uniCatAgricultural,
    UniversityCategory.medical => uniCatMedical,
    UniversityCategory.specialized => uniCatSpecialized,
  };

  String division(Division d) => switch (d) {
    Division.barishal => uniDivBarishal,
    Division.chattogram => uniDivChattogram,
    Division.dhaka => uniDivDhaka,
    Division.khulna => uniDivKhulna,
    Division.mymensingh => uniDivMymensingh,
    Division.rajshahi => uniDivRajshahi,
    Division.rangpur => uniDivRangpur,
    Division.sylhet => uniDivSylhet,
  };

  String admissionTest(AdmissionTest t) => switch (t) {
    AdmissionTest.own => uniTestOwn,
    AdmissionTest.gst => uniTestGst,
    AdmissionTest.agricultural => uniTestAgricultural,
    AdmissionTest.engineering => uniTestEngineering,
    AdmissionTest.medical => uniTestMedical,
    AdmissionTest.none => uniTestNone,
  };

  String travelMode(TravelMode m) => switch (m) {
    TravelMode.bus => uniModeBus,
    TravelMode.train => uniModeTrain,
    TravelMode.launch => uniModeLaunch,
    TravelMode.air => uniModeAir,
    TravelMode.metro => uniModeMetro,
    TravelMode.local => uniModeLocal,
  };

  String routineKind(RoutineKind k) => switch (k) {
    RoutineKind.exam => uniKindExam,
    RoutineKind.applicationOpens => uniKindOpens,
    RoutineKind.applicationCloses => uniKindCloses,
  };

  /// "Today", "Tomorrow", "5 days to go".
  String daysUntil(int days) => switch (days) {
    0 => uniToday,
    1 => uniTomorrow,
    _ => uniDaysLeft(days),
  };

  /// A cost range in taka; null when neither end is known.
  String? costRange(int? min, int? max) => switch ((min, max)) {
    (final a?, final b?) when a == b => uniCostFrom(a),
    (final a?, final b?) => uniCostRange(a, b),
    (final a?, null) => uniCostFrom(a),
    (null, final b?) => uniCostUpTo(b),
    _ => null,
  };
}

/// Why the guide couldn't load: no internet (nothing stored), or course-service answered with something else (a 404
/// from an older service, a page that isn't the guide) — not the student's internet then.
String guideLoadFailed(AppLocalizations l10n, Object error) =>
    error is CourseApiUnavailable ? l10n.uniLoadFailed : l10n.uniLoadFailedOther;

IconData travelIcon(TravelMode mode) => switch (mode) {
  TravelMode.bus => Icons.directions_bus_rounded,
  TravelMode.train => Icons.train_rounded,
  TravelMode.launch => Icons.directions_boat_rounded,
  TravelMode.air => Icons.flight_rounded,
  TravelMode.metro => Icons.subway_rounded,
  TravelMode.local => Icons.electric_rickshaw_rounded,
};

/// Opens [uri] outside the app; when nothing on the phone can, says so and copies [copy] (default: the link, or the
/// number or address of a `tel:`/`mailto:`) (Rule E5: words, not only a missing reaction).
Future<void> openLink(BuildContext context, WidgetRef ref, Uri uri, {String? copy, String? copiedMessage}) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = copiedMessage ?? context.l10n.uniLinkFailed;
  if (await ref.read(linkOpenerProvider).open(uri)) return;
  final text = copy ?? (uri.isScheme('tel') || uri.isScheme('mailto') ? uri.path : uri.toString());
  await Clipboard.setData(ClipboardData(text: text));
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// "Source: (title) · checked (date)" for each of a section's sources, each a link to the source (Q-36). More than
/// [shown] collapse behind "Show all n sources", so a long list never pushes the facts off the screen.
class SourceLines extends ConsumerStatefulWidget {
  const SourceLines(this.sources, {super.key});

  final List<GuideSource> sources;
  static const shown = 2;

  @override
  ConsumerState<SourceLines> createState() => _SourceLinesState();
}

class _SourceLinesState extends ConsumerState<SourceLines> {
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final sources = widget.sources;
    final collapsed = !_all && sources.length > SourceLines.shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final source in collapsed ? sources.take(SourceLines.shown) : sources)
          Semantics(
            link: true,
            child: InkWell(
              onTap: () => openLink(context, ref, source.url),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    children: [
                      Icon(Icons.link_rounded, size: 16, color: theme.colorScheme.primary),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(l10n.uniSource(source.title, guideDate(source.checked, language)), style: style),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (collapsed)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => setState(() => _all = true),
              child: Text(l10n.uniShowAllSources(sources.length)),
            ),
          ),
      ],
    );
  }
}
