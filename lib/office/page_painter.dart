// Draws a Smart Office page the way the website's canvas does (drawPage() in
// assets/js/workplace.js): background, typed lines, then every object in order.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_drawing/path_drawing.dart';

import 'office_doc.dart';
import 'page_layout.dart';

const _ink = Color(0xFF0F241A);

const Map<String, String> kIcons = {
  'star': 'M12 2l2.9 6.6 7.1.6-5.4 4.7 1.7 7-6.3-3.8-6.3 3.8 1.7-7L2 9.2l7.1-.6L12 2Z',
  'heart': 'M12 21s-7.5-4.6-10-9.2C.5 8.4 2.6 5 6 5c2 0 3.5 1.1 4.3 2.4C11.1 6.1 12.6 5 14.6 5c3.4 0 5.5 3.4 4 6.8C19.5 16.4 12 21 12 21Z',
  'check': 'M5 13l4 4L19 7',
  'flag': 'M5 3v18 M5 4h11l-2 4 2 4H5Z',
  'pin': 'M12 22s7-7.2 7-12a7 7 0 1 0-14 0c0 4.8 7 12 7 12Z M12 13a3 3 0 1 0 0-6 3 3 0 0 0 0 6Z',
  'bulb': 'M9 18h6M10 22h4 M12 2a6 6 0 0 0-3.5 10.9c.6.4.9 1.1.9 1.9v.2h5.2v-.2c0-.8.3-1.5.9-1.9A6 6 0 0 0 12 2Z',
  'arrowRight': 'M5 12h14M13 6l6 6-6 6',
  'arrowDown': 'M12 5v14M6 13l6 6 6-6',
  'question': 'M9.5 9a2.5 2.5 0 1 1 3.8 2.1c-.8.5-1.3 1-1.3 1.9v.5 M12 17h.01 M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20Z',
  'exclaim': 'M12 8v5M12 17h.01 M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20Z',
  'home': 'M3 11l9-7 9 7M5 10v10h14V10',
  'bookmark': 'M6 3h12v18l-6-4-6 4Z',
  'clock': 'M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20Z M12 6v6l4 2',
  'user': 'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8Z M4 21a8 8 0 0 1 16 0',
  'mail': 'M3 5h18v14H3Z M3 6l9 7 9-7',
  'phone': 'M5 3h4l2 5-2.5 1.5a11 11 0 0 0 6 6L16 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 5a2 2 0 0 1 2-2Z',
  'calendar': 'M4 5h16v16H4Z M4 10h16 M8 3v4 M16 3v4',
  'cross': 'M6 6l12 12M18 6 6 18',
};
final Map<String, Path> _iconPaths = {};

/// Paints one page in page units (794 × 1123); scale the canvas to fit.
class PagePainter extends CustomPainter {
  PagePainter({required this.kind, required this.page, required this.images, this.forExport = false, this.highlight, this.revision = 0})
    : _photoCount = images.length;

  final String kind;
  final Map<String, dynamic> page;

  /// Decoded photos by object id.
  final Map<String, ui.Image> images;
  final bool forExport;

  /// A rectangle (page units) to outline, e.g. the line or cell being edited.
  final Rect? highlight;

  /// Bump to force a repaint after the page map was changed in place.
  final int revision;

  // [images] is usually a shared cache that fills in over time, so remember its size.
  final int _photoCount;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / kPageW);
    canvas.clipRect(const Rect.fromLTWH(0, 0, kPageW, kPageH));
    paintPage(canvas, kind, page, images, forExport: forExport);
    final h = highlight;
    if (h != null) {
      canvas.drawRect(
        h,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFF8E7FE0),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PagePainter old) =>
      old.page != page || old.revision != revision || old._photoCount != _photoCount || old.highlight != highlight || old.kind != kind;
}

void paintPage(Canvas canvas, String kind, Map<String, dynamic> page, Map<String, ui.Image> images, {bool forExport = false}) {
  _drawBackground(canvas, kind);
  if (kind == 'minutes') _drawMeetingBanner(canvas, page);
  _drawLineTexts(canvas, kind, page);
  for (final o in pageObjects(page)) {
    // One odd object (e.g. saved by a newer website) must not stop the page from drawing.
    final saved = canvas.getSaveCount();
    try {
      _drawObject(canvas, o, images, forExport);
    } catch (e) {
      canvas.restoreToCount(saved);
      debugPrint('Could not draw ${o['type']}: $e');
    }
  }
}

