// Edits the app can make to a page, written to give the same JSON the website's
// editor produces (setLineText, cascadeWrap, placeBlock, tableOp, addPage…).

import 'dart:math' as math;

import 'minutes_templates.dart';
import 'office_doc.dart';
import 'page_layout.dart';

const String kDefaultInk = '#0f241a';

/// Sets one typed line (empty text removes it). Keeps the line's colour, size and bold.
void setLineText(Map<String, dynamic> page, int idx, String text, {String? color}) {
  final lines = pageLines(page);
  if (text.trim().isEmpty) {
    lines.remove('$idx');
    return;
  }
  final prev = lines['$idx'];
  final ln = <String, dynamic>{'t': text, 'c': color ?? (prev is Map ? prev['c'] : null) ?? kDefaultInk};
  if (prev is Map && prev['s'] != null) ln['s'] = prev['s'];
  if (prev is Map && prev['b'] == true) ln['b'] = true;
  lines['$idx'] = ln;
}

/// Types [text] on line [idx]; text that doesn't fit flows onto the next lines,
/// pushing what is there along (the website's cascadeWrap). Returns false if
/// some text had to be cut at the bottom of the page.
bool typeOnLine(Map<String, dynamic> page, String kind, int idx, String text) {
  final g = LineGeom.of(kind);
  final lines = pageLines(page);
  setLineText(page, idx, text);
  for (var i = idx; i < g.ys.length; i++) {
    final ln = lines['$i'];
    if (ln is! Map) break;
    final size = g.sizeOf(ln), bold = g.boldOf(ln);
    final t = strOf(ln['t']);
    if (measure(t, size, bold) <= g.maxTextW) break;
    final parts = splitToFit(t, g.maxTextW, size, bold);
    ln['t'] = parts[0];
    if (i == g.ys.length - 1) return false; // last line on the page: nowhere to wrap to
    final next = lines['${i + 1}'];
    final nextText = next is Map ? strOf(next['t']) : '';
    setLineText(page, i + 1, parts[1] + (nextText.isNotEmpty ? ' $nextText' : ''), color: strOf(ln['c']).isEmpty ? null : strOf(ln['c']));
  }
  return true;
}

/// Types [text] on line [idx] of page [pageIndex]. Text that doesn't fit goes onto the next
/// line; when that line already has writing, an empty line is put in first, so nothing
/// below is changed: it all moves down (onto the next or a new page when needed).
/// Returns the page and line the text ended on.
({int page, int line}) typeOnLineShifting(Map<String, dynamic> item, String kind, int pageIndex, int idx, String text) {
  final g = LineGeom.of(kind);
  final count = g.ys.length;
  var p = pageIndex, i = idx;
  setLineText(itemPages(item)[p], i, text);
  while (true) {
    final ln = pageLines(itemPages(item)[p])['$i'];
    if (ln is! Map) break;
    final size = g.sizeOf(ln), bold = g.boldOf(ln);
    final t = strOf(ln['t']);
    if (measure(t, size, bold) <= g.maxTextW) break;
    final parts = splitToFit(t, g.maxTextW, size, bold);
    ln['t'] = parts[0];
    final color = strOf(ln['c']).isEmpty ? null : strOf(ln['c']);
    // where the rest goes: the next line, or the top of the next page
    var np = p, ni = i + 1;
    if (ni >= count) {
      np = p + 1;
      ni = 0;
      final pages = itemPages(item);
      if (np >= pages.length || pageMeeting(pages[np]) != pageMeeting(pages[p])) np = _insertPageAfter(item, p);
    }
    final next = pageLines(itemPages(item)[np])['$ni'];
    if (next is Map && strOf(next['t']).trim().isNotEmpty) insertBlankLine(item, kind, np, ni);
    setLineText(itemPages(item)[np], ni, parts[1], color: color);
    p = np;
    i = ni;
  }
  return (page: p, line: i);
}

/* ---------------- pages ---------------- */

int pageMeeting(Map p) => numOr(p['meeting'], 0).toInt();

