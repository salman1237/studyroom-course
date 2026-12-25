import 'dart:convert';

/// Course-service responses shaped like docs/API_Design.md §3 (made-up values, not imported content).
Map<String, Object?> courseJson({String id = 'DU-B-bn', int setCount = 1}) => {
  'id': id,
  'university_code': 'DU',
  'unit_code': 'B',
  'language': 'bn',
  'title': {'en': 'DU Unit-B (Humanities)', 'bn': 'ঢাবি খ ইউনিট (মানবিক)'},
  'set_count': setCount,
};

Map<String, Object?> coursePage(List<Map<String, Object?>> items) => {
  'items': items,
  'page': 1,
  'per_page': 100,
  'total': items.length,
};

Map<String, Object?> setJson({
  String noteCode = 'DU_B_2025-26',
  String release = 'v1-2026-12-14',
  bool ranked = false,
}) => {
  'note_code': noteCode,
  'academic_year': '2025-26',
  'year_label': {'en': '2025–26', 'bn': '২০২৫–২৬'},
  'set_label': null,
  'language': 'bn',
  'release': release,
  'question_count': 60,
  'held_count': 2,
  'bonus_count': 0,
  'bonus_only_count': 0,
  'duration_min': 45,
  'negative_marking': '0.25',
  'twin_note_code': null,
  'ranked': ranked,
};

Map<String, Object?> courseDetailJson({String release = 'v1-2026-12-14'}) => {
  ...courseJson(),
  'sets': [setJson(release: release)],
};

/// A minimal `studyroom.bundle/1` for [noteCode] at [release].
String bundleText(String noteCode, String release, {String schema = 'studyroom.bundle/1', bool questions = true}) =>
    jsonEncode({
      'schema': schema,
      'note_code': noteCode,
      'release': release,
      if (questions)
        'questions': [
          {'id': 'q1', 'answer': 'A'},
        ],
    });
