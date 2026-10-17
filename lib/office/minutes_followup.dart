// "Continue from an earlier meeting": a follow-up meeting that copies the
// attendees, meeting details, open action items, pending decisions, open risks
// and requests from the previous minutes, and keeps the previous file (with its
// own history) attached below, so a meeting series stays in one file.
// Ported from readMeeting() / fillFromPrevious() / attachPrevious() in the
// website's assets/js/workplace.js, so both make the same file.

import 'package:intl/intl.dart';

import 'minutes_share.dart' show parseDue;
import 'office_doc.dart';
import 'page_edits.dart' show pageMeeting, relabelMeetings;
import 'page_layout.dart';

/// A table from the previous meeting: its section, headings (lower case) and rows.
class PrevTable {
  PrevTable(this.section, this.head, this.rows);
  final String section;
  final List<String> head; // lower case
  final List<List<String>> rows;
}

class PrevMeeting {
  final Map<String, String> meta = {}, next = {};
  final List<PrevTable> tables = [];
}

/// Values from the latest meeting of a minutes file, grouped by section.
PrevMeeting readMeeting(Map<String, dynamic> item) {
  final out = PrevMeeting();
  var section = '';
  for (final page in itemPages(item).where((p) => pageMeeting(p) == 0)) {
    final objs = pageObjects(page)..sort((a, b) => bboxOf(a).top.compareTo(bboxOf(b).top));
    for (final o in objs) {
      if (o['type'] == 'text' && o['bg'] != null) {
        section = strOf(o['text']).trim().toLowerCase();
        continue;
      }
      if (o['type'] != 'table') continue;
      final cells = tableCells(o);
      final labels = listOf(o['labelCols']).map((v) => numOr(v, -1).toInt()).toList();
      if (labels.isNotEmpty) {
        final target = RegExp('next meeting|follow-up').hasMatch(section) ? out.next : (section.isEmpty ? out.meta : null);
        if (target == null) continue;
        for (final row in cells) {
          for (final lc in labels) {
            if (lc + 1 >= row.length) continue;
            final k = row[lc].trim().toLowerCase();
            if (k.isNotEmpty && row[lc + 1].isNotEmpty && !target.containsKey(k)) target[k] = row[lc + 1].trim();
          }
        }
        if (section.isEmpty && out.meta['next meeting'] != null) out.next['date'] ??= out.meta['next meeting']!;
        continue;
      }
      if (o['header'] == true && cells.isNotEmpty) {
        out.tables.add(PrevTable(section, cells.first.map((h) => h.trim().toLowerCase()).toList(), cells.skip(1).toList()));
      }
    }
  }
  return out;
}

final _doneRe = RegExp(r'^(completed?|done|closed|cancel+ed|approved|agreed|carried|defeated|withdrawn|rejected)\b', caseSensitive: false);

PrevTable? _findPrevTable(PrevMeeting prev, List<String> head, RegExp re) {
  final sig = head.join('|');
  for (final t in prev.tables) {
    if (t.head.join('|') == sig) return t;
  }
  for (final t in prev.tables) {
    if (t.head.any(re.hasMatch)) return t;
  }
  return null;
}

/// Fills table [t] (heading row kept) with [rows]; keeps at least one empty row for new entries.
void _setTableRows(Map<String, dynamic> t, List<List<String>> rows) {
  final cols = listOf(t['colW']).length;
  final cells = t['cells'] as List;
  final rowH = (t['rowH'] as List);
  final h = rowH.length > 1 ? rowH[1] : (rowH.isNotEmpty ? rowH[0] : 28);
  final body = [
    for (final r in rows) [for (var c = 0; c < cols; c++) c < r.length ? r[c] : ''],
  ];
  final blanks = (cells.length - 1 - body.length) < 1 ? 1 : cells.length - 1 - body.length;
  for (var b = 0; b < blanks; b++) {
    body.add(List<String>.filled(cols, '', growable: true));
  }
  if (cells.isNotEmpty && strOf((cells.first as List).first) == '#') {
    for (var i = 0; i < body.length; i++) {
      body[i][0] = '${i + 1}';
    }
  }
  t['cells'] = [cells.first, ...body];
  t['rowH'] = [rowH.isNotEmpty ? rowH.first : h, for (var i = 0; i < body.length; i++) h];
}

