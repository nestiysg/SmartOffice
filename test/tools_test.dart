import 'package:flutter_test/flutter_test.dart';
import 'package:smart_office/office/calc.dart';
import 'package:smart_office/office/drawing.dart';
import 'package:smart_office/office/holiday_themes.dart';
import 'package:smart_office/office/minutes_share.dart';
import 'package:smart_office/office/minutes_templates.dart';
import 'package:smart_office/office/office_doc.dart';

import 'screens_test.dart' show loadFonts;

void main() {
  setUpAll(loadFonts);

  test('calculation boxes work out sums', () {
    expect(evaluate('4.2 × 3.5 + 2'), closeTo(16.7, 1e-9));
    expect(evaluate('(2 + 3) * 4'), 20);
    expect(evaluate('10 ÷ 4'), 2.5);
    expect(evaluate('2^3 - 1'), 7);
    expect(evaluate('50% * 200'), 100);
    expect(evaluate('√16 + 2π'), closeTo(4 + 2 * 3.14159265, 1e-6));
    expect(evaluate('1,200 x 3'), 3600);
    expect(evaluate('−5 + 2'), -3);
    expect(evaluate('2 +'), isNull);
    expect(evaluate('hello'), isNull);
    expect(evaluate('1/0'), isNull);
    expect(formatNumber(16.700000001), '16.7');
    expect(calcText('Floor', '4.2 × 3.5'), 'Floor: 4.2 × 3.5 = 14.7');
    final box = newCalcBox('design', 'Floor', '4.2 × 3.5');
    expect(box['type'], 'text'); // the website shows it as a text box
    expect(box['text'], 'Floor: 4.2 × 3.5 = 14.7');
    expect((box['calc'] as Map)['expr'], '4.2 × 3.5');
  });

  test('measurements, at actual size and to scale', () {
    expect(lengthLabel(378, 1), '10.0 cm');
    expect(lengthLabel(378, 100), '10.00 m');
    expect(lengthLabel(37.8, 50), '50.0 cm');
    final sq = [const Offset(0, 0), const Offset(378, 0), const Offset(378, 378), const Offset(0, 378)];
    expect(areaLabel(sq, 1), '100.0 cm²');
    expect(areaLabel(sq, 100), '100.00 m²');
    final d = newDimension(const Offset(10, 10), const Offset(10 + 378, 10), 100);
    expect(d['type'], 'dimension');
    expect(d['label'], '10.00 m');
    final page = newPage()..['objects'] = [d, newArea(sq, 100)];
    expect(measurementsOn(page).map((m) => m.value), ['10.00', '100.00']);
  });

  test('moving and resizing keeps photos in proportion', () {
    final photo = <String, dynamic>{'type': 'image', 'x': 100.0, 'y': 100.0, 'w': 200.0, 'h': 100.0};
    final before = geometryOf(photo);
    translateObject(photo, 30, -20);
    expect([photo['x'], photo['y']], [130.0, 80.0]);
    resizeObject(photo, 300, 0);
    expect([photo['w'], photo['h']], [300.0, 150.0]);
    restoreGeometry(photo, before);
    expect([photo['x'], photo['y'], photo['w'], photo['h']], [100.0, 100.0, 200.0, 100.0]);
    final stroke = newStroke('pen', '#000', 2, const Offset(1, 1));
    addStrokePoint(stroke, const Offset(5, 5));
    translateObject(stroke, 10, 10);
    expect((stroke['points'] as List).last, {'x': 15.0, 'y': 15.0});
  });

  test('share: attendees, owners and due dates are read like the website', () {
    final item = createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first);
    final tables = itemPages(item).expand(pageObjects).where((o) => o['type'] == 'table').toList();
    final attendees = tables[1]['cells'] as List;
    attendees[1] = ['Ann Lee', 'PM', 'ann@example.com', 'Present'];
    attendees[2] = ['Bo Tan', 'Dev', '', 'Present'];
    final actions = tables.firstWhere((t) => (t['cells'] as List).first[1] == 'Action')['cells'] as List;
    actions[1] = ['1', 'Book the venue', 'Ann', '24 Oct', 'Not started'];
    actions[2] = ['2', 'Send the budget', 'Bo Tan', 'tomorrow', ''];
    final d = collectMinutes(item);
    expect(d.meetingDate, 'Fri, 16 October 2026');
    expect(d.attendees.map((a) => a.name), ['Ann Lee', 'Bo Tan']);
    expect(d.tasks.length, 2);
    expect(d.tasks[0].email, 'ann@example.com'); // first name matches the attendee
    expect(d.tasks[0].due, '2026-10-24');
    expect(d.tasks[1].due, '2026-10-17'); // "tomorrow" from the meeting date
    expect(d.tasks[1].email, '');
    expect(d.context, contains('Book the venue'));

    d.attendees[1].email = 'bo@example.com';
    expect(writeBackEmails(item, d.attendees), isTrue);
    expect(attendees[2][2], 'bo@example.com');
  });

  test('due dates', () {
    final ref = DateTime(2026, 10, 16); // a Friday
    expect(parseDue('2026-11-03', ref), '2026-11-03');
    expect(parseDue('3/11', ref), '2026-11-03');
    expect(parseDue('Nov 3', ref), '2026-11-03');
    expect(parseDue('next monday', ref), '2026-10-19');
    expect(parseDue('Fri', ref), '2026-10-23');
    expect(parseDue('5 Jan', ref), '2027-01-05'); // already well past this year: next January
    expect(parseDue('someday', ref), '');
  });

  test('holiday themes for Nestiy', () {
    expect(holidayTheme('Christmas Day'), 'christmas');
    expect(holidayTheme('Boxing Day'), 'christmas');
    expect(holidayTheme("New Year's Day"), 'new-year');
    expect(holidayTheme('Chinese New Year'), 'lunar-new-year');
    expect(holidayTheme('Lunar New Year'), 'lunar-new-year');
    expect(holidayTheme('Deepavali'), 'deepavali');
    expect(holidayTheme('Hari Raya Puasa'), 'eid');
    expect(holidayTheme('Eid al-Adha'), 'eid');
    expect(holidayTheme('Vesak Day'), 'vesak');
    expect(holidayTheme('Good Friday'), 'good-friday');
    expect(holidayTheme('Easter Monday'), 'easter');
    expect(holidayTheme('Labour Day'), 'labour-day');
    expect(holidayTheme('National Day'), 'national-day');
    expect(holidayTheme('Independence Day'), 'national-day');
    expect(holidayTheme('Thanksgiving Day'), 'thanksgiving');
    expect(holidayTheme('Mid-Autumn Festival'), 'mid-autumn');
    expect(holidayTheme('Holi'), 'holi');
    expect(holidayTheme('Whit Monday'), 'generic');
  });
}
