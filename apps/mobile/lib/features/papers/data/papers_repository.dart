import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, AssetManifest, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/db/app_database.dart';
import '../../../domain/exact.dart';
import 'catalog.dart';

/// A list as the repository could get it: fresh from course-service, or the stored copy when it is unreachable.
class Catalog<T> {
  const Catalog(this.value, {this.offline = false, this.fetchedAt});

  final T value;

  /// True when course-service could not be reached and this is the last stored copy.
  final bool offline;

  /// When the stored copy was fetched (only when [offline]).
  final DateTime? fetchedAt;
}

/// Courses, sets and set bundles (FR-3.2, NFR-R1). Signed in: course-service, stored for offline use. Demo: the
/// shipped assets only, nothing is downloaded.
abstract interface class PapersRepository {
  Future<Catalog<List<CourseSummary>>> courses();

  /// Throws [CourseApiNotFound] for a course that is not served.
  Future<Catalog<CourseDetail>> course(String courseId);

  /// The set's bundle: downloaded or revalidated (ETag) when online, the stored copy when course-service can't be
  /// reached. Throws the [CourseApiException] when there is no stored copy to fall back on.
  Future<Bundle> bundle(String noteCode);

  /// note_code → release of every set that opens offline.
  Future<Map<String, String>> downloaded();

  /// The set's bundle as stored on this phone, without the network (practice draws only from these, FR-6.1); null
  /// when it isn't downloaded or can't be read.
  Future<Bundle?> storedBundle(String noteCode);
}

class RemotePapersRepository implements PapersRepository {
  RemotePapersRepository(this._api, this._db, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final CourseApi _api;
  final AppDatabase _db;
  final DateTime Function() _clock;

  static const _coursesKey = 'courses';
  static String _courseKey(String id) => 'course:$id';

  @override
  Future<Catalog<List<CourseSummary>>> courses() async {
    try {
      final list = await _api.courses();
      await _db.cache(_coursesKey, jsonEncode([for (final c in list) c.toJson()]), _clock());
      return Catalog(list);
    } on CourseApiException catch (e) {
      if (!_storedCopyServes(e)) rethrow;
      final stored = await _stored(_coursesKey, (json) {
        if (json is! List) throw const CatalogShapeError('cached courses');
        return [for (final c in json) CourseSummary.fromJson(c)];
      });
      if (stored == null) rethrow;
      return stored;
    }
  }

  @override
  Future<Catalog<CourseDetail>> course(String courseId) async {
    try {
      final detail = await _api.course(courseId);
      await _db.cache(_courseKey(courseId), jsonEncode(detail.toJson()), _clock());
      return Catalog(detail);
    } on CourseApiNotFound {
      await _db.forget(_courseKey(courseId)); // no longer served: don't list it offline either
      rethrow;
    } on CourseApiException catch (e) {
      if (!_storedCopyServes(e)) rethrow;
      final stored = await _stored(_courseKey(courseId), CourseDetail.fromJson);
      if (stored == null) rethrow;
      return stored;
    }
  }

  @override
  Future<Bundle> bundle(String noteCode) async {
    final row = await _db.bundle(noteCode);
    final stored = row == null ? null : _parseStored(noteCode, row.json);
    try {
      final response = await _api.bundle(noteCode, ifNoneMatch: stored == null ? null : row!.etag);
      switch (response) {
        case BundleNotModified():
          return stored!; // a tag is only sent with a readable stored copy
        case BundleBody(:final bundle, :final etag):
          await _db.saveBundle(
            noteCode: noteCode,
            release: bundle.release,
            etag: etag,
            json: bundle.json,
            at: _clock(),
          );
          return bundle;
      }
    } on CourseApiException catch (e) {
      if (stored == null || !_storedCopyServes(e)) rethrow;
      return stored; // offline (NFR-R1), or a network that answers for the server (captive portal)
    }
  }

  @override
  Future<Map<String, String>> downloaded() => _db.storedReleases();

  @override
  Future<Bundle?> storedBundle(String noteCode) async {
    final row = await _db.bundle(noteCode);
    return row == null ? null : _parseStored(noteCode, row.json);
  }

  /// The stored copy stands in when course-service can't be reached ([CourseApiUnavailable]) or something else
  /// answered for it ([CourseApiRequestError]: a captive portal's redirect or HTML page). Never on 401 (sign in
  /// again) or 404 (no longer served).
  static bool _storedCopyServes(CourseApiException e) => e is CourseApiUnavailable || e is CourseApiRequestError;

  /// A damaged stored copy counts as none: it is downloaded again, never served.
  Bundle? _parseStored(String noteCode, String json) {
    try {
      return Bundle.parse(noteCode, json);
    } on CatalogShapeError {
      return null;
    }
  }

  Future<Catalog<T>?> _stored<T>(String key, T Function(Object? json) parse) async {
    final row = await _db.cached(key);
    if (row == null) return null;
    try {
      return Catalog(parse(jsonDecode(row.json)), offline: true, fetchedAt: row.fetchedAt);
    } on FormatException {
      return null;
    } on CatalogShapeError {
      return null;
    }
  }
}

/// Demo mode (FR-1.2): the demo catalogue and bundles shipped in `assets/` (synced from `content/` by
/// `scripts/sync_assets.py`). Nothing is downloaded or stored. Course and set fields are built the way course-service
/// builds them (D-024): counts from the bundle's questions, a twin only when it is shipped too.
class DemoPapersRepository implements PapersRepository {
  /// [listAssets] lists the shipped asset paths (default: the asset manifest); tests pass their own.
  DemoPapersRepository({AssetBundle? assets, this._listAssets}) : _assets = assets ?? rootBundle;

