import 'dart:math' as math;

import 'package:html/dom.dart' as dom;

/// flutter_svg draws no `<marker>`s, and the source's diagrams carry meaning in them (DU_A_2024-25 Q534399: the
/// arrowheads are the answer). This copies each marker's content next to the shape that references it, placed as SVG
/// 1.1 §11.6 says (vertex, `orient`, `refX/refY`, `markerUnits`, the marker's `viewBox`), as a plain `<g>` flutter_svg
/// can draw. Works on `line`, `polyline`, `polygon` and `path` (M L H V C S Q T Z, absolute and relative).
///
/// Returns false when some marker could not be placed (an arc in a marked path, an unknown marker id, an unreadable
/// number): the caller then says the diagram may be incomplete instead of showing it as if whole.
bool expandSvgMarkers(dom.Element svg) {
  final markers = {for (final m in svg.querySelectorAll('marker')) ?m.attributes['id']: m};
  var complete = true;
  final marked = svg
      .querySelectorAll('*')
      .where((e) => e.localName != 'marker' && !_insideMarker(e) && _markerAttrs.any(e.attributes.containsKey))
      .toList();
  for (final shape in marked) {
    final vertices = _vertices(shape);
    final groups = <dom.Element>[];
    for (final attr in _markerAttrs) {
      final ref = shape.attributes[attr];
      if (ref == null || ref == 'none') continue;
      final id = RegExp(r'^url\(\s*#([^)\s]+)\s*\)$').firstMatch(ref.trim())?.group(1);
      final marker = id == null ? null : markers[id];
      if (marker == null || vertices == null || vertices.isEmpty) {
        complete = false;
        continue;
      }
      final at = switch (attr) {
        'marker-start' => [(vertices.first, true)],
        'marker-end' => [(vertices.last, false)],
        _ => [for (final v in vertices.skip(1).take(math.max(0, vertices.length - 2))) (v, false)],
      };
      for (final (vertex, isStart) in at) {
        final g = _place(marker, vertex, shape, isStart: isStart);
        if (g == null) {
          complete = false;
        } else {
          groups.add(g);
        }
      }
    }
    final parent = shape.parent;
    if (parent == null) continue;
    var at = parent.nodes.indexOf(shape) + 1;
    for (final g in groups) {
      // In the shape's own coordinate system: its transform applies to its markers too.
      final transform = shape.attributes['transform'];
      final node = transform == null
          ? g
          : (dom.Element.tag('g')
              ..attributes['transform'] = transform
              ..append(g));
      parent.nodes.insert(at++, node);
    }
  }
  return complete;
}

const _markerAttrs = ['marker-start', 'marker-mid', 'marker-end'];

bool _insideMarker(dom.Element e) {
  for (var p = e.parent; p != null; p = p.parent) {
    if (p.localName == 'marker') return true;
  }
  return false;
}

/// A vertex and the direction (radians) the path has there: for the first/last, the start/end tangent; in between,
/// the bisector of the incoming and outgoing directions.
typedef _Vertex = ({double x, double y, double inAngle, double outAngle});

double? _num(String? s, [double fallback = 0]) => s == null ? fallback : double.tryParse(s.trim());

List<_Vertex>? _vertices(dom.Element e) {
  switch (e.localName) {
    case 'line':
      final x1 = _num(e.attributes['x1']), y1 = _num(e.attributes['y1']);
      final x2 = _num(e.attributes['x2']), y2 = _num(e.attributes['y2']);
      if (x1 == null || y1 == null || x2 == null || y2 == null) return null;
      final a = math.atan2(y2 - y1, x2 - x1);
      return [(x: x1, y: y1, inAngle: a, outAngle: a), (x: x2, y: y2, inAngle: a, outAngle: a)];
    case 'polyline' || 'polygon':
      final nums = _numbers(e.attributes['points'] ?? '');
      if (nums == null || nums.length < 4 || nums.length.isOdd) return null;
      final pts = [for (var i = 0; i < nums.length; i += 2) (nums[i], nums[i + 1])];
      if (e.localName == 'polygon') pts.add(pts.first);
      return _fromPoints(pts);
    case 'path':
      return _pathVertices(e.attributes['d'] ?? '');
  }
  return null;
}

List<double>? _numbers(String s) {
  final out = <double>[];
  for (final m in RegExp(r'[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?').allMatches(s)) {
    final v = double.tryParse(m.group(0)!);
    if (v == null) return null;
    out.add(v);
  }
  return out;
}

