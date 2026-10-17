// Meeting minutes as a step-by-step form. The minutes stay the same pages and
// tables as on the website (so the PDF looks like the template); this reads
// them into sections the app shows one at a time, writes the answers back into
// the same tables and text boxes, and lays the pages out again like the
// website's layoutTemplate().

import 'dart:math' as math;

import 'office_doc.dart';
import 'page_edits.dart';
import 'page_layout.dart';

const _blockTypes = {'text', 'list', 'table', 'image'};

/// What kind of answer a field or column takes.
enum AnswerKind { text, date, time, choice, person }

class FieldSpec {
  const FieldSpec(this.kind, [this.choices = const []]);
  final AnswerKind kind;
  final List<String> choices;
}

/// Labels and columns that name someone, picked from the attendees.
const _personLabels = {
  'owner',
  'presenter',
  'presented by',
  'agreed by',
  'moved',
  'seconded',
  'chair',
  'chair / facilitator',
  'chairperson',
  'facilitator',
  'minutes taken by',
  'note taker',
  'secretary',
  'prepared by',
  'approved by',
  'project manager',
  'follow-up sent by',
  'team member',
};

/// Guesses the input for a label or column heading ("Date", "Status"…).
FieldSpec specFor(String label) {
  final l = label.trim().toLowerCase();
  if (l == 'attendance') return const FieldSpec(AnswerKind.choice, ['Present', 'Apologies', 'Absent', 'Remote']);
  if (l == 'status') return const FieldSpec(AnswerKind.choice, ['Not started', 'In progress', 'Done', 'Blocked']);
  if (l == 'overall status') return const FieldSpec(AnswerKind.choice, ['Green', 'Amber', 'Red']);
  if (l == 'outcome') return const FieldSpec(AnswerKind.choice, ['Agreed', 'Deferred', 'Rejected', 'Under review']);
  if (l == 'result') return const FieldSpec(AnswerKind.choice, ['Carried', 'Defeated', 'Tabled']);
  if (l == 'priority' || l == 'impact' || l == 'likelihood') return const FieldSpec(AnswerKind.choice, ['High', 'Medium', 'Low']);
  if (l == 'quorum present') return const FieldSpec(AnswerKind.choice, ['Yes', 'No']);
  if (l.contains('date') || l == 'next meeting') return const FieldSpec(AnswerKind.date);
  if (_personLabels.contains(l)) return const FieldSpec(AnswerKind.person);
  if (l == 'time' || l == 'called to order' || l == 'adjourned at') return const FieldSpec(AnswerKind.time);
  return const FieldSpec(AnswerKind.text);
}

/// One part of a section: label/value fields, a table of rows, or free notes.
sealed class FormPart {}

class FieldsPart extends FormPart {
  FieldsPart(this.table, this.fields);
  final Map<String, dynamic> table;

  /// (label, row, value column)
  final List<({String label, int r, int c})> fields;

  String valueOf(int i) {
    final f = fields[i];
    final cells = tableCells(table);
    return f.c < cells[f.r].length ? cells[f.r][f.c] : '';
  }

  void setValue(int i, String v) => setCell(table, fields[i].r, fields[i].c, v);
}

class RowsPart extends FormPart {
  RowsPart(this.table, this.columns, this.rows, this.minRows, this.numberCol);
  final Map<String, dynamic> table;

  /// Column headings ("Name", "Role / organisation"…).
  final List<String> columns;

  /// The filled-in rows (blank template rows are left out).
  final List<List<String>> rows;

  /// Rows the template had, kept as blank lines to write on by hand.
  final int minRows;

  /// The "#" column, numbered automatically; -1 if none.
  final int numberCol;

  bool get hasHeader => table['header'] == true;

  /// Columns the person fills in.
  List<int> get inputCols => [
    for (var c = 0; c < columns.length; c++)
      if (c != numberCol) c,
  ];

