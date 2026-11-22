// Meeting-minutes templates, ported from MINUTES_TEMPLATES in the website's
// assets/js/workplace.js, so minutes started in the app look the same online.

import 'package:intl/intl.dart';

import '../models/user.dart';
import 'minutes_followup.dart';
import 'office_doc.dart';
import 'page_layout.dart';

Map<String, dynamic> newTable(
  double x,
  double y,
  double w,
  int rows,
  int cols, {
  List<double>? widths,
  bool header = true,
  double rowH = 30,
  List<int> labelCols = const [],
  double fontSize = 13,
}) {
  final fr = widths != null && widths.length == cols ? widths : null;
  final frSum = fr == null ? cols.toDouble() : fr.reduce((a, b) => a + b);
  return {
    'id': newId('table'),
    'type': 'table',
    'x': x,
    'y': y,
    'colW': [for (var c = 0; c < cols; c++) w * (fr == null ? 1 : fr[c]) / frSum],
    'rowH': [for (var r = 0; r < rows; r++) rowH],
    'cells': [
      for (var r = 0; r < rows; r++) [for (var c = 0; c < cols; c++) ''],
    ],
    'header': header,
    'labelCols': labelCols,
    'fontSize': fontSize,
    'color': '#0f241a',
    'stroke': '#a9cdb8',
    'headerFill': '#E2F2E8',
  };
}

Map<String, dynamic> _text(String text, {double? w, double h = 0, double size = 13, String color = '#0f241a', bool bold = false, String? bg}) => {
  'id': newId('text'),
  'type': 'text',
  'x': kMarginX,
  'y': 0.0,
  'w': w ?? kContentW,
  'h': h,
  'text': text,
  'fontSize': size,
  'color': color,
  'bold': bold,
  'keep': true,
  'bg': ?bg,
};

/// A text box for the app's "Add text" in meeting minutes (same style as the template text).
Map<String, dynamic> minutesTextBox(String text) => _text(text);

Map<String, dynamic> _title(String t) => _text(t, size: 26, bold: true, color: '#0C3A2B')..['tight'] = true;
Map<String, dynamic> _sub(String t) => _text(t, size: 14, color: '#5C7568');
Map<String, dynamic> _section(String t) => _text(t, size: 14, bold: true, color: '#0C3A2B', bg: '#E2F2E8')..['keepNext'] = true;

Map<String, dynamic> _table(List<String>? head, List<List<String>> rows, {List<double>? widths, double rowH = 28, List<int> labelCols = const []}) {
  final cols = head?.length ?? rows.first.length;
  final t = newTable(
    kMarginX,
    0,
    kContentW,
    rows.length + (head != null ? 1 : 0),
    cols,
    header: head != null,
    widths: widths,
    rowH: rowH,
    labelCols: labelCols,
  );
  final cells = t['cells'] as List;
  if (head != null) cells[0] = List<String>.from(head);
  for (var i = 0; i < rows.length; i++) {
    cells[i + (head != null ? 1 : 0)] = List<String>.from(rows[i]);
  }
  return t;
}

Map<String, dynamic> _meta(List<List<String>> pairs, {double rowH = 28}) {
  final rows = <List<String>>[];
  for (var i = 0; i < pairs.length; i += 2) {
    final a = pairs[i], b = i + 1 < pairs.length ? pairs[i + 1] : ['', ''];
    rows.add([a[0], a[1], b[0], b[1]]);
  }
  return _table(null, rows, widths: [1.1, 2, 1.1, 2], labelCols: [0, 2], rowH: rowH);
}

List<List<String>> _blanks(int n, int cols, {bool numbered = false}) => [
  for (var i = 0; i < n; i++) [for (var c = 0; c < cols; c++) numbered && c == 0 ? '${i + 1}' : ''],
];

Map<String, dynamic> _actions(int n) =>
    _table(['#', 'Action', 'Owner', 'Due date', 'Status'], _blanks(n, 5, numbered: true), widths: [0.4, 3.4, 1.4, 1.2, 1.2]);
