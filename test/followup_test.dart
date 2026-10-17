import 'package:flutter_test/flutter_test.dart';
import 'package:smart_office/office/minutes_followup.dart';
import 'package:smart_office/office/minutes_templates.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/office/page_edits.dart';

import 'screens_test.dart' show loadFonts;

List<Map<String, dynamic>> tables(Map<String, dynamic> item, {int meeting = 0}) =>
    itemPages(item).where((p) => pageMeeting(p) == meeting).expand(pageObjects).where((o) => o['type'] == 'table').toList();

void main() {
  setUpAll(loadFonts);

  test('continuing a meeting carries over attendees, open actions and pending decisions', () {
    final prev = createMinutesItem('Weekly sync — 09 Oct', DateTime(2026, 10, 9, 9, 30), kMinutesTemplates.first);
    final t = tables(prev);
    (t[0]['cells'] as List)[1][1] = 'Room 4.02'; // Location
    (t[0]['cells'] as List)[2][1] = 'Ann Lee'; // Chair / facilitator
    (t[1]['cells'] as List)[1] = ['Ann Lee', 'PM', 'ann@example.com', 'Present'];
    (t[1]['cells'] as List)[2] = ['Bo Tan', 'Dev', '', 'Apologies'];
    final decisions = t.firstWhere((x) => (x['cells'] as List).first[1] == 'Decision')['cells'] as List;
    decisions[1] = ['1', 'Move launch', 'All', 'Deferred'];
    decisions[2] = ['2', 'Hire a designer', 'All', 'Agreed'];
    final actions = t.firstWhere((x) => (x['cells'] as List).first[1] == 'Action')['cells'] as List;
    actions[1] = ['1', 'Book the venue', 'Ann', '24 Oct', 'Done'];
    actions[2] = ['2', 'Send the budget', 'Bo', '30 Oct', 'In progress'];
    final next = t.firstWhere((x) => (x['cells'] as List).first[0] == 'Date' && (x['cells'] as List).length == 2)['cells'] as List;
    next[0][1] = '16 Oct 2026';
    next[0][3] = '10:00 AM';

    expect(minutesDateOf(prev), 'Fri, 9 October 2026');
    expect(nextMeetingOf(prev, DateTime(2026, 10, 9, 9, 30)), DateTime(2026, 10, 16, 10));
    expect(followUpName(strOf(prev['name']), DateTime(2026, 10, 16)), 'Weekly sync — 16 Oct');

    final item = createMinutesItem('Weekly sync — 16 Oct', DateTime(2026, 10, 16, 10), kMinutesTemplates.first, previous: prev);
    expect(item['carried'], 1);
    expect(meetingCount(item), 2);
    expect((item['meetings'] as List).map((m) => (m as Map)['name']), ['Weekly sync — 16 Oct', 'Weekly sync — 09 Oct']);
    expect(item['seriesOf'], prev['id']);

    final nt = tables(item);
    expect((nt[0]['cells'] as List)[1][1], 'Room 4.02'); // details copied
    expect((nt[0]['cells'] as List)[0][1], 'Fri, 16 October 2026'); // but not the date
    expect((nt[1]['cells'] as List)[1], ['Ann Lee', 'PM', 'ann@example.com', '']); // attendance cleared
    expect((nt[1]['cells'] as List)[2][0], 'Bo Tan');
    final newActions = nt.firstWhere((x) => (x['cells'] as List).first[1] == 'Action')['cells'] as List;
    expect(newActions[1], ['1', 'Send the budget', 'Bo', '30 Oct', 'In progress']); // the done one stays behind
    final newDecisions = nt.firstWhere((x) => (x['cells'] as List).first[1] == 'Decision')['cells'] as List;
    expect(newDecisions[1][1], 'Move launch');
    final agenda = nt.firstWhere((x) => (x['cells'] as List).first[1] == 'Agenda item')['cells'] as List;
    expect(agenda[1], ['1', 'Review of previous minutes and open actions', 'Ann Lee', '']);

    // the earlier meeting is attached below, marked as previous
    final old = itemPages(item).where((p) => pageMeeting(p) == 1).toList();
    expect(old.length, itemPages(prev).length);
    expect(old.first['meetingLabel'], 'Weekly sync — 09 Oct · Fri, 9 October 2026');
    expect(tables(item, meeting: 1)[1]['cells'], (t[1]['cells'] as List));
    // and is a copy: changing the new file leaves the old one alone
    ((tables(item, meeting: 1)[1]['cells'] as List)[1] as List)[0] = 'Changed';
    expect((t[1]['cells'] as List)[1][0], 'Ann Lee');
  });
}
