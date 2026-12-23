// F007: the grading files reach the app as assets, byte for byte the same as their sources in content/grading/.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final grading = Directory('../../content/grading').listSync().whereType<File>().map((f) => f.uri.pathSegments.last);
  test('content/grading has its JSON sources', () => expect(grading.where((n) => n.endsWith('.json')), isNotEmpty));
  for (final name in grading.where((n) => n.endsWith('.json'))) {
    test('assets/grading/$name is bundled and equals content/grading/$name', () async {
      final bundled = await rootBundle.loadString('assets/grading/$name', cache: false);
      final source = File('../../content/grading/$name').readAsStringSync();
      expect(bundled, source, reason: 'run: bash scripts/verify.sh sync');
      expect(jsonDecode(bundled), isA<Map<String, Object?>>());
    });
  }

  test('every bundled demo set equals its source in content/bundles/ (none ship without one)', () async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final demo = manifest.listAssets().where((a) => a.startsWith('assets/demo/') && a.endsWith('.json'));
    for (final asset in demo) {
      final source = File('../../content/bundles/${asset.split('/').last}');
      expect(source.existsSync(), isTrue, reason: '$asset has no source; run: bash scripts/verify.sh sync');
      expect(await rootBundle.loadString(asset, cache: false), source.readAsStringSync(), reason: asset);
    }
  });

  test('every demo set bundle in content/bundles/ is bundled into the app', () async {
    final manifest = (await AssetManifest.loadFromAssetBundle(rootBundle)).listAssets().toSet();
    final demoSets =
        jsonDecode(File('../../content/catalog/demo_sets.json').readAsStringSync()) as Map<String, Object?>;
    final codes = (demoSets['sets']! as List<Object?>).map((s) => (s! as Map<String, Object?>)['note_code']! as String);
    expect(codes, isNotEmpty);
    final bundles = Directory('../../content/bundles').listSync().whereType<File>().map((f) => f.uri.pathSegments.last);
    for (final code in codes) {
      for (final name in bundles.where((n) => n.startsWith('$code@') && n.endsWith('.json'))) {
        expect(manifest, contains('assets/demo/$name'), reason: 'run: bash scripts/verify.sh sync');
      }
    }
  });
}