Map<String, dynamic> _decisions(int n) => _table(['#', 'Decision', 'Agreed by', 'Outcome'], _blanks(n, 4, numbered: true), widths: [0.4, 3.6, 1.5, 1.3]);
Map<String, dynamic> _agenda(int n) => _table(['#', 'Agenda item', 'Presenter', 'Time'], _blanks(n, 4, numbered: true), widths: [0.4, 3.8, 1.5, 1]);
Map<String, dynamic> _attendees(int n) =>
    _table(['Name', 'Role / organisation', 'Email (optional)', 'Attendance'], _blanks(n, 4), widths: [1.8, 1.8, 2.4, 1.2]);
Map<String, dynamic> _motions(int n) => _table(
  ['#', 'Motion / resolution', 'Moved', 'Seconded', 'For', 'Against', 'Abstain', 'Result'],
  _blanks(n, 8, numbered: true),
  widths: [0.35, 2.4, 1.05, 1.15, 0.6, 0.92, 0.92, 0.95],
);

class MinutesTemplate {
  const MinutesTemplate(this.key, this.name, this.desc, this.build);
  final String key, name, desc;
  final List<Map<String, dynamic>> Function(String name, String date, String time) build;
}

final List<MinutesTemplate> kMinutesTemplates = [
  MinutesTemplate(
    'standard',
    'Standard meeting minutes',
    'Formal minutes: attendees, agenda, discussion, decisions, actions and sign-off.',
    (name, date, time) => [
      _title('Meeting Minutes'),
      _sub(name),
      _meta([
        ['Date', date],
        ['Time', time],
        ['Location', ''],
        ['Meeting type', ''],
        ['Chair / facilitator', ''],
        ['Minutes taken by', ''],
      ]),
      _section('Attendees'),
      _attendees(4),
      _section('Agenda'),
      _agenda(4),
      _section('Discussion & key points'),
      _text('', h: 110),
      _section('Decisions'),
      _decisions(3),
      _section('Action items'),
      _actions(4),
      _section('Next meeting'),
      _meta([
        ['Date', ''],
        ['Time', ''],
        ['Location', ''],
        ['Focus', ''],
      ]),
      _section('Approval'),
      _meta([
        ['Prepared by', ''],
        ['Date', ''],
        ['Approved by', ''],
        ['Signature', ''],
      ], rowH: 36),
    ],
  ),
  MinutesTemplate(
    'team',
    'Team weekly meeting',
    'Quick team sync: updates per person, blockers, discussion and actions.',
    (name, date, time) => [
      _title('Team Meeting Minutes'),
      _sub(name),
      _meta([
        ['Date', date],
        ['Time', time],
        ['Facilitator', ''],
        ['Note taker', ''],
      ]),
      _section('Attendees'),
      _attendees(4),
      _section('Team updates'),
      _table(['Team member', 'Done since last meeting', 'Planned next', 'Blockers'], _blanks(4, 4), widths: [1.4, 2.4, 2.4, 1.6], rowH: 44),
      _section('Discussion'),
      _text('', h: 100),
      _section('Action items'),
      _actions(4),
      _section('Next meeting'),
      _meta([
        ['Date', ''],
        ['Time', ''],
      ]),
    ],
  ),
  MinutesTemplate(
    'board',
    'Board meeting',
    'Formal board / committee minutes with quorum, reports, motions and votes.',
    (name, date, time) => [
      _title('Board Meeting Minutes'),
      _sub(name),
      _meta([
        ['Organisation', ''],
        ['Date', date],
        ['Location', ''],
        ['Called to order', time],
        ['Chairperson', ''],
        ['Secretary', ''],
        ['Quorum present', ''],
        ['Adjourned at', ''],
      ]),
      _section('Directors present'),
      _table(['Name', 'Position', 'Email (optional)', 'Attendance'], _blanks(5, 4), widths: [1.8, 1.6, 2.4, 1.2]),
      _section('Approval of previous minutes'),
      _text('', h: 50),
      _section('Reports'),
      _table(['Report', 'Presented by', 'Summary'], _blanks(3, 3), widths: [1.6, 1.4, 3.6]),
      _section('Motions & resolutions'),
      _motions(3),
      _section('Action items'),
      _actions(3),
      _section('Adjournment & signatures'),
      _meta([
        ['Chairperson', ''],
        ['Date', ''],
        ['Secretary', ''],
        ['Date', ''],
      ], rowH: 40),
    ],
  ),
  MinutesTemplate(
    'project',
    'Project status meeting',
    'Workstream RAG status, risks & issues, decisions and next actions.',
    (name, date, time) => [
      _title('Project Status Meeting'),
      _sub(name),
      _meta([
        ['Project', ''],
        ['Date', date],
        ['Project manager', ''],
        ['Time', time],
        ['Overall status', ''],
        ['Phase', ''],
      ]),
      _section('Attendees'),
      _attendees(4),
      _section('Workstream status'),
      _table(['Workstream', 'Owner', 'Status', 'Progress / notes', 'Next steps'], _blanks(4, 5), widths: [1.5, 1.1, 1, 2.2, 2]),
      _text('Status key: Green / On track  ·  Amber / At risk  ·  Red / Blocked', size: 11, color: '#5C7568'),
      _section('Risks & issues'),
      _table(['Risk / issue', 'Impact', 'Likelihood', 'Mitigation', 'Owner'], _blanks(3, 5), widths: [2.2, 0.9, 1, 2.4, 1.1]),
      _section('Decisions'),
      _decisions(2),
      _section('Action items'),
      _actions(4),
    ],
  ),
  MinutesTemplate(
    'client',
    'Client meeting',
    'External meeting record: objectives, requests, agreed next steps.',
    (name, date, time) => [
      _title('Client Meeting Minutes'),
      _sub(name),
      _meta([
        ['Client', ''],
        ['Date', date],
        ['Project / account', ''],
        ['Time', time],
        ['Location / call link', ''],
        ['Prepared by', ''],
      ]),
      _section('Attendees'),
      _attendees(4),
      _section('Meeting objectives'),
      _text('', h: 60),
      _section('Discussion summary'),
      _text('', h: 110),
      _section('Client requests & feedback'),
      _table(['Request / feedback', 'Priority', 'Owner', 'Due date'], _blanks(3, 4), widths: [3.6, 1, 1.3, 1.2]),
      _section('Agreed next steps'),
      _table(['#', 'Next step', 'Owner', 'Due date', 'Status'], _blanks(3, 5, numbered: true), widths: [0.4, 3.4, 1.4, 1.2, 1.2]),
      _section('Follow-up'),
      _meta([
        ['Next meeting', ''],
        ['Follow-up sent by', ''],
      ]),
    ],
  ),
  MinutesTemplate(
    'blank',
    'Simple minutes',
    'Just the essentials: meeting details, notes and action items.',
    (name, date, time) => [
      _title('Meeting Minutes'),
      _sub(name),
      _meta([
        ['Date', date],
        ['Time', time],
        ['Location', ''],
        ['Chair', ''],
      ]),
      _section('Attendees'),
      _attendees(3),
      _section('Notes'),
      _text('', h: 200),
      _section('Action items'),
      _actions(3),
    ],
  ),
];