  final AssetBundle _assets;
  final Future<List<String>> Function()? _listAssets;
  late final Future<_Demo> _demo = _load();

  static const catalogAsset = 'assets/catalog/demo_sets.json';
  static const bundleFolder = 'assets/demo/';

  @override
  Future<Catalog<List<CourseSummary>>> courses() async => Catalog((await _demo).courses);

  @override
  Future<Catalog<CourseDetail>> course(String courseId) async {
    final detail = (await _demo).details[courseId];
    if (detail == null) throw const CourseApiNotFound('course');
    return Catalog(detail);
  }

  @override
  Future<Bundle> bundle(String noteCode) async {
    final bundle = (await _demo).bundles[noteCode];
    if (bundle == null) throw const CourseApiNotFound('bundle');
    return bundle;
  }

  @override
  Future<Map<String, String>> downloaded() async => {
    for (final b in (await _demo).bundles.values) b.noteCode: b.release,
  };

  @override
  Future<Bundle?> storedBundle(String noteCode) async => (await _demo).bundles[noteCode];

  Future<_Demo> _load() async {
    final catalog = jsonDecode(await _assets.loadString(catalogAsset));
    if (catalog is! Map || catalog['courses'] is! List || catalog['sets'] is! List) {
      throw const CatalogShapeError('demo catalogue');
    }
    final paths = await (_listAssets ?? () async => (await AssetManifest.loadFromAssetBundle(_assets)).listAssets())();
    final files = <String, List<String>>{};
    for (final path in paths) {
      if (!path.startsWith(bundleFolder) || !path.endsWith('.json')) continue;
      final name = path.substring(bundleFolder.length);
      final at = name.indexOf('@');
      if (at <= 0) throw CatalogShapeError('demo bundle file name $name');
      (files[name.substring(0, at)] ??= []).add(path);
    }

    final entries = <Map<Object?, Object?>>[
      for (final s in catalog['sets'] as List)
        if (s is Map) s else throw const CatalogShapeError('demo set'),
    ];
    final bundles = <String, Bundle>{};
    for (final entry in entries) {
      final code = entry['note_code'];
      if (code is! String) throw const CatalogShapeError('demo set note_code');
      final paths = files[code] ?? const [];
      if (paths.isEmpty) continue; // listed but not shipped: not offered
      if (paths.length > 1) throw CatalogShapeError('demo set $code ships ${paths.length} releases');
      final bundle = Bundle.parse(code, await _assets.loadString(paths.single));
      if (paths.single != '$bundleFolder$code@${bundle.release}.json') {
        throw CatalogShapeError('demo bundle ${paths.single} is not release ${bundle.release}');
      }
      bundles[code] = bundle;
    }

    final courses = <CourseSummary>[];
    final details = <String, CourseDetail>{};
    for (final c in catalog['courses'] as List) {
      if (c is! Map) throw const CatalogShapeError('demo course');
      final sets =
          [
            for (final entry in entries)
              if (entry['course_id'] == c['id'] && bundles[entry['note_code']] != null)
                _setSummary(bundles[entry['note_code']]!, entry['twin_note_code'], bundles),
          ]..sort((a, b) {
            final byYear = b.academicYear.compareTo(a.academicYear); // newest first, as course-service lists them
            return byYear != 0 ? byYear : a.noteCode.compareTo(b.noteCode);
          });
      final course = CourseSummary.fromJson({...c, 'set_count': sets.length});
      courses.add(course);
      details[course.id] = CourseDetail(course: course, sets: sets);
    }
    courses.sort((a, b) {
      for (final (x, y) in [(a.universityCode, b.universityCode), (a.unitCode, b.unitCode), (a.language, b.language)]) {
        final order = x.compareTo(y);
        if (order != 0) return order;
      }
      return 0;
    });
    return _Demo(courses, details, bundles);
  }

