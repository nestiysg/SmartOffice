// Page geometry and text layout, ported from the website's assets/js/workplace.js
// so pages look (and wrap) the same in the app as on the website.

import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'office_doc.dart';

const double kPageW = 794; // ~A4 @ 96dpi, in page units
const double kPageH = 1123;
const double kRuleTop = 70, kRuleBottom = 40, kRuleGap = 34;
const double kGridGap = 28;
const double kTextPad = 6;
const double kMarginX = 50;
const double kContentW = kPageW - 100;
const String kFont = 'Inter';

/// Where typed lines sit: notes and minutes type on each ruled line, designs in each grid row.
class LineGeom {
  const LineGeom(this.ys, this.gap, this.x0, this.x1, this.font);
  final List<double> ys;
  final double gap, x0, x1, font;

  static final Map<String, LineGeom> _cache = {};

  static LineGeom of(String kind) => _cache.putIfAbsent(kind, () {
    final ys = <double>[];
    if (kind == 'note' || kind == 'minutes') {
      for (var y = kRuleTop; y < kPageH - kRuleBottom; y += kRuleGap) {
        ys.add(y);
      }
      return kind == 'note' ? LineGeom(ys, kRuleGap, 78, kPageW - 44, 18) : LineGeom(ys, kRuleGap, 50, kPageW - 50, 16);
    }
    for (var k = 1; k * kGridGap < kPageH - 6; k++) {
      ys.add(k * kGridGap);
    }
    return LineGeom(ys, kGridGap, kGridGap + 6, kPageW - kGridGap, 15);
  });

  int indexAt(double y) => ((y - ys.first) / gap).ceil().clamp(0, ys.length - 1);

  double get maxSize => (gap * 0.78).floorToDouble();
  double sizeOf(Map? ln) => math.max(10, math.min(maxSize, numOr(ln?['s'], font)));
  bool boldOf(Map? ln) => ln?['b'] == true;
  double get maxTextW => x1 - x0 - 2;
}

/* ---------------- text measuring ---------------- */

TextStyle fontStyle(double size, bool bold, {Color color = const Color(0xFF0F241A)}) =>
    TextStyle(fontFamily: kFont, fontSize: size, fontWeight: bold ? FontWeight.w600 : FontWeight.w400, color: color, height: 1.0);

final Map<String, double> _measureCache = {};

double measure(String text, double size, bool bold) {
  if (text.isEmpty) return 0;
  final key = '$size|$bold|$text';
  final hit = _measureCache[key];
  if (hit != null) return hit;
  final tp = TextPainter(
    text: TextSpan(text: text, style: fontStyle(size, bold)),
    textDirection: TextDirection.ltr,
  )..layout();
  final w = tp.width;
  if (_measureCache.length > 20000) _measureCache.clear();
  _measureCache[key] = w;
  return w;
}

/// Word-wraps like the website: breaks at spaces, and splits words longer than the box.
List<String> wrapText(String text, double maxW, double size, bool bold) {
  final out = <String>[];
  for (final para in text.split('\n')) {
    if (para.isEmpty) {
      out.add('');
      continue;
    }
    var line = '';
    for (final word in para.split(' ')) {
      final test = line.isNotEmpty ? '$line $word' : word;
      if (measure(test, size, bold) <= maxW || line.isEmpty) {
        line = test;
      } else {
        out.add(line);
        line = word;
      }
      while (measure(line, size, bold) > maxW && line.length > 1) {
        var cut = line.length - 1;
        while (cut > 1 && measure(line.substring(0, cut), size, bold) > maxW) {
          cut--;
        }
        out.add(line.substring(0, cut));
        line = line.substring(cut);
      }
    }
    out.add(line);
  }
  return out;
}

/// Splits a typed line where it stops fitting (at a space when possible).
List<String> splitToFit(String text, double maxW, double size, bool bold) {
  var cut = text.length;
  while (cut > 0 && measure(text.substring(0, cut), size, bold) > maxW) {
    cut--;
  }
  final sp = cut > 0 ? text.lastIndexOf(' ', cut) : -1;
  if (sp > 0) return [text.substring(0, sp), text.substring(sp + 1)];
  return [text.substring(0, cut), text.substring(cut)];
}

