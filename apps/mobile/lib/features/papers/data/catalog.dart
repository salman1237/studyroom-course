/// Courses and sets as course-service lists them (docs/API_Design.md §3, F018), and a set's stored bundle (F032).
library;

import 'dart:convert';

import '../../../domain/exact.dart';

/// A response from course-service (or a demo asset) without the fields the app needs.
final class CatalogShapeError implements Exception {
  const CatalogShapeError(this.what);

  final String what;

  @override
  String toString() => 'CatalogShapeError($what)';
}

/// `{"en": "...", "bn": "..."}`.
class Label {
  const Label({required this.en, required this.bn});

  factory Label.fromJson(Object? json, String what) {
    if (json is Map && json['en'] is String && json['bn'] is String) {
      return Label(en: json['en'] as String, bn: json['bn'] as String);
    }
    throw CatalogShapeError(what);
  }

  final String en;
  final String bn;

  /// The label in [languageCode] (`bn` or anything else → English).
  String of(String languageCode) => languageCode == 'bn' ? bn : en;

  Map<String, Object?> toJson() => {'en': en, 'bn': bn};

  @override
  bool operator ==(Object other) => other is Label && other.en == en && other.bn == bn;

  @override
  int get hashCode => Object.hash(en, bn);
}

T _field<T>(Map<Object?, Object?> json, String key, String what) {
  final value = json[key];
  if (value is T) return value;
  throw CatalogShapeError('$what.$key');
}

/// A negative mark as course-service writes it: a decimal string, ≥ 0, at most 2 places (`numeric(4,2)`). Anything
/// else is refused here, so no screen ever shows a raw or rounded mark.
String _negativeMarking(Map<Object?, Object?> json, String what) {
  final text = _field<String>(json, 'negative_marking', what);
  final value = Exact.tryParse(text);
  if (value == null || value.isNegative || !value.fits(2)) throw CatalogShapeError('$what.negative_marking');
  return text;
}

String _language(Map<Object?, Object?> json, String what) {
  final value = _field<String>(json, 'language', what);
  if (value == 'bn' || value == 'en') return value;
  throw CatalogShapeError('$what.language');
}

/// One course (target), e.g. `DU-A-bn`.
class CourseSummary {
  const CourseSummary({
    required this.id,
    required this.universityCode,
    required this.unitCode,
    required this.language,
    required this.title,
    required this.setCount,
  });

  factory CourseSummary.fromJson(Object? json) {
    if (json is! Map) throw const CatalogShapeError('course');
    return CourseSummary(
      id: _field<String>(json, 'id', 'course'),
      universityCode: _field<String>(json, 'university_code', 'course'),
      unitCode: _field<String>(json, 'unit_code', 'course'),
      language: _language(json, 'course'),
      title: Label.fromJson(json['title'], 'course.title'),
      setCount: _field<int>(json, 'set_count', 'course'),
    );
  }

  final String id;
  final String universityCode;
  final String unitCode;
  final String language;
  final Label title;
  final int setCount;

  Map<String, Object?> toJson() => {
    'id': id,
    'university_code': universityCode,
    'unit_code': unitCode,
    'language': language,
    'title': title.toJson(),
    'set_count': setCount,
  };
}

/// One set (past paper) in a course, at its current release.
class SetSummary {
  const SetSummary({
    required this.noteCode,
    required this.academicYear,
    required this.yearLabel,
    required this.setLabel,
    required this.language,
    required this.release,
    required this.questionCount,
    required this.heldCount,
    required this.bonusCount,
    required this.durationMin,
    required this.negativeMarking,
    required this.twinNoteCode,
    this.ranked = false,
    this.bonusOnlyCount = 0,
  });

