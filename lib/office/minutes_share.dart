// What "Finish meeting & share" needs from a minutes item: attendees with
// emails, action items with owner and due date, and a plain-text copy for
// Nestiy Support. Ported from collectMinutes() / parseDue() / writeBackEmails()
// in the website's assets/js/workplace.js, so both give the same results.

import 'package:intl/intl.dart';

import 'office_doc.dart';
import 'page_edits.dart' show pageMeeting;
import 'page_layout.dart';

final emailRe = RegExp(r'''[^\s@<>()[\],;:"]+@[^\s@<>()[\],;:"]+\.[a-z]{2,}''', caseSensitive: false);

class Attendee {
  Attendee(this.name, this.email);
  final String name;
  String email;
}

class MinutesTask {
  MinutesTask({required this.text, required this.owner, required this.dueText, required this.status, required this.tableId, required this.row});
  final String text, dueText, status, tableId;
  final int row;
  String owner;
  String email = '';

  /// YYYY-MM-DD, or '' if the due date couldn't be read.
  String due = '';

  /// Key of this task's Nestiy Support report in `item['supportReports']` (same as the website).
  String get key => '$tableId:$row';
}

class MinutesShareData {
  MinutesShareData(this.title, this.meetingDate, this.attendees, this.tasks, this.context);
  final String title, meetingDate, context;
  final List<Attendee> attendees;
  final List<MinutesTask> tasks;
}

int _col(List<String> head, RegExp re) {
  for (var i = 0; i < head.length; i++) {
    if (re.hasMatch(head[i].trim())) return i;
  }
  return -1;
}

/// The current meeting's objects, top to bottom (earlier meetings are history).
List<Map<String, dynamic>> _meetingObjects(Map<String, dynamic> item) => [
  for (final p in itemPages(item).where((p) => pageMeeting(p) == 0))
    ...(pageObjects(p)..sort((a, b) => bboxOf(a).top.compareTo(bboxOf(b).top))),
];

MinutesShareData collectMinutes(Map<String, dynamic> item) {
  final attendees = <Attendee>[];
  final tasks = <MinutesTask>[];
  final lines = <String>[];
  var meetingDate = '';
  final seen = <String>{};
  for (final o in _meetingObjects(item)) {
    if (o['type'] == 'text' && strOf(o['text']).isNotEmpty) lines.add(o['bg'] != null ? '\n## ${o['text']}' : strOf(o['text']));
    if (o['type'] != 'table') continue;
    final cells = tableCells(o);
    final labels = listOf(o['labelCols']).map((v) => numOr(v, -1).toInt()).toList();
    if (labels.isNotEmpty) {
      for (final row in cells) {
        for (final lc in labels) {
          if (lc >= row.length || row[lc].isEmpty) continue;
          final value = lc + 1 < row.length ? row[lc + 1] : '';
          lines.add('${row[lc]}: $value');
          if (meetingDate.isEmpty && row[lc].trim().toLowerCase() == 'date' && value.isNotEmpty) meetingDate = value;
        }
      }
      continue;
    }
    final header = o['header'] == true;
    final head = header && cells.isNotEmpty ? cells.first : <String>[];
    for (var r = 0; r < cells.length; r++) {
      final row = cells[r];
      if (row.any((v) => v.isNotEmpty)) lines.add(row.join(' | '));
      if (!header || r == 0) continue;
      String at(int i) => i >= 0 && i < row.length ? row[i] : '';
      final iName = _col(head, RegExp(r'^(name|team member)$', caseSensitive: false));
      final iEmail = _col(head, RegExp(r'e-?mail', caseSensitive: false));
      if (iName > -1 && at(iName).trim().isNotEmpty) {
        final em = emailRe.firstMatch(at(iEmail))?.group(0)?.toLowerCase() ?? '';
        final key = at(iName).trim().toLowerCase();
        if (seen.add(key)) {
          attendees.add(Attendee(at(iName).trim(), em));
        } else if (em.isNotEmpty) {
          for (final a in attendees) {
            if (a.name.toLowerCase() == key && a.email.isEmpty) a.email = em;
          }
        }
      }
      final iTask = _col(head, RegExp(r'^(action|next step|task)', caseSensitive: false));
      if (iTask > -1 && at(iTask).trim().isNotEmpty) {
        tasks.add(
          MinutesTask(
            text: at(iTask).trim(),
            owner: at(_col(head, RegExp(r'^owner', caseSensitive: false))).trim(),
            dueText: at(_col(head, RegExp(r'^due', caseSensitive: false))).trim(),
            status: at(_col(head, RegExp(r'^status', caseSensitive: false))),
            tableId: strOf(o['id']),
            row: r,
          ),
        );
      }
    }
  }
  for (final t in tasks) {
    t.email = emailFor(t.owner, attendees);
  }
  final refYmd = meetingDate.isNotEmpty ? parseDue(meetingDate) : '';
  final ref = refYmd.isNotEmpty ? DateTime.parse(refYmd) : DateTime.now();
  for (final t in tasks) {
    t.due = parseDue(t.dueText, ref);
  }
  final context = lines.join('\n');
  return MinutesShareData(strOf(item['name']), meetingDate, attendees, tasks, context.length > 14000 ? context.substring(0, 14000) : context);
}