/// Copies the relevant topics from [prevItem] into new template objects. Returns open actions carried over.
int fillFromPrevious(List<Map<String, dynamic>> objs, Map<String, dynamic> prevItem) {
  final prev = readMeeting(prevItem);
  final prevTitle = strOf(prevItem['name']) + (minutesDateOf(prevItem).isNotEmpty ? ' (${minutesDateOf(prevItem)})' : '');
  final chair = prev.meta['chair / facilitator'] ?? prev.meta['chair'] ?? prev.meta['chairperson'] ?? prev.meta['facilitator'] ?? '';
  final skipMeta = RegExp(r'^(date|time|called to order|adjourned at|quorum present|overall status)$');
  var section = '';
  var carried = 0;
  for (final o in objs) {
    if (o['type'] == 'text') {
      if (o['bg'] != null) {
        section = strOf(o['text']).trim().toLowerCase();
      } else if (section == 'approval of previous minutes' && strOf(o['text']).isEmpty) {
        o['text'] = 'Minutes of $prevTitle — approved / amended: ';
      }
      continue;
    }
    if (o['type'] != 'table') continue;
    final cells = o['cells'] as List;
    final labels = listOf(o['labelCols']).map((v) => numOr(v, -1).toInt()).toList();
    if (labels.isNotEmpty) {
      if (section.isNotEmpty) continue; // only the meeting details at the top
      for (final row in cells.cast<List>()) {
        for (final lc in labels) {
          if (lc + 1 >= row.length) continue;
          final k = strOf(row[lc]).trim().toLowerCase();
          if (k.isNotEmpty && !skipMeta.hasMatch(k) && strOf(row[lc + 1]).isEmpty && prev.meta[k] != null) row[lc + 1] = prev.meta[k];
        }
      }
      continue;
    }
    if (o['header'] != true) continue;
    final head = (cells.first as List).map((h) => strOf(h).trim().toLowerCase()).toList();
    int col(RegExp re) => head.indexWhere(re.hasMatch);
    // previous rows re-mapped onto this table's columns by heading name
    List<List<String>> pick(PrevTable pt, List<int> cols) => [
      for (final r in pt.rows)
        if ([for (var i = 1; i < r.length; i++) r[i]].any((v) => v.trim().isNotEmpty) || (pt.head.first != '#' && r.isNotEmpty && r.first.trim().isNotEmpty))
          [
            for (var i = 0; i < head.length; i++)
              cols.contains(i) && pt.head.contains(head[i]) && pt.head.indexOf(head[i]) < r.length ? r[pt.head.indexOf(head[i])] : '',
          ],
    ];
    final all = [for (var i = 0; i < head.length; i++) i];
    PrevTable? pt;
    if (col(RegExp(r'^attendance$')) > -1 && col(RegExp(r'^name$')) > -1) {
      // attendees / directors: the same people, attendance cleared
      pt = _findPrevTable(prev, head, RegExp(r'^name$'));
      if (pt != null) _setTableRows(o, pick(pt, all.where((i) => head[i] != 'attendance').toList()));
    } else if (col(RegExp(r'^team member$')) > -1) {
      pt = _findPrevTable(prev, head, RegExp(r'^team member$'));
      if (pt != null) _setTableRows(o, pick(pt, [col(RegExp(r'^team member$'))]));
    } else if (col(RegExp(r'^workstream$')) > -1) {
      pt = _findPrevTable(prev, head, RegExp(r'^workstream$'));
      if (pt != null) _setTableRows(o, pick(pt, [col(RegExp(r'^workstream$')), col(RegExp(r'^owner$')), col(RegExp(r'^status$'))]));
    } else if (col(RegExp(r'^risk')) > -1 || col(RegExp(r'^request')) > -1) {
      // risks and client requests stay open
      pt = _findPrevTable(prev, head, RegExp(r'^(risk|request)'));
      if (pt != null) _setTableRows(o, pick(pt, all));
    } else if (col(RegExp(r'^(action|next step)')) > -1) {
      // open action items carry over
      pt = _findPrevTable(prev, head, RegExp(r'^(action|next step)'));
      final st = col(RegExp(r'^status$'));
      if (pt != null) {
        final rows = pick(pt, all).where((r) => st < 0 || !_doneRe.hasMatch(r[st].trim())).toList();
        _setTableRows(o, rows);
        carried += rows.length;
      }
    } else if (col(RegExp(r'^decision$')) > -1) {
      // decisions still pending
      pt = _findPrevTable(prev, head, RegExp(r'^decision$'));
      final oc = col(RegExp(r'^outcome$'));
      if (pt != null && oc > -1) {
        _setTableRows(o, pick(pt, all).where((r) => RegExp(r'^(under review|deferred|pending|tabled)', caseSensitive: false).hasMatch(r[oc].trim())).toList());
      }
    } else if (col(RegExp(r'^motion')) > -1) {
      // deferred motions
      pt = _findPrevTable(prev, head, RegExp(r'^motion'));
      final res = col(RegExp(r'^result$'));
      if (pt != null && res > -1) {
        _setTableRows(o, pick(pt, all).where((r) => RegExp(r'^(deferred|tabled)', caseSensitive: false).hasMatch(r[res].trim())).toList());
      }
    } else if (col(RegExp(r'^agenda item$')) > -1 && cells.length > 1) {
      // the agenda opens with a review of the last meeting
      final row = List<String>.filled(head.length, '', growable: true);
      row[col(RegExp(r'^agenda item$'))] = 'Review of previous minutes and open actions';
      if (col(RegExp(r'^presenter$')) > -1) row[col(RegExp(r'^presenter$'))] = chair;
      if (head.first == '#') row[0] = '1';
      cells[1] = row;
    }
  }
  return carried;
}