  factory SetSummary.fromJson(Object? json) {
    if (json is! Map) throw const CatalogShapeError('set');
    final setLabel = json['set_label'];
    final twin = json['twin_note_code'];
    if (setLabel != null && setLabel is! String) throw const CatalogShapeError('set.set_label');
    if (twin != null && twin is! String) throw const CatalogShapeError('set.twin_note_code');
    final ranked = json['ranked'];
    if (ranked != null && ranked is! bool) throw const CatalogShapeError('set.ranked');
    final bonusOnly = json['bonus_only_count'];
    if (bonusOnly != null && (bonusOnly is! int || bonusOnly < 0)) {
      throw const CatalogShapeError('set.bonus_only_count');
    }
    return SetSummary(
      noteCode: _field<String>(json, 'note_code', 'set'),
      academicYear: _field<String>(json, 'academic_year', 'set'),
      yearLabel: Label.fromJson(json['year_label'], 'set.year_label'),
      setLabel: setLabel as String?,
      language: _language(json, 'set'),
      release: _field<String>(json, 'release', 'set'),
      questionCount: _field<int>(json, 'question_count', 'set'),
      heldCount: _field<int>(json, 'held_count', 'set'),
      bonusCount: _field<int>(json, 'bonus_count', 'set'),
      durationMin: _field<int>(json, 'duration_min', 'set'),
      // A decimal string ("0.25"): parse it with Exact, never compare it as text or read it as a double.
      negativeMarking: _negativeMarking(json, 'set'),
      twinNoteCode: twin as String?,
      ranked: ranked == true,
      bonusOnlyCount: bonusOnly as int? ?? 0,
    );
  }

  final String noteCode;

  /// Sort key only (course-service lists sets newest first): never show it or match on it; show [yearLabel]. In demo
  /// mode it is the printed English label (`2025–26`, an en dash), not the catalogue's `2025-26`.
  final String academicYear;
  final Label yearLabel;
  final String? setLabel;
  final String language;
  final String release;
  final int questionCount;

  /// Shown, never scored.
  final int heldCount;
  final int bonusCount;
  final int durationMin;
  final String negativeMarking;

  /// Null unless the twin is itself listed, so it can drive "switch language" directly.
  final String? twinNoteCode;

  /// A ranked-only paper (F050, FR-4.8): taken once, started and marked on course-service, its answers withheld until
  /// it is handed in; never in a mock, practice or a drill. A listing without the field (older stored copy) is not.
  final bool ranked;

  /// Bonus questions without an answer key (Q-14, F078): +1 to everyone, never answered right, so not in coverage.
  /// Included in [bonusCount]. A listing without the field (older stored copy) has none.
  final int bonusOnlyCount;

  Map<String, Object?> toJson() => {
    'note_code': noteCode,
    'academic_year': academicYear,
    'year_label': yearLabel.toJson(),
    'set_label': setLabel,
    'language': language,
    'release': release,
    'question_count': questionCount,
    'held_count': heldCount,
    'bonus_count': bonusCount,
    'duration_min': durationMin,
    'negative_marking': negativeMarking,
    'twin_note_code': twinNoteCode,
    'ranked': ranked,
    'bonus_only_count': bonusOnlyCount,
  };
}

/// A course with its sets, in course-service order (newest first).
class CourseDetail {
  const CourseDetail({required this.course, required this.sets});

  factory CourseDetail.fromJson(Object? json) {
    if (json is! Map) throw const CatalogShapeError('course');
    final sets = json['sets'];
    if (sets is! List) throw const CatalogShapeError('course.sets');
    return CourseDetail(course: CourseSummary.fromJson(json), sets: [for (final s in sets) SetSummary.fromJson(s)]);
  }

  final CourseSummary course;
  final List<SetSummary> sets;

  Map<String, Object?> toJson() => {
    ...course.toJson(),
    'sets': [for (final s in sets) s.toJson()],
  };
}

/// A set's bundle exactly as course-service served it (or as shipped in the demo assets). [json] is the stored text;
/// [decode] parses it. Only `note_code`, `release` and `schema` are checked here; the question model is F033's.
class Bundle {
  Bundle({required this.noteCode, required this.release, required this.json});

  static const schema = 'studyroom.bundle/1';

  /// The bundle in [text], which must be a `studyroom.bundle/1` object for [noteCode] with a release.
  factory Bundle.parse(String noteCode, String text) {
    final Object? data;
    try {
      data = jsonDecode(text);
    } on FormatException {
      throw CatalogShapeError('bundle $noteCode: not JSON');
    }
    if (data is! Map) throw CatalogShapeError('bundle $noteCode: not an object');
    if (data['schema'] != schema) throw CatalogShapeError('bundle $noteCode: schema');
    if (data['note_code'] != noteCode) throw CatalogShapeError('bundle $noteCode: note_code');
    final release = data['release'];
    if (release is! String || release.isEmpty) throw CatalogShapeError('bundle $noteCode: release');
    if (data['questions'] is! List) throw CatalogShapeError('bundle $noteCode: questions');
    return Bundle(noteCode: noteCode, release: release, json: text);
  }

  final String noteCode;
  final String release;
  final String json;

  Map<String, Object?> decode() => (jsonDecode(json) as Map).cast<String, Object?>();
}