/// An owner's email: typed in the owner cell, or the attendee with that name (full, then first name).
String emailFor(String owner, List<Attendee> attendees) {
  final direct = emailRe.firstMatch(owner);
  if (direct != null) return direct.group(0)!.toLowerCase();
  final o = owner.toLowerCase().trim();
  if (o.isEmpty) return '';
  for (final a in attendees) {
    if (a.email.isNotEmpty && a.name.toLowerCase() == o) return a.email;
  }
  final first = o.split(RegExp(r'\s+')).first;
  for (final a in attendees) {
    if (a.email.isNotEmpty && a.name.toLowerCase().split(RegExp(r'\s+')).first == first) return a.email;
  }
  return '';
}

const _months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// "17 Oct", "Oct 17", "17/10", "17/10/2026", "2026-10-17", "Fri, 17 October 2026", "tomorrow", "next Friday".
String parseDue(String text, [DateTime? ref]) {
  var t = text.trim().toLowerCase().replaceFirst(RegExp(r'^(mon|tue|wed|thu|fri|sat|sun)[a-z]*,\s*(?=\S*\d|[a-z]{3,}\s+\d)'), '');
  if (t.isEmpty) return '';
  ref ??= DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  DateTime? d;
  RegExpMatch? m;
  if (t == 'today') {
    d = today;
  } else if (t == 'tomorrow') {
    d = today.add(const Duration(days: 1));
  } else if ((m = RegExp(r'^(?:next\s+)?(mon|tue|wed|thu|fri|sat|sun)[a-z]*$').firstMatch(t)) != null) {
    final target = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'].indexOf(m!.group(1)!) + 1; // DateTime.monday = 1
    var add = (target - today.weekday + 7) % 7;
    if (add == 0) add = 7;
    d = today.add(Duration(days: add));
  } else if ((m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(t)) != null) {
    d = DateTime(int.parse(m!.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
  } else if ((m = RegExp(r'^(\d{1,2})[/.\-](\d{1,2})(?:[/.\-](\d{2,4}))?$').firstMatch(t)) != null) {
    final y = m!.group(3) == null ? ref.year : (int.parse(m.group(3)!) < 100 ? 2000 + int.parse(m.group(3)!) : int.parse(m.group(3)!));
    d = DateTime(y, int.parse(m.group(2)!), int.parse(m.group(1)!)); // day / month (SG, UK, AU)
  } else if ((m = RegExp(r'^(\d{1,2})(?:st|nd|rd|th)?\s+([a-z]{3,})\.?,?\s*(\d{4})?$').firstMatch(t)) != null &&
      _months.contains(m!.group(2)!.substring(0, 3))) {
    d = DateTime(m.group(3) != null ? int.parse(m.group(3)!) : ref.year, _months.indexOf(m.group(2)!.substring(0, 3)) + 1, int.parse(m.group(1)!));
  } else if ((m = RegExp(r'^([a-z]{3,})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s*(\d{4})?$').firstMatch(t)) != null &&
      _months.contains(m!.group(1)!.substring(0, 3))) {
    d = DateTime(m.group(3) != null ? int.parse(m.group(3)!) : ref.year, _months.indexOf(m.group(1)!.substring(0, 3)) + 1, int.parse(m.group(2)!));
  }
  if (d == null) return '';
  // A date without a year that is already well in the past most likely means next year.
  if (!RegExp(r'\d{4}').hasMatch(t) && d.isBefore(DateTime(ref.year, ref.month - 2, ref.day))) d = DateTime(d.year + 1, d.month, d.day);
  return ymd(d);
}

/// Saves emails typed on the share screen into the attendee tables. Returns true if anything changed.
bool writeBackEmails(Map<String, dynamic> item, List<Attendee> list) {
  var changed = false;
  for (final page in itemPages(item)) {
    for (final o in pageObjects(page)) {
      if (o['type'] != 'table' || o['header'] != true) continue;
      final cells = o['cells'] as List;
      if (cells.isEmpty) continue;
      final head = (cells.first as List).map(strOf).toList();
      final iName = _col(head, RegExp(r'^(name|team member)$', caseSensitive: false));
      final iEmail = _col(head, RegExp(r'e-?mail', caseSensitive: false));
      if (iName < 0 || iEmail < 0) continue;
      for (var r = 1; r < cells.length; r++) {
        final row = cells[r] as List;
        if (iName >= row.length) continue;
        final name = strOf(row[iName]).trim().toLowerCase();
        for (final a in list) {
          if (a.name.isNotEmpty && a.name.toLowerCase() == name && emailRe.hasMatch(a.email) && (iEmail >= row.length || row[iEmail] != a.email)) {
            while (row.length <= iEmail) {
              row.add('');
            }
            row[iEmail] = a.email;
            changed = true;
          }
        }
      }
    }
  }
  return changed;
}

/// When the current meeting in [item] took place, from its "Date" and "Time" cells (as the
/// templates write them: "Thu, 16 October 2026" and "9:30 AM"). Null if the date can't be read.
DateTime? meetingWhen(Map<String, dynamic> item) {
  var date = '', time = '';
  for (final o in _meetingObjects(item)) {
    if (o['type'] != 'table') continue;
    final labels = listOf(o['labelCols']).map((v) => numOr(v, -1).toInt()).toList();
    for (final row in tableCells(o)) {
      for (final lc in labels) {
        if (lc + 1 >= row.length) continue;
        final label = row[lc].trim().toLowerCase();
        final value = row[lc + 1].trim();
        if (value.isEmpty) continue;
        if (date.isEmpty && label == 'date') date = value;
        if (time.isEmpty && (label == 'time' || label == 'start time')) time = value;
      }
    }
  }
  if (date.isEmpty) return null;
  DateTime? day;
  for (final f in ['EEE, d MMMM y', 'EEEE, d MMMM y', 'd MMMM y', 'd MMM y', 'EEE d MMM y', 'yyyy-MM-dd', 'd/M/y']) {
    try {
      day = DateFormat(f).parseLoose(date);
      break;
    } catch (_) {}
  }
  day ??= DateTime.tryParse(date);
  if (day == null) return null;
  final t = RegExp(r'(\d{1,2})[:.](\d{2})\s*([ap]\.?m\.?)?', caseSensitive: false).firstMatch(time);
  if (t == null) return DateTime(day.year, day.month, day.day);
  var h = int.parse(t.group(1)!);
  final m = int.parse(t.group(2)!);
  final ap = (t.group(3) ?? '').toLowerCase();
  if (ap.startsWith('p') && h < 12) h += 12;
  if (ap.startsWith('a') && h == 12) h = 0;
  return DateTime(day.year, day.month, day.day, h, m);
}