List<_Vertex> _fromPoints(List<(double, double)> pts) {
  final out = <_Vertex>[];
  for (var i = 0; i < pts.length; i++) {
    final (x, y) = pts[i];
    final inA = i > 0 ? math.atan2(y - pts[i - 1].$2, x - pts[i - 1].$1) : null;
    final outA = i < pts.length - 1 ? math.atan2(pts[i + 1].$2 - y, pts[i + 1].$1 - x) : null;
    out.add((x: x, y: y, inAngle: inA ?? outA ?? 0, outAngle: outA ?? inA ?? 0));
  }
  return out;
}

/// Vertices of a path made of straight and Bézier segments; null if it has an arc or can't be read.
List<_Vertex>? _pathVertices(String d) {
  final tokens = RegExp(r'[MmLlHhVvCcSsQqTtZzAa]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?')
      .allMatches(d)
      .map((m) => m.group(0)!)
      .toList();
  final out = <_Vertex>[];
  var i = 0;
  var cx = 0.0, cy = 0.0, sx = 0.0, sy = 0.0;
  // The previous segment's last control point, for S (after C/S) and T (after Q/T) reflection; reset by any other.
  (double, double)? cubic, quad;
  String? cmd;
  double next() => double.parse(tokens[i++]);
  bool hasNumber() => i < tokens.length && !RegExp('[A-Za-z]').hasMatch(tokens[i]);

  void segment(double x0, double y0, double tx0, double ty0, double tx1, double ty1, double x1, double y1) {
    // Tangent at the start: towards the first distinct control point; at the end: from the last distinct one.
    var outA = math.atan2(ty0 - y0, tx0 - x0);
    if (tx0 == x0 && ty0 == y0) outA = math.atan2(y1 - y0, x1 - x0);
    var inA = math.atan2(y1 - ty1, x1 - tx1);
    if (tx1 == x1 && ty1 == y1) inA = math.atan2(y1 - y0, x1 - x0);
    if (out.isEmpty || out.last.x != x0 || out.last.y != y0) {
      out.add((x: x0, y: y0, inAngle: outA, outAngle: outA));
    } else {
      final last = out.removeLast();
      out.add((x: last.x, y: last.y, inAngle: last.inAngle, outAngle: outA));
    }
    out.add((x: x1, y: y1, inAngle: inA, outAngle: inA));
  }

  try {
    while (i < tokens.length) {
      if (RegExp('[A-Za-z]').hasMatch(tokens[i])) {
        cmd = tokens[i++];
      } else if (cmd == null) {
        return null;
      }
      final c = cmd;
      final rel = c == c.toLowerCase();
      final ox = rel ? cx : 0.0, oy = rel ? cy : 0.0;
      ({(double, double)? cubic, (double, double)? quad}) next2 = (cubic: null, quad: null);
      switch (c.toUpperCase()) {
        case 'M':
          cx = ox + next();
          cy = oy + next();
          sx = cx;
          sy = cy;
          cmd = rel ? 'l' : 'L'; // following pairs are line-tos
          (cubic, quad) = (null, null);
          continue;
        case 'L':
          final x = ox + next(), y = oy + next();
          segment(cx, cy, x, y, cx, cy, x, y);
          (cx, cy) = (x, y);
        case 'H':
          final x = (rel ? cx : 0) + next();
          segment(cx, cy, x, cy, cx, cy, x, cy);
          cx = x;
        case 'V':
          final y = (rel ? cy : 0) + next();
          segment(cx, cy, cx, y, cx, cy, cx, y);
          cy = y;
        case 'C':
          final x1 = ox + next(),
              y1 = oy + next(),
              x2 = ox + next(),
              y2 = oy + next(),
              x = ox + next(),
              y = oy + next();
          segment(cx, cy, x1, y1, x2, y2, x, y);
          (cx, cy) = (x, y);
          next2 = (cubic: (x2, y2), quad: null);
        case 'S':
          final (x1, y1) = cubic == null ? (cx, cy) : (2 * cx - cubic.$1, 2 * cy - cubic.$2);
          final x2 = ox + next(), y2 = oy + next(), x = ox + next(), y = oy + next();
          segment(cx, cy, x1, y1, x2, y2, x, y);
          (cx, cy) = (x, y);
          next2 = (cubic: (x2, y2), quad: null);
        case 'Q':
          final qx = ox + next(), qy = oy + next(), x = ox + next(), y = oy + next();
          segment(cx, cy, qx, qy, qx, qy, x, y);
          (cx, cy) = (x, y);
          next2 = (cubic: null, quad: (qx, qy));
        case 'T':
          final (qx, qy) = quad == null ? (cx, cy) : (2 * cx - quad.$1, 2 * cy - quad.$2);
          final x = ox + next(), y = oy + next();
          segment(cx, cy, qx, qy, qx, qy, x, y);
          (cx, cy) = (x, y);
          next2 = (cubic: null, quad: (qx, qy));
        case 'Z':
          if (cx != sx || cy != sy) segment(cx, cy, sx, sy, cx, cy, sx, sy);
          (cx, cy) = (sx, sy);
          if (hasNumber()) return null;
          (cubic, quad) = (null, null);
          continue;
        default: // A: arcs are not placed
          return null;
      }
      (cubic, quad) = (next2.cubic, next2.quad);
    }
  } on FormatException {
    return null;
  } on RangeError {
    return null;
  }
  return out;
}

