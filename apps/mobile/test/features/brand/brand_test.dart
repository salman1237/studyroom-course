// F073: the app is called Admission Aid (FR-20, Q-34) and carries the Campus365 logo from the official brand kit: the
// Android launcher icon (adaptive, monochrome layer, PNG fallback), the brand badge on launch and sign in, About.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:flutter/foundation.dart';
import 'package:studyroom_course/core/bubbles/bubble_field.dart';
import 'package:studyroom_course/core/widgets/brand_badge.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';

const res = 'android/app/src/main/res';
const logoAsset = 'assets/brand/campus365_icon.svg';
// The brand kit's C arc (02-Vector-SVG-Outlined/Campus365_Icon_Color.svg), the path every logo here must draw.
const cArc =
    'M 63.83 176.74 A 84.00 84.00 0 0 1 63.83 23.26 A 20.00 20.00 0 0 1 80.10 59.80 A 44.00 44.00 0 0 0 80.10 140.20 '
    'A 20.00 20.00 0 0 1 63.83 176.74 Z';

String read(String path) => File(path).readAsStringSync();

(int, int) pngSize(String path) {
  final bytes = File(path).readAsBytesSync();
  expect(bytes.sublist(1, 4), 'PNG'.codeUnits, reason: path);
  final header = ByteData.sublistView(Uint8List.fromList(bytes), 16, 24);
  return (header.getUint32(0), header.getUint32(4));
}