  /// Writes [rows] back into the table, numbered, padded with blank rows.
  void writeBack() {
    final cells = (table['cells'] as List);
    final rowH = (table['rowH'] as List?) ?? [];
    final head = hasHeader && cells.isNotEmpty ? cells.first : null;
    final headH = hasHeader && rowH.isNotEmpty ? rowH.first : null;
    final dataH = rowH.length > (hasHeader ? 1 : 0) ? rowH[hasHeader ? 1 : 0] : 28;
    final out = <List<String>>[for (final r in rows) List<String>.from(r)];
    while (out.length < math.max(1, minRows)) {
      out.add(List<String>.filled(columns.length, '', growable: true));
    }
    if (numberCol >= 0) {
      for (var i = 0; i < out.length; i++) {
        out[i][numberCol] = '${i + 1}';
      }
    }
    table['cells'] = [?head, ...out];
    table['rowH'] = [?headH, for (var i = 0; i < out.length; i++) dataH];
  }
}

class NotesPart extends FormPart {
  NotesPart(this.obj, this.minH);
  final Map<String, dynamic> obj;
  final double minH;

  String get text => strOf(obj['text']);

  void setText(String v) {
    obj['text'] = v.replaceAll(RegExp(r'\s+$'), '');
    obj['h'] = math.max(minH, textLayout(obj).h);
  }
}

class MinutesSection {
  MinutesSection(this.title);
  final String title;
  final List<FormPart> parts = [];
  final List<String> hints = [];
}

/// The current meeting of a minutes item, read as sections.
class MinutesForm {
  MinutesForm._(this.item, this.sections, this.subtitle);

  final Map<String, dynamic> item;
  final List<MinutesSection> sections;

  /// The line under the title that repeats the meeting name.
  final Map<String, dynamic>? subtitle;

  static List<int> _currentPages(Map<String, dynamic> item) {
    final pages = itemPages(item);
    return [
      for (var i = 0; i < pages.length; i++)
        if (pageMeeting(pages[i]) == 0) i,
    ];
  }

  /// The current meeting's text boxes, tables and photos, top to bottom.
  static List<Map<String, dynamic>> _blocks(Map<String, dynamic> item) {
    final pages = itemPages(item);
    final out = <Map<String, dynamic>>[];
    for (final i in _currentPages(item)) {
      final objs = pageObjects(pages[i]).where((o) => _blockTypes.contains(o['type'])).toList()
        ..sort((a, b) => numOr(a['y'], 0).compareTo(numOr(b['y'], 0)));
      out.addAll(objs);
    }
    return out;
  }

  static bool _isHeading(Map o) => o['type'] == 'text' && o['bg'] != null && o['bold'] == true;
  static bool _isTitle(Map o) => o['type'] == 'text' && numOr(o['fontSize'], 13) >= 20;

  factory MinutesForm.read(Map<String, dynamic> item) {
    final sections = [MinutesSection('Meeting details')];
    Map<String, dynamic>? subtitle;
    var sawTable = false;
    for (final o in _blocks(item)) {
      final sec = sections.last;
      if (_isHeading(o)) {
        sections.add(MinutesSection(strOf(o['text']).trim().isEmpty ? 'Section' : strOf(o['text']).trim()));
        continue;
      }
      if (_isTitle(o)) continue;
      if (o['type'] == 'text') {
        final size = numOr(o['fontSize'], 13);
        if (sections.length == 1 && !sawTable && subtitle == null && o['bold'] != true) {
          subtitle = o; // "Weekly sync — 10 Oct" under the title
        } else if (size < 12 && o['keep'] == true) {
          sec.hints.add(strOf(o['text']));
        } else {
          sec.parts.add(NotesPart(o, o['keep'] == true ? numOr(o['h'], 0) : 0));
        }
      } else if (o['type'] == 'table') {
        sawTable = true;
        final cells = tableCells(o);
        if (cells.isEmpty) continue;
        final labels = listOf(o['labelCols']).map((v) => numOr(v, -1).toInt()).toList();
        if (labels.isNotEmpty) {
          final fields = <({String label, int r, int c})>[];
          for (var r = 0; r < cells.length; r++) {
            for (final c in labels) {
              if (c + 1 < cells[r].length && cells[r][c].trim().isNotEmpty) fields.add((label: cells[r][c].trim(), r: r, c: c + 1));
            }
          }
          sec.parts.add(FieldsPart(o, fields));
        } else {
          final header = o['header'] == true;
          final cols = listOf(o['colW']).length;
          final names = [
            for (var c = 0; c < cols; c++)
              header && c < cells[0].length && cells[0][c].trim().isNotEmpty ? cells[0][c].trim() : 'Column ${c + 1}',
          ];
          final numberCol = names.indexOf('#');
          final data = cells.skip(header ? 1 : 0).toList();
          final filled = [
            for (final r in data)
              if ([
                for (var c = 0; c < r.length; c++)
                  if (c != numberCol) r[c],
              ].any((v) => v.trim().isNotEmpty))
                [for (var c = 0; c < cols; c++) c < r.length ? r[c] : ''],
          ];
          sec.parts.add(RowsPart(o, names, filled, data.length, numberCol));
        }
      }
    }
    return MinutesForm._(item, sections.where((s) => s.parts.isNotEmpty || s.hints.isNotEmpty).toList(), subtitle);
  }