Paint _stroke(Color c, double w) => Paint()
  ..style = PaintingStyle.stroke
  ..color = c
  ..strokeWidth = w
  ..isAntiAlias = true;
Paint _fill(Color c) => Paint()
  ..style = PaintingStyle.fill
  ..color = c
  ..isAntiAlias = true;

void _drawBackground(Canvas canvas, String kind) {
  canvas.drawRect(const Rect.fromLTWH(0, 0, kPageW, kPageH), _fill(Colors.white));
  if (kind == 'note') {
    final p = _stroke(const Color(0xFFD3E4DA), 1);
    for (final y in LineGeom.of('note').ys) {
      canvas.drawLine(Offset(40, y + 0.5), Offset(kPageW - 40, y + 0.5), p);
    }
    canvas.drawLine(const Offset(70, 26), const Offset(70, kPageH - 20), _stroke(const Color(0xFFF0C3BB), 1));
  } else if (kind == 'minutes') {
    final p = _stroke(const Color(0xFFEDF4F0), 1);
    for (final y in LineGeom.of('minutes').ys) {
      canvas.drawLine(Offset(40, y + 0.5), Offset(kPageW - 40, y + 0.5), p);
    }
    canvas.drawRect(const Rect.fromLTWH(0, 0, kPageW, 6), _fill(const Color(0xFF1E8E5A)));
  } else {
    final p = _stroke(const Color(0xFFE2EEE7), 1);
    for (double x = 0; x <= kPageW; x += kGridGap) {
      canvas.drawLine(Offset(x + 0.5, 0), Offset(x + 0.5, kPageH), p);
    }
    for (double y = 0; y <= kPageH; y += kGridGap) {
      canvas.drawLine(Offset(0, y + 0.5), Offset(kPageW, y + 0.5), p);
    }
  }
}

/// Draws [text] with its vertical middle at [y] (canvas textBaseline = 'middle').
void drawTextMiddle(Canvas canvas, String text, double x, double y, TextStyle style, {double? maxWidth}) {
  if (text.isEmpty) return;
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: maxWidth != null ? '…' : null,
  )..layout(maxWidth: maxWidth ?? double.infinity);
  tp.paint(canvas, Offset(x, y - tp.height / 2));
}

void _drawLineTexts(Canvas canvas, String kind, Map<String, dynamic> page) {
  final g = LineGeom.of(kind);
  pageLines(page).forEach((key, ln) {
    final i = int.tryParse(key) ?? -1;
    if (ln is! Map || i < 0 || i >= g.ys.length) return;
    final t = strOf(ln['t']);
    if (t.isEmpty) return;
    drawTextMiddle(canvas, t, g.x0, g.ys[i] - g.gap / 2 + 1, fontStyle(g.sizeOf(ln), g.boldOf(ln), color: parseColor(ln['c']) ?? _ink));
  });
}

void _drawMeetingBanner(Canvas canvas, Map<String, dynamic> page) {
  final label = page['meetingLabel'];
  if (label is! String || label.isEmpty) return;
  final text = 'PREVIOUS MEETING  ·  $label';
  const style = TextStyle(fontFamily: kFont, fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF7A5A16), height: 1);
  final tw = (TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout()).width;
  final w = math.min(kPageW - 100, tw + 24);
  canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(50, 10, w, 20), const Radius.circular(10)), _fill(const Color(0xFFFBF1DD)));
  drawTextMiddle(canvas, text, 62, 20.5, style, maxWidth: w - 24);
}

Path _dashed(Path p, Map o) {
  final w = numOr(o['strokeWidth'], 2);
  if (o['dash'] == 'dashed') return dashPath(p, dashArray: CircularIntervalList([w * 3 + 2, w * 2 + 2]));
  if (o['dash'] == 'dotted') return dashPath(p, dashArray: CircularIntervalList([0.01, w * 2 + 1]));
  return p;
}