String _meetingLabel(Map item, int m) {
  final meetings = listOf(item['meetings']);
  final info = m < meetings.length && meetings[m] is Map ? meetings[m] as Map : const {};
  final name = strOf(info['name']).isEmpty ? 'Earlier meeting' : strOf(info['name']);
  return name + (strOf(info['date']).isNotEmpty ? ' · ${strOf(info['date'])}' : '');
}

/// Marks the first page of each earlier meeting so it shows a "Previous meeting" banner.
void relabelMeetings(Map<String, dynamic> item) {
  if (item['kind'] != 'minutes') return;
  var last = -1;
  for (final p in itemPages(item)) {
    final m = pageMeeting(p);
    if (m > 0 && m != last) {
      p['meetingLabel'] = _meetingLabel(item, m);
    } else {
      p.remove('meetingLabel');
    }
    last = m;
  }
}

/// Adds a page like the website: inside the same meeting in a meeting series,
/// otherwise at the end. Returns the new page's index.
int addPage(Map<String, dynamic> item, int fromIndex) {
  final pages = item['pages'] as List;
  itemPages(item);
  if (listOf(item['meetings']).length > 1) {
    final m = pageMeeting(pages[fromIndex] as Map);
    var at = fromIndex + 1;
    while (at < pages.length && pageMeeting(pages[at] as Map) == m) {
      at++;
    }
    final np = newPage()..['meeting'] = m;
    pages.insert(at, np);
    relabelMeetings(item);
    return at;
  }
  pages.add(newPage());
  return pages.length - 1;
}

/// Inserts a page right after [index] (used when a new block doesn't fit).
int _insertPageAfter(Map<String, dynamic> item, int index) {
  final pages = item['pages'] as List;
  final np = newPage();
  final m = pageMeeting(pages[index] as Map);
  if (m != 0) np['meeting'] = m;
  pages.insert(index + 1, np);
  relabelMeetings(item);
  return index + 1;
}

/// Puts [objs] below everything already on page [pageIndex], moving to a new
/// page when they don't fit. Returns the page they went on.
int placeBlock(Map<String, dynamic> item, int pageIndex, List<Map<String, dynamic>> objs) {
  final kind = strOf(item['kind']);
  final pages = itemPages(item);
  var page = pages[pageIndex];
  final heights = objs.map((o) {
    o['y'] = 0.0;
    return bboxOf(o).height;
  }).toList();
  final total = heights.fold<double>(0, (a, h) => a + h + 12);
  var y = freeYOnPage(page, kind);
  if (y + math.min(total, kPageH - 120) > kPageH - 40) {
    pageIndex = _insertPageAfter(item, pageIndex);
    page = itemPages(item)[pageIndex];
    y = 50;
  }
  final list = page['objects'] as List;
  for (var i = 0; i < objs.length; i++) {
    objs[i]['y'] = y;
    list.add(objs[i]);
    y += heights[i] + 12;
  }
  return pageIndex;
}

/// A new text box in the style of the item: minutes use the template text style.
Map<String, dynamic> newTextBox(String kind, String text) {
  if (kind == 'minutes') return minutesTextBox(text)..remove('keep');
  final g = LineGeom.of(kind);
  final x = g.x0 - kTextPad;
  final o = <String, dynamic>{
    'id': newId('text'),
    'type': 'text',
    'x': x,
    'y': 0.0,
    'w': g.x1 - x,
    'h': 0,
    'text': text,
    'fontSize': kind == 'note' ? 18 : 16,
    'color': kDefaultInk,
    'bold': false,
  };
  o['h'] = textLayout(o).h;
  return o;
}

/// A photo sized like the website does when one is added.
Map<String, dynamic> newPhoto(String dataUrl, int width, int height) {
  final ratio = height / width;
  var w = math.min(math.min(520.0, kPageW - 80), width.toDouble());
  var h = w * ratio;
  if (h > 680) {
    h = 680;
    w = h / ratio;
  }
  return {'id': newId('img'), 'type': 'image', 'x': (kPageW - w) / 2, 'y': 0.0, 'w': w, 'h': h, 'src': dataUrl};
}