  SetSummary _setSummary(Bundle bundle, Object? twin, Map<String, Bundle> shipped) {
    final b = bundle.decode();
    final code = bundle.noteCode;
    final questions = [
      for (final q in b['questions']! as List)
        if (q is Map) q else throw CatalogShapeError('demo $code question'),
    ];
    final yearLabel = Label.fromJson(b['academic_year'], 'demo $code academic_year');
    // The bundle has a JSON number (bundle.schema.json). Its shortest decimal text (Dart's num.toString) is parsed
    // exactly, never used as a double; course-service sends the column's two places, so more is refused.
    final raw = b['negative_marking'];
    final negative = raw is num ? Exact.tryParse('$raw') : null;
    if (negative == null || negative.isNegative || !negative.fits(2)) {
      throw CatalogShapeError('demo $code negative_marking');
    }
    final duration = b['duration_min'];
    final language = b['language'];
    final setLabel = b['set_label'];
    if (duration is! int || (language != 'bn' && language != 'en') || (setLabel != null && setLabel is! String)) {
      throw CatalogShapeError('demo $code fields');
    }
    return SetSummary(
      noteCode: code,
      academicYear: yearLabel.en, // no catalogue year in the assets: the printed label ("2025–26") sorts the same way
      yearLabel: yearLabel,
      setLabel: setLabel as String?,
      language: language! as String,
      release: bundle.release,
      questionCount: questions.length,
      heldCount: questions.where((q) => q['held'] == true || q['not_scored'] != null).length, // F106: never scored
      bonusCount: questions.where((q) => q['bonus_reason'] != null).length,
      bonusOnlyCount: questions
          .where((q) => q['bonus_reason'] != null && q['answer'] == null && q['held'] != true)
          .length,
      durationMin: duration,
      negativeMarking: negative.format(2),
      twinNoteCode: twin is String && shipped.containsKey(twin) ? twin : null,
    );
  }
}

class _Demo {
  const _Demo(this.courses, this.details, this.bundles);

  final List<CourseSummary> courses;
  final Map<String, CourseDetail> details;
  final Map<String, Bundle> bundles;
}

/// Demo session → the shipped assets; otherwise course-service with the on-device store. While the session is still
/// loading this is the remote one: screens must `watch` it (it changes when the session resolves), never read it once.
final papersRepositoryProvider = Provider<PapersRepository>((ref) {
  if (ref.watch(sessionProvider).value is GuestSession) return DemoPapersRepository();
  return RemotePapersRepository(ref.watch(courseApiProvider), ref.watch(appDatabaseProvider));
});
