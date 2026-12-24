// F063: the stored papers listed without their questions, and deleting one (AppDatabase.downloads / deleteBundle).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/db/app_database.dart';

import '../../helpers/app_harness.dart';

void main() {
  late AppDatabase db;
  final en = File('assets/demo/DU_A_2025-26_EN@v2-2026-12-13.json').readAsStringSync();
  final bn = File('assets/demo/DU_A_2025-26@v2-2026-12-13.json').readAsStringSync();

  setUp(() => db = memoryDatabase());

  Future<void> save(String code, String json, DateTime at) =>
      db.saveBundle(noteCode: code, release: 'v2-2026-12-13', etag: null, json: json, at: at);

  test('each stored paper with its labels, release and size in UTF-8 bytes; newest download first', () async {
    await save('DU_A_2025-26_EN', en, DateTime.utc(2026, 12, 20));
    await save('DU_A_2025-26', bn, DateTime.utc(2026, 12, 22));
    final list = await db.downloads();
    expect([for (final d in list) d.noteCode], ['DU_A_2025-26', 'DU_A_2025-26_EN']);
    final b = list.first;
    expect(b.bytes, utf8.encode(bn).length, reason: 'Bangla text takes several bytes a letter');
    expect(b.bytes, greaterThan(bn.length));
    expect(b.release, 'v2-2026-12-13');
    expect(b.downloadedAt.isAtSameMomentAs(DateTime.utc(2026, 12, 22)), isTrue);
    expect((b.yearEn, b.yearBn, b.setLabel, b.language), ('2025–26', '২০২৫–২৬', null, 'bn'));
    expect(
      (b.university, b.unitEn, b.unitBn),
      ('DU', 'Science Unit (Unit A / Ka — Bangla Version)', 'বিজ্ঞান ইউনিট (‘ক’ ইউনিট — বাংলা ভার্সন)'),
      reason: "the bundle's own unit label, as imported",
    );
    expect(list.last.language, 'en');
  });

  test('a set label is read; a damaged copy is still listed (by its code) so it can be deleted', () async {
    final labelled = (jsonDecode(en) as Map<String, Object?>)..['set_label'] = 'Set 2';
    await save('WITH_SET', jsonEncode(labelled), DateTime.utc(2026, 12, 20));
    await save('BROKEN', 'not json at all', DateTime.utc(2026, 12, 19));
    final list = await db.downloads();
    expect(list.first.setLabel, 'Set 2');
    final broken = list.last;
    expect((broken.noteCode, broken.bytes, broken.yearEn, broken.university), ('BROKEN', 15, null, null));
  });

  test('deleting removes only that set, fires bundlesChanged, and leaves stored exams alone', () async {
    await save('DU_A_2025-26_EN', en, DateTime.utc(2026, 12, 20));
    await save('DU_A_2025-26', bn, DateTime.utc(2026, 12, 22));
    var changed = 0;
    final sub = db.bundlesChanged.listen((_) => changed++);
    addTearDown(sub.cancel);
    await db.deleteBundle('DU_A_2025-26');
    expect(changed, 1);
    expect(await db.bundle('DU_A_2025-26'), isNull);
    expect(await db.storedReleases(), {'DU_A_2025-26_EN': 'v2-2026-12-13'});
    await db.deleteBundle('NOT_THERE'); // nothing to delete: no error
    expect([for (final d in await db.downloads()) d.noteCode], ['DU_A_2025-26_EN']);
  });
}