/// Saves edited text into a text box or list (empty text removes it, unless it is part of a template).
void setObjectText(Map<String, dynamic> page, Map<String, dynamic> obj, String raw) {
  final text = raw.replaceAll(RegExp(r'\n$'), '');
  if (text.trim().isEmpty) {
    if (obj['keep'] == true) {
      if (obj['type'] == 'text') {
        obj['text'] = '';
      } else {
        obj['items'] = <dynamic>[];
      }
    } else {
      removeObject(page, obj);
    }
    return;
  }
  if (obj['type'] == 'text') {
    obj['text'] = text;
  } else {
    obj['items'] = text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  }
  obj['h'] = math.max(textLayout(obj).h, numOr(obj['h'], 0));
}

void removeObject(Map<String, dynamic> page, Map<String, dynamic> obj) {
  (page['objects'] as List).remove(obj);
}

/* ---------------- tables ---------------- */

void setCell(Map<String, dynamic> t, int r, int c, String text) {
  final cells = t['cells'] as List;
  if (r >= cells.length) return;
  final row = cells[r] as List;
  while (row.length <= c) {
    row.add('');
  }
  row[c] = text.replaceAll(RegExp(r'\s+$'), '');
}

void addRowBelow(Map<String, dynamic> t, int r) {
  final cells = t['cells'] as List;
  final rowH = t['rowH'] as List;
  final cols = listOf(t['colW']).length;
  final at = r + 1;
  cells.insert(at, List<String>.filled(cols, '', growable: true));
  rowH.insert(math.min(at, rowH.length), rowH.isEmpty ? 30 : rowH[math.min(r, rowH.length - 1)] ?? 30);
}

/// Returns false when it is the only row (delete the table instead).
bool deleteRow(Map<String, dynamic> t, int r) {
  final cells = t['cells'] as List;
  if (cells.length <= 1) return false;
  cells.removeAt(r);
  final rowH = t['rowH'] as List;
  if (r < rowH.length) rowH.removeAt(r);
  return true;
}

/// A label for a table cell when editing it: the column heading, or the label to its left.
String cellLabel(Map<String, dynamic> t, int r, int c) {
  final cells = tableCells(t);
  if (t['header'] == true && r > 0 && c < cells[0].length && cells[0][c].trim().isNotEmpty) return cells[0][c];
  final labels = listOf(t['labelCols']).map((v) => numOr(v, -1).toInt()).toSet();
  if (c > 0 && labels.contains(c - 1) && cells[r][c - 1].trim().isNotEmpty) return cells[r][c - 1];
  return 'Row ${r + 1}, column ${c + 1}';
}

/* ---------------- empty lines and copying ---------------- */

/// Puts an empty line at [idx] on page [pageIndex]: that line and the ones below move
/// down one. A written line pushed off the bottom goes to the top of the next page,
/// which moves down in turn; when there is no next page, a new one is added.
/// Returns false if the page doesn't exist.
bool insertBlankLine(Map<String, dynamic> item, String kind, int pageIndex, int idx) {
  final pages = itemPages(item);
  if (pageIndex < 0 || pageIndex >= pages.length) return false;
  final count = LineGeom.of(kind).ys.length;
  final lines = pageLines(pages[pageIndex]);
  final moved = <String, dynamic>{};
  Object? overflow;
  lines.forEach((k, v) {
    final i = int.tryParse(k);
    if (i == null || i < idx) {
      moved[k] = v;
    } else if (i + 1 < count) {
      moved['${i + 1}'] = v;
    } else {
      overflow = v;
    }
  });
  lines
    ..clear()
    ..addAll(moved);
  final carried = overflow;
  if (carried is Map && strOf(carried['t']).trim().isNotEmpty) {
    var next = pageIndex + 1;
    if (next >= itemPages(item).length || pageMeeting(itemPages(item)[next]) != pageMeeting(itemPages(item)[pageIndex])) {
      next = _insertPageAfter(item, pageIndex);
    }
    insertBlankLine(item, kind, next, 0);
    pageLines(itemPages(item)[next])['0'] = carried;
  }
  return true;
}