void main() {
  group('application id (F080, Q-10)', () {
    const id = 'app.campus365.admissionaid';

    test('Gradle ships app.campus365.admissionaid as the application id and namespace', () {
      final gradle = read('android/app/build.gradle.kts');
      expect(gradle, contains('applicationId = "$id"'));
      expect(gradle, contains('namespace = "$id"'));
      expect(gradle, isNot(contains('studyroom')));
    });

    test('MainActivity lives in that package, so the manifest\'s .MainActivity resolves', () {
      const path = 'android/app/src/main/kotlin/app/campus365/admissionaid/MainActivity.kt';
      expect(read(path), startsWith('package $id\n'));
      expect(Directory('android/app/src/main/kotlin/app/campus365/studyroom').existsSync(), isFalse);
      expect(read('android/app/src/main/AndroidManifest.xml'), contains('android:name=".MainActivity"'));
    });

    test('the iOS bundle id is the same', () {
      final project = read('ios/Runner.xcodeproj/project.pbxproj');
      expect(project, contains('PRODUCT_BUNDLE_IDENTIFIER = $id;'));
      expect(project, isNot(contains('studyroom')));
    });

    test('the Dart, Kotlin and Swift sides name the same method channels', () {
      final kotlin = read('android/app/src/main/kotlin/app/campus365/admissionaid/MainActivity.kt');
      final kotlinChannels = RegExp(r'binaryMessenger, "([^"]+)"').allMatches(kotlin).map((m) => m[1]).toSet();
      final dartChannels = {
        for (final file in [
          'lib/core/platform/exam_clock.dart',
          'lib/core/platform/links.dart',
          'lib/core/platform/auth_return.dart',
        ])
          ...RegExp(r"MethodChannel\('([^']+)'\)").allMatches(read(file)).map((m) => m[1]),
      };
      expect(kotlinChannels, {'admissionaid/boot_clock', 'admissionaid/links', 'admissionaid/auth_return'});
      expect(dartChannels, kotlinChannels);
      // iOS has the links channel only (no boot clock there yet: exam_clock.dart falls back; no Google sign-in there yet:
      // its button isn't offered, F064).
      final swift = read('ios/Runner/AppDelegate.swift');
      final swiftChannels = RegExp(r'FlutterMethodChannel\(name: "([^"]+)"').allMatches(swift).map((m) => m[1]).toSet();
      expect(swiftChannels, {'admissionaid/links'});
      expect(swiftChannels.difference(dartChannels), isEmpty);
      expect(swift, isNot(contains('studyroom')));
    });

    test("Google's return page, the manifest and the app agree on the link and the package (F064)", () {
      final page = read('../backend/app/modules/auth/google_return.html');
      final gradle = read('android/app/build.gradle.kts');
      final id = RegExp('applicationId = "([^"]+)"').firstMatch(gradle)![1];
      expect(page, contains('intent://auth/google?'));
      expect(page, contains('#Intent;scheme=admissionaid;package=$id;end'));
      final manifest = read('android/app/src/main/AndroidManifest.xml');
      expect(manifest, contains('android:scheme="admissionaid" android:host="auth"'));
      expect(manifest, contains('android:name="flutter_deeplinking_enabled" android:value="false"')); // never a route
    });
  });

  group('Android launcher', () {
    test('the label is Admission Aid and the icon is the launcher mipmap', () {
      final manifest = read('android/app/src/main/AndroidManifest.xml');
      expect(manifest, contains('android:label="Admission Aid"'));
      expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
      expect(manifest, isNot(contains('StudyRoom')));
    });

    test('Android 8+: an adaptive icon with background, foreground and a monochrome layer for themed icons', () {
      final adaptive = read('$res/mipmap-anydpi-v26/ic_launcher.xml');
      expect(adaptive, contains('<adaptive-icon'));
      for (final layer in ['background', 'foreground', 'monochrome']) {
        expect(adaptive, contains('<$layer android:drawable="@drawable/ic_launcher_$layer"'), reason: layer);
        final drawable = read('$res/drawable/ic_launcher_$layer.xml');
        expect(drawable, contains('<vector'), reason: layer);
        expect(drawable, contains('android:viewportWidth="108"'), reason: '$layer: the adaptive icon grid');
      }
    });

    test('the foreground and monochrome layers draw the brand kit logo, the monochrome in one colour', () {
      final foreground = read('$res/drawable/ic_launcher_foreground.xml');
      final monochrome = read('$res/drawable/ic_launcher_monochrome.xml');
      for (final layer in [foreground, monochrome]) {
        expect(layer, contains(cArc));
        expect(RegExp('<path').allMatches(layer), hasLength(4), reason: 'C arc, two orbital nodes, the spark');
      }
      for (final colour in [
        '#FF00D2FF',
        '#FF0066FF',
        '#FF7C3AED',
        '#FFEC4899',
        '#FFFF2E63',
        '#FF00E5A0',
        '#FFFFD60A',
        '#FFFF6B35',
        '#FF00B4D8',
        '#FFFF9500',
      ]) {
        expect(foreground, contains(colour), reason: 'brand colour $colour');
      }
      expect(RegExp(r'android:fillColor="(#[0-9A-F]{8})"').allMatches(monochrome).map((m) => m[1]).toSet(), {
        '#FFFFFFFF',
      });
      expect(monochrome, isNot(contains('<gradient')));
    });

    test('the foreground is the kit SVG redrawn: same shapes, gradient lines and stops, in order', () {
      final svg = read(logoAsset);
      final foreground = read('$res/drawable/ic_launcher_foreground.xml');
      final monochrome = read('$res/drawable/ic_launcher_monochrome.xml');
      String num(String v) => double.parse(v).toString();
      // each kit shape as the drawable's pathData (a circle is drawn as two arcs from its left edge) and its fill
      final shapes = <(String, String)>[];
      for (final m in RegExp(r'<(path|circle) ([^>]*)/>').allMatches(svg)) {
        String a(String name) => RegExp('(?:^|\\s)$name="([^"]+)"').firstMatch(m[2]!)![1]!;
        final fill = RegExp(r'url\(#(\w+)\)').firstMatch(a('fill'))![1]!;
        if (m[1] == 'path') {
          shapes.add((a('d'), fill));
        } else {
          final (cx, cy, r) = (double.parse(a('cx')), double.parse(a('cy')), double.parse(a('r')));
          final rr = r.toStringAsFixed(0);
          shapes.add((
            'M ${(cx - r).toStringAsFixed(2)},${num('$cy')} a $rr,$rr 0 1,0 ${2 * r ~/ 1},0 '
                'a $rr,$rr 0 1,0 -${2 * r ~/ 1},0 Z',
            fill,
          ));
        }
      }
      expect(shapes, hasLength(4));
      final drawn = RegExp(
        r'<path android:pathData="([^"]+)">\s*<aapt:attr name="android:fillColor">\s*'
        r'<gradient android:type="linear" android:startX="([0-9.]+)" android:startY="([0-9.]+)" '
        r'android:endX="([0-9.]+)" android:endY="([0-9.]+)">([\s\S]*?)</gradient>',
      ).allMatches(foreground).toList();
      expect(drawn, hasLength(4));
      for (var i = 0; i < 4; i++) {
        final (d, fill) = shapes[i];
        final layer = drawn[i];
        expect(layer[1], d, reason: 'shape $i ($fill)');
        expect(monochrome, contains('android:pathData="$d"'), reason: 'monochrome shape $i');
        final kit = RegExp('<linearGradient id="$fill" ([^>]*)>([\\s\\S]*?)</linearGradient>').firstMatch(svg)!;
        String g(String name) => num(RegExp('$name="([0-9.]+)"').firstMatch(kit[1]!)![1]!);
        expect([for (var k = 2; k <= 5; k++) num(layer[k]!)], [g('x1'), g('y1'), g('x2'), g('y2')], reason: fill);
        final kitStops = [
          for (final st in RegExp(r'offset="([0-9.]+)%" stop-color="#([0-9A-F]{6})"').allMatches(kit[2]!))
            '${double.parse(st[1]!) / 100} #FF${st[2]}',
        ];
        final drawnStops = [
          for (final st in RegExp(r'android:offset="([0-9.]+)" android:color="(#[0-9A-F]{8})"').allMatches(layer[6]!))
            '${double.parse(st[1]!)} ${st[2]}',
        ];
        expect(drawnStops, kitStops, reason: '$fill stops');
      }
    });

    test('the background gradient spans the visible 72dp (18 to 90 on both axes)', () {
      final background = read('$res/drawable/ic_launcher_background.xml');
      expect(background, contains('android:startX="18" android:startY="18" android:endX="90" android:endY="90"'));
    });

    test('the reminder notification\'s small icon is the logo in one colour, kept in release builds', () {
      // Android draws a small icon from its alpha only: the full-colour launcher icon would be a blob.
      final icon = read('$res/drawable/ic_stat_reminder.xml');
      expect(icon, contains('android:viewportWidth="24"'));
      expect(icon, isNot(contains('<gradient')));
      expect(RegExp(r'android:fillColor="(#[0-9A-F]{8})"').allMatches(icon).map((m) => m[1]).toSet(), {'#FFFFFFFF'});
      final monochrome = read('$res/drawable/ic_launcher_monochrome.xml');
      final paths = RegExp(r'android:pathData="([^"]+)"').allMatches(icon).map((m) => m[1]).toList();
      expect(paths, RegExp(r'android:pathData="([^"]+)"').allMatches(monochrome).map((m) => m[1]).toList());
      double attr(String name) => double.parse(RegExp('android:$name="([0-9.]+)"').firstMatch(icon)![1]!);
      final (scale, dx, dy) = (attr('scaleX'), attr('translateX'), attr('translateY'));
      // the logo's extent in kit units: x 13.98 (C arc) to 166.56 (nodes), y 16 to 184 (C arc)
      for (final (x, y) in [(13.98, 16.0), (166.56, 184.0)]) {
        expect(dx + x * scale, inInclusiveRange(1, 23), reason: 'x $x');
        expect(dy + y * scale, inInclusiveRange(0, 24), reason: 'y $y');
      }
      // centred: the middle of that extent lands on (12, 12)
      expect(dx + (13.98 + 166.56) / 2 * scale, closeTo(12, 0.5), reason: 'horizontal centre');
      expect(dy + (16 + 184) / 2 * scale, closeTo(12, 0.5), reason: 'vertical centre');
      expect(
        read('lib/features/reminders/data/reminder_scheduler.dart'),
        contains("AndroidInitializationSettings('ic_stat_reminder')"),
      );
      expect(read('$res/raw/keep.xml'), contains('tools:keep="@drawable/ic_stat_reminder"'));
    });

    test('the background is the kit\'s Cosmic gradient', () {
      final background = read('$res/drawable/ic_launcher_background.xml');
      for (final colour in ['#FF1E1B4B', '#FF0F172A', '#FF0B1120']) {
        expect(background, contains(colour), reason: colour);
      }
    });

    for (final layer in ['foreground', 'monochrome']) {
      test('$layer: the logo stays in the 66dp safe zone and keeps the kit\'s clearspace inside the 72dp mask', () {
        // Read from the drawable itself: the group's transform, the C arc's circle (centre (97.98, 100), r 84, from
        // its end points), each orbital node's circle ("M x,y a 21,21 ..." starts at its left edge) and the spark's
        // points (a quadratic curve stays inside its control points).
        final xml = read('$res/drawable/ic_launcher_$layer.xml');
        double attr(String name) => double.parse(RegExp('android:$name="([0-9.]+)"').firstMatch(xml)![1]!);
        final (scale, dx, dy) = (attr('scaleX'), attr('translateX'), attr('translateY'));
        expect(attr('scaleY'), scale);
        double reach(double x, double y, double radius) {
          final (px, py) = (dx + x * scale - 54, dy + y * scale - 54);
          return math.sqrt(px * px + py * py) + radius * scale;
        }

        final reaches = <String, double>{'C arc': reach(97.98, 100, 84)};
        final nodes = RegExp(r'M ([0-9.]+),([0-9.]+) a 21,21').allMatches(xml).toList();
        expect(nodes, hasLength(2), reason: 'two orbital nodes');
        for (final node in nodes) {
          reaches['node at ${node[1]},${node[2]}'] = reach(double.parse(node[1]!) + 21, double.parse(node[2]!), 21);
        }
        final spark = RegExp(r'android:pathData="(M [0-9. ]+ Q[^"]+)"').firstMatch(xml)![1]!;
        final numbers = RegExp('[0-9.]+').allMatches(spark).map((m) => double.parse(m[0]!)).toList();
        expect(numbers.length, greaterThan(8), reason: 'the spark');
        for (var k = 0; k + 1 < numbers.length; k += 2) {
          reaches['spark point $k'] = reach(numbers[k], numbers[k + 1], 0);
        }
        const stroke = 40; // the C arc's width: the kit's clearspace unit
        for (final MapEntry(key: part, value: r) in reaches.entries) {
          expect(r, lessThanOrEqualTo(33), reason: '$part: outside the safe zone');
          expect(36 - r, greaterThanOrEqualTo(stroke * scale), reason: '$part: less than 1x clearspace to the mask');
        }
      });
    }

    testWidgets('Android 7: the kit\'s rounded app tile as a PNG in every density', (tester) async {
      const sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
      for (final MapEntry(key: density, value: size) in sizes.entries) {
        final path = '$res/mipmap-$density/ic_launcher.png';
        expect(pngSize(path), (size, size), reason: density);
        final pixels = await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
          final image = (await codec.getNextFrame()).image;
          return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        });
        // (r, g, b, a) at a point given in the tile's 200-unit grid.
        List<int> at(double x, double y) {
          final offset = ((y * size / 200).floor() * size + (x * size / 200).floor()) * 4;
          return [for (var c = 0; c < 4; c++) pixels!.getUint8(offset + c)];
        }

        expect(at(1, 1)[3], 0, reason: '$density: the corner is outside the rounded tile');
        final ground = at(100, 16);
        expect(ground[3], 255, reason: '$density: the tile is opaque');
        expect(
          ground[0] < 0x40 && ground[1] < 0x40 && ground[2] < 0x60 && ground[2] > ground[0],
          isTrue,
          reason: '$density: the Cosmic ground, got $ground',
        );
        final arc = at(57, 100);
        expect(
          arc[2] > 0xB0 && arc[2] > arc[0] && arc[2] > arc[1],
          isTrue,
          reason: '$density: the C arc\'s blue at its middle, got $arc',
        );
      }
    });

    test('iOS shows the same name', () {
      final plist = read('ios/Runner/Info.plist');
      for (final key in ['CFBundleDisplayName', 'CFBundleName']) {
        expect(plist, matches(RegExp('<key>$key</key>\\s*<string>Admission Aid</string>')), reason: key);
      }
    });
  });

  group('in the app', () {
    test('the logo asset is the brand kit icon, bundled', () {
      expect(read(logoAsset), contains(cArc.replaceAll(' Z', ' Z"')));
      expect(read('pubspec.yaml'), contains('- $logoAsset'));
    });

    late FakeCampus365Api api;
    late MemoryTokenStore tokens;
    setUp(() {
      api = FakeCampus365Api();
      tokens = MemoryTokenStore();
    });

    Finder logo() => find.byWidgetPredicate(
      (w) =>
          w is SvgPicture &&
          w.bytesLoader is SvgAssetLoader &&
          (w.bytesLoader as SvgAssetLoader).assetName == logoAsset,
    );

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets("sign in (${locale.languageCode}): Campus365's 365 in bubbles and named in words; nothing of the old "
          'name', (tester) async {
        await pumpApp(tester, locale: locale, api: api, tokens: tokens);
        final written = find.byWidgetPredicate(
          (w) => w is BubbleField && listEquals(w.rows, writeBubbles('365', width: 26)),
        );
        expect(written, findsOneWidget);
        expect(find.textContaining('Campus365'), findsWidgets);
        expect(find.textContaining('StudyRoom'), findsNothing);
        expect(find.textContaining('স্টাডিরুম'), findsNothing);
        expect(tester.widget<Title>(find.byType(Title)).title, 'Admission Aid', reason: 'the task switcher name');
      });

      testWidgets('launch (${locale.languageCode}): the logo and the name', (tester) async {
        final me = Completer<Campus365User>();
        api.meByToken = {'test-token': () => me.future};
        tokens.token = 'test-token';
        await pumpAppNoSettle(tester, locale: locale, api: api, tokens: tokens);
        expect(find.descendant(of: find.byType(BrandBadge), matching: logo()), findsOneWidget);
        expect(find.text('Admission Aid'), findsOneWidget);
        me.complete(testUser);
        await tester.pumpAndSettle();
      });

      testWidgets('launch (${locale.languageCode}) at text scale 2.0 on 360x690: no overflow', (tester) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final me = Completer<Campus365User>();
        api.meByToken = {'test-token': () => me.future};
        tokens.token = 'test-token';
        await pumpAppNoSettle(tester, locale: locale, api: api, tokens: tokens, textScale: 2);
        expect(find.text('Admission Aid'), findsOneWidget);
        expect(tester.takeException(), isNull);
        me.complete(testUser);
        await tester.pumpAndSettle();
      });
    }

    testWidgets('the badge is decoration only: TalkBack reads the name, not the picture', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(const MaterialApp(home: Center(child: BrandBadge())));
      expect(find.bySemanticsLabel(RegExp('.')), findsNothing);
      semantics.dispose();
    });
  });
}
