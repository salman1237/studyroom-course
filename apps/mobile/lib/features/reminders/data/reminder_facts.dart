import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../../core/db/exam_store.dart';
import '../../bank/domain/bank.dart' show guideIdOf;
import '../../course_home/data/course_home_data.dart';
import '../../mistakes/data/mistakes_data.dart';
import '../../onboarding/data/target_controller.dart';
import '../../onboarding/domain/targets.dart';
import '../../universities/data/guide_repository.dart';
import '../../universities/domain/guide.dart';
import '../domain/reminder_plan.dart';
import '../domain/streak.dart';

/// What the reminders can speak of now (F127): the guide's dates and the work stored on this phone. Each part that
/// can't be read is left out; the reminders then speak of practice.
Future<ReminderFacts> reminderFacts(Ref ref) async {
  final now = ref.read(homeClockProvider)().toLocal();
  var exams = const <ReminderDate>[];
  var forms = const <ReminderDate>[];
  // What is known now, never waited for: the plan is made again when either arrives ([ReminderSync]).
  if (ref.read(guideProvider).value?.guide case final guide?) {
    (exams, forms) = reminderDates(guide.universities, ref.read(targetProvider).value, GuideDate.of(now));
  }
  var answered = const <DateTime>[];
  try {
    final demo = ref.read(sessionProvider).value is GuestSession;
    answered = [for (final t in await ref.read(examStoreProvider).answeredAt(demo: demo)) t.toLocal()];
  } on Object {
    // unreadable: as if nothing was answered
  }
  final streak = streakOf(answered, now);
  return ReminderFacts(
    exams: exams,
    forms: forms,
    lastAnswered: answered.isEmpty ? null : answered.reduce((a, b) => a.isAfter(b) ? a : b),
    streakDays: streak.days,
    studiedToday: streak.studiedToday,
    // counted for Practice and Course home; never loaded for a reminder alone
    mistakes: ref.read(mistakesToFixProvider.exists) ? ref.read(mistakesToFixProvider).value ?? 0 : 0,
  );
}

/// Whether the guide or the target is still being read: a plan made now would know less than one made in a moment.
bool reminderFactsComing(Ref ref) {
  bool coming(AsyncValue<Object?> v) => v.isLoading && !v.hasValue && !v.hasError;
  return coming(ref.read(guideProvider)) || coming(ref.read(targetProvider));
}

/// The guide's exams and last days to apply, from [today] on. The exams are the target's ([target]: a course id,
/// `DU-A-bn`, or one of the bank's, `bank:RU`) while it has any to come, else everyone's. Only the exam of the target's
/// own unit, or of a university with one test, is [ReminderDate.own]. The forms are everyone's, as a student applies to
/// many.
(List<ReminderDate>, List<ReminderDate>) reminderDates(List<University> universities, String? target, GuideDate today) {
  final bank = bankTargetCode(target);
  final parts = bank == null ? (target ?? '').split('-') : [bank];
  final code = (bank == null ? parts.first : guideIdOf(bank)).toUpperCase();
  final unit = parts.length > 1 ? parts[1] : null;
  bool own(RoutineEntry e) =>
      e.university.id.toUpperCase() == code ||
      (code == 'GST' && e.university.profile.admissionTest == AdmissionTest.gst);
  final routine = admissionRoutine(universities, today);
  final exams = [
    for (final e in routine)
      if (e.kind == RoutineKind.exam) e,
  ];
  final ofUniversity = exams.where(own).toList();
  final ofUnit = ofUniversity.where((e) => e.unit.id == unit).toList();
  final oneTest = ofUniversity.isNotEmpty && ofUniversity.first.university.units.length == 1;
  final isOwn = ofUnit.isNotEmpty || oneTest;
  final chosen = ofUnit.isNotEmpty
      ? ofUnit
      : ofUniversity.isNotEmpty
      ? ofUniversity
      : exams;
  List<ReminderDate> dates(List<RoutineEntry> entries, {bool own = false}) => [
    for (final day in routineDays(entries)) _named(day, own: own),
  ];
  return (
    dates(chosen, own: isOwn),
    dates([
      for (final e in routine)
        if (e.kind == RoutineKind.applicationCloses) e,
    ]),
  );
}

/// One day of one university (or of the GST test), named: with its unit when there is only one.
ReminderDate _named(List<RoutineEntry> day, {required bool own}) {
  final first = day.first;
  final units = {for (final e in day) e.unit.id};
  final gst = first.university.profile.admissionTest == AdmissionTest.gst;
  String name(String language) {
    final unit = first.unit.name.of(language).replaceFirst(RegExp(r'\s*\(.*$'), ''); // without what it teaches
    // the guide names the shared test's units "GST Unit A": its first word is the test's name
    if (gst) return units.length > 1 ? unit.split(' ').first : unit;
    final whose = first.university.shortOf(language) ?? first.university.name.of(language);
    return units.length > 1 || first.university.units.length == 1 ? whose : '$whose $unit';
  }

  final d = first.date;
  return ReminderDate(day: DateTime.utc(d.year, d.month, d.day), en: name('en'), bn: name('bn'), own: own);
}
