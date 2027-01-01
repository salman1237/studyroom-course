import 'dart:convert';

import 'package:studyroom_course/features/universities/data/guide_repository.dart';
import 'package:studyroom_course/features/universities/domain/guide.dart';

/// The guide repository, faked: [onLoad] answers (default: an empty guide). Every call is counted in [loads].
class FakeGuideRepository implements GuideRepository {
  FakeGuideRepository([Future<GuideCopy> Function()? onLoad])
    : onLoad = onLoad ?? (() async => GuideCopy(Guide.parse(const {'universities': <Object>[]})));

  /// A repository answering with [json] parsed as `GET /api/v1/guide`'s body.
  factory FakeGuideRepository.of(Map<String, Object?> json, {bool offline = false, DateTime? fetchedAt}) =>
      FakeGuideRepository(() async => GuideCopy(Guide.parse(json), offline: offline, fetchedAt: fetchedAt));

  Future<GuideCopy> Function() onLoad;
  var loads = 0;

  @override
  Future<GuideCopy> load() {
    loads++;
    return onLoad();
  }
}

/// A source entry as the guide writes it.
Map<String, Object?> source(String id, {String title = 'A source', String checked = '2026-12-20'}) => {
  'id': id,
  'title': title,
  'url': 'https://example.ac.bd/$id',
  'checked': checked,
};

/// A synthetic university document (made-up facts, example.ac.bd links): override any top-level field with [extra].
Map<String, Object?> university(String id, {String? en, String? bn, Map<String, Object?> extra = const {}}) => {
  'id': id,
  'name': {'en': en ?? 'University $id', 'bn': bn ?? 'বিশ্ববিদ্যালয় $id'},
  'short_name': {'en': id, 'bn': id},
  'profile': {
    'ownership': 'public',
    'category': 'general',
    'admission_test': 'own',
    'established': 1950,
    'website': 'https://example.ac.bd/$id',
    'sources': ['s1'],
  },
  'sources': [source('s1')],
  ...extra,
};

Map<String, Object?> guideJson(List<Map<String, Object?>> universities) => {
  'universities': universities,
  'updated_at': '2026-12-20T00:00:00Z',
};

String guideText(List<Map<String, Object?>> universities) => jsonEncode(guideJson(universities));

/// A unit of a university's guide, its facts from the source `circ`.
Map<String, Object?> unit(
  String id, {
  String? opens,
  String? closes,
  String? exam,
  Map<String, Object?> extra = const {},
}) => {
  'id': id,
  'name': {'en': 'Unit $id', 'bn': 'ইউনিট $id'},
  'session': '2026-27',
  'application_opens': ?opens,
  'application_closes': ?closes,
  'exam_date': ?exam,
  'sources': ['circ'],
  ...extra,
};