/// The new meeting on top, the previous file (with its own history) below.
void attachPrevious(Map<String, dynamic> item, Map<String, dynamic> prevItem, Map<String, dynamic> newInfo) {
  final older = [
    for (final p in itemPages(prevItem))
      (Map<String, dynamic>.from(p)
        ..['objects'] = [for (final o in pageObjects(p)) _deepCopy(o)]
        ..['lines'] = _deepCopy(pageLines(p))
        ..['meeting'] = pageMeeting(p) + 1
        ..remove('meetingLabel')),
  ];
  final prevMeetings = listOf(prevItem['meetings']).isNotEmpty
      ? listOf(prevItem['meetings'])
      : [
          {'name': strOf(prevItem['name']), 'date': minutesDateOf(prevItem)},
        ];
  item['meetings'] = [newInfo, ...prevMeetings];
  item['pages'] = [...itemPages(item), ...older];
  item['seriesOf'] = prevItem['seriesOf'] ?? prevItem['id'];
  relabelMeetings(item);
}

dynamic _deepCopy(dynamic v) {
  if (v is Map) return {for (final e in v.entries) e.key.toString(): _deepCopy(e.value)};
  if (v is List) return [for (final x in v) _deepCopy(x)];
  return v;
}

String minutesDateOf(Map<String, dynamic> item) {
  final meta = readMeeting(item).meta;
  return meta['date'] ?? meta['called to order'] ?? '';
}

/// "Weekly sync — 05 Oct" -> "Weekly sync — 12 Oct".
String followUpName(String prevName, DateTime date) {
  var base = prevName.replaceFirst(RegExp(r'\s+[—\-–]\s+[^—\-–]+$'), '').trim();
  if (base.isEmpty) base = 'Meeting';
  return '$base — ${DateFormat('dd MMM').format(date)}';
}

/// When the previous minutes said the next meeting is (date and time), if they did.
DateTime? nextMeetingOf(Map<String, dynamic> prevItem, DateTime fallback) {
  final next = readMeeting(prevItem).next;
  final d = parseDue(next['date'] ?? '');
  if (d.isEmpty) return null;
  final day = DateTime.parse(d);
  final m = RegExp(r'^(\d{1,2})[:.](\d{2})\s*([ap]\.?m\.?)?', caseSensitive: false).firstMatch((next['time'] ?? '').trim());
  if (m == null) return DateTime(day.year, day.month, day.day, fallback.hour, fallback.minute);
  var h = int.parse(m.group(1)!);
  final ap = m.group(3);
  if (ap != null) {
    final pm = ap.toLowerCase().startsWith('p');
    if (h == 12) {
      h = pm ? 12 : 0;
    } else if (pm) {
      h += 12;
    }
  }
  return DateTime(day.year, day.month, day.day, h, int.parse(m.group(2)!));
}

/// Minutes items in an Office to continue from, latest first.
List<Map<String, dynamic>> minutesForFollowUp(List<Map<String, dynamic>> items) =>
    items.where((i) => i['kind'] == 'minutes').toList()..sort((a, b) => numOr(b['updatedAt'], 0).compareTo(numOr(a['updatedAt'], 0)));
