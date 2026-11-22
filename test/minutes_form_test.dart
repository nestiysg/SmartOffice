import 'package:flutter_test/flutter_test.dart';
import 'package:smart_office/office/minutes_form.dart';
import 'package:smart_office/office/minutes_templates.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/office/page_layout.dart';

import 'screens_test.dart' show loadFonts;

void main() {
  setUpAll(loadFonts);

  Map<String, dynamic> minutes() => createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first);

  test('reads the standard template as steps', () {
    final form = MinutesForm.read(minutes());
    expect(form.sections.map((s) => s.title).toList(), [
      'Meeting details',
      'Attendees',
      'Agenda',
      'Discussion & key points',
      'Decisions',
      'Action items',
      'Next meeting',
      'Approval',
    ]);
    final details = form.sections.first.parts.single as FieldsPart;
    expect(details.fields.map((f) => f.label), ['Date', 'Time', 'Location', 'Meeting type', 'Chair / facilitator', 'Minutes taken by']);
    expect(details.valueOf(0), 'Fri, 16 October 2026');
    final attendees = form.sections[1].parts.single as RowsPart;
    expect(attendees.columns, ['Name', 'Role / organisation', 'Email (optional)', 'Attendance']);
    expect(attendees.rows, isEmpty);
    expect(attendees.minRows, 4);
    expect((form.sections[2].parts.single as RowsPart).numberCol, 0);
    expect(form.sections[3].parts.single, isA<NotesPart>());
  });

  test('answers go back into the tables, numbered, with blank rows kept', () {
    final item = minutes();
    final form = MinutesForm.read(item);
    final agenda = form.sections[2].parts.single as RowsPart;
    agenda.rows.add(['', 'Budget', 'Ann', '10 min']);
    agenda.rows.add(['', 'Hiring', 'Bo', '']);
    (form.sections[3].parts.single as NotesPart).setText('Budget: approved\nHiring: two roles');
    form.setName('Weekly sync 2');
    form.apply();
    final cells = agenda.table['cells'] as List;
    expect(cells[1], ['1', 'Budget', 'Ann', '10 min']);
    expect(cells[2], ['2', 'Hiring', 'Bo', '']);
    expect(cells.length, 5); // heading + 4 rows, like the template
    expect(cells[4][0], '4');
    expect(item['name'], 'Weekly sync 2');
    expect(form.subtitle!['text'], 'Weekly sync 2');

    // Read again: the same answers come back.
    final again = MinutesForm.read(item);
    expect((again.sections[2].parts.single as RowsPart).rows.length, 2);
  });

  test('a long table pushes what follows down and onto a new page, without overlaps', () {
    final item = minutes();
    final pagesBefore = itemPages(item).length;
    final form = MinutesForm.read(item);
    final attendees = form.sections[1].parts.single as RowsPart;
    for (var i = 0; i < 30; i++) {
      attendees.rows.add(['Person $i', 'Team', 'p$i@example.com', 'Present']);
    }
    form.apply();
    expect(itemPages(item).length, greaterThan(pagesBefore));
    for (final page in itemPages(item)) {
      final boxes = pageObjects(page).map(bboxOf).toList()..sort((a, b) => a.top.compareTo(b.top));
      for (var i = 1; i < boxes.length; i++) {
        expect(boxes[i].top, greaterThanOrEqualTo(boxes[i - 1].bottom - 0.01));
      }
      for (final b in boxes) {
        expect(b.bottom, lessThanOrEqualTo(kPageH));
      }
    }
    // Removing them again drops the extra page.
    attendees.rows.clear();
    form.apply();
    expect(itemPages(item).length, pagesBefore);
  });

  test('laying out an untouched template again changes nothing', () {
    final item = minutes();
    List<List<double>> ys() => [
      for (final p in itemPages(item)) [for (final o in pageObjects(p)) numOr(o['y'], 0)],
    ];
    final before = ys();
    MinutesForm.read(item).apply();
    expect(ys(), before);
  });

  test('field kinds', () {
    expect(specFor('Date').kind, AnswerKind.date);
    expect(specFor('Due date').kind, AnswerKind.date);
    expect(specFor('Time').kind, AnswerKind.time);
    expect(specFor('Attendance').choices, contains('Apologies'));
    expect(specFor('Location').kind, AnswerKind.text);
  });

  test('list markers', () {
    Map<String, dynamic> list(bool ordered, String? style) => {
      'type': 'list',
      'ordered': ordered,
      'listStyle': ?style,
      'items': ['a', 'b', 'c', 'd'],
    };
    expect(listMarker(list(true, null), 3), '4.');
    expect(listMarker(list(true, 'paren'), 0), '1)');
    expect(listMarker(list(true, 'lower-alpha'), 27), 'ab.');
    expect(listMarker(list(true, 'upper-roman'), 3), 'IV.');
    expect(listMarker(list(false, null), 0), '•');
    expect(listMarker(list(false, 'check'), 0), '✓');
  });
}