/// Everything written in [item] as plain text, in page order: the ruled lines (with
/// the empty lines between them), then text boxes, lists and tables. For "Copy all".
String itemPlainText(Map<String, dynamic> item) {
  final out = <String>[];
  for (final page in itemPages(item)) {
    final block = <String>[];
    final lines = pageLines(page);
    final idx = lines.keys.map(int.tryParse).whereType<int>().toList()..sort();
    if (idx.isNotEmpty) {
      for (var i = idx.first; i <= idx.last; i++) {
        final l = lines['$i'];
        block.add(l is Map ? strOf(l['t']) : '');
      }
    }
    for (final o in pageObjects(page)) {
      if (strOf(o['text']).isNotEmpty) block.add(strOf(o['text']));
      final items = listOf(o['items']).map(strOf).toList();
      for (var i = 0; i < items.length; i++) {
        if (items[i].isNotEmpty) block.add(o['ordered'] == true ? '${i + 1}. ${items[i]}' : '• ${items[i]}');
      }
      for (final row in listOf(o['cells'])) {
        final cells = listOf(row).map(strOf).toList();
        if (cells.any((c) => c.isNotEmpty)) block.add(cells.join('\t'));
      }
    }
    if (block.isNotEmpty) out.add(block.join('\n'));
  }
  return out.join('\n\n');
}

/// Adds [objs] after everything in the current meeting (page [fromPage] onwards), one below
/// the other, starting new pages as needed; a heading marked `keepNext` stays with what
/// follows it. Returns the page the last one went on.
int flowBlocks(Map<String, dynamic> item, int fromPage, List<Map<String, dynamic>> objs) {
  final kind = strOf(item['kind']);
  var pageIndex = fromPage;
  var y = freeYOnPage(itemPages(item)[pageIndex], kind);
  final hs = [for (final o in objs) (o..['y'] = 0.0, bboxOf(o).height).$2];
  for (var i = 0; i < objs.length; i++) {
    final o = objs[i];
    final keepNext = o['keepNext'] == true;
    final need = hs[i] + (keepNext && i + 1 < objs.length ? 6 + math.min(hs[i + 1], 120) : 0);
    if (y + need > kPageH - 40 && y > 60) {
      pageIndex = _insertPageAfter(item, pageIndex);
      y = 34;
    }
    o['y'] = y;
    (itemPages(item)[pageIndex]['objects'] as List).add(o);
    y += hs[i] + (keepNext ? 6 : (o['tight'] == true ? 2 : 14));
    o.remove('keepNext');
    o.remove('tight');
  }
  return pageIndex;
}

/// The last page of the meeting being written (earlier meetings of a series come after it).
int lastPageOfCurrentMeeting(Map<String, dynamic> item) {
  final pages = itemPages(item);
  var last = 0;
  for (var i = 0; i < pages.length; i++) {
    if (pageMeeting(pages[i]) == 0) last = i;
  }
  return last;
}

/* ---------------- several lines at once ---------------- */

/// The text of lines [from]..[to] on [page], one per line (empty lines kept).
String linesText(Map<String, dynamic> page, int from, int to) =>
    [for (var i = from; i <= to; i++) pageLines(page)['$i'] is Map ? strOf((pageLines(page)['$i'] as Map)['t']) : ''].join('\n');

/// Moves lines [from]..[to] together one line up ([delta] -1) or down (+1) on [page]; the line
/// they pass goes to the other side. False at the top or bottom of the page.
bool moveLineBlock(Map<String, dynamic> page, String kind, int from, int to, int delta) {
  final count = LineGeom.of(kind).ys.length;
  if (delta == 0 || from + delta < 0 || to + delta >= count) return false;
  final lines = pageLines(page);
  Object? at(int i) => lines['$i'];
  final block = [for (var i = from; i <= to; i++) at(i)];
  final passed = delta < 0 ? at(from - 1) : at(to + 1);
  void put(int i, Object? v) => v is Map ? lines['$i'] = v : lines.remove('$i');
  for (var k = 0; k < block.length; k++) {
    put(from + delta + k, block[k]);
  }
  put(delta < 0 ? to : from, passed);
  return true;
}