/* ---------------- text boxes and lists ---------------- */

class TextRow {
  TextRow(this.t, this.x, [this.pre]);
  final String t;
  final double x;
  final String? pre;
}

class TextLayoutResult {
  TextLayoutResult(this.rows, this.lh, this.size, this.bold, this.h);
  final List<TextRow> rows;
  final double lh, size, h;
  final bool bold;
}

/* ---------------- list markers (listMarker() on the website) ---------------- */

/// Bullet styles for `listStyle` on a bullet list. No style = "•".
const Map<String, String> kBullets = {'disc': '•', 'circle': '◦', 'square': '▪', 'dash': '–', 'check': '✓', 'arrow': '→', 'box': '□'};

/// Number styles for `listStyle` on a numbered list. No style = "1.".
const List<String> kNumberStyles = ['decimal', 'paren', 'lower-alpha', 'upper-alpha', 'lower-roman', 'upper-roman'];

String _roman(int n) {
  const v = [
    (1000, 'm'),
    (900, 'cm'),
    (500, 'd'),
    (400, 'cd'),
    (100, 'c'),
    (90, 'xc'),
    (50, 'l'),
    (40, 'xl'),
    (10, 'x'),
    (9, 'ix'),
    (5, 'v'),
    (4, 'iv'),
    (1, 'i'),
  ];
  final b = StringBuffer();
  for (final (value, s) in v) {
    while (n >= value) {
      b.write(s);
      n -= value;
    }
  }
  return b.toString();
}

String _alpha(int n) {
  var r = '';
  while (n > 0) {
    n--;
    r = String.fromCharCode(97 + n % 26) + r;
    n ~/= 26;
  }
  return r;
}

/// The marker in front of list item [i] ("•", "3.", "c)", "iv."…).
String listMarker(Map o, int i) {
  final style = o['listStyle'];
  final n = i + 1;
  if (o['ordered'] != true) return kBullets[style] ?? '•';
  return switch (style) {
    'paren' => '$n)',
    'lower-alpha' => '${_alpha(n)}.',
    'upper-alpha' => '${_alpha(n).toUpperCase()}.',
    'lower-roman' => '${_roman(n)}.',
    'upper-roman' => '${_roman(n).toUpperCase()}.',
    _ => '$n.',
  };
}

/// Room for the markers, so item text lines up.
double listIndent(Map o, double size, bool bold) {
  final ordered = o['ordered'] == true;
  final base = measure(ordered ? '00. ' : '•  ', size, bold);
  if (o['listStyle'] == null) return base;
  var w = base;
  final items = listOf(o['items']);
  for (var i = 0; i < items.length; i++) {
    w = math.max(w, measure(listMarker(o, i) + (ordered ? ' ' : '  '), size, bold));
  }
  return w;
}

TextLayoutResult textLayout(Map o) {
  final size = numOr(o['fontSize'], 18);
  final bold = o['bold'] == true;
  final lh = size * 1.3;
  final maxW = math.max(12.0, numOr(o['w'], 260) - kTextPad * 2);
  final rows = <TextRow>[];
  if (o['type'] == 'text') {
    for (final l in wrapText(strOf(o['text']), maxW, size, bold)) {
      rows.add(TextRow(l, kTextPad));
    }
  } else {
    final indent = listIndent(o, size, bold);
    final items = listOf(o['items']);
    for (var i = 0; i < items.length; i++) {
      final lines = wrapText(strOf(items[i]), math.max(12.0, maxW - indent), size, bold);
      for (var j = 0; j < lines.length; j++) {
        rows.add(TextRow(lines[j], kTextPad + indent, j == 0 ? listMarker(o, i) : null));
      }
    }
  }
  return TextLayoutResult(rows, lh, size, bold, math.max(1, rows.length) * lh + kTextPad * 2);
}

/* ---------------- tables ---------------- */

class TableLayoutResult {
  TableLayoutResult(this.xs, this.ys, this.wraps, this.lh);
  final List<double> xs, ys;
  final List<List<List<String>>> wraps;
  final double lh;
  double get w => xs.last;
  double get h => ys.last;
}

