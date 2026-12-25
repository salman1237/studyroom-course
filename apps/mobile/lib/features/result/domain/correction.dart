import '../../../domain/exact.dart';

/// A `GET /me/corrections` body that is not what the app needs.
class CorrectionShapeError implements Exception {
  const CorrectionShapeError(this.field);

  final String field;

  @override
  String toString() => 'CorrectionShapeError($field)';
}

/// One of my attempts that course-service re-graded after a corrected release (F052, API_Design §3
/// `GET /me/corrections`). Marks are exact decimal text, mocks only.
class Correction {
  const Correction({
    required this.id,
    required this.attemptId,
    required this.noteCode,
    required this.courseId,
    required this.mode,
    required this.fromRelease,
    required this.toRelease,
    required this.oldMark,
    required this.newMark,
  });

  /// Throws [CorrectionShapeError] when a field the app needs is missing or of the wrong kind; unknown fields are
  /// ignored (API_Design §4).
  factory Correction.fromJson(Object? json) {
    if (json is! Map) throw const CorrectionShapeError('item');
    String text(String key) {
      final value = json[key];
      if (value is! String || value.isEmpty) throw CorrectionShapeError(key);
      return value;
    }

    String? mark(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! String || Exact.tryParse(value) == null) throw CorrectionShapeError(key);
      return value;
    }

    final mode = text('mode');
    final oldMark = mark('old_mark');
    final newMark = mark('new_mark');
    final scored = mode == 'mock' || mode == 'ranked';
    if (scored && (oldMark == null || newMark == null)) throw const CorrectionShapeError('mark');
    return Correction(
      id: text('correction_id'),
      attemptId: text('attempt_id').toLowerCase(),
      noteCode: text('note_code'),
      courseId: text('course_id'),
      mode: mode,
      fromRelease: text('from_release'),
      toRelease: text('to_release'),
      oldMark: oldMark,
      newMark: newMark,
    );
  }

  final String id;
  final String attemptId;
  final String noteCode;
  final String courseId;

  /// `mock`, `practice` or `drill`.
  final String mode;
  final String fromRelease;
  final String toRelease;

  /// The mark before and after the re-grade, as course-service stores it (`"40.25"`); null for practice and drills.
  final String? oldMark;
  final String? newMark;
}

/// The items of a `GET /me/corrections` body. Throws [CorrectionShapeError].
List<Correction> correctionsFromJson(Object? json) {
  if (json is! Map) throw const CorrectionShapeError('body');
  final items = json['items'];
  if (items is! List) throw const CorrectionShapeError('items');
  return [for (final item in items) Correction.fromJson(item)];
}