  String get name => strOf(item['name']);

  /// Everyone named in the attendee tables so far, for "who" fields.
  List<String> attendeeNames() {
    final out = <String>[];
    for (final s in sections) {
      for (final p in s.parts) {
        if (p is! RowsPart) continue;
        final c = p.columns.indexWhere((n) => n.toLowerCase() == 'name');
        if (c < 0) continue;
        for (final r in p.rows) {
          final n = r[c].trim();
          if (n.isNotEmpty && !out.contains(n)) out.add(n);
        }
      }
    }
    return out;
  }

  void setName(String name) {
    item['name'] = name;
    final sub = subtitle;
    if (sub != null) sub['text'] = name;
    final meetings = item['meetings'];
    if (meetings is List && meetings.isNotEmpty && meetings.first is Map) (meetings.first as Map)['name'] = name;
  }

  /// Writes every section back and lays the current meeting's pages out again.
  void apply() {
    for (final s in sections) {
      for (final p in s.parts) {
        if (p is RowsPart) p.writeBack();
      }
    }
    relayout(item);
  }

  /// Stacks the current meeting's blocks down its pages like the website's
  /// layoutTemplate(): headings stay with what follows, pages are added or
  /// dropped as needed. Drawings stay where they are.
  static void relayout(Map<String, dynamic> item) {
    final pages = item['pages'] as List;
    final blocks = _blocks(item);
    var idx = _currentPages(item);
    if (idx.isEmpty) return;
    for (final i in idx) {
      (pages[i] as Map)['objects'] = pageObjects(pages[i] as Map<String, dynamic>).where((o) => !_blockTypes.contains(o['type'])).toList();
    }
    final hs = blocks.map((o) => bboxOf(o).height).toList();
    var cur = 0;
    var y = 34.0;
    for (var i = 0; i < blocks.length; i++) {
      final o = blocks[i];
      final keepNext = _isHeading(o), tight = _isTitle(o);
      final need = hs[i] + (keepNext && i + 1 < blocks.length ? 6 + math.min(hs[i + 1], 120) : 0);
      if (y + need > kPageH - 40 && y > 60) {
        cur++;
        if (cur >= idx.length) {
          pages.insert(idx.last + 1, newPage());
          idx = _currentPages(item);
        }
        y = 34;
      }
      o['y'] = y;
      ((pages[idx[cur]] as Map)['objects'] as List).add(o);
      y += hs[i] + (keepNext ? 6 : (tight ? 2 : 14));
    }
    // Drop now-empty pages at the end of the meeting.
    for (var k = idx.length - 1; k > cur; k--) {
      final p = pages[idx[k]] as Map<String, dynamic>;
      if (pageObjects(p).isEmpty && pageLines(p).isEmpty) pages.removeAt(idx[k]);
    }
    relabelMeetings(item);
  }
}