/// The marker's content as a `<g>` at [vertex]: translate(vertex) rotate(orient) scale(markerUnits) viewBox
/// translate(-ref). Null when an attribute can't be read.
dom.Element? _place(dom.Element marker, _Vertex vertex, dom.Element shape, {required bool isStart}) {
  final a = marker.attributes;
  final refX = _num(a['refX']), refY = _num(a['refY']);
  final width = _num(a['markerWidth'], 3), height = _num(a['markerHeight'], 3);
  // stroke-width is inherited: the shape's own, else its nearest ancestor's (a <g stroke-width>), else 1.
  final strokeWidth = _num(_inherited(shape, 'stroke-width') ?? '1');
  if (refX == null || refY == null || width == null || height == null || strokeWidth == null) return null;

  final orient = (a['orient'] ?? '0').trim();
  final double degrees;
  if (orient == 'auto' || orient == 'auto-start-reverse') {
    final dir = _bisect(vertex.inAngle, vertex.outAngle) * 180 / math.pi;
    degrees = orient == 'auto-start-reverse' && isStart ? dir + 180 : dir;
  } else {
    final fixed = double.tryParse(orient.replaceAll('deg', ''));
    if (fixed == null) return null;
    degrees = fixed;
  }

  final scale = (a['markerUnits'] ?? 'strokeWidth') == 'userSpaceOnUse' ? 1.0 : strokeWidth;
  // With a viewBox, content and refX/refY are in viewBox units, scaled to fit markerWidth × markerHeight (meet); the
  // ref point lands on the vertex either way, so the viewBox origin and alignment cancel out.
  var viewBox = '';
  if (a['viewBox'] case final vb?) {
    final n = _numbers(vb);
    if (n == null || n.length != 4 || n[2] <= 0 || n[3] <= 0) return null;
    viewBox = ' scale(${_f(math.min(width / n[2], height / n[3]))})';
  }
  final ref = 'translate(${_f(-refX)} ${_f(-refY)})';
  // Marker content inherits from the marker and its ancestors, not from the shape (§11.6.2): their paint is written
  // on the group, so whatever the shape's parent sets (a <g fill="none">) can't leak into the head.
  final g = dom.Element.tag('g');
  for (final (name, initial) in _paint) {
    final value = _inherited(marker, name) ?? initial;
    if (value != null) g.attributes[name] = value;
  }
  if (a['opacity'] case final opacity?) g.attributes['opacity'] = opacity;
  g.attributes['transform'] =
      'translate(${_f(vertex.x)} ${_f(vertex.y)}) rotate(${_f(degrees)}) scale(${_f(scale)})$viewBox $ref';
  for (final child in marker.nodes) {
    g.append(child.clone(true));
  }
  return g;
}

/// Inherited presentation attributes and their SVG initial values (null: leave to the renderer's default).
const _paint = [
  ('fill', 'black'),
  ('fill-opacity', '1'),
  ('fill-rule', 'nonzero'),
  ('stroke', 'none'),
  ('stroke-width', '1'),
  ('stroke-opacity', '1'),
  ('stroke-linecap', 'butt'),
  ('stroke-linejoin', 'miter'),
  ('stroke-miterlimit', '4'),
  ('stroke-dasharray', 'none'),
  ('stroke-dashoffset', '0'),
  ('visibility', 'visible'),
  ('color', null),
  ('font-family', null),
  ('font-size', null),
  ('font-weight', null),
  ('font-style', null),
  ('text-anchor', null),
];

/// The value of an inherited attribute at [e]: its own, else its nearest ancestor's (`inherit` passes it up).
String? _inherited(dom.Element e, String name) {
  for (dom.Element? n = e; n != null; n = n.parent) {
    final v = n.attributes[name];
    if (v != null && v.trim() != 'inherit') return v;
  }
  return null;
}

/// The direction halfway between two directions (the shorter way round).
double _bisect(double a, double b) => math.atan2(math.sin(a) + math.sin(b), math.cos(a) + math.cos(b));

String _f(double v) {
  final r = (v * 1e6).roundToDouble() / 1e6;
  return r == r.truncateToDouble() ? r.toInt().toString() : r.toString();
}
