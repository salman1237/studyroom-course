import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/course_api.dart';
import '../../../core/db/app_database.dart';
import '../domain/guide.dart';

/// The guide and whether it is the copy stored on this phone (no network), with when that copy was downloaded.
class GuideCopy {
  const GuideCopy(this.guide, {this.offline = false, this.fetchedAt});

  final Guide guide;
  final bool offline;
  final DateTime? fetchedAt;
}

/// The university admission guide (F076, FR-21): `GET /api/v1/guide` from course-service, kept on this phone so the
/// section opens offline from the last download (Data_Model §2 `catalog_cache`, keys `guide` and `guide:etag`).
/// Public facts, the same for every student: kept at sign-out, and used in the demo too.
abstract interface class GuideRepository {
  /// The guide: downloaded (or revalidated) when course-service answers, else the stored copy. Throws a
  /// [CourseApiException] when neither is there.
  Future<GuideCopy> load();
}

class RemoteGuideRepository implements GuideRepository {
  RemoteGuideRepository(this._api, this._db, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final CourseApi _api;
  final AppDatabase _db;
  final DateTime Function() _clock;

  static const bodyKey = 'guide';
  static const etagKey = 'guide:etag';

  @override
  Future<GuideCopy> load() async {
    final storedRow = await _db.cached(bodyKey);
    final stored = storedRow == null ? null : _parse(storedRow.json);
    final etag = stored == null ? null : (await _db.cached(etagKey))?.json;
    try {
      switch (await _api.guide(ifNoneMatch: etag)) {
        case GuideNotModified():
          return GuideCopy(stored!, fetchedAt: storedRow!.fetchedAt); // a tag is only sent with a readable copy
        case GuideBody(:final text, etag: final newTag):
          final guide = _parse(text);
          if (guide == null) throw const CourseApiRequestError('guide', 200); // not a guide: a portal's page?
          final at = _clock();
          await _db.cache(bodyKey, text, at);
          if (newTag == null) {
            await _db.forget(etagKey);
          } else {
            await _db.cache(etagKey, newTag, at);
          }
          return GuideCopy(guide, fetchedAt: at);
      }
    } on CourseApiException catch (e) {
      // offline, or something else answered for course-service: the last download stands in (NFR-R1)
      if (stored == null || !(e is CourseApiUnavailable || e is CourseApiRequestError)) rethrow;
      return GuideCopy(stored, offline: true, fetchedAt: storedRow!.fetchedAt);
    }
  }

  /// A damaged stored copy counts as none.
  static Guide? _parse(String text) {
    try {
      return Guide.parse(jsonDecode(text));
    } on FormatException {
      return null;
    } on GuideShapeError {
      return null;
    }
  }
}

final guideRepositoryProvider = Provider<GuideRepository>(
  (ref) => RemoteGuideRepository(ref.watch(courseApiProvider), ref.watch(appDatabaseProvider)),
);

/// The guide for the Universities tab and a university's page; `ref.invalidate(guideProvider)` downloads again.
final guideProvider = FutureProvider<GuideCopy>((ref) => ref.watch(guideRepositoryProvider).load());
