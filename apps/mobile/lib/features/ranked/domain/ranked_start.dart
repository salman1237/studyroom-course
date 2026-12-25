/// A ranked mock as course-service started it (F050, API_Design §2 `POST /api/v1/ranked/{note_code}/start`).
library;

import 'dart:convert';

import '../../exam/domain/exam_paper.dart';

/// A start answer without the fields the app needs, or with a paper the exam can't run.
final class RankedShapeError implements Exception {
  const RankedShapeError(this.what);

  final String what;

  @override
  String toString() => 'RankedShapeError($what)';
}

final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

/// The server's attempt id and times, and the paper without its answers. The timer runs from the server's
/// `started_at`: [offset] (server clock − phone clock, measured when the answer arrived) turns the server's times into
/// the phone's and the phone's hand-in back into the server's.
final class RankedStart {
  const RankedStart._({
    required this.attemptId,
    required this.noteCode,
    required this.release,
    required this.startedAt,
    required this.endsAt,
    required this.uploadBy,
    required this.offset,
    required this.bundleText,
    required this.paper,
  });

  /// Reads [text] (the start answer) for [noteCode]; [receivedAt] is the phone's clock when it arrived. Throws
  /// [RankedShapeError].
  factory RankedStart.parse(String text, {required String noteCode, required DateTime receivedAt}) {
    final Object? data;
    try {
      data = jsonDecode(text);
    } on FormatException {
      throw const RankedShapeError('not JSON');
    }
    if (data is! Map<String, Object?>) throw const RankedShapeError('not an object');
    final attemptId = data['attempt_id'];
    if (attemptId is! String || !_uuid.hasMatch(attemptId)) throw const RankedShapeError('attempt_id');
    if (data['note_code'] != noteCode) throw const RankedShapeError('note_code');
    final release = data['release'];
    if (release is! String || release.isEmpty) throw const RankedShapeError('release');
    final startedAt = _time(data['started_at'], 'started_at');
    final endsAt = _time(data['ends_at'], 'ends_at');
    final uploadBy = _time(data['upload_by'], 'upload_by');
    final serverTime = _time(data['server_time'], 'server_time');
    if (!endsAt.isAfter(startedAt) || uploadBy.isBefore(endsAt)) throw const RankedShapeError('times');
    final bundle = data['bundle'];
    if (bundle is! Map) throw const RankedShapeError('bundle');
    final bundleText = jsonEncode(bundle);
    final ExamPaper paper;
    try {
      paper = ExamPaper.parse(bundleText);
    } on ExamPaperError {
      throw const RankedShapeError('bundle');
    }
    // Never a paper with its answers before the hand-in, and always the one asked for.
    if (!paper.answersWithheld || paper.noteCode != noteCode || paper.release != release) {
      throw const RankedShapeError('bundle');
    }
    return RankedStart._(
      attemptId: attemptId.toLowerCase(),
      noteCode: noteCode,
      release: release,
      startedAt: startedAt,
      endsAt: endsAt,
      uploadBy: uploadBy,
      offset: serverTime.difference(receivedAt.toUtc()),
      bundleText: bundleText,
      paper: paper,
    );
  }

  final String attemptId;
  final String noteCode;
  final String release;

  /// On the server's clock.
  final DateTime startedAt;
  final DateTime endsAt;
  final DateTime uploadBy;

  /// Server clock − phone clock.
  final Duration offset;

  /// The paper as served (answers withheld), stored with the exam.
  final String bundleText;
  final ExamPaper paper;

  /// The start and end on the phone's clock, to the second (the exam stores whole seconds).
  DateTime get localStartedAt => _wholeSeconds(startedAt.subtract(offset));
  DateTime get localEndAt => localStartedAt.add(endsAt.difference(startedAt));
}

DateTime _time(Object? value, String what) {
  if (value is! String) throw RankedShapeError(what);
  final parsed = DateTime.tryParse(value);
  // An aware time only (Dart reads one with a zone as UTC): a time without its zone would be read in the phone's.
  if (parsed == null || !parsed.isUtc) throw RankedShapeError(what);
  return parsed.toUtc();
}

DateTime _wholeSeconds(DateTime t) {
  final u = t.toUtc();
  return DateTime.utc(u.year, u.month, u.day, u.hour, u.minute, u.second);
}