void _fillStroke(Canvas canvas, Path path, Map o) {
  final fill = o['fill'];
  if (fill != null && fill != 'none') {
    final c = parseColor(fill);
    if (c != null) canvas.drawPath(path, _fill(c));
  }
  final p = _stroke(parseColor(o['stroke']) ?? _ink, numOr(o['strokeWidth'], 2))..strokeJoin = StrokeJoin.round;
  if (o['dash'] == 'dotted') p.strokeCap = StrokeCap.round;
  canvas.drawPath(_dashed(path, o), p);
}

Path _rounded(double x, double y, double w, double h, double r) {
  final rect = Rect.fromLTWH(math.min(x, x + w), math.min(y, y + h), w.abs(), h.abs());
  r = math.max(0, math.min(r, math.min(w.abs() / 2, h.abs() / 2)));
  return Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
}

Path _poly(List<Offset> pts) => Path()..addPolygon(pts, true);

void _arrowHead(Canvas canvas, Offset from, Offset to, double size, Paint fill) {
  final a = math.atan2(to.dy - from.dy, to.dx - from.dx);
  canvas.drawPath(
    _poly([
      to,
      Offset(to.dx - size * math.cos(a - math.pi / 7), to.dy - size * math.sin(a - math.pi / 7)),
      Offset(to.dx - size * math.cos(a + math.pi / 7), to.dy - size * math.sin(a + math.pi / 7)),
    ]),
    fill,
  );
}

void _drawLineObj(Canvas canvas, Map o) {
  final w = numOr(o['strokeWidth'], 2), size = math.max(10.0, w * 3.5);
  final p1 = Offset(numOr(o['x1'], 0), numOr(o['y1'], 0)), p2 = Offset(numOr(o['x2'], 0), numOr(o['y2'], 0));
  final len = (p2 - p1).distance == 0 ? 1 : (p2 - p1).distance;
  final u = (p2 - p1) / len.toDouble();
  final hasEnd = o['type'] == 'arrow' || o['type'] == 'darrow', hasStart = o['type'] == 'darrow';
  final s = p1 + (hasStart ? u * size * 0.8 : Offset.zero);
  final e = p2 - (hasEnd ? u * size * 0.8 : Offset.zero);
  final color = parseColor(o['stroke']) ?? _ink;
  final paint = _stroke(color, w)..strokeCap = StrokeCap.round;
  canvas.drawPath(
    _dashed(
      Path()
        ..moveTo(s.dx, s.dy)
        ..lineTo(e.dx, e.dy),
      o,
    ),
    paint,
  );
  if (hasEnd) _arrowHead(canvas, p1, p2, size, _fill(color));
  if (hasStart) _arrowHead(canvas, p2, p1, size, _fill(color));
}

void _drawTextObj(Canvas canvas, Map o, bool forExport) {
  final L = textLayout(o);
  final x = numOr(o['x'], 0), y = numOr(o['y'], 0), w = numOr(o['w'], 260);
  final h = math.max(numOr(o['h'], 0), L.h);
  final bg = parseColor(o['bg']);
  if (bg != null) canvas.drawPath(_rounded(x, y, w, h, 4), _fill(bg));
  final hasText = strOf(o['text']).isNotEmpty || listOf(o['items']).isNotEmpty;
  if (!forExport && bg == null && !(o['keep'] == true && hasText)) {
    canvas.drawPath(
      dashPath(Path()..addRect(Rect.fromLTWH(x, y, w, h)), dashArray: CircularIntervalList([4.0, 3.0])),
      _stroke(const Color.fromRGBO(30, 142, 90, 0.28), 1),
    );
  }
  final style = fontStyle(L.size, L.bold, color: parseColor(o['color']) ?? _ink);
  for (var i = 0; i < L.rows.length; i++) {
    final r = L.rows[i];
    final cy = y + kTextPad + i * L.lh + L.lh / 2;
    if (r.pre != null) drawTextMiddle(canvas, r.pre!, x + kTextPad, cy, style);
    drawTextMiddle(canvas, r.t, x + r.x, cy, style);
  }
}

