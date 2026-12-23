// F033: flutter_svg draws no <marker>; expandSvgMarkers places each marker's content as a plain <g> (SVG 1.1 §11.6).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:studyroom_course/core/content/svg_markers.dart';

const arrow =
    '<defs><marker id="ah" markerWidth="5" markerHeight="5" refX="4" refY="2.5" orient="auto">'
    '<path d="M0,0 L5,2.5 L0,5 Z" fill="#0066FF"/></marker></defs>';

dom.Element svg(String body) =>
    html.parseFragment('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">$body</svg>').children.single;

/// Transforms of the groups the expansion added (marker content outside `<marker>`).
List<String> placed(dom.Element s) => [
  for (final g in s.querySelectorAll('g'))
    if (g.querySelector('path') != null && g.attributes['transform']!.startsWith('translate'))
      g.attributes['transform']!,
];

void main() {
  test('Q534399 option A (real): each of the 5 acceleration arrows gets its head, at the line end, along the line', () {
    final bundle = jsonDecode(File('assets/demo/DU_A_2024-25@v2-2026-12-13.json').readAsStringSync()) as Map;
    final q = (bundle['questions'] as List).cast<Map>().firstWhere((q) => q['id'].toString() == '534399');
    final s = html.parseFragment((q['options'] as Map)['A']['html'] as String).querySelector('svg')!;
    expect(expandSvgMarkers(s), isTrue);
    final heads = placed(s);
    expect(heads, hasLength(5));
    // <line x1="16" y1="14" x2="24" y2="22" stroke-width="1.5" marker-end="url(#ah_A)">: 45°, scaled by the stroke.
    expect(heads.first, 'translate(24 22) rotate(45) scale(1.5) translate(-4 -2.5)');
    // <line x1="50" y1="31" x2="59" y2="31">: pointing right.
    expect(heads[2], 'translate(59 31) rotate(0) scale(1.5) translate(-4 -2.5)');
    // <line x1="69" y1="26" x2="60" y2="29">: pointing left and a little down.
    expect(heads[3], startsWith('translate(60 29) rotate(161.565051)'));
    // The head is the marker's own triangle, in its own colour.
    expect(s.querySelectorAll('g > path[fill="#0066FF"]'), hasLength(5));
  });

  test('every diagram in the demo bundles is complete: one head per marker reference', () {
    var refs = 0, heads = 0;
    for (final f in Directory('assets/demo').listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
      final b = jsonDecode(f.readAsStringSync()) as Map;
      for (final q in (b['questions'] as List).cast<Map>()) {
        final fields = [q['stem'], ...(q['options'] as Map).values, q['explanation']].whereType<Map>();
        for (final field in fields) {
          for (final s in html.parseFragment(field['html'] as String).querySelectorAll('svg')) {
            refs += RegExp('marker-(start|mid|end)="url').allMatches(s.outerHtml).length;
            expect(expandSvgMarkers(s), isTrue, reason: '${q['id']}');
            heads += placed(s).length;
          }
        }
      }
    }
    expect(refs, 20);
    expect(heads, refs);
  });

  test('polyline: start, every middle vertex (bisector) and end; auto-start-reverse turns the start head round', () {
    final s = svg(
      '$arrow<defs><marker id="r" refX="0" refY="0" orient="auto-start-reverse"><path d="M0,0 L1,0"/></marker></defs>'
      '<polyline points="0,0 10,0 10,10" marker-start="url(#r)" marker-mid="url(#ah)" marker-end="url(#ah)"/>',
    );
    expect(expandSvgMarkers(s), isTrue);
    expect(placed(s), [
      'translate(0 0) rotate(180) scale(1) translate(0 0)', // start: along the first segment, reversed
      'translate(10 0) rotate(45) scale(1) translate(-4 -2.5)', // the corner: halfway between 0° and 90°
      'translate(10 10) rotate(90) scale(1) translate(-4 -2.5)',
    ]);
  });

  test('a fixed orient, userSpaceOnUse units and a marker viewBox', () {
    final s = svg(
      '<defs><marker id="m" refX="5" refY="5" markerWidth="2" markerHeight="4" viewBox="0 0 10 10" orient="30deg" '
      'markerUnits="userSpaceOnUse"><path d="M0,0 L10,5 L0,10 Z"/></marker></defs>'
      '<line x1="0" y1="0" x2="0" y2="9" stroke-width="3" marker-end="url(#m)"/>',
    );
    expect(expandSvgMarkers(s), isTrue);
    expect(placed(s), ['translate(0 9) rotate(30) scale(1) scale(0.2) translate(-5 -5)']);
  });

  test('path ends: a curve ends along its last control point; relative commands; a closed path', () {
    final s = svg(
      '$arrow<path d="M0,0 C0,10 10,10 10,0" marker-end="url(#ah)"/>'
      '<path d="m0,0 l10,0 h0 v10" marker-end="url(#ah)"/>'
      '<path d="M0,0 Q5,5 10,0 T20,0" marker-end="url(#ah)"/>'
      '<path d="M0,0 L10,0 L10,10 Z" marker-end="url(#ah)"/>',
    );
    expect(expandSvgMarkers(s), isTrue);
    final heads = placed(s);
    expect(heads[0], 'translate(10 0) rotate(-90) scale(1) translate(-4 -2.5)'); // from (10,10) up to (10,0)
    expect(heads[1], 'translate(10 10) rotate(90) scale(1) translate(-4 -2.5)');
    expect(
      heads[2],
      'translate(20 0) rotate(45) scale(1) translate(-4 -2.5)',
    ); // T reflects (5,5) to (15,-5): (15,-5)→(20,0)
    expect(heads[3], 'translate(0 0) rotate(-135) scale(1) translate(-4 -2.5)'); // closing segment (10,10)→(0,0)
  });

  test('a shape with a transform: its heads get the same transform', () {
    final s = svg('$arrow<line x1="0" y1="0" x2="10" y2="0" transform="rotate(90)" marker-end="url(#ah)"/>');
    expect(expandSvgMarkers(s), isTrue);
    final wrapper = s.querySelectorAll('g').firstWhere((g) => g.attributes['transform'] == 'rotate(90)');
    expect(wrapper.children.single.attributes['transform'], startsWith('translate(10 0) rotate(0)'));
  });

  test('what can not be placed is reported, never silently dropped', () {
    for (final body in [
      '$arrow<path d="M0,0 A5,5 0 0 1 10,0" marker-end="url(#ah)"/>', // an arc
      '$arrow<line x1="0" y1="0" x2="10" y2="0" marker-end="url(#missing)"/>', // unknown id
      '$arrow<line x1="0" y1="0" x2="ten" y2="0" marker-end="url(#ah)"/>', // unreadable number
      '<defs><marker id="b" orient="sideways"><path d="M0,0"/></marker></defs>'
          '<line x2="10" marker-end="url(#b)"/>', // unknown orient
    ]) {
      expect(expandSvgMarkers(svg(body)), isFalse, reason: body);
    }
    expect(expandSvgMarkers(svg('$arrow<line x2="10" marker-end="none"/>')), isTrue);
  });

  test('a head takes its paint from the marker and its ancestors, not from around the shape', () {
    final s = svg(
      '<defs fill="red"><marker id="m" refX="0" refY="0" orient="auto" opacity="0.5" stroke="blue">'
      '<path d="M0,0 L1,1"/></marker></defs>'
      '<g fill="none" stroke-width="2"><line x1="0" y1="0" x2="10" y2="0" marker-end="url(#m)"/></g>',
    );
    expect(expandSvgMarkers(s), isTrue);
    final head = s.querySelectorAll('g').firstWhere((g) => (g.attributes['transform'] ?? '').startsWith('translate'));
    expect(head.attributes['fill'], 'red'); // from <defs>, not the shape's <g fill="none">
    expect(head.attributes['stroke'], 'blue'); // the marker's own
    expect(head.attributes['opacity'], '0.5');
    expect(head.attributes['stroke-width'], '1'); // the marker's (initial), not the shape's group
    // ...while the head's size follows the line's inherited stroke width (2, from its <g>).
    expect(head.attributes['transform'], 'translate(10 0) rotate(0) scale(2) translate(0 0)');
  });

  test('a stroke width with units is not guessed', () {
    final s = svg('$arrow<line x2="10" stroke-width="1.5px" marker-end="url(#ah)"/>');
    expect(expandSvgMarkers(s), isFalse);
  });

  test('a diagram without markers is left as it was', () {
    final s = svg('<circle cx="5" cy="5" r="2"/>');
    final before = s.outerHtml;
    expect(expandSvgMarkers(s), isTrue);
    expect(s.outerHtml, before);
  });
}
