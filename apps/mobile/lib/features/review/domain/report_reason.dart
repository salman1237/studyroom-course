/// Why a student reports a question (FR-5.5, F061): the wire names course-service accepts on `POST /api/v1/reports`.
enum ReportReason {
  wrongAnswer('wrong_answer'),
  wrongQuestion('wrong_question'),
  typo('typo'),
  image('image'),
  other('other');

  const ReportReason(this.wire);

  final String wire;
}

/// The longest note course-service keeps (`question_report.note`, 500 characters).
const reportNoteMax = 500;

/// The note as sent: trimmed, and none when blank.
String? reportNote(String text) {
  final trimmed = text.trim();
  return trimmed.isEmpty ? null : trimmed;
}