void _drawTable(Canvas canvas, Map t) {
  final L = tableLayout(t);
  final x = numOr(t['x'], 0), y = numOr(t['y'], 0);
  final cells = tableCells(t);
  final cols = L.xs.length - 1;
  final headerFill = parseColor(t['headerFill']) ?? const Color(0xFFE2F2E8);
  final labelCols = listOf(t['labelCols']).map((v) => numOr(v, -1).toInt()).toSet();
  for (var r = 0; r < cells.length; r++) {
    for (var c = 0; c < cols; c++) {
      final txt = c < cells[r].length ? cells[r][c] : '';
      final fill = (t['header'] == true && r == 0)
          ? headerFill
          : labelCols.contains(c)
          ? const Color(0xFFF3F9F5)
          : (statusFill(txt) ?? Colors.white);
      canvas.drawRect(Rect.fromLTRB(x + L.xs[c], y + L.ys[r], x + L.xs[c + 1], y + L.ys[r + 1]), _fill(fill));
    }
  }
  final grid = _stroke(parseColor(t['stroke']) ?? const Color(0xFFA9CDB8), 1);
  for (final cx in L.xs) {
    canvas.drawLine(Offset(x + cx, y), Offset(x + cx, y + L.h), grid);
  }
  for (final cy in L.ys) {
    canvas.drawLine(Offset(x, y + cy), Offset(x + L.w, y + cy), grid);
  }
  canvas.drawRect(Rect.fromLTWH(x, y, L.w, L.h), grid..strokeWidth = math.max(1.5, numOr(t['lineWidth'], 1) * 0.8));
  final size = numOr(t['fontSize'], 13);
  final color = parseColor(t['color']) ?? _ink;
  for (var r = 0; r < L.wraps.length; r++) {
    for (var c = 0; c < L.wraps[r].length && c < cols; c++) {
      final style = fontStyle(size, isBoldCell(t, r, c), color: color);
      final x0 = x + L.xs[c] + kTextPad, y0 = y + L.ys[r] + kTextPad;
      final lines = L.wraps[r][c];
      for (var i = 0; i < lines.length; i++) {
        drawTextMiddle(canvas, lines[i], x0, y0 + i * L.lh + L.lh / 2, style);
      }
    }
  }
}

void _labelBadge(Canvas canvas, String text, Offset at, Color color, Color bg) {
  final style = TextStyle(fontFamily: kFont, fontSize: 12, fontWeight: FontWeight.w600, color: color, height: 1);
  final tw = (TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout()).width;
  canvas.drawRect(Rect.fromLTWH(at.dx - tw / 2 - 4, at.dy - 8, tw + 8, 16), _fill(bg));
  drawTextMiddle(canvas, text, at.dx - tw / 2, at.dy, style);
}

