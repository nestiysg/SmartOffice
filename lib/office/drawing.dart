// Pen strokes, shapes, lists and tables made in the app, written as the same
// objects the website's drawing tools save (see onPointerDown() in workplace.js).

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'minutes_templates.dart' show newTable;
import 'office_doc.dart';
import 'page_layout.dart';

/// Shapes drawn by dragging, with the website's type names.
enum ShapeKind {
  rect('rect'),
  ellipse('ellipse'),
  triangle('triangle'),
  star('star'),
  hexagon('hexagon'),
  line('line'),
  arrow('arrow'),
  darrow('darrow');

  const ShapeKind(this.type);
  final String type;

  bool get isLine => this == line || this == arrow || this == darrow;
}

double _r(double v) => (v * 10).roundToDouble() / 10;
Map<String, double> _pt(Offset p) => {'x': _r(p.dx), 'y': _r(p.dy)};

/// A pen or highlighter stroke (`tool`: pen | marker).
Map<String, dynamic> newStroke(String tool, String color, double width, Offset start) => {
  'id': newId('path'),
  'type': 'path',
  'tool': tool,
  'stroke': color,
  'strokeWidth': width,
  'points': [_pt(start)],
};

void addStrokePoint(Map<String, dynamic> stroke, Offset p) => (stroke['points'] as List).add(_pt(p));

/// A shape from a drag between [a] and [b]. A tap (tiny drag) gives the website's default size.
Map<String, dynamic> newShape(ShapeKind kind, Offset a, Offset b, {required String color, required double width, String? fill}) {
  if (kind.isLine) {
    var end = b;
    if ((b - a).distance < 4) end = a + const Offset(140, 0);
    return {
      'id': newId('line'),
      'type': kind.type,
      'x1': _r(a.dx),
      'y1': _r(a.dy),
      'x2': _r(end.dx),
      'y2': _r(end.dy),
      'stroke': color,
      'strokeWidth': width,
      'dash': 'solid',
    };
  }
  var r = Rect.fromPoints(a, b);
  if (r.width < 6 && r.height < 6) {
    r = Rect.fromLTWH(a.dx, a.dy, 120, kind == ShapeKind.star || kind == ShapeKind.triangle ? 110 : 80);
  }
  return {
    'id': newId('shape'),
    'type': kind.type,
    'x': _r(r.left),
    'y': _r(r.top),
    'w': _r(r.width),
    'h': _r(r.height),
    'stroke': color,
    'fill': fill ?? 'none',
    'strokeWidth': width,
    'dash': 'solid',
  };
}

/// Moves a shape being drawn so it spans [a]–[b].
void updateShape(Map<String, dynamic> o, Offset a, Offset b) {
  if (o['x1'] != null) {
    o['x2'] = _r(b.dx);
    o['y2'] = _r(b.dy);
    return;
  }
  final r = Rect.fromPoints(a, b);
  o['x'] = _r(r.left);
  o['y'] = _r(r.top);
  o['w'] = _r(r.width);
  o['h'] = _r(r.height);
}

const _erasable = {'path', 'line', 'arrow', 'darrow', 'rect', 'ellipse', 'triangle', 'star', 'hexagon', 'flow-rect', 'flow-diamond', 'flow-terminal', 'icon', 'dimension', 'area'};

double _segDist(Offset p, Offset a, Offset b) {
  final d = b - a;
  final len2 = d.dx * d.dx + d.dy * d.dy;
  final t = len2 == 0 ? 0.0 : (((p.dx - a.dx) * d.dx + (p.dy - a.dy) * d.dy) / len2).clamp(0.0, 1.0);
  return (p - (a + d * t)).distance;
}

double _rectEdgeDist(Rect r, Offset p) {
  final c = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft];
  var d = double.infinity;
  for (var i = 0; i < 4; i++) {
    d = math.min(d, _segDist(p, c[i], c[(i + 1) % 4]));
  }
  return d;
}

/// Drawings (not text, tables or photos) the eraser at [p] touches.
List<Map<String, dynamic>> erasableAt(Map<String, dynamic> page, Offset p, double radius) {
  final out = <Map<String, dynamic>>[];
  for (final o in pageObjects(page)) {
    if (!_erasable.contains(o['type'])) continue;
    final reach = radius + numOr(o['strokeWidth'], 2) * (o['tool'] == 'marker' || o['tool'] == 'eraser' ? 1.2 : 0.5);
    if (!bboxOf(o).inflate(reach).contains(p)) continue;
    var hit = false;
    if (o['type'] == 'path') {
      final pts = pointsOf(o['points']);
      if (pts.length == 1) hit = (pts.first - p).distance <= reach;
      for (var i = 1; i < pts.length && !hit; i++) {
        hit = _segDist(p, pts[i - 1], pts[i]) <= reach;
      }
    } else if (o['x1'] != null) {
      hit = _segDist(p, Offset(numOr(o['x1'], 0), numOr(o['y1'], 0)), Offset(numOr(o['x2'], 0), numOr(o['y2'], 0))) <= reach;
    } else {
      final b = bboxOf(o);
      final filled = o['fill'] != null && o['fill'] != 'none';
      hit = filled || o['type'] == 'icon' || o['type'] == 'area' ? b.inflate(reach).contains(p) : _rectEdgeDist(b, p) <= reach;
    }
    if (hit) out.add(o);
  }
  return out;
}

/// A bullet or numbered list in the style of the item.
Map<String, dynamic> newList(String kind, List<String> items, {required bool ordered, String? style}) {
  final g = LineGeom.of(kind);
  final x = kind == 'minutes' ? kMarginX : g.x0 - kTextPad;
  final o = <String, dynamic>{
    'id': newId('list'),
    'type': 'list',
    'x': x,
    'y': 0.0,
    'w': (kind == 'minutes' ? kMarginX + kContentW : g.x1) - x,
    'h': 0,
    'items': items,
    'ordered': ordered,
    'listStyle': ?style,
    'fontSize': kind == 'note' ? 18 : (kind == 'minutes' ? 13 : 16),
    'color': '#0f241a',
    'bold': false,
  };
  o['h'] = textLayout(o).h;
  return o;
}

/// A table like the website's "Insert table" (insertTable() in workplace.js).
Map<String, dynamic> newInsertTable(String kind, int rows, int cols, {bool header = true}) {
  final w = kind == 'minutes' ? kContentW : math.min(620.0, kPageW - 120);
  final x = kind == 'minutes' ? kMarginX : (kPageW - w) / 2;
  final t = newTable(x, 0, w, rows, cols, header: header);
  if (kind != 'minutes') t['headerFill'] = '#ECEBFB';
  return t;
}