bool isBoldCell(Map t, int r, int c) {
  if (t['header'] == true && r == 0) return true;
  if (listOf(t['labelCols']).any((v) => numOr(v, -1).toInt() == c)) return true;
  final bc = t['boldCells'];
  return bc is Map && bc['$r,$c'] == true;
}

List<List<String>> tableCells(Map t) => listOf(t['cells']).map((row) => listOf(row).map((v) => v == null ? '' : v.toString()).toList()).toList();

TableLayoutResult tableLayout(Map t) {
  final size = numOr(t['fontSize'], 13);
  final lh = size * 1.3;
  final colW = listOf(t['colW']).map((v) => numOr(v, 60)).toList();
  final rowH = listOf(t['rowH']).map((v) => numOr(v, 0)).toList();
  final cells = tableCells(t);
  final xs = <double>[0];
  for (final w in colW) {
    xs.add(xs.last + w);
  }
  final ys = <double>[0];
  final wraps = <List<List<String>>>[];
  for (var r = 0; r < cells.length; r++) {
    var h = r < rowH.length && rowH[r] > 0 ? rowH[r] : lh + kTextPad * 2;
    final wr = <List<String>>[];
    for (var c = 0; c < cells[r].length; c++) {
      final txt = cells[r][c];
      final w = c < colW.length ? colW[c] : 60.0;
      final lines = txt.isNotEmpty ? wrapText(txt, math.max(8, w - kTextPad * 2), size, isBoldCell(t, r, c)) : <String>[];
      wr.add(lines);
      h = math.max(h, lines.length * lh + kTextPad * 2);
    }
    wraps.add(wr);
    ys.add(ys.last + h);
  }
  return TableLayoutResult(xs, ys, wraps, lh);
}

/// The table cell under a page position, as (row, column).
(int, int)? cellAt(Map t, Offset pos) {
  final L = tableLayout(t);
  final x = numOr(t['x'], 0), y = numOr(t['y'], 0);
  var r = -1, c = -1;
  for (var i = 0; i < L.xs.length - 1; i++) {
    if (pos.dx >= x + L.xs[i] - 1 && pos.dx <= x + L.xs[i + 1] + 1) c = i;
  }
  for (var i = 0; i < L.ys.length - 1; i++) {
    if (pos.dy >= y + L.ys[i] - 1 && pos.dy <= y + L.ys[i + 1] + 1) r = i;
  }
  return r < 0 || c < 0 ? null : (r, c);
}

/* ---------------- object bounds ---------------- */

Rect bboxOf(Map o) {
  switch (o['type']) {
    case 'path':
      final pts = pointsOf(o['points']);
      if (pts.isEmpty) return Rect.zero;
      final pad = numOr(o['strokeWidth'], 2) * (o['tool'] == 'marker' ? 1.4 : 0.6);
      return _ptsRect(pts).inflate(pad);
    case 'line':
    case 'arrow':
    case 'darrow':
    case 'dimension':
      final p = math.max(6.0, numOr(o['strokeWidth'], 2) * 2);
      return Rect.fromPoints(Offset(numOr(o['x1'], 0), numOr(o['y1'], 0)), Offset(numOr(o['x2'], 0), numOr(o['y2'], 0))).inflate(p);
    case 'area':
      final pts = pointsOf(o['pts']);
      return pts.isEmpty ? Rect.zero : _ptsRect(pts);
    case 'icon':
      final s = numOr(o['size'], 32);
      return Rect.fromLTWH(numOr(o['x'], 0), numOr(o['y'], 0), s, s);
    case 'table':
      final L = tableLayout(o);
      return Rect.fromLTWH(numOr(o['x'], 0), numOr(o['y'], 0), L.w, L.h);
    case 'text':
    case 'list':
      return Rect.fromLTWH(numOr(o['x'], 0), numOr(o['y'], 0), numOr(o['w'], 260), math.max(numOr(o['h'], 0), textLayout(o).h));
    default:
      return Rect.fromLTWH(numOr(o['x'], 0), numOr(o['y'], 0), numOr(o['w'], 0), numOr(o['h'], 0));
  }
}