void _drawObject(Canvas canvas, Map<String, dynamic> o, Map<String, ui.Image> images, bool forExport) {
  final opacity = numOr(o['opacity'], 1).clamp(0.0, 1.0);
  final layered = opacity < 1;
  if (layered) canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
  final x = numOr(o['x'], 0), y = numOr(o['y'], 0), w = numOr(o['w'], 0), h = numOr(o['h'], 0);
  switch (o['type']) {
    case 'path':
      final pts = pointsOf(o['points']);
      if (pts.isEmpty) break;
      final sw = numOr(o['strokeWidth'], 2);
      final tool = o['tool'];
      final ink = parseColor(o['stroke']) ?? _ink;
      final color = tool == 'eraser'
          ? Colors.white
          : tool == 'marker'
          ? ink.withValues(alpha: 0.42)
          : ink;
      final p = _stroke(color, tool == 'marker' || tool == 'eraser' ? sw * 2.4 : sw)
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      if (pts.length == 1) path.lineTo(pts.first.dx + 0.01, pts.first.dy);
      for (final q in pts.skip(1)) {
        path.lineTo(q.dx, q.dy);
      }
      canvas.drawPath(path, p);
    case 'line' || 'arrow' || 'darrow':
      _drawLineObj(canvas, o);
    case 'rect':
      _fillStroke(canvas, _rounded(x, y, w, h, 4), o);
    case 'ellipse':
      _fillStroke(canvas, Path()..addOval(Rect.fromCenter(center: Offset(x + w / 2, y + h / 2), width: w.abs(), height: h.abs())), o);
    case 'triangle':
      _fillStroke(canvas, _poly([Offset(x + w / 2, y), Offset(x + w, y + h), Offset(x, y + h)]), o);
    case 'star':
      final c = Offset(x + w / 2, y + h / 2);
      _fillStroke(
        canvas,
        _poly(
          List.generate(10, (i) {
            final a = -math.pi / 2 + i * math.pi / 5, r = i.isEven ? 1.0 : 0.42;
            return Offset(c.dx + (w / 2) * r * math.cos(a), c.dy + (h / 2) * r * math.sin(a) + h * 0.04);
          }),
        ),
        o,
      );
    case 'hexagon':
      final c = Offset(x + w / 2, y + h / 2);
      _fillStroke(
        canvas,
        _poly(
          List.generate(6, (i) {
            final a = (math.pi / 3) * i - math.pi / 6;
            return Offset(c.dx + (w / 2) * math.cos(a), c.dy + (h / 2) * math.sin(a));
          }),
        ),
        o,
      );
    case 'flow-rect':
      _fillStroke(canvas, _rounded(x, y, w, h, 2), o);
    case 'flow-diamond':
      _fillStroke(canvas, _poly([Offset(x + w / 2, y), Offset(x + w, y + h / 2), Offset(x + w / 2, y + h), Offset(x, y + h / 2)]), o);
    case 'flow-terminal':
      _fillStroke(canvas, _rounded(x, y, w, h, math.min(h.abs() / 2, 40)), o);
    case 'text' || 'list':
      _drawTextObj(canvas, o, forExport);
    case 'table':
      _drawTable(canvas, o);
    case 'image':
      final img = images[o['id']];
      final dst = Rect.fromLTWH(x, y, w, h);
      if (img != null) {
        canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), dst, Paint()..filterQuality = FilterQuality.high);
      } else {
        canvas.drawPath(dashPath(Path()..addRect(dst), dashArray: CircularIntervalList([4.0, 3.0])), _stroke(const Color(0xFFCFE3D8), 1));
        drawTextMiddle(
          canvas,
          'Loading photo…',
          x + 8,
          y + 16,
          const TextStyle(fontFamily: kFont, fontSize: 12, color: Color(0xFF8AA89A), height: 1),
        );
      }
    case 'icon':
      final s = numOr(o['size'], 32);
      final path = _iconPaths.putIfAbsent(strOf(o['iconKey']), () => parseSvgPathData(kIcons[o['iconKey']] ?? kIcons['star']!));
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(s / 24);
      canvas.drawPath(
        path,
        _stroke(parseColor(o['color']) ?? _ink, 2)
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
    case 'dimension':
      final p1 = Offset(numOr(o['x1'], 0), numOr(o['y1'], 0)), p2 = Offset(numOr(o['x2'], 0), numOr(o['y2'], 0));
      final paint = _stroke(parseColor(o['stroke']) ?? _ink, 1.4);
      canvas.drawLine(p1, p2, paint);
      final ang = math.atan2(p2.dy - p1.dy, p2.dx - p1.dx) + math.pi / 2;
      final tick = Offset(math.cos(ang) * 6, math.sin(ang) * 6);
      canvas.drawLine(p1 + tick, p1 - tick, paint);
      canvas.drawLine(p2 + tick, p2 - tick, paint);
      _labelBadge(canvas, strOf(o['label']), Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2 - 12), _ink, Colors.white);
    case 'area':
      final pts = pointsOf(o['pts']);
      if (pts.isEmpty) break;
      final path = _poly(pts);
      canvas.drawPath(path, _fill(parseColor(o['fill']) ?? const Color.fromRGBO(224, 162, 62, 0.18)));
      canvas.drawPath(dashPath(path, dashArray: CircularIntervalList([5.0, 4.0])), _stroke(parseColor(o['stroke']) ?? const Color(0xFFE0A23E), 1.6));
      final c = pts.reduce((a, b) => a + b) / pts.length.toDouble();
      if (strOf(o['label']).isNotEmpty) _labelBadge(canvas, strOf(o['label']), c, const Color(0xFF7A5A16), Colors.white);
  }
  if (layered) canvas.restore();
}

/// Draws one object in page units (used for the stroke or shape being drawn).
void paintObject(Canvas canvas, Map<String, dynamic> o, Map<String, ui.Image> images) => _drawObject(canvas, o, images, false);
