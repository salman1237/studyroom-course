// F032: demo mode lists and opens the shipped demo sets only (assets/catalog + assets/demo, synced from content/).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';
import 'package:studyroom_course/features/papers/data/papers_repository.dart';

import '../../../helpers/catalog_fixtures.dart';

/// Assets from a map, for the cases the real assets don't have.
class MapAssets extends AssetBundle {
  MapAssets(this.files);

  final Map<String, String> files;

  @override
  Future<ByteData> load(String key) async {
    final text = files[key];
    if (text == null) throw StateError('no asset $key');
    return ByteData.sublistView(utf8.encode(text));
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      utf8.decode((await load(key)).buffer.asUint8List());

  @override
  void evict(String key) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the real demo assets', () {
    late DemoPapersRepository repo;
    setUp(() => repo = DemoPapersRepository());

    test('the three demo courses, sorted by university, unit, language, with their titles', () async {
      final courses = (await repo.courses()).value;
      expect([for (final c in courses) (c.id, c.setCount)], [('DU-A-bn', 2), ('DU-A-en', 1), ('DU-B-bn', 1)]);
      expect(courses.first.title.en, 'DU Unit-A (Science), Bangla version');
      expect(courses.last.title.bn, 'ঢাবি খ ইউনিট (মানবিক)');
      expect([for (final c in courses) c.language], ['bn', 'en', 'bn']);
      expect((await repo.courses()).offline, isFalse);
    });

    test(
      'sets: counts from the bundle\'s questions, newest first, negative marking as course-service writes it',
      () async {
        final duA = (await repo.course('DU-A-bn')).value;
        expect([for (final s in duA.sets) s.noteCode], ['DU_A_2025-26', 'DU_A_2024-25']);
        expect(
          [for (final s in duA.sets) (s.questionCount, s.heldCount, s.bonusCount, s.durationMin, s.negativeMarking)],
          [(89, 6, 0, 45, '0.25'), (90, 0, 0, 45, '0.25')],
        );
        expect(duA.sets.first.yearLabel.bn, '২০২৫–২৬');
        expect([for (final s in duA.sets) s.release], ['v2-2026-12-13', 'v2-2026-12-13']);
        final duB = (await repo.course('DU-B-bn')).value.sets.single;
        expect((duB.noteCode, duB.questionCount, duB.heldCount, duB.language), ('DU_B_2025-26', 60, 2, 'bn'));
      },
    );

    test('a twin is named only when it is shipped too (DU_A_2024-25_EN is not a demo set)', () async {
      final duA = (await repo.course('DU-A-bn')).value.sets;
      expect(
        {for (final s in duA) s.noteCode: s.twinNoteCode},
        {'DU_A_2025-26': 'DU_A_2025-26_EN', 'DU_A_2024-25': null},
      );
      final en = (await repo.course('DU-A-en')).value.sets.single;
      expect((en.twinNoteCode, en.language, en.questionCount, en.heldCount), ('DU_A_2025-26', 'en', 90, 4));
    });

    test('every demo set opens offline, exactly as shipped; nothing else does', () async {
      final shipped = Directory('assets/demo').listSync().whereType<File>().where((f) => f.path.endsWith('.json'));
      expect(await repo.downloaded(), {
        for (final f in shipped)
          f.uri.pathSegments.last.split('@').first: f.uri.pathSegments.last.split('@').last.replaceAll('.json', ''),
      });
      for (final f in shipped) {
        final code = f.uri.pathSegments.last.split('@').first;
        expect((await repo.bundle(code)).json, f.readAsStringSync(), reason: code);
      }
      await expectLater(repo.bundle('DU_A_2024-25_EN'), throwsA(isA<CourseApiNotFound>()));
      await expectLater(repo.course('JU-A-bn'), throwsA(isA<CourseApiNotFound>()));
    });
  });

  group('demo assets that are not right fail closed', () {
    String catalogue({List<Map<String, Object?>>? sets}) => jsonEncode({
      'courses': [courseJson()..remove('set_count')],
      'sets':
          sets ??
          [
            {'note_code': 'DU_B_2025-26', 'course_id': 'DU-B-bn', 'twin_note_code': null},
          ],
    });
    String bundle({String release = 'v1', Object? negative = 0.25}) => jsonEncode({
      ...jsonDecode(bundleText('DU_B_2025-26', release)) as Map<String, Object?>,
      'academic_year': {'en': '2025–26', 'bn': '২০২৫–২৬'},
      'duration_min': 45,
      'language': 'bn',
      'set_label': null,
      'negative_marking': negative,
    });

    DemoPapersRepository demo(Map<String, String> files) => DemoPapersRepository(
      assets: MapAssets({DemoPapersRepository.catalogAsset: catalogue(), ...files}),
      listAssets: () async => files.keys.toList(),
    );

    test('set and course fields come from each bundle, sorted like course-service, whatever the file order', () async {
      Map<String, Object?> course(String id, String unit, String language) => {
        ...courseJson(id: id)..remove('set_count'),
        'unit_code': unit,
        'language': language,
      };
      String set(String code, String year, {String language = 'bn', String? label, bool bonus = false}) => jsonEncode({
        ...jsonDecode(bundleText(code, 'v1')) as Map<String, Object?>,
        'academic_year': {'en': year, 'bn': year},
        'duration_min': 60,
        'language': language,
        'set_label': label,
        'negative_marking': 0.2,
        'questions': [
          {'id': 'q1', 'held': false, 'bonus_reason': null},
          {'id': 'q2', 'held': false, 'bonus_reason': bonus ? 'no correct option' : null},
          {'id': 'q3', 'held': true, 'bonus_reason': null},
        ],
      });
      final files = {
        'assets/demo/X_OLD@v1.json': set('X_OLD', '2023–24', label: 'Set 2'),
        'assets/demo/X_NEW@v1.json': set('X_NEW', '2025–26', bonus: true),
        'assets/demo/Y_EN@v1.json': set('Y_EN', '2025–26', language: 'en'),
      };
      final repo = DemoPapersRepository(
        assets: MapAssets({
          DemoPapersRepository.catalogAsset: jsonEncode({
            'courses': [course('JU-B-en', 'B', 'en'), course('DU-B-bn', 'B', 'bn'), course('DU-A-bn', 'A', 'bn')],
            'sets': [
              {'note_code': 'Y_EN', 'course_id': 'JU-B-en', 'twin_note_code': null},
              {'note_code': 'X_OLD', 'course_id': 'DU-A-bn', 'twin_note_code': null},
              {'note_code': 'X_NEW', 'course_id': 'DU-A-bn', 'twin_note_code': null},
            ],
          }),
          ...files,
        }),
        listAssets: () async => files.keys.toList(),
      );
      expect(
        [for (final c in (await repo.courses()).value) (c.id, c.setCount)],
        [('DU-A-bn', 2), ('DU-B-bn', 0), ('JU-B-en', 1)],
      );
      final sets = (await repo.course('DU-A-bn')).value.sets;
      expect(
        [for (final s in sets) (s.noteCode, s.setLabel, s.bonusCount, s.heldCount, s.questionCount)],
        [('X_NEW', null, 1, 1, 3), ('X_OLD', 'Set 2', 0, 1, 3)],
      );
      expect((sets.first.durationMin, sets.first.negativeMarking, sets.first.language), (60, '0.20', 'bn'));
      expect((await repo.course('JU-B-en')).value.sets.single.language, 'en');
    });

    test('a well-formed set loads (the fakes themselves are right)', () async {
      final repo = demo({'assets/demo/DU_B_2025-26@v1.json': bundle()});
      expect((await repo.course('DU-B-bn')).value.sets.single.negativeMarking, '0.25');
      final r2 = demo({'assets/demo/DU_B_2025-26@v1.json': bundle(negative: 0.2)});
      expect((await r2.course('DU-B-bn')).value.sets.single.negativeMarking, '0.20');
    });

    test('a listed set that is not shipped is simply not offered', () async {
      final repo = demo({});
      expect((await repo.courses()).value.single.setCount, 0);
      expect(await repo.downloaded(), isEmpty);
    });

    test('two releases of one set, a file name that is not its release, or a bad negative marking', () async {
      for (final files in [
        {'assets/demo/DU_B_2025-26@v1.json': bundle(), 'assets/demo/DU_B_2025-26@v2.json': bundle(release: 'v2')},
        {'assets/demo/DU_B_2025-26@v9.json': bundle()},
        {'assets/demo/DU_B_2025-26@v1.json': bundle(negative: 0.125)},
        {'assets/demo/DU_B_2025-26@v1.json': bundle(negative: -0.25)},
        {'assets/demo/DU_B_2025-26@v1.json': bundle(negative: '1e-1')},
        {'assets/demo/DU_B_2025-26@v1.json': bundle(negative: '0.25')}, // the schema says a number
        {'assets/demo/DU_B_2025-26.json': bundle()},
      ]) {
        await expectLater(demo(files).courses(), throwsA(isA<CatalogShapeError>()), reason: '${files.keys}');
      }
    });
  });
}