Rect _ptsRect(List<Offset> pts) {
  var minX = pts.first.dx, maxX = minX, minY = pts.first.dy, maxY = minY;
  for (final p in pts) {
    minX = math.min(minX, p.dx);
    maxX = math.max(maxX, p.dx);
    minY = math.min(minY, p.dy);
    maxY = math.max(maxY, p.dy);
  }
  return Rect.fromLTRB(minX, minY, maxX, maxY);
}

double _distToSegment(Offset p, Offset a, Offset b) {
  final d = b - a;
  final len2 = d.dx * d.dx + d.dy * d.dy;
  final t = len2 == 0 ? 0.0 : (((p.dx - a.dx) * d.dx + (p.dy - a.dy) * d.dy) / len2).clamp(0.0, 1.0);
  return (p - (a + d * t)).distance;
}

/// Top-most object under a page position (same rules as the website's hitTest).
Map<String, dynamic>? hitTest(List<Map<String, dynamic>> objects, Offset pos, {double tolerance = 8, bool Function(Map)? filter}) {
  for (var i = objects.length - 1; i >= 0; i--) {
    final o = objects[i];
    if (filter != null && !filter(o)) continue;
    if (o['x1'] != null) {
      final d = _distToSegment(pos, Offset(numOr(o['x1'], 0), numOr(o['y1'], 0)), Offset(numOr(o['x2'], 0), numOr(o['y2'], 0)));
      if (d <= math.max(tolerance, numOr(o['strokeWidth'], 2) / 2 + 3)) return o;
      continue;
    }
    if (bboxOf(o).inflate(2).contains(pos)) return o;
  }
  return null;
}

/// Lowest point used on a page (objects and typed lines), for placing new blocks under it.
double freeYOnPage(Map<String, dynamic> page, String kind) {
  var y = 40.0;
  for (final o in pageObjects(page)) {
    y = math.max(y, bboxOf(o).bottom);
  }
  final g = LineGeom.of(kind);
  pageLines(page).forEach((k, ln) {
    final i = int.tryParse(k) ?? -1;
    if (i >= 0 && i < g.ys.length && strOf(ln['t']).isNotEmpty) y = math.max(y, g.ys[i] + 4);
  });
  return y + 20;
}

/// Background colour for status words in table cells ("Done", "At risk", "Blocked"…).
Color? statusFill(String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  for (final f in _statusFills) {
    if (f.$1.hasMatch(t)) return f.$2;
  }
  return null;
}

final _statusFills = <(RegExp, Color)>[
  (
    RegExp(r'^(done|complete|completed|green|on track|closed|approved|agreed|accepted|carried|passed|adopted|present|yes)\b', caseSensitive: false),
    const Color(0xFFE3F4E9),
  ),
  (
    RegExp(r'^(in progress|amber|ongoing|pending|at risk|deferred|tabled|open|on hold|under review|not started|medium)\b', caseSensitive: false),
    const Color(0xFFFBF1DD),
  ),
  (
    RegExp(r'^(red|blocked|overdue|late|failed|rejected|defeated|withdrawn|cancelled|canceled|absent|apologies|high)\b', caseSensitive: false),
    const Color(0xFFFBEAE7),
  ),
];

/// Parses CSS colours the website stores: #rgb, #rrggbb, #rrggbbaa, rgb() and rgba().
Color? parseColor(dynamic v) {
  if (v is! String) return null;
  final s = v.trim();
  if (s.startsWith('#')) {
    var h = s.substring(1);
    if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
    if (h.length == 6) h = 'ff$h';
    if (h.length == 8 && s.length == 9) h = h.substring(6) + h.substring(0, 6); // #rrggbbaa
    final n = int.tryParse(h, radix: 16);
    return n == null ? null : Color(n);
  }
  final m = RegExp(r'rgba?\(([^)]+)\)').firstMatch(s);
  if (m != null) {
    final p = m.group(1)!.split(',').map((e) => double.tryParse(e.trim()) ?? 0).toList();
    if (p.length >= 3) {
      return Color.fromRGBO(p[0].round(), p[1].round(), p[2].round(), p.length > 3 ? p[3] : 1);
    }
  }
  return null;
}