/// Removes lines [from]..[to] on [page]; the lines below move up to close the gap.
void deleteLineBlock(Map<String, dynamic> page, String kind, int from, int to) {
  final count = LineGeom.of(kind).ys.length;
  final lines = pageLines(page);
  final n = to - from + 1;
  for (var i = from; i < count; i++) {
    final src = lines['${i + n}'];
    if (src is Map) {
      lines['$i'] = src;
    } else {
      lines.remove('$i');
    }
  }
}

/// Puts the lines of [text] in at line [idx] of page [pageIndex]: the lines there move down
/// (onto the next or a new page when needed), long lines wrap onto the next line, and empty
/// lines are kept. Returns where the pasted lines start and end.
({int page, int from, int endPage, int to}) pasteLines(Map<String, dynamic> item, String kind, int pageIndex, int idx, String text) {
  final count = LineGeom.of(kind).ys.length;
  final rows = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').replaceAll('\t', '  ').split('\n');
  while (rows.length > 1 && rows.last.trim().isEmpty) {
    rows.removeLast();
  }
  var p = pageIndex, i = idx;
  var endP = p, endI = i;
  for (final row in rows) {
    if (i >= count) {
      final pages = itemPages(item);
      p = (p + 1 >= pages.length || pageMeeting(pages[p + 1]) != pageMeeting(pages[p])) ? _insertPageAfter(item, p) : p + 1;
      i = 0;
    }
    insertBlankLine(item, kind, p, i);
    final end = row.trim().isEmpty ? (page: p, line: i) : typeOnLineShifting(item, kind, p, i, row.trimRight());
    endP = end.page;
    endI = end.line;
    p = end.page;
    i = end.line + 1;
  }
  return (page: pageIndex, from: idx, endPage: endP, to: endI);
}

/// The list marks the app writes at the start of a line: "• " for points, "1. " for numbers.
final _bulletMark = RegExp(r'^\s*[•\-\*–]\s+');
final _numberMark = RegExp(r'^\s*\d{1,3}[.)]\s+');

/// [text] without a point or number at the start.
String stripListMark(String text) => text.replaceFirst(_bulletMark, '').replaceFirst(_numberMark, '');

/// Turns the written lines [from]..[to] on page [pageIndex] into points ([numbered] false) or
/// a numbered list; when they all already are, they go back to plain lines. Empty lines are
/// left as they are. A line that gets too long wraps onto the next line (the lines below move
/// down). Returns the last line of the block afterwards.
int setLinesList(Map<String, dynamic> item, String kind, int pageIndex, int from, int to, {required bool numbered}) {
  final page = itemPages(item)[pageIndex];
  String textAt(int i) => pageLines(page)['$i'] is Map ? strOf((pageLines(page)['$i'] as Map)['t']) : '';
  final written = [
    for (var i = from; i <= to; i++)
      if (textAt(i).trim().isNotEmpty) i,
  ];
  if (written.isEmpty) return to;
  final mark = numbered ? _numberMark : _bulletMark;
  final undo = written.every((i) => mark.hasMatch(textAt(i)));
  final texts = <int, String>{};
  var n = 0;
  for (final i in written) {
    final plain = stripListMark(textAt(i));
    n++;
    texts[i] = undo ? plain : (numbered ? '$n. $plain' : '• $plain');
  }
  // bottom-up, so a line that wraps only moves the lines below it
  var extra = 0;
  for (final i in written.reversed) {
    final end = typeOnLineShifting(item, kind, pageIndex, i, texts[i]!);
    if (end.page == pageIndex) extra += end.line - i;
  }
  return math.min(to + extra, LineGeom.of(kind).ys.length - 1);
}

/// The first and last written lines on [page], or null when nothing is written on the lines.
({int from, int to})? writtenRange(Map<String, dynamic> page) {
  final idx = pageLines(
    page,
  ).entries.where((e) => e.value is Map && strOf((e.value as Map)['t']).trim().isNotEmpty).map((e) => int.tryParse(e.key)).whereType<int>().toList()..sort();
  return idx.isEmpty ? null : (from: idx.first, to: idx.last);
}
