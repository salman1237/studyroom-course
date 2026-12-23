import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';

import '../../exam/domain/exam_paper.dart';
import '../../onboarding/data/target_controller.dart';
import '../../papers/data/papers_repository.dart';
import '../domain/drill.dart';
import 'drill_controller.dart';

/// What the practice setup offers for the chosen target (FR-6.1): its papers on this phone and, per subject, how
/// many of their questions a drill can draw from.
class PracticeSetup {
  const PracticeSetup({required this.courseId, required this.papers, required this.texts, required this.subjects});

  final String courseId;

  /// The target's downloaded papers that this build can read, in the course's order.
  final List<ExamPaper> papers;

  /// note code → the bundle text each paper was read from.
  final Map<String, String> texts;

  /// subject → drillable questions, in the order subjects first appear (empty: nothing downloaded).
  final Map<String, int> subjects;
}

/// `note_code@release` pairs Practice has fetched because the stored copy was older than the listed release: each is
/// fetched once per app run, so a server that keeps answering an older release can't make the setup fetch in a loop
/// (each 200 saves, and a save reads the setup again). Only a fetch that worked is remembered: offline, the next read
/// tries again.
final refetchedReleasesProvider = Provider<Set<String>>((ref) => <String>{});

/// Goes up whenever a bundle is stored or replaced on this phone.
final bundleRevisionProvider = NotifierProvider<BundleRevision, int>(BundleRevision.new);

class BundleRevision extends Notifier<int> {
  @override
  int build() {
    final saved = ref.watch(appDatabaseProvider).bundleSaved.listen((_) => state++);
    ref.onDispose(saved.cancel);
    return 0;
  }
}

/// The practice setup for the chosen target, read again whenever a bundle is stored or replaced (a paper downloaded
/// from Past papers, a new release with a corrected key or a newly held question: the drill always draws from what
/// is on the phone now). Draws only from downloaded sets; one whose stored release is older than the course lists is
/// fetched again when online (offline the stored copy is used). The course's set list is read as Course home reads
/// it (its stored copy offline). Closes drill sessions a closed app left open first, so they count in the next
/// drill's order. Throws what the papers repository throws for the course list.
final practiceSetupProvider = FutureProvider.autoDispose<PracticeSetup>((ref) async {
  final target = ref.watch(targetProvider.future);
  final papers = ref.watch(papersRepositoryProvider);
  ref.watch(bundleRevisionProvider); // a download or a new release reads the papers again
  final courseId = await target;
  if (courseId == null) throw StateError('Practice without a target'); // the router never shows it then
  await ref.read(drillControllerProvider.notifier).closeLeftovers();
  final course = (await papers.course(courseId)).value;
  final read = <ExamPaper>[];
  final texts = <String, String>{};
  for (final set in course.sets) {
    final stored = await papers.storedBundle(set.noteCode);
    if (stored == null) continue; // not downloaded
    var bundle = stored;
    final listed = '${set.noteCode}@${set.release}';
    final refetched = ref.read(refetchedReleasesProvider);
    if (bundle.release != set.release && !refetched.contains(listed)) {
      // The course lists a newer release (a corrected key, a newly held question): fetch it, as Start does for a
      // mock; offline the stored copy is used.
      try {
        bundle = await papers.bundle(set.noteCode);
        refetched.add(listed);
      } on Object {
        // keep the stored copy
      }
    }
    try {
      read.add(ExamPaper.parse(bundle.json));
      texts[set.noteCode] = bundle.json;
    } on ExamPaperError {
      continue; // a paper this build can't read is left out of practice, as it can't be started either
    }
  }
  return PracticeSetup(courseId: courseId, papers: read, texts: texts, subjects: drillSubjects(read));
}, retry: (_, _) => null);