/// Stacks template blocks down the pages; section headings always stay with their content.
void _layoutTemplate(Map<String, dynamic> item, List<Map<String, dynamic>> objs) {
  final pages = item['pages'] as List;
  var pageIdx = 0;
  var y = 34.0;
  final hs = objs.map((o) {
    o['y'] = 0.0;
    return bboxOf(o).height;
  }).toList();
  for (var i = 0; i < objs.length; i++) {
    final o = objs[i];
    final keepNext = o['keepNext'] == true, tight = o['tight'] == true;
    final need = hs[i] + (keepNext && i + 1 < objs.length ? 6 + (hs[i + 1] < 120 ? hs[i + 1] : 120) : 0);
    if (y + need > kPageH - 40 && y > 60) {
      pages.add(newPage());
      pageIdx++;
      y = 34;
    }
    o['y'] = y;
    ((pages[pageIdx] as Map)['objects'] as List).add(o);
    y +=
        hs[i] +
        (keepNext
            ? 6
            : tight
            ? 2
            : 14);
    o.remove('keepNext');
    o.remove('tight');
  }
}

/// A new meeting-minutes item, laid out from [template] like the website does.
/// With [previous], it continues that meeting series (see minutes_followup.dart):
/// `carried` is how many open action items came over.
Map<String, dynamic> createMinutesItem(String name, DateTime when, MinutesTemplate template, {Map<String, dynamic>? previous}) {
  final item = newItem(ItemKind.minutes, name)..['template'] = template.key;
  final date = DateFormat('EEE, d MMMM y').format(when);
  final time = DateFormat.jm().format(when);
  final objs = template.build(name, date, time);
  final carried = previous != null ? fillFromPrevious(objs, previous) : 0;
  _layoutTemplate(item, objs);
  if (previous != null) {
    attachPrevious(item, previous, {'name': name, 'date': date});
    item['carried'] = carried;
  }
  return item;
}

/// Meeting minutes written by Nestiy Record from what each person said, in order:
/// the people as attendees, each person's notes, then the whole conversation.
Map<String, dynamic> createRecordedMinutes(String name, DateTime when, List<({String speaker, String text})> said, {Duration? length}) {
  final item = newItem(ItemKind.minutes, name)
    ..['template'] = 'standard'
    ..['recorded'] = true;
  final date = DateFormat('EEE, d MMMM y').format(when);
  final time = DateFormat.jm().format(when);
  final people = <String>[];
  for (final s in said) {
    if (!people.contains(s.speaker)) people.add(s.speaker);
  }
  final mins = length == null ? '' : '${(length.inSeconds / 60).ceil()} min';
  final objs = <Map<String, dynamic>>[
    _title('Meeting Minutes'),
    _sub(name),
    _meta([
      ['Date', date],
      ['Time', time],
      ['Location', ''],
      [
        'Recorded',
        ['Nestiy Record', if (mins.isNotEmpty) mins].join(' · '),
      ],
    ]),
    _section('Attendees'),
    _table(
      ['Name', 'Role / organisation', 'Email (optional)', 'Attendance'],
      [
        for (final p in people) [p, '', '', 'Present'],
        if (people.isEmpty) ['', '', '', ''],
      ],
      widths: [1.8, 1.8, 2.4, 1.2],
    ),
    _section('What each person said'),
    for (final p in people) ...[
      _text(p, bold: true, color: '#0C3A2B')..['keepNext'] = true,
      ..._chunks(
        [
          for (final s in said)
            if (s.speaker == p) s.text,
        ].join(' '),
      ),
    ],
    _section('Conversation'),
    ..._chunks([for (final s in _merged(said)) '${s.speaker}: ${s.text}'].join('\n')),
    _section('Action items'),
    _actions(3),
  ];
  _layoutTemplate(item, objs);
  return item;
}

/// Phrases one after another by the same person, joined.
List<({String speaker, String text})> _merged(List<({String speaker, String text})> said) {
  final out = <({String speaker, String text})>[];
  for (final s in said) {
    if (out.isNotEmpty && out.last.speaker == s.speaker) {
      out[out.length - 1] = (speaker: s.speaker, text: '${out.last.text} ${s.text}');
    } else {
      out.add(s);
    }
  }
  return out;
}

/// Text boxes of at most about a third of a page each, so long text flows over the pages.
List<Map<String, dynamic>> _chunks(String text) {
  if (text.trim().isEmpty) return [_text('')];
  const maxChars = 900;
  final out = <Map<String, dynamic>>[];
  var cur = StringBuffer();
  for (final para in text.split('\n')) {
    for (final word in para.split(' ')) {
      if (cur.length + word.length + 1 > maxChars) {
        out.add(_text(cur.toString().trim()));
        cur = StringBuffer();
      }
      cur.write('$word ');
    }
    final s = cur.toString();
    cur = StringBuffer(s.isEmpty ? '' : '${s.trimRight()}\n');
  }
  if (cur.toString().trim().isNotEmpty) out.add(_text(cur.toString().trim()));
  return out;
}
